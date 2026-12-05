import 'dart:convert';
import 'dart:io';

class ServerApiException implements Exception {
  const ServerApiException(this.message, {this.code});
  final String message;
  final int? code;
  @override
  String toString() => message;
}

class AuthSession {
  const AuthSession(
      {required this.accessToken,
      required this.userId,
      required this.tenantId,
      required this.displayName});
  final String accessToken;
  final String userId;
  final String tenantId;
  final String displayName;
}

class AgentSummary {
  const AgentSummary(
      {required this.id, required this.name, this.description = ''});
  final String id;
  final String name;
  final String description;
}

class GovernanceDecision {
  const GovernanceDecision({
    required this.verdict,
    this.decisionId,
    this.incidentId,
    this.reasonCode,
    this.traceId,
    this.message,
    this.dispatchStatus,
    this.pauseReason,
    this.allowedActions = const [],
  });

  final String verdict;
  final String? decisionId;
  final String? incidentId;
  final String? reasonCode;
  final String? traceId;
  final String? message;
  final String? dispatchStatus;
  final String? pauseReason;
  final List<String> allowedActions;

  bool get blocked => const {'block', 'error', 'unknown'}.contains(verdict);
  bool get paused =>
      const {'pause', 'require_approval'}.contains(verdict) ||
      pauseReason == 'SECURITY_REVIEW';

  factory GovernanceDecision.fromJson(Map<String, dynamic> json) {
    final reasonCodes = json['reasonCodes'];
    final actions = json['allowedActions'];
    return GovernanceDecision(
      verdict: '${json['decision'] ?? json['verdict'] ?? 'unknown'}',
      decisionId: json['decisionId']?.toString(),
      incidentId: json['incidentId']?.toString(),
      reasonCode: reasonCodes is List && reasonCodes.isNotEmpty
          ? reasonCodes.first.toString()
          : null,
      traceId: json['traceId']?.toString(),
      message: (json['message'] ?? json['userMessage'])?.toString(),
      dispatchStatus: json['dispatchStatus']?.toString(),
      pauseReason: json['pauseReason']?.toString(),
      allowedActions: actions is List
          ? actions.map((value) => value.toString()).toList()
          : const [],
    );
  }
}

class ExecutionReceipt {
  const ExecutionReceipt(
      {required this.executionId,
      required this.conversationId,
      required this.status,
      this.governanceDecision});
  final String executionId;
  final String conversationId;
  final String status;
  final GovernanceDecision? governanceDecision;
}

class LocalToolCall {
  const LocalToolCall(
      {required this.callId,
      required this.executionId,
      this.parentExecutionId,
      required this.agentId,
      required this.deviceId,
      required this.workspaceId,
      required this.toolCode,
      required this.arguments,
      required this.expiresAt});
  final String callId;
  final String executionId;
  final String? parentExecutionId;
  final String agentId;
  final String deviceId;
  final String workspaceId;
  final String toolCode;
  final Map<String, dynamic> arguments;
  final DateTime expiresAt;

  factory LocalToolCall.fromJson(Map<String, dynamic> json) => LocalToolCall(
        callId: json['callId'] as String,
        executionId: json['executionId'] as String,
        parentExecutionId: json['parentExecutionId'] as String?,
        agentId: json['agentId'] as String,
        deviceId: json['deviceId'] as String,
        workspaceId: json['workspaceId'] as String,
        toolCode: json['toolCode'] as String,
        arguments: Map<String, dynamic>.from(json['arguments'] as Map),
        expiresAt: DateTime.parse(json['expiresAt'] as String),
      );
}

class LocalToolResult {
  const LocalToolResult(
      {required this.callId,
      required this.success,
      required this.output,
      this.error});
  final String callId;
  final bool success;
  final String output;
  final String? error;
  Map<String, dynamic> toJson() => {
        'success': success,
        'output': output,
        if (error != null)
          'error': error!.length <= 4000
              ? error
              : '${error!.substring(0, 3980)}[错误摘要已截断]',
      };
}

/// 仅与企业 Server 通信；模型密钥和 Agent 循环均不进入桌面端。
class ServerApi {
  ServerApi(Uri baseUrl, {HttpClient? httpClient})
      : baseUrl = _validateBase(baseUrl),
        _http = httpClient ?? HttpClient() {
    _http.connectionTimeout = const Duration(seconds: 15);
  }
  final Uri baseUrl;
  final HttpClient _http;
  AuthSession? _session;
  AuthSession? get session => _session;
  bool _closed = false;

  static Uri _validateBase(Uri uri) {
    final loopback = ['localhost', '127.0.0.1', '::1'].contains(uri.host);
    if (uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.scheme != 'https' && !(uri.scheme == 'http' && loopback))) {
      throw const ServerApiException('请输入 HTTPS Server 地址；本机调试可使用 HTTP。');
    }
    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    return uri.replace(path: path.isEmpty ? '/api' : path);
  }

  Future<AuthSession> login(String username, String password) async {
    final data = await _request('POST', '/auth/login',
        body: {
          'username': username,
          'password': password,
        },
        authenticated: false) as Map;
    final user = data['userInfo'] as Map;
    final token = data['accessToken'] as String;
    if (token.isEmpty || user['id'] == null || user['tenantId'] == null) {
      throw const ServerApiException('Server 未返回有效的企业身份。');
    }
    return _session = AuthSession(
        accessToken: token,
        userId: user['id'].toString(),
        tenantId: user['tenantId'].toString(),
        displayName:
            (user['nickname'] ?? user['username'] ?? username).toString());
  }

  Future<List<AgentSummary>> listAgents() async {
    final agents = <AgentSummary>[];
    var page = 1;
    while (true) {
      final data = await _request('GET', '/agents', query: {
        'page': '$page',
        'size': '100',
        'status': 'active',
      }) as Map;
      final records = data['records'] as List;
      agents.addAll(records
          .whereType<Map>()
          .where((v) => v['status'] == 'active')
          .map((v) => AgentSummary(
              id: v['id'].toString(),
              name: v['name'].toString(),
              description: (v['description'] ?? '').toString())));
      if (records.isEmpty ||
          agents.length >= (data['total'] as num? ?? records.length) ||
          page >= 100) {
        break;
      }
      page++;
    }
    return agents;
  }

  Future<ExecutionReceipt> executeAgent(
    String agentId,
    String prompt, {
    String? conversationId,
    String? deviceId,
    String? workspaceId,
  }) async {
    if (prompt.trim().isEmpty) throw const ServerApiException('请输入任务内容。');
    final data =
        await _request('POST', '/agents/${_id(agentId)}/execute', body: {
      'prompt': prompt,
      if (conversationId != null) 'conversationId': conversationId,
      if (deviceId != null)
        'context': {
          'desktopDeviceId': deviceId,
          'desktopWorkspaceId': workspaceId,
        },
    }) as Map;
    final securityDecision =
        data['securityDecision'] ?? data['governanceDecision'];
    return ExecutionReceipt(
        executionId: data['executionId'] as String,
        conversationId: data['conversationId'] as String? ?? '',
        status: data['status'] as String? ?? 'queued',
        governanceDecision: securityDecision is Map
            ? GovernanceDecision.fromJson(
                Map<String, dynamic>.from(securityDecision))
            : null);
  }

  Future<Map<String, dynamic>> execution(
          String agentId, String executionId) async =>
      Map<String, dynamic>.from(await _request(
              'GET', '/agents/${_id(agentId)}/executions/${_id(executionId)}')
          as Map);

  Future<List<Map<String, dynamic>>> executionLogs(
      String agentId, String executionId) async {
    final data = await _request(
        'GET', '/agents/${_id(agentId)}/executions/${_id(executionId)}/logs',
        query: {'page': '1', 'size': '100'}) as Map;
    return (data['records'] as List)
        .map((v) => Map<String, dynamic>.from(v as Map))
        .toList();
  }

  Future<void> stopExecution(String agentId, String executionId) async {
    await _request(
        'POST', '/agents/${_id(agentId)}/executions/${_id(executionId)}/stop');
  }

  Future<List<Map<String, dynamic>>> listExecutions(String agentId) async {
    final data = await _request('GET', '/agents/${_id(agentId)}/executions',
        query: {'page': '1', 'size': '100'}) as Map;
    return (data['records'] as List)
        .map((value) => Map<String, dynamic>.from(value as Map))
        .toList();
  }

  Future<void> submitExecutionInput(String agentId, String executionId,
      {required String approvalId, required bool approved}) async {
    await _request(
        'POST', '/agents/${_id(agentId)}/executions/${_id(executionId)}/input',
        body: {
          'approvalId': approvalId,
          'approvalDecision': approved ? 'approve' : 'deny'
        });
  }

  Future<String> registerDevice() async {
    final data = await _request('POST', '/desktop/devices', body: {
      'name': 'SchemaPlex Desktop',
      'platform': Platform.operatingSystem,
      'supportsExactEdit': true,
      'supportsReadRange': true,
    }) as Map;
    final deviceId = data['deviceId'] as String;
    final backend = Platform.isMacOS
        ? 'MACOS_SEATBELT'
        : Platform.isWindows
            ? 'WINDOWS_MXC'
            : 'UNSUPPORTED';
    await _request(
      'POST',
      '/system/sandbox-policy/runtime/desktop/acknowledge',
      body: {'deviceId': deviceId, 'backend': backend},
    );
    return deviceId;
  }

  Future<List<LocalToolCall>> pendingTools(String deviceId) async =>
      (await _request('GET', '/desktop/devices/${_id(deviceId)}/calls') as List)
          .map((v) =>
              LocalToolCall.fromJson(Map<String, dynamic>.from(v as Map)))
          .toList();

  Future<void> completeTool(String deviceId, LocalToolResult result) async {
    await _request('POST',
        '/desktop/devices/${_id(deviceId)}/calls/${_id(result.callId)}/result',
        body: result.toJson());
  }

  Future<void> validateTool(String deviceId, String callId) async {
    await _request(
        'GET', '/desktop/devices/${_id(deviceId)}/calls/${_id(callId)}');
  }

  Future<void> unregisterDevice(String deviceId) async {
    await _request('DELETE', '/desktop/devices/${_id(deviceId)}');
  }

  Future<void> logout() async {
    try {
      if (_session != null) await _request('POST', '/auth/logout');
    } finally {
      _session = null;
    }
  }

  void close() {
    _closed = true;
    _session = null;
    _http.close(force: true);
  }

  Future<dynamic> workspaceRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) =>
      _request(method, path,
          body: body,
          query: query,
          responseTimeout: method == 'POST' &&
                  path.startsWith('/semantic/versions/') &&
                  path.endsWith('/configuration/suggestions')
              ? const Duration(seconds: 100)
              : const Duration(seconds: 30));

  Future<Map<String, dynamic>> uploadWorkspaceAttachment(
      String name, List<int> bytes) async {
    if (bytes.isEmpty || bytes.length > 20 * 1024 * 1024) {
      throw const ServerApiException('附件大小应在 1 B 至 20 MiB 之间。');
    }
    final boundary = 'schemaplex-${DateTime.now().microsecondsSinceEpoch}';
    final safeName = name.replaceAll(RegExp(r'["\r\n]'), '_');
    final request = await _workspaceHttp('POST', '/desktop/attachments');
    request.headers.contentType = ContentType('multipart', 'form-data',
        parameters: {'boundary': boundary});
    request.add(utf8.encode(
        '--$boundary\r\nContent-Disposition: form-data; name="file"; '
        'filename="$safeName"\r\nContent-Type: application/octet-stream\r\n\r\n'));
    request.add(bytes);
    request.add(utf8.encode('\r\n--$boundary--\r\n'));
    final result = await _workspaceBytes(request, 1024 * 1024);
    final envelope = jsonDecode(utf8.decode(result)) as Map;
    if (envelope['code'] != 200) {
      throw ServerApiException('${envelope['message'] ?? '上传失败'}',
          code: envelope['code'] as int?);
    }
    return Map<String, dynamic>.from(envelope['data'] as Map);
  }

  Future<List<int>> downloadWorkspaceExport(String id) async {
    final request = await _workspaceHttp(
        'GET', '/desktop/data/exports/${_id(id)}/download');
    return _workspaceBytes(request, 32 * 1024 * 1024, binary: true);
  }

  Stream<Map<String, dynamic>> workspacePostEvents(
      String path, Map<String, dynamic> body) async* {
    final request = await _workspaceHttp('POST', path);
    request.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(body));
    final response = await request.close().timeout(const Duration(seconds: 90));
    if (response.statusCode != 200 ||
        response.headers.contentType?.mimeType != 'text/event-stream') {
      if (response.statusCode == 401) _session = null;
      await response.drain<void>();
      throw ServerApiException('无法接收查询进度（HTTP ${response.statusCode}）。',
          code: response.statusCode);
    }
    String? type;
    final data = <String>[];
    final lines = utf8.decoder
        .bind(response)
        .transform(const LineSplitter())
        .timeout(const Duration(seconds: 90));
    await for (final line in lines) {
      if (line.startsWith('event:')) {
        type = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        data.add(line.substring(5).trimLeft());
      } else if (line.isEmpty) {
        if (data.isNotEmpty) {
          final decoded = jsonDecode(data.join('\n'));
          if (decoded is Map<String, dynamic>) {
            yield {if (type != null) 'type': type, ...decoded};
          }
        }
        type = null;
        data.clear();
      }
    }
  }

  Stream<String> workspaceEvents(String agentId, String executionId) async* {
    try {
      final request = await _workspaceHttp('GET',
          '/agents/${_id(agentId)}/executions/${_id(executionId)}/events');
      request.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
      final response =
          await request.close().timeout(const Duration(seconds: 30));
      if (response.statusCode != 200 ||
          response.headers.contentType?.mimeType != 'text/event-stream') {
        if (response.statusCode == 401) _session = null;
        await response.drain<void>();
        throw ServerApiException('无法订阅执行事件。', code: response.statusCode);
      }
      final lines = utf8.decoder.bind(response).transform(const LineSplitter());
      yield* lines.handleError(
        (Object _) {},
        test: (error) => _closed && error is IOException,
      );
    } on IOException catch (error, stack) {
      // 断流作为事件报告给活跃订阅，取消中的订阅正常结束。
      if (!_closed) yield* Stream<String>.error(error, stack);
    }
  }

  Stream<Map<String, dynamic>> workspaceEventData(
      String agentId, String executionId) async* {
    final data = <String>[];
    try {
      await for (final line in workspaceEvents(agentId, executionId)) {
        if (line.startsWith('data:')) {
          final value = line.substring(5);
          data.add(value.startsWith(' ') ? value.substring(1) : value);
        } else if (line.isEmpty && data.isNotEmpty) {
          final frame = data.join('\n');
          data.clear();
          try {
            final event = jsonDecode(frame);
            if (event is Map<String, dynamic>) yield event;
          } on FormatException {
            // 略过损坏的事件帧，后续连接可通过已保存的快照恢复。
          }
        }
      }
    } on IOException catch (error, stack) {
      // 异步生成器在取消时抛出异常会使取消 Future 失败。
      yield* Stream<Map<String, dynamic>>.error(error, stack);
    }
  }

  Future<HttpClientRequest> _workspaceHttp(String method, String path) async {
    final auth = _session;
    if (_closed || auth == null) {
      throw const ServerApiException('请先登录。', code: 401);
    }
    final request = await _http
        .openUrl(method, baseUrl.replace(path: '${baseUrl.path}$path'))
        .timeout(const Duration(seconds: 20));
    request.followRedirects = false;
    request.headers
        .set(HttpHeaders.authorizationHeader, 'Bearer ${auth.accessToken}');
    return request;
  }

  Future<List<int>> _workspaceBytes(HttpClientRequest request, int limit,
      {bool binary = false}) async {
    final response = await request.close().timeout(const Duration(seconds: 30));
    if (response.statusCode == 401) _session = null;
    final bytes = <int>[];
    await for (final part in response.timeout(const Duration(seconds: 30))) {
      if (bytes.length + part.length > limit) {
        throw const ServerApiException('Server 响应超过大小限制。');
      }
      bytes.addAll(part);
    }
    if (response.statusCode != 200 ||
        (binary &&
            response.headers.contentType?.mimeType == 'application/json')) {
      throw ServerApiException('Server 请求失败（HTTP ${response.statusCode}）。',
          code: response.statusCode);
    }
    return bytes;
  }

  String _id(String value) => Uri.encodeComponent(value);

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool authenticated = true,
    Duration responseTimeout = const Duration(seconds: 30),
  }) async {
    if (_closed) throw const ServerApiException('连接已关闭。');
    final auth = _session;
    if (authenticated && auth == null) {
      throw const ServerApiException('请先登录。', code: 401);
    }
    final uri =
        baseUrl.replace(path: '${baseUrl.path}$path', queryParameters: query);
    HttpClientRequest? request;
    try {
      request =
          await _http.openUrl(method, uri).timeout(const Duration(seconds: 20));
      // 禁止重定向，避免把企业 Bearer 凭证发送给其他主机。
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (authenticated) {
        request.headers.set(
            HttpHeaders.authorizationHeader, 'Bearer ${auth!.accessToken}');
      }
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response = await request.close().timeout(responseTimeout);
      final bytes = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        bytes.addAll(chunk);
        if (bytes.length > 4 * 1024 * 1024) {
          throw const ServerApiException('响应过大，请缩小任务查询范围。');
        }
      }
      if (response.statusCode == 401) {
        _session = null;
        throw const ServerApiException('登录已过期，请重新连接。', code: 401);
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ServerApiException('Server 请求失败（HTTP ${response.statusCode}）。',
            code: response.statusCode);
      }
      final envelope = jsonDecode(utf8.decode(bytes)) as Map;
      if (envelope['code'] != 200) {
        final code = envelope['code'] as int?;
        if (code == 401) _session = null;
        throw ServerApiException(
            (envelope['message'] ?? 'Server 拒绝了请求。').toString(),
            code: code);
      }
      return envelope['data'];
    } on ServerApiException {
      rethrow;
    } on SocketException {
      request?.abort();
      final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
      throw ServerApiException('无法连接 Server（$host:${uri.port}）。请检查服务地址和端口。');
    } catch (_) {
      request?.abort();
      throw const ServerApiException('无法完成 Server 请求。请检查网络和服务地址；提交的任务不会自动重发。');
    }
  }
}
