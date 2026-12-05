import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/enterprise/server_api.dart';

void main() {
  late _ApiServer server;

  setUp(() async {
    server = await _ApiServer.start();
  });

  tearDown(() async {
    await server.close();
  });

  test('登录使用企业身份，后续请求携带 Bearer 而不重复发送密码', () async {
    final session = await server.api.login('employee', 'login-only-password');
    server.responder = (request, captured) => _respond(request, {
          'records': [
            {'id': 'agent-1', 'name': '企业助手', 'status': 'active'},
          ],
          'total': 1,
        });

    final agents = await server.api.listAgents();

    expect(session.userId, 'user-1');
    expect(session.tenantId, 'tenant-1');
    expect(session.displayName, '员工');
    expect(identical(server.api.session, session), isTrue);
    expect(server.requests.first.method, 'POST');
    expect(server.requests.first.path, '/api/auth/login');
    expect(server.requests.first.authorization, isNull);
    expect(server.requests.first.body, {
      'username': 'employee',
      'password': 'login-only-password',
    });
    expect(server.requests.last.authorization, 'Bearer test-access-token');
    expect(server.requests.last.body, isNull);
    expect(agents.single.name, '企业助手');
  });

  test('登录连接被拒绝时在提示中提供目标端口', () async {
    final listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = listener.port;
    await listener.close();
    final api = ServerApi(Uri.parse('http://127.0.0.1:$port/api'));
    addTearDown(api.close);
    await expectLater(
      api.login('employee', 'login-only-password'),
      throwsA(isA<ServerApiException>()
          .having(
              (error) => error.message, 'message', contains('127.0.0.1:$port'))
          .having((error) => error.message, 'message',
              isNot(contains('login-only-password')))),
    );
  });

  test('Agent 列表按 active 查询并读取后续分页', () async {
    await server.signIn();
    server.responder = (request, captured) {
      final page = captured.query['page'];
      return _respond(request, {
        'records': [
          {
            'id': page == '1' ? 'agent-1' : 'agent-2',
            'name': page == '1' ? '研发助手' : '业务助手',
            'description': '企业授权能力',
            'status': 'active',
          },
        ],
        'total': 2,
      });
    };

    final agents = await server.api.listAgents();

    expect(agents.map((agent) => agent.id), ['agent-1', 'agent-2']);
    final requests = server.requests.skip(1).toList();
    expect(requests.map((request) => request.query['page']), ['1', '2']);
    expect(requests.every((request) => request.path == '/api/agents'), isTrue);
    expect(
      requests.every((request) =>
          request.query['status'] == 'active' &&
          request.query['size'] == '100'),
      isTrue,
    );
  });

  test('非 active Agent 不进入员工可选列表', () async {
    await server.signIn();
    server.responder = (request, captured) => _respond(request, {
          'records': [
            {'id': 'hidden', 'name': '草稿', 'status': 'draft'},
            {'id': 'active', 'name': '可用助手', 'status': 'active'},
            {'id': 'disabled', 'name': '已停用', 'status': 'disabled'},
          ],
          'total': 1,
        });

    expect(
        (await server.api.listAgents()).map((agent) => agent.id), ['active']);
  });

  test('带设备的任务使用已定义的 desktop context 并返回执行凭据', () async {
    await server.signIn();
    server.responder = (request, captured) => _respond(request, {
          'executionId': 'execution-1',
          'conversationId': 'conversation-1',
          'status': 'running',
        });

    final receipt = await server.api.executeAgent(
      'agent-1',
      '修复订单测试',
      conversationId: 'conversation-1',
      deviceId: 'device-1',
      workspaceId: 'workspace-1',
    );

    expect(server.requests.last.path, '/api/agents/agent-1/execute');
    expect(server.requests.last.method, 'POST');
    expect(server.requests.last.body, {
      'prompt': '修复订单测试',
      'conversationId': 'conversation-1',
      'context': {
        'desktopDeviceId': 'device-1',
        'desktopWorkspaceId': 'workspace-1',
      },
    });
    expect(receipt.executionId, 'execution-1');
    expect(receipt.conversationId, 'conversation-1');
    expect(receipt.status, 'running');
  });

  test('普通企业任务不要求本地目录或设备 context', () async {
    await server.signIn();
    server.responder = (request, captured) => _respond(request, {
          'executionId': 'execution-cloud',
          'status': 'queued',
        });

    await server.api.executeAgent('agent-1', '整理客户反馈');

    expect(server.requests.last.body, {'prompt': '整理客户反馈'});
  });

  test('执行回执保留结构化安全复核身份与允许动作', () async {
    await server.signIn();
    server.responder = (request, captured) => _respond(request, {
          'executionId': 'execution-secure',
          'conversationId': 'conversation-secure',
          'status': 'paused',
          'securityDecision': {
            'decisionId': 'dec-1',
            'decision': 'pause',
            'incidentId': 'incident-1',
            'traceId': 'trace-1',
            'message': '该操作需要管理员复核',
            'dispatchStatus': 'NOT_DISPATCHED',
            'pauseReason': 'SECURITY_REVIEW',
            'allowedActions': ['APPROVE_ONCE', 'REJECT'],
            'reasonCodes': ['workspace-write-guard'],
          },
        });

    final receipt = await server.api.executeAgent('agent-1', '写入受保护文件');
    final decision = receipt.governanceDecision;

    expect(decision, isNotNull);
    expect(decision!.paused, isTrue);
    expect(decision.incidentId, 'incident-1');
    expect(decision.decisionId, 'dec-1');
    expect(decision.reasonCode, 'workspace-write-guard');
    expect(decision.allowedActions, ['APPROVE_ONCE', 'REJECT']);
  });

  test('空任务在发出网络请求前拒绝', () async {
    await server.signIn();
    final requestCount = server.requests.length;

    await expectLater(
      server.api.executeAgent('agent-1', '  \n '),
      throwsA(isA<ServerApiException>()),
    );

    expect(server.requests.length, requestCount);
  });

  test('任务状态保留 Server outputResult，日志解开分页封装', () async {
    await server.signIn();
    server.responder = (request, captured) {
      if (captured.path.endsWith('/logs')) {
        return _respond(request, {
          'records': [
            {'id': 'log-1', 'message': '测试已通过', 'level': 'INFO'},
          ],
          'total': 1,
        });
      }
      return _respond(request, {
        'executionId': 'execution-1',
        'status': 'completed',
        'outputResult': '订单修复完成，12 项测试通过。',
      });
    };

    final execution = await server.api.execution('agent-1', 'execution-1');
    final logs = await server.api.executionLogs('agent-1', 'execution-1');

    expect(execution['status'], 'completed');
    expect(execution['outputResult'], '订单修复完成，12 项测试通过。');
    expect(logs.single['message'], '测试已通过');
    expect(server.requests.last.path,
        '/api/agents/agent-1/executions/execution-1/logs');
    expect(server.requests.last.query, {'page': '1', 'size': '100'});
  });

  test('设备注册、领取调用、回传结果和退出使用同一设备协议', () async {
    await server.signIn();
    server.responder = (request, captured) {
      if (captured.method == 'POST' &&
          captured.path == '/api/desktop/devices') {
        return _respond(request, {'deviceId': 'device-1'});
      }
      if (captured.method == 'GET') {
        return _respond(request, [
          {
            'callId': 'call-1',
            'executionId': 'execution-1',
            'agentId': 'agent-1',
            'deviceId': 'device-1',
            'workspaceId': 'workspace-1',
            'toolCode': 'sys.read',
            'arguments': {'path': 'README.md', 'startLine': 2, 'endLine': 3},
            'expiresAt': '2026-11-19T08:00:00Z',
          },
        ]);
      }
      return _respond(request, null);
    };

    final deviceId = await server.api.registerDevice();
    final calls = await server.api.pendingTools(deviceId);
    await server.api.completeTool(
      deviceId,
      const LocalToolResult(
        callId: 'call-1',
        success: true,
        output: '项目说明',
      ),
    );
    await server.api.unregisterDevice(deviceId);

    expect(deviceId, 'device-1');
    expect(server.requests[1].body, {
      'name': 'SchemaPlex Desktop',
      'platform': Platform.operatingSystem,
      'supportsExactEdit': true,
      'supportsReadRange': true,
    });
    expect(server.requests[2].path,
        '/api/system/sandbox-policy/runtime/desktop/acknowledge');
    expect((server.requests[2].body as Map)['deviceId'], 'device-1');
    final call = calls.single;
    expect(call.callId, 'call-1');
    expect(call.executionId, 'execution-1');
    expect(call.agentId, 'agent-1');
    expect(call.deviceId, 'device-1');
    expect(call.workspaceId, 'workspace-1');
    expect(call.toolCode, 'sys.read');
    expect(call.arguments, {'path': 'README.md', 'startLine': 2, 'endLine': 3});
    expect(call.expiresAt, DateTime.utc(2026, 11, 19, 8));
    expect(server.requests[3].path, '/api/desktop/devices/device-1/calls');
    expect(server.requests[4].path,
        '/api/desktop/devices/device-1/calls/call-1/result');
    expect(server.requests[4].body, {'success': true, 'output': '项目说明'});
    expect(server.requests.last.method, 'DELETE');
    expect(server.requests.last.path, '/api/desktop/devices/device-1');
    expect(
        server.requests.skip(1).every(
            (request) => request.authorization == 'Bearer test-access-token'),
        isTrue);
  });

  test('执行前核验绑定设备调用并拒绝已取消请求', () async {
    await server.signIn();
    server.responder = (request, captured) => _respond(request, null);
    await server.api.validateTool('device-1', 'call-1');
    expect(server.requests.last.method, 'GET');
    expect(server.requests.last.path,
        '/api/desktop/devices/device-1/calls/call-1');
    expect(server.requests.last.authorization, 'Bearer test-access-token');
    server.responder = (request, captured) =>
        _respond(request, null, code: 404, message: '调用已取消');
    await expectLater(
        server.api.validateTool('device-1', 'call-1'),
        throwsA(isA<ServerApiException>()
            .having((error) => error.code, 'code', 404)));
  });

  test('拒绝或失败结果保留错误摘要供 Server 继续执行', () async {
    await server.signIn();
    server.responder = (request, captured) => _respond(request, null);

    await server.api.completeTool(
      'device-1',
      const LocalToolResult(
        callId: 'call-2',
        success: false,
        output: '',
        error: '用户拒绝读取此文件',
      ),
    );

    expect(server.requests.last.body, {
      'success': false,
      'output': '',
      'error': '用户拒绝读取此文件',
    });
  });

  test('本机长错误符合 Server 的 4000 字符结果契约', () async {
    await server.signIn();
    server.responder = (request, captured) => _respond(request, null);
    await server.api.completeTool(
        'device-1',
        LocalToolResult(
            callId: 'call-long',
            success: false,
            output: '',
            error: '本机路径过长' * 1000));
    final error = (server.requests.last.body as Map)['error'] as String;
    expect(error.length, lessThanOrEqualTo(4000));
    expect(error, endsWith('[错误摘要已截断]'));
  });

  for (final businessEnvelope in [false, true]) {
    test('${businessEnvelope ? '业务' : 'HTTP'} 401 清除会话并阻止后续凭据请求', () async {
      await server.signIn();
      server.responder = (request, captured) => _respond(
            request,
            null,
            status: businessEnvelope ? 200 : 401,
            code: 401,
            message: '会话已过期',
          );

      await expectLater(
        server.api.listAgents(),
        throwsA(isA<ServerApiException>().having(
          (error) => error.code,
          'code',
          401,
        )),
      );
      final requestCount = server.requests.length;
      expect(server.api.session, isNull);
      await expectLater(
        server.api.registerDevice(),
        throwsA(isA<ServerApiException>().having(
          (error) => error.code,
          'code',
          401,
        )),
      );
      expect(server.requests.length, requestCount);
    });
  }

  test('HTTP 与业务拒绝均传播错误而不伪装成成功结果', () async {
    await server.signIn();
    server.responder = (request, captured) => _respond(
          request,
          null,
          status: 503,
          code: 503,
        );
    await expectLater(
      server.api.listAgents(),
      throwsA(
          isA<ServerApiException>().having((error) => error.code, 'code', 503)),
    );
    server.responder = (request, captured) => _respond(
          request,
          null,
          code: 403,
          message: '没有 Agent 执行权限',
        );
    await expectLater(
      server.api.executeAgent('agent-1', '生成报告'),
      throwsA(isA<ServerApiException>()
          .having((error) => error.code, 'code', 403)
          .having((error) => error.message, 'message', '没有 Agent 执行权限')),
    );
    expect(server.api.session, isNotNull);
  });

  test('未登录与关闭连接均不会向 Server 发请求', () async {
    await expectLater(
      server.api.listAgents(),
      throwsA(isA<ServerApiException>()),
    );
    server.api.close();
    await expectLater(
      server.api.login('employee', 'password'),
      throwsA(isA<ServerApiException>()),
    );
    expect(server.requests, isEmpty);
  });

  test('退出失败也清除内存登录会话', () async {
    await server.signIn();
    server.responder = (request, captured) => _respond(
          request,
          null,
          status: 503,
          code: 503,
        );

    await expectLater(server.api.logout(), throwsA(isA<ServerApiException>()));

    expect(server.requests.last.path, '/api/auth/logout');
    expect(server.api.session, isNull);
  });

  test('不接受远端明文 HTTP 或包含凭据查询片段的 Server 地址', () {
    for (final address in [
      'http://enterprise.example/api',
      'ftp://localhost/api',
      'https://user:password@enterprise.example/api',
      'https://enterprise.example/api?token=secret',
      'https://enterprise.example/api#fragment',
    ]) {
      expect(
        () => ServerApi(Uri.parse(address)),
        throwsA(isA<ServerApiException>()),
        reason: address,
      );
    }
    for (final address in [
      'https://enterprise.example',
      'http://localhost:8080/api',
      'http://127.0.0.1:8080/api/',
      'http://[::1]:8080/api',
    ]) {
      final api = ServerApi(Uri.parse(address));
      expect(api.baseUrl.path, '/api');
      api.close();
    }
  });

  test('跨主机重定向不会携带 Bearer 访问目标主机', () async {
    await server.signIn();
    final target = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var targetRequests = 0;
    target.listen((request) async {
      targetRequests++;
      await _respond(request, {'records': [], 'total': 0});
    });
    try {
      server.responder = (request, captured) async {
        request.response.statusCode = HttpStatus.temporaryRedirect;
        request.response.headers.set(
          HttpHeaders.locationHeader,
          'http://localhost:${target.port}/api/agents',
        );
        await request.response.close();
      };

      await expectLater(
        server.api.listAgents(),
        throwsA(isA<ServerApiException>().having(
          (error) => error.code,
          'code',
          HttpStatus.temporaryRedirect,
        )),
      );

      expect(targetRequests, 0);
      expect(server.requests.last.authorization, 'Bearer test-access-token');
    } finally {
      await target.close(force: true);
    }
  });

  test('POST 网络中断不自动重新提交可能已经创建的任务', () async {
    await server.signIn();
    server.responder = (request, captured) async {
      final socket = await request.response.detachSocket(writeHeaders: false);
      socket.destroy();
    };

    await expectLater(
      server.api.executeAgent('agent-1', '执行一次任务'),
      throwsA(isA<ServerApiException>().having(
        (error) => error.message,
        'message',
        contains('不会自动重发'),
      )),
    );

    expect(
      server.requests.where((request) => request.path.endsWith('/execute')),
      hasLength(1),
    );
  });

  test('查询计划 POST 在连接关闭前收到进度', () async {
    await server.signIn();
    final finish = Completer<void>();
    final events = StreamIterator(server.api.workspacePostEvents(
      '/desktop/data/conversations/data-1/queries/stream',
      {'question': '按月统计金额', 'clientRequestId': 'request-1'},
    ));
    addTearDown(() {
      if (!finish.isCompleted) finish.complete();
      return events.cancel();
    });
    server.responder = (request, captured) async {
      final response = request.response;
      response.headers.contentType =
          ContentType('text', 'event-stream', charset: 'utf-8');
      response.bufferOutput = false;
      response.write('data: {"type":"progress","message":"正在规划"}\n\n');
      await response.flush();
      await finish.future;
      response.write('event: complete\ndata: {"turn":{"id":"turn-1"}}\n\n');
      await response.close();
    };

    expect(await events.moveNext(), isTrue);
    expect(events.current, {'type': 'progress', 'message': '正在规划'});
    expect(server.requests.last.method, 'POST');
    expect(server.requests.last.authorization, 'Bearer test-access-token');
    expect(server.requests.last.body, {
      'question': '按月统计金额',
      'clientRequestId': 'request-1',
    });
    finish.complete();
    expect(await events.moveNext(), isTrue);
    expect(events.current, {
      'type': 'complete',
      'turn': {'id': 'turn-1'}
    });
    expect(await events.moveNext(), isFalse);
  });

  group('执行事件 SSE', () {
    late StreamIterator<Map<String, dynamic>> events;

    setUp(() async {
      await server.signIn();
      server.responder = _sendWorkspaceEvent;
      events = StreamIterator(
        server.api.workspaceEventData('agent-1', 'execution-1'),
      );
      addTearDown(events.cancel);
    });

    test('主动关闭客户端时正常结束已连接的订阅', () async {
      expect(await events.moveNext(), isTrue);
      expect(events.current['eventType'], 'CONNECTED');

      final finished = events.moveNext();
      server.api.close();

      expect(await finished, isFalse);
    });

    test('取消已连接订阅并立即关闭客户端时正常完成', () async {
      expect(await events.moveNext(), isTrue);

      final cancelled = events.cancel();
      server.api.close();

      await cancelled;
    });

    test('收到响应头之前取消订阅并关闭客户端时正常完成', () async {
      final requested = Completer<void>();
      server.responder = (request, captured) async {
        requested.complete();
      };
      final subscription = server.api
          .workspaceEventData('agent-1', 'execution-1')
          .listen((_) => fail('不应收到执行事件'));
      addTearDown(subscription.cancel);
      await requested.future;

      final cancelled = subscription.cancel();
      server.api.close();

      await cancelled;
    });

    test('客户端仍在使用时断流会报告网络错误', () async {
      expect(await events.moveNext(), isTrue);

      final interrupted =
          expectLater(events.moveNext(), throwsA(isA<HttpException>()));
      await server.disconnect();

      await interrupted;
    });

    test('实际活动订阅断流时只收到一次网络错误', () async {
      final connected = Completer<void>();
      final interrupted = Completer<Object>();
      final subscription = server.api
          .workspaceEventData('agent-1', 'execution-1')
          .timeout(const Duration(seconds: 5))
          .listen(
        (event) {
          expect(event['eventType'], 'CONNECTED');
          connected.complete();
        },
        onError: (Object error) => interrupted.complete(error),
        onDone: () => fail('断流应通知网络错误'),
        cancelOnError: true,
      );
      addTearDown(subscription.cancel);
      await connected.future;

      await server.disconnect();

      expect(await interrupted.future, isA<HttpException>());
    });

    test('等待响应头的订阅在取消期间遇到服务器断开时正常结束', () async {
      final requested = Completer<void>();
      server.responder = (request, captured) async {
        requested.complete();
      };
      final subscription = server.api
          .workspaceEventData('agent-1', 'execution-1')
          .timeout(const Duration(seconds: 5))
          .listen((_) => fail('不应收到执行事件'));
      addTearDown(subscription.cancel);
      await requested.future;

      final cancelled = subscription.cancel();
      await server.disconnect();

      await cancelled;
    });

    test('读取 SSE 响应体时取消和服务器断开并发，取消正常完成', () async {
      final connected = Completer<void>();
      final subscription = server.api
          .workspaceEventData('agent-1', 'execution-1')
          .listen((_) => connected.complete());
      addTearDown(subscription.cancel);
      await connected.future;
      await Future<void>.delayed(Duration.zero);

      final cancelled = subscription.cancel();
      await server.disconnect();

      await cancelled;
    });

    test('暂停后的活动订阅断流只能通过流回调报告', () async {
      final connected = Completer<void>();
      final interrupted = Completer<Object>();
      final subscription = server.api
          .workspaceEventData('agent-1', 'execution-1')
          .timeout(const Duration(seconds: 5))
          .listen(
            (_) => connected.complete(),
            onError: (Object error) => interrupted.complete(error),
            cancelOnError: true,
          );
      addTearDown(subscription.cancel);
      await connected.future;

      subscription.pause();
      await server.disconnect();
      subscription.resume();

      expect(await interrupted.future, isA<HttpException>());
    });
  });
}

class _CapturedRequest {
  const _CapturedRequest({
    required this.method,
    required this.path,
    required this.query,
    required this.authorization,
    required this.body,
  });

  final String method;
  final String path;
  final Map<String, String> query;
  final String? authorization;
  final Object? body;
}

typedef _Responder = Future<void> Function(
  HttpRequest request,
  _CapturedRequest captured,
);

class _ApiServer {
  _ApiServer(this._server)
      : api = ServerApi(Uri.parse('http://127.0.0.1:${_server.port}/api'));

  final HttpServer _server;
  final ServerApi api;
  final List<_CapturedRequest> requests = [];
  _Responder? responder;

  static Future<_ApiServer> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final harness = _ApiServer(server);
    server.listen(harness._handle);
    return harness;
  }

  Future<void> signIn() async {
    await api.login('employee', 'password');
  }

  Future<void> _handle(HttpRequest request) async {
    final text = await utf8.decoder.bind(request).join();
    final captured = _CapturedRequest(
      method: request.method,
      path: request.uri.path,
      query: request.uri.queryParameters,
      authorization: request.headers.value(HttpHeaders.authorizationHeader),
      body: text.isEmpty ? null : jsonDecode(text),
    );
    requests.add(captured);
    if (responder != null) {
      await responder!(request, captured);
      return;
    }
    await _respond(request, {
      'accessToken': 'test-access-token',
      'userInfo': {
        'id': 'user-1',
        'tenantId': 'tenant-1',
        'username': 'employee',
        'nickname': '员工',
      },
    });
  }

  Future<void> close() async {
    api.close();
    await disconnect();
  }

  Future<void> disconnect() => _server.close(force: true);
}

Future<void> _sendWorkspaceEvent(
  HttpRequest request,
  _CapturedRequest _,
) async {
  final response = request.response;
  response.headers.contentType = ContentType('text', 'event-stream');
  response.bufferOutput = false;
  response.write('data: {"eventType":"CONNECTED"}\n\n');
  await response.flush();
}

Future<void> _respond(
  HttpRequest request,
  Object? data, {
  int status = 200,
  int code = 200,
  String message = 'ok',
}) async {
  request.response.statusCode = status;
  request.response.headers.contentType = ContentType.json;
  request.response.write(jsonEncode({
    'code': code,
    'message': message,
    'data': data,
  }));
  await request.response.close();
}
