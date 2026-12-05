import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:schemaplexai_desktop/features/enterprise/artifact_client.dart';
import 'package:schemaplexai_desktop/features/enterprise/execution_status.dart';
import 'package:schemaplexai_desktop/features/enterprise/local_approval_mode.dart';
import 'package:schemaplexai_desktop/features/enterprise/local_tool_executor.dart';
import 'package:schemaplexai_desktop/features/enterprise/server_api.dart';

const _benchmarkToolTiming =
    kDebugMode && bool.fromEnvironment('SCHEMAPLEX_DEBUG_CHAT_TIMING');

class EnterpriseTask {
  EnterpriseTask(
      {required this.agent, required this.prompt, required this.receipt})
      : status = receipt.status,
        governanceDecision = receipt.governanceDecision;

  final AgentSummary agent;
  final String prompt;
  final ExecutionReceipt receipt;
  String status;
  GovernanceDecision? governanceDecision;
  String output = '';
  List<Map<String, dynamic>> logs = [];
  bool loaded = false;
  Map<String, dynamic>? pendingApproval;
  bool submittingApproval = false;

  ExecutionStatus get executionStatus => ExecutionStatus(status);
  bool get running => !executionStatus.terminal && !executionStatus.waiting;
}

class LocalOperation {
  LocalOperation(
      {required this.call,
      required this.result,
      required this.approved,
      this.automatic = false})
      : completedAt = DateTime.now();
  final LocalToolCall call;
  final LocalToolResult result;
  final bool approved;
  final bool automatic;
  final DateTime completedAt;
  String delivery = '结果待回传';
}

class LocalWorkspaceGrant {
  const LocalWorkspaceGrant._(
      this.mode, this.deviceId, this.path, this._workspaceGeneration);

  final LocalApprovalMode mode;
  final String deviceId;
  final String path;
  final int _workspaceGeneration;
}

class EnterpriseController extends ChangeNotifier {
  EnterpriseController({
    ServerApi Function(Uri)? apiFactory,
    LocalToolExecutor Function(Directory)? executorFactory,
    DateTime Function()? now,
    this.pollInterval = const Duration(seconds: 2),
    this.activeDevicePollInterval = const Duration(milliseconds: 500),
    this.employeeWorkspace = false,
  })  : _apiFactory = apiFactory ?? ((url) => ServerApi(url)),
        _executorFactory =
            executorFactory ?? ((directory) => LocalToolExecutor(directory)),
        _now = now ?? DateTime.now;

  final ServerApi Function(Uri) _apiFactory;
  final LocalToolExecutor Function(Directory) _executorFactory;
  final DateTime Function() _now;
  final Stopwatch? _toolTimingClock =
      _benchmarkToolTiming ? (Stopwatch()..start()) : null;
  final Duration pollInterval;
  final Duration activeDevicePollInterval;
  final bool employeeWorkspace;
  ServerApi? get workspaceApi => connected ? _api : null;
  ServerApi? _api;
  LocalToolExecutor? _executor;
  Timer? _pollTimer;
  Timer? _activeDevicePollTimer;
  Future<bool>? _deviceRefresh;
  int _generation = 0;
  int _toolGeneration = 0;
  int _workspaceGeneration = 0;
  String? _activeLocalExecutionId;
  LocalWorkspaceGrant? _activeLocalGrant;
  LocalWorkspaceGrant? _localReservation;
  bool _disposed = false;
  bool busy = false;
  bool sending = false;
  bool loadingHistory = false;
  bool _refreshing = false;
  bool _flushing = false;
  String? error;
  String? localError;
  String? deviceId;
  String? workspacePath;
  String? serverAddress;
  AuthSession? get session => _api?.session;
  bool get connected => session != null;
  Uri? get serverBaseUrl => connected ? _api?.baseUrl : null;
  List<AgentSummary> agents = [];
  final List<EnterpriseTask> tasks = [];
  final List<LocalOperation> localOperations = [];
  AgentSummary? selectedAgent;
  EnterpriseTask? selectedTask;
  final Map<String, LocalToolCall> _pending = {};
  final Map<String, LocalOperation> _resultsToSend = {};
  final Set<String> _executing = {};
  final Set<String> _automatic = {};
  final Set<String> _finishedCalls = {};
  final Set<String> _historyRequested = {};

  List<LocalToolCall> get pendingTools => List.unmodifiable(
      _pending.values.where((call) => !_automatic.contains(call.callId)));
  bool isToolPending(LocalToolCall call) =>
      identical(_pending[call.callId], call) &&
      !_automatic.contains(call.callId) &&
      call.expiresAt.isAfter(_now());
  bool get localWorkspaceReady => deviceId != null && workspacePath != null;
  bool get supportsAutomaticShell => _executor?.supportsAutomaticShell ?? false;

  LocalWorkspaceGrant? localWorkspaceGrant(LocalApprovalMode mode) {
    final device = deviceId;
    final path = workspacePath;
    if (device == null || path == null || _executor == null) return null;
    return LocalWorkspaceGrant._(mode, device, path, _workspaceGeneration);
  }

  LocalWorkspaceGrant? reserveLocalWorkspace(LocalApprovalMode mode) {
    if (_localReservation != null || _activeLocalExecutionId != null) {
      return null;
    }
    return _localReservation = localWorkspaceGrant(mode);
  }

  void releaseLocalReservation(LocalWorkspaceGrant grant) {
    if (identical(_localReservation, grant)) _localReservation = null;
  }

  bool get hasUnsentResults => _resultsToSend.isNotEmpty;
  bool isExecuting(String callId) => _executing.contains(callId);
  bool get observing => _refreshing;
  bool get canReleaseWorkspace =>
      _localReservation == null &&
      !tasks.any((task) => task.running) &&
      _pending.isEmpty &&
      _executing.isEmpty &&
      _resultsToSend.isEmpty;
  bool get canSend =>
      connected &&
      selectedAgent != null &&
      !sending &&
      selectedTask?.running != true &&
      (_executor == null || !tasks.any((task) => task.running));

  Future<void> connect(String address, String username, String password) async {
    if (busy) return;
    final uri = Uri.tryParse(address.trim());
    if (uri == null ||
        !{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      error = '请输入有效的 Server 地址。';
      _notify();
      return;
    }
    _api?.close();
    _releaseLocalState();
    final generation = _generation;
    busy = true;
    error = null;
    localError = null;
    ServerApi api;
    try {
      api = _apiFactory(uri);
    } catch (failure) {
      busy = false;
      error = '连接失败：$failure';
      _notify();
      return;
    }
    _api = api;
    _notify();
    try {
      await api.login(username.trim(), password);
      final loadedAgents =
          employeeWorkspace ? <AgentSummary>[] : await api.listAgents();
      if (!_current(generation, api)) return;
      agents = loadedAgents;
      selectedAgent = agents.isEmpty ? null : agents.first;
      serverAddress = address.trim();
      if (selectedAgent != null) await loadHistory(selectedAgent!);
      if (!_current(generation, api)) return;
      try {
        deviceId = await api.registerDevice();
      } catch (failure) {
        if (!_current(generation, api)) return;
        localError = '本机工具连接不可用：$failure';
      }
      if (_current(generation, api)) _schedulePoll(generation);
    } catch (failure) {
      if (!_current(generation, api)) return;
      error = '连接失败：$failure';
      api.close();
      _api = null;
    } finally {
      if (!_disposed && generation == _generation) {
        busy = false;
        _notify();
      }
    }
  }

  void trackWorkspaceExecution(
      AgentSummary agent, String prompt, ExecutionReceipt receipt,
      {LocalWorkspaceGrant? localGrant}) {
    if (!connected) return;
    if (tasks.any((task) => task.receipt.executionId == receipt.executionId)) {
      return;
    }
    tasks.insert(
        0, EnterpriseTask(agent: agent, prompt: prompt, receipt: receipt));
    if (tasks.first.running &&
        localGrant != null &&
        identical(_localReservation, localGrant) &&
        isCurrentLocalGrant(localGrant)) {
      _activeLocalExecutionId = receipt.executionId;
      _activeLocalGrant = localGrant;
      _localReservation = null;
      if (_benchmarkToolTiming) {
        debugPrint('SCHEMAPLEX_CHAT_TIMING ${jsonEncode({
              'phase': 'local_approval_mode',
              'executionId': receipt.executionId,
              'approvalMode': localGrant.mode.name,
            })}');
      }
      _dispatchAutomaticTool();
      _scheduleActiveDevicePoll();
    }
    _notify();
  }

  bool isCurrentLocalGrant(LocalWorkspaceGrant? grant) =>
      grant != null &&
      grant.deviceId == deviceId &&
      grant.path == workspacePath &&
      grant._workspaceGeneration == _workspaceGeneration;

  void _dispatchAutomaticTool() {
    final grant = _activeLocalGrant;
    if (grant == null ||
        !isCurrentLocalGrant(grant) ||
        _executing.isNotEmpty ||
        _flushing ||
        _resultsToSend.isNotEmpty) {
      return;
    }
    for (final call in _pending.values.toList()) {
      if (call.workspaceId == 'local' &&
          (call.parentExecutionId ?? call.executionId) ==
              _activeLocalExecutionId &&
          grant.mode.allows(call.toolCode) &&
          (call.toolCode != 'sys.bash' || supportsAutomaticShell)) {
        unawaited(_decide(call, approved: true, automatic: true));
        return;
      }
    }
  }

  Future<void> authorizeWorkspace(String path) async {
    if (!connected) return;
    if (deviceId == null) {
      localError = '本机工具连接尚未建立，请检查 Server 桌面端能力后重新登录。';
      _notify();
      return;
    }
    if (!canReleaseWorkspace) {
      localError = '请先完成当前任务和本机操作，再切换工作目录。';
      _notify();
      return;
    }
    try {
      final directory = Directory(path.trim());
      final canonical = await directory.resolveSymbolicLinks();
      if (!await directory.exists()) throw const FileSystemException('目录不存在');
      if (!canReleaseWorkspace) throw const FileSystemException('当前任务正在使用本机目录');
      _executor?.cancelAll();
      _executor = _executorFactory(Directory(canonical));
      _toolGeneration++;
      _workspaceGeneration++;
      workspacePath = canonical;
      localError = null;
    } catch (failure) {
      localError = '工作目录授权失败：$failure';
    }
    _notify();
  }

  void revokeWorkspace() {
    if (!canReleaseWorkspace) {
      localError = '请先完成当前任务和本机操作，再撤销工作目录。';
    } else {
      _executor?.cancelAll();
      _executor = null;
      workspacePath = null;
      _toolGeneration++;
      _workspaceGeneration++;
      localError = null;
    }
    _notify();
  }

  void chooseAgent(AgentSummary agent) {
    selectedAgent = agent;
    if (selectedTask?.agent.id != agent.id) selectedTask = null;
    _notify();
    unawaited(loadHistory(agent));
  }

  Future<void> loadHistory(AgentSummary agent, {bool force = false}) async {
    final api = _api;
    if (force) _historyRequested.remove(agent.id);
    if (api == null || !_historyRequested.add(agent.id)) return;
    final generation = _generation;
    loadingHistory = true;
    _notify();
    try {
      final records = await api.listExecutions(agent.id);
      if (!_current(generation, api)) return;
      for (final record in records) {
        final id = record['executionId']?.toString();
        if (id == null || tasks.any((task) => task.receipt.executionId == id)) {
          continue;
        }
        final task = EnterpriseTask(
            agent: agent,
            prompt: record['inputPrompt']?.toString() ?? '历史任务',
            receipt: ExecutionReceipt(
                executionId: id,
                conversationId: record['conversationId']?.toString() ?? '',
                status: record['status']?.toString() ?? 'unknown'));
        final output = record['outputResult'];
        task.output = output == null
            ? ''
            : output is String
                ? output
                : const JsonEncoder.withIndent('  ').convert(output);
        task.loaded = !task.running;
        tasks.add(task);
      }
      _notify();
    } catch (failure) {
      if (_ensureSession(api, generation)) {
        _historyRequested.remove(agent.id);
        error = '历史任务读取失败：$failure';
      }
    } finally {
      if (_current(generation, api)) {
        loadingHistory = false;
        _notify();
      }
    }
  }

  Future<void> reloadHistory() async {
    final agent = selectedAgent;
    if (agent == null || loadingHistory) return;
    error = null;
    await loadHistory(agent, force: true);
    if (connected && error == null) await refresh();
  }

  void selectTask(EnterpriseTask task) {
    selectedTask = task;
    selectedAgent = task.agent;
    task.loaded = false;
    _notify();
    unawaited(refresh());
  }

  void newConversation() {
    selectedTask = null;
    error = null;
    _notify();
  }

  Future<void> sendPrompt(String prompt) async {
    final api = _api;
    final agent = selectedAgent;
    if (api == null || agent == null || sending || prompt.trim().isEmpty) {
      return;
    }
    if (workspacePath != null && !localWorkspaceReady) {
      error = '本机工具连接尚未恢复，请稍后重试。';
      _notify();
      return;
    }
    if (selectedTask?.running == true ||
        (_executor != null &&
            (_localReservation != null || tasks.any((task) => task.running)))) {
      error = '请等待当前任务结束，或停止后再提交新任务。';
      _notify();
      return;
    }
    final generation = _generation;
    sending = true;
    error = null;
    _notify();
    try {
      final receipt = await api.executeAgent(
        agent.id,
        prompt.trim(),
        conversationId: selectedTask?.receipt.conversationId,
        deviceId: _executor == null ? null : deviceId,
        workspaceId: _executor == null ? null : 'local',
      );
      if (!_current(generation, api)) return;
      final task =
          EnterpriseTask(agent: agent, prompt: prompt.trim(), receipt: receipt);
      tasks.insert(0, task);
      selectedTask = task;
      if (_executor != null && deviceId != null) {
        _activeLocalExecutionId = receipt.executionId;
        _scheduleActiveDevicePoll();
      }
    } catch (failure) {
      if (_current(generation, api)) error = '任务提交失败：$failure';
    } finally {
      if (!_disposed && generation == _generation) {
        sending = false;
        _notify();
      }
    }
  }

  Future<String> preview(LocalToolCall call) async {
    final api = _api;
    if (api == null || !_ensureSession(api, _generation)) {
      throw const ServerApiException('登录已过期，请重新连接。');
    }
    if (!isToolPending(call)) {
      throw const FileSystemException('本机操作已失效');
    }
    if (_executor == null) return '尚未授权本机工作目录。此操作将被拒绝。';
    return _executor!.preview(call);
  }

  Future<String> saveOutput(String relativePath, String content) async {
    final executor = _executor;
    if (executor == null) throw const FileSystemException('请先授权本机工作目录');
    return executor.saveArtifact(relativePath, content);
  }

  ArtifactClient createArtifactClient() {
    final api = _api;
    final generation = _generation;
    if (api == null || !_ensureSession(api, generation)) {
      throw const ServerApiException('请先连接企业 Server。', code: 401);
    }
    return ArtifactClient(api,
        onSessionInvalid: () => _ensureSession(api, generation));
  }

  Future<String> saveArtifactBytes(String relativePath, List<int> bytes,
      {required ArtifactClient source}) async {
    final api = _api;
    final generation = _generation;
    if (api == null ||
        !_ensureSession(api, generation) ||
        !source.belongsTo(api)) {
      throw const ServerApiException('产物会话已结束。', code: 401);
    }
    final executor = _executor;
    if (executor == null) throw const FileSystemException('请先授权本机工作目录');
    final path = await executor.saveArtifactBytes(relativePath, bytes);
    if (!_ensureSession(api, generation) || !source.belongsTo(api)) {
      throw const ServerApiException('产物会话已结束。', code: 401);
    }
    return path;
  }

  Future<void> stopTask(EnterpriseTask task) async {
    final api = _api;
    if (api == null || !task.running) return;
    final generation = _generation;
    try {
      await api.stopExecution(task.agent.id, task.receipt.executionId);
      if (_current(generation, api)) {
        task.status = 'cancelled';
        if (task.receipt.executionId == _activeLocalExecutionId) {
          _terminateLocalCalls();
        }
        _notify();
      }
    } catch (failure) {
      if (_current(generation, api)) {
        error = '停止任务失败：$failure';
        _notify();
      }
    }
  }

  Future<void> decideServerApproval(
      EnterpriseTask task, String decision) async {
    final api = _api;
    final approval = task.pendingApproval;
    if (api == null || approval == null || task.submittingApproval) return;
    final allowed =
        (approval['allowedDecisions'] as List?)?.cast<String>() ?? [];
    if (!allowed.contains(decision)) return;
    final generation = _generation;
    task.submittingApproval = true;
    error = null;
    _notify();
    try {
      await api.submitExecutionInput(task.agent.id, task.receipt.executionId,
          approvalId: approval['approvalId'] as String,
          approved: decision == 'approve');
      if (!_current(generation, api)) return;
      task.pendingApproval = null;
      task.status = 'running';
      task.loaded = false;
    } catch (failure) {
      if (_current(generation, api)) error = '审批提交失败：$failure';
    } finally {
      if (_current(generation, api)) {
        task.submittingApproval = false;
        _notify();
      }
    }
  }

  Future<void> decide(LocalToolCall call, {required bool approved}) =>
      _decide(call, approved: approved);

  Future<void> _decide(LocalToolCall call,
      {required bool approved, bool automatic = false}) async {
    final api = _api;
    if (api == null ||
        !_ensureSession(api, _generation) ||
        !identical(_pending[call.callId], call) ||
        call.deviceId != deviceId ||
        _executing.contains(call.callId) ||
        _finishedCalls.contains(call.callId) ||
        _resultsToSend.containsKey(call.callId)) {
      return;
    }
    if (!call.expiresAt.isAfter(_now())) {
      _expirePendingTools();
      _notify();
      return;
    }
    final generation = _generation;
    final toolGeneration = _toolGeneration;
    _executing.add(call.callId);
    if (automatic) _automatic.add(call.callId);
    _recordToolTiming('tool_decision', call,
        decisionSource: automatic ? 'automatic' : 'human',
        decision: approved ? 'approve' : 'deny');
    _notify();
    if (approved) {
      try {
        await api.validateTool(call.deviceId, call.callId);
      } catch (failure) {
        if (_ensureSession(api, generation) &&
            toolGeneration == _toolGeneration) {
          _executing.remove(call.callId);
          _automatic.remove(call.callId);
          final status = failure is ServerApiException ? failure.code : null;
          // 短暂断线时保留待验证的请求，操作尚未执行，可以重试验证。
          if (!automatic || (status != null && status < 500)) {
            _pending.remove(call.callId);
            _finishedCalls.add(call.callId);
          }
          localError = '本机操作核验失败，未执行：$failure';
          _notify();
        }
        return;
      }
      if (!_ensureSession(api, generation) ||
          toolGeneration != _toolGeneration ||
          !identical(_pending[call.callId], call)) {
        return;
      }
    }
    LocalToolResult result;
    bool executorStarted = false;
    try {
      if (_executor == null) {
        result = LocalToolResult(
            callId: call.callId,
            success: false,
            output: '',
            error: '未授权本机工作目录');
      } else {
        final executor = _executor!;
        if (automatic) {
          await executor.prepareAutomatic(call);
          if (!_ensureSession(api, generation) ||
              toolGeneration != _toolGeneration) {
            return;
          }
        }
        if (approved) {
          executorStarted = true;
          _recordToolTiming('executor_start', call);
        }
        result = await executor.execute(call,
            approved: approved, automatic: automatic);
      }
    } catch (failure) {
      result = LocalToolResult(
          callId: call.callId,
          success: false,
          output: '',
          error: failure.toString());
    }
    if (!_ensureSession(api, generation) || toolGeneration != _toolGeneration) {
      return;
    }
    if (approved && !executorStarted) {
      _recordToolTiming('preparation_failed', call, success: false);
    }
    // 先保存结果再回传。任何网络重试都不能重新执行本机操作。
    final operation = LocalOperation(
        call: call, result: result, approved: approved, automatic: automatic);
    _resultsToSend[call.callId] = operation;
    _recordToolTiming('result_queued', call, success: result.success);
    localOperations.insert(0, operation);
    if (localOperations.length > 100) localOperations.removeLast();
    _pending.remove(call.callId);
    _executing.remove(call.callId);
    _automatic.remove(call.callId);
    await _flushResults(api, generation);
    if (_current(generation, api) && toolGeneration == _toolGeneration) {
      _dispatchAutomaticTool();
    }
    _notify();
  }

  Future<void> refresh() async {
    final api = _api;
    if (api == null || _refreshing || !_ensureSession(api, _generation)) return;
    _refreshing = true;
    _expirePendingTools();
    _notify();
    final generation = _generation;
    error = null;
    try {
      await _flushResults(api, generation);
      if (!_ensureSession(api, generation)) return;
      await _refreshDeviceSingleFlight(api, generation);
      if (!_ensureSession(api, generation)) return;
      // 已领取的工具通过独立的服务端核验，无需等待状态与日志查询。
      _dispatchAutomaticTool();
      for (final task in tasks
          .where((t) => t.running || !t.loaded || t.executionStatus.waiting)
          .toList()) {
        final snapshot =
            await api.execution(task.agent.id, task.receipt.executionId);
        if (!_ensureSession(api, generation)) return;
        task.status = '${snapshot['status'] ?? task.status}';
        final securityReview =
            snapshot['securityReview'] ?? snapshot['securityDecision'];
        if (securityReview is Map) {
          task.governanceDecision = GovernanceDecision.fromJson(
              Map<String, dynamic>.from(securityReview));
        } else if (securityReview is String && securityReview.isNotEmpty) {
          task.governanceDecision = GovernanceDecision(verdict: securityReview);
        } else if (!task.executionStatus.waiting &&
            !task.executionStatus.securityBlocked &&
            task.governanceDecision?.blocked != true &&
            task.governanceDecision?.paused != true) {
          task.governanceDecision = null;
        }
        if (!task.running &&
            task.receipt.executionId == _activeLocalExecutionId) {
          _terminateLocalCalls();
        }
        final approval = snapshot['pendingApproval'];
        task.pendingApproval =
            approval is Map ? Map<String, dynamic>.from(approval) : null;
        final normalizedStatus = task.status.toLowerCase();
        final deliverable = normalizedStatus == 'completed' ||
            normalizedStatus == 'completed_with_fallback';
        final output =
            deliverable ? snapshot['outputResult'] : snapshot['errorMessage'];
        if (output != null) {
          task.output = output is String
              ? output
              : const JsonEncoder.withIndent('  ').convert(output);
        }
        task.logs =
            await api.executionLogs(task.agent.id, task.receipt.executionId);
        if (!_ensureSession(api, generation)) return;
        task.loaded = true;
      }
    } catch (failure) {
      if (_ensureSession(api, generation)) {
        error = '同步失败，请检查连接或重新登录：$failure';
      }
    } finally {
      _refreshing = false;
    }
    if (_current(generation, api)) _notify();
  }

  Future<bool> _refreshDeviceSingleFlight(ServerApi api, int generation) {
    final pending = _deviceRefresh;
    if (pending != null) return pending;
    final refresh = _refreshDevice(api, generation);
    return _deviceRefresh = refresh.whenComplete(() {
      if (_current(generation, api)) _deviceRefresh = null;
    });
  }

  Future<bool> _refreshDevice(ServerApi api, int generation) async {
    final id = deviceId;
    if (id != null) {
      final toolGeneration = _toolGeneration;
      try {
        final calls = await api.pendingTools(id);
        if (!_ensureSession(api, generation) ||
            toolGeneration != _toolGeneration) {
          return false;
        }
        var added = false;
        for (final call in calls) {
          if (call.deviceId == id &&
              call.expiresAt.isAfter(_now()) &&
              !_finishedCalls.contains(call.callId) &&
              !_resultsToSend.containsKey(call.callId)) {
            _pending.putIfAbsent(call.callId, () {
              added = true;
              _recordToolTiming('tool_observed', call);
              return call;
            });
          }
        }
        return added;
      } on ServerApiException catch (failure) {
        if (failure.code != 403) rethrow;
        if (!_ensureSession(api, generation) ||
            toolGeneration != _toolGeneration) {
          return false;
        }
        deviceId = null;
        _workspaceGeneration++;
        _localReservation = null;
        _terminateLocalCalls(delivery: '设备会话已失效，回传已撤销');
        _notify();
      }
    }
    try {
      final registered = await api.registerDevice();
      if (!_ensureSession(api, generation)) return false;
      deviceId = registered;
      localError = null;
    } catch (failure) {
      if (_ensureSession(api, generation)) {
        localError = '本机工具连接正在恢复：$failure';
      }
    }
    return false;
  }

  void _expirePendingTools() {
    final now = _now();
    _pending.removeWhere((id, call) {
      if (_executing.contains(id) || call.expiresAt.isAfter(now)) return false;
      _finishedCalls.add(id);
      localError = '本机操作已超过确认期限。';
      return true;
    });
  }

  Future<void> _flushResults(ServerApi api, int generation) async {
    final id = deviceId;
    if (_flushing || id == null) return;
    _flushing = true;
    final toolGeneration = _toolGeneration;
    try {
      for (final entry in _resultsToSend.entries.toList()) {
        if (!_ensureSession(api, generation) ||
            toolGeneration != _toolGeneration) {
          return;
        }
        try {
          final operation = entry.value;
          await api.completeTool(id, operation.result);
          _recordToolTiming('receipt_ack', operation.call,
              success: operation.result.success);
          if (!_ensureSession(api, generation) ||
              toolGeneration != _toolGeneration) {
            return;
          }
          _resultsToSend.remove(entry.key);
          _finishedCalls.add(entry.key);
          _setDelivery(entry.key, '已回传');
          localError = null;
        } catch (failure) {
          if (!_ensureSession(api, generation) ||
              toolGeneration != _toolGeneration) {
            return;
          }
          if (failure is ServerApiException &&
              {404, 409}.contains(failure.code)) {
            _resultsToSend.remove(entry.key);
            _finishedCalls.add(entry.key);
            _setDelivery(entry.key, '服务端已结束，未接收');
            localError = 'Server 已结束此请求，未接收本机结果；本机操作不会重放。';
          } else {
            localError = '操作结果待回传：$failure';
          }
        }
      }
    } finally {
      _flushing = false;
    }
  }

  void _recordToolTiming(String phase, LocalToolCall call,
      {String? decisionSource, String? decision, bool? success}) {
    final clock = _toolTimingClock;
    if (clock == null) return;
    debugPrint('SCHEMAPLEX_TOOL_TIMING ${jsonEncode({
          'phase': phase,
          'callId': call.callId,
          'executionId': call.executionId,
          'parentExecutionId': call.parentExecutionId,
          'timestamp': _now().toUtc().toIso8601String(),
          'controllerElapsedMs': clock.elapsedMilliseconds,
          if (decisionSource != null) 'decisionSource': decisionSource,
          if (decision != null) 'decision': decision,
          if (success != null) 'success': success,
        })}');
  }

  void _setDelivery(String callId, String delivery) {
    for (final operation in localOperations) {
      if (operation.call.callId == callId) operation.delivery = delivery;
    }
  }

  Future<void> disconnect() async {
    final api = _api;
    final id = deviceId;
    _releaseLocalState();
    busy = false;
    _api = null;
    _notify();
    if (api == null) return;
    try {
      if (id != null) await api.unregisterDevice(id);
      await api.logout();
    } catch (_) {
      // 本机会话已销毁，远端按超时结束未完成的工具请求。
    } finally {
      api.close();
    }
  }

  void _schedulePoll(int generation) {
    _pollTimer?.cancel();
    _pollTimer = Timer(pollInterval, () async {
      if (_disposed || generation != _generation) return;
      await refresh();
      if (!_disposed && generation == _generation) _schedulePoll(generation);
    });
  }

  void _scheduleActiveDevicePoll({bool backoff = false}) {
    _activeDevicePollTimer?.cancel();
    final api = _api;
    if (api == null || _activeLocalExecutionId == null || deviceId == null) {
      return;
    }
    final generation = _generation;
    final toolGeneration = _toolGeneration;
    _activeDevicePollTimer =
        Timer(backoff ? pollInterval : activeDevicePollInterval, () async {
      if (!_current(generation, api) || toolGeneration != _toolGeneration) {
        return;
      }
      var added = false;
      var failed = false;
      try {
        // 服务端领取会移出队列，所有刷新共用同一在途请求。
        added = await _refreshDeviceSingleFlight(api, generation);
      } catch (_) {
        // 常规刷新会显示连接错误，活跃轮询先恢复默认间隔。
        failed = true;
      }
      if (!_ensureSession(api, generation) ||
          toolGeneration != _toolGeneration) {
        return;
      }
      if (added) {
        _dispatchAutomaticTool();
        _notify();
      }
      _scheduleActiveDevicePoll(backoff: failed);
    });
  }

  bool _current(int generation, ServerApi api) =>
      !_disposed && generation == _generation && identical(api, _api);

  bool _ensureSession(ServerApi api, int generation) {
    if (!_current(generation, api)) return false;
    if (api.session != null) return true;
    _releaseLocalState();
    _api = null;
    api.close();
    busy = false;
    error = '登录已过期，请重新连接。';
    localError = null;
    _notify();
    return false;
  }

  void _terminateLocalCalls({String delivery = '任务已结束，回传已撤销'}) {
    _toolGeneration++;
    _activeDevicePollTimer?.cancel();
    _activeLocalExecutionId = null;
    _activeLocalGrant = null;
    _executor?.cancelAll();
    _finishedCalls.addAll(_pending.keys);
    _finishedCalls.addAll(_executing);
    _finishedCalls.addAll(_resultsToSend.keys);
    for (final callId in _resultsToSend.keys) {
      _setDelivery(callId, delivery);
    }
    _pending.clear();
    _executing.clear();
    _automatic.clear();
    _resultsToSend.clear();
    if (workspacePath != null) {
      _executor = _executorFactory(Directory(workspacePath!));
    }
  }

  void _releaseLocalState() {
    _generation++;
    _toolGeneration++;
    _workspaceGeneration++;
    _activeLocalExecutionId = null;
    _activeLocalGrant = null;
    _localReservation = null;
    _pollTimer?.cancel();
    _activeDevicePollTimer?.cancel();
    _deviceRefresh = null;
    _executor?.cancelAll();
    _executor = null;
    deviceId = null;
    workspacePath = null;
    serverAddress = null;
    agents = [];
    tasks.clear();
    localOperations.clear();
    selectedAgent = null;
    selectedTask = null;
    _pending.clear();
    _resultsToSend.clear();
    _executing.clear();
    _automatic.clear();
    _finishedCalls.clear();
    sending = false;
    loadingHistory = false;
    _historyRequested.clear();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _releaseLocalState();
    _api?.close();
    super.dispose();
  }
}
