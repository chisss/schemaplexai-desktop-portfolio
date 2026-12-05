import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/schema_plex_desktop_app.dart';
import 'package:schemaplexai_desktop/features/enterprise/enterprise_controller.dart';
import 'package:schemaplexai_desktop/features/enterprise/local_approval_mode.dart';
import 'package:schemaplexai_desktop/features/enterprise/local_tool_executor.dart';
import 'package:schemaplexai_desktop/features/enterprise/server_api.dart';

const _agent =
    AgentSummary(id: 'agent-1', name: '企业研发助手', description: '遵循团队规范协助研发');

class _FakeApi extends ServerApi {
  _FakeApi() : super(Uri.parse('http://localhost/api'));

  AuthSession? _auth;
  @override
  AuthSession? get session => _auth;
  final prompts = <String>[];
  final conversationIds = <String?>[];
  final results = <LocalToolResult>[];
  List<LocalToolCall> calls = [];
  bool failResultOnce = false;
  int resultAttempts = 0;
  int stops = 0;
  final approvals = <bool>[];
  List<Map<String, dynamic>> history = [];
  Map<String, dynamic> snapshot = {
    'status': 'completed',
    'outputResult': '测试已完成：全部通过'
  };
  Completer<Map<String, dynamic>>? pendingExecution;
  Completer<void>? pendingValidation;
  Completer<void>? pendingDelivery;
  ServerApiException? validationFailure;
  int validations = 0;
  bool expireOnPoll = false;
  String? unavailableDevice;
  Completer<String>? renewedDevice;
  int registrations = 0;
  int devicePolls = 0;
  int executionReads = 0;
  Completer<List<LocalToolCall>>? pendingDevicePoll;
  bool failDevicePollOnce = false;

  @override
  Future<AuthSession> login(String username, String password) async =>
      _auth = const AuthSession(
          accessToken: 'session',
          userId: 'user-1',
          tenantId: 'tenant-1',
          displayName: '研发同事');
  @override
  Future<List<AgentSummary>> listAgents() async => [_agent];
  @override
  Future<List<Map<String, dynamic>>> listExecutions(String agentId) async =>
      history;
  @override
  Future<String> registerDevice() async {
    registrations++;
    return renewedDevice != null ? await renewedDevice!.future : 'device-1';
  }

  @override
  Future<ExecutionReceipt> executeAgent(String agentId, String prompt,
      {String? conversationId, String? deviceId, String? workspaceId}) async {
    prompts.add(prompt);
    conversationIds.add(conversationId);
    return ExecutionReceipt(
        executionId: 'exec-${prompts.length}',
        conversationId: 'conversation-1',
        status: 'running');
  }

  @override
  Future<Map<String, dynamic>> execution(String agentId, String executionId) {
    executionReads++;
    return pendingExecution?.future ?? Future.value(snapshot);
  }

  @override
  Future<List<Map<String, dynamic>>> executionLogs(
          String agentId, String executionId) async =>
      [
        {'message': '已运行测试'}
      ];
  @override
  Future<List<LocalToolCall>> pendingTools(String deviceId) async {
    devicePolls++;
    if (expireOnPoll) {
      _auth = null;
      throw const ServerApiException('登录已过期', code: 401);
    }
    if (deviceId == unavailableDevice) {
      throw const ServerApiException('设备不可用或不属于当前用户', code: 403);
    }
    if (failDevicePollOnce) {
      failDevicePollOnce = false;
      throw const ServerApiException('连接中断');
    }
    final pending = pendingDevicePoll;
    return pending == null ? calls : await pending.future;
  }

  @override
  Future<void> validateTool(String deviceId, String callId) async {
    validations++;
    if (validationFailure != null) throw validationFailure!;
    await pendingValidation?.future;
  }

  @override
  Future<void> completeTool(String deviceId, LocalToolResult result) async {
    resultAttempts++;
    await pendingDelivery?.future;
    if (failResultOnce) {
      failResultOnce = false;
      throw const ServerApiException('连接中断');
    }
    results.add(result);
  }

  @override
  Future<void> stopExecution(String agentId, String executionId) async =>
      stops++;
  @override
  Future<void> submitExecutionInput(String agentId, String executionId,
      {required String approvalId, required bool approved}) async {
    approvals.add(approved);
  }

  @override
  Future<void> unregisterDevice(String deviceId) async {}
  @override
  Future<void> logout() async => _auth = null;
  @override
  void close() {
    _auth = null;
    super.close();
  }
}

class _FakeExecutor extends LocalToolExecutor {
  _FakeExecutor() : super(Directory.systemTemp);
  int runs = 0;
  bool cancelled = false;
  bool failPreview = false;
  final automaticCalls = <String>[];
  @override
  Future<void> prepareAutomatic(LocalToolCall call) async {
    if (failPreview) throw const FileSystemException('无法读取原文');
  }

  @override
  Future<String> preview(LocalToolCall call) async {
    if (failPreview) throw const FileSystemException('无法读取原文');
    return '文件变更预览';
  }

  @override
  Future<LocalToolResult> execute(LocalToolCall call,
      {required bool approved, bool automatic = false}) async {
    runs++;
    if (automatic) automaticCalls.add(call.callId);
    return LocalToolResult(
        callId: call.callId, success: approved, output: '执行结果');
  }

  @override
  void cancelAll() => cancelled = true;
}

EnterpriseController _controller(_FakeApi api,
        {_FakeExecutor? executor, DateTime Function()? now}) =>
    EnterpriseController(
        apiFactory: (_) => api,
        executorFactory: (_) => executor ?? _FakeExecutor(),
        now: now,
        pollInterval: const Duration(days: 1),
        activeDevicePollInterval: const Duration(days: 1));

LocalToolCall _call({
  String executionId = 'exec-1',
  String? parentExecutionId,
  String callId = 'call-1',
  String toolCode = 'sys.write',
  DateTime? expiresAt,
}) =>
    LocalToolCall(
        callId: callId,
        executionId: executionId,
        parentExecutionId: parentExecutionId,
        agentId: _agent.id,
        deviceId: 'device-1',
        workspaceId: 'local',
        toolCode: toolCode,
        arguments: {'path': 'test.txt', 'content': 'hello'},
        expiresAt: expiresAt ?? DateTime.now().add(const Duration(minutes: 2)));

const _toolTimingEnabled =
    kDebugMode && bool.fromEnvironment('SCHEMAPLEX_DEBUG_CHAT_TIMING');

List<Map<String, dynamic>> _captureTiming([String kind = 'TOOL']) {
  final prefix = 'SCHEMAPLEX_${kind}_TIMING ';
  final events = <Map<String, dynamic>>[];
  final previous = debugPrint;
  addTearDown(() => debugPrint = previous);
  debugPrint = (message, {wrapWidth}) {
    if (message != null && message.startsWith(prefix)) {
      events.add(
          jsonDecode(message.substring(prefix.length)) as Map<String, dynamic>);
    } else {
      previous(message, wrapWidth: wrapWidth);
    }
  };
  return events;
}

void main() {
  test('automatic preparation failure reports a receipt without execution',
      () async {
    final events = _captureTiming();
    final api = _FakeApi()
      ..snapshot = {'status': 'running'}
      ..calls = [_call()];
    final executor = _FakeExecutor()..failPreview = true;
    final controller = _controller(api, executor: executor);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.authorizeWorkspace(Directory.systemTemp.path);
    controller.trackWorkspaceExecution(
      _agent,
      '本机任务',
      const ExecutionReceipt(
          executionId: 'exec-1',
          conversationId: 'conversation',
          status: 'running'),
      localGrant: controller.reserveLocalWorkspace(LocalApprovalMode.full)!,
    );

    await controller.refresh();
    await Future<void>.delayed(Duration.zero);
    expect(executor.runs, 0);
    expect(api.results.single.success, isFalse);
    expect(api.results.single.error, contains('无法读取原文'));
    if (_toolTimingEnabled) {
      expect(events.map((event) => event['phase']), [
        'tool_observed',
        'tool_decision',
        'preparation_failed',
        'result_queued',
        'receipt_ack',
      ]);
      expect(events.skip(2).map((event) => event['success']),
          everyElement(isFalse));
    }
  });

  test('automatic tools drain in order without waiting for execution status',
      () async {
    final events = _captureTiming();
    final api = _FakeApi()
      ..snapshot = {'status': 'running'}
      ..pendingExecution = Completer<Map<String, dynamic>>()
      ..pendingDelivery = Completer<void>()
      ..calls = [_call(), _call(callId: 'call-2')];
    final executor = _FakeExecutor();
    final controller = _controller(api, executor: executor);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.authorizeWorkspace(Directory.systemTemp.path);
    final grant = controller.reserveLocalWorkspace(LocalApprovalMode.full)!;
    controller.trackWorkspaceExecution(
      _agent,
      '本机任务',
      const ExecutionReceipt(
          executionId: 'exec-1',
          conversationId: 'conversation',
          status: 'running'),
      localGrant: grant,
    );

    final refresh = controller.refresh();
    await Future<void>.delayed(Duration.zero);
    expect(executor.automaticCalls, ['call-1']);
    expect(api.resultAttempts, 1);
    expect(api.results, isEmpty);
    expect(
        events.map((event) => event['phase']),
        _toolTimingEnabled
            ? [
                'tool_observed',
                'tool_observed',
                'tool_decision',
                'executor_start',
                'result_queued',
              ]
            : []);

    api.pendingDelivery!.complete();
    await Future<void>.delayed(Duration.zero);
    expect(executor.automaticCalls, ['call-1', 'call-2']);
    expect(api.results.map((result) => result.callId), ['call-1', 'call-2']);
    expect(api.validations, 2);
    expect(controller.observing, isTrue);
    api.pendingExecution!.complete(api.snapshot);
    await refresh;
    if (_toolTimingEnabled) {
      expect(
          events
              .where((event) => event['phase'] == 'tool_decision')
              .map((event) => event['decisionSource']),
          ['automatic', 'automatic']);
      expect(
          events
              .where((event) => event['phase'] == 'receipt_ack')
              .map((event) => event['callId']),
          ['call-1', 'call-2']);
    } else {
      expect(events, isEmpty);
    }
  });

  test('workspace modes bind tool approval to the active parent execution',
      () async {
    final chatEvents = _captureTiming('CHAT');
    final toolEvents = _captureTiming();
    for (final mode in LocalApprovalMode.values) {
      chatEvents.clear();
      toolEvents.clear();
      final api = _FakeApi()..snapshot = {'status': 'running'};
      final executor = _FakeExecutor();
      final controller = _controller(api, executor: executor);
      addTearDown(controller.dispose);
      await controller.connect('http://localhost/api', 'employee', 'password');
      await controller.authorizeWorkspace(Directory.systemTemp.path);
      final grant = controller.reserveLocalWorkspace(mode)!;
      expect(controller.reserveLocalWorkspace(LocalApprovalMode.full), isNull);
      const receipt = ExecutionReceipt(
          executionId: 'parent',
          conversationId: 'conversation',
          status: 'running');
      controller.trackWorkspaceExecution(
        _agent,
        '无授权任务',
        const ExecutionReceipt(
            executionId: 'ungranted',
            conversationId: 'conversation',
            status: 'running'),
        localGrant: controller.localWorkspaceGrant(mode),
      );
      controller.trackWorkspaceExecution(_agent, '父任务', receipt,
          localGrant: grant);
      controller.trackWorkspaceExecution(_agent, '父任务', receipt,
          localGrant: grant);
      final list = _call(
          callId: 'list',
          executionId: 'child',
          parentExecutionId: 'parent',
          toolCode: 'sys.ls');
      final write = _call(
          callId: 'write', executionId: 'child', parentExecutionId: 'parent');
      final unrelated =
          _call(callId: 'other', executionId: 'another', toolCode: 'sys.ls');
      api.calls = [list, write, unrelated, list];
      for (var i = 0; i < 4; i++) {
        await controller.refresh();
        await Future<void>.delayed(Duration.zero);
      }
      final allowed = [
        if (mode != LocalApprovalMode.ask) list.callId,
        if (mode == LocalApprovalMode.full) write.callId,
      ];
      expect(executor.automaticCalls, allowed);
      expect(api.validations, allowed.length);
      expect(api.results.map((result) => result.callId), allowed);
      expect(controller.pendingTools.map((call) => call.callId), [
        if (!allowed.contains(list.callId)) list.callId,
        if (!allowed.contains(write.callId)) write.callId,
        unrelated.callId,
      ]);
      expect(
          controller.localOperations.every((operation) => operation.automatic),
          isTrue);
      expect(
          chatEvents,
          _toolTimingEnabled
              ? [
                  {
                    'phase': 'local_approval_mode',
                    'executionId': 'parent',
                    'approvalMode': mode.name,
                  }
                ]
              : isEmpty);
      final observed = toolEvents
          .where((event) => event['phase'] == 'tool_observed')
          .toList();
      expect(observed.map((event) => event['callId']),
          _toolTimingEnabled ? ['list', 'write', 'other'] : isEmpty);
      if (_toolTimingEnabled) {
        expect(observed.first, {
          'phase': 'tool_observed',
          'callId': 'list',
          'executionId': 'child',
          'parentExecutionId': 'parent',
          'timestamp': isA<String>(),
          'controllerElapsedMs': isNonNegative,
        });
      }
    }
  });

  testWidgets('active device polling shares a request with regular refresh',
      (tester) async {
    const cadence = Duration(milliseconds: 500);
    final api = _FakeApi()..snapshot = {'status': 'running'};
    final executor = _FakeExecutor();
    final controller = EnterpriseController(
      apiFactory: (_) => api,
      executorFactory: (_) => executor,
      activeDevicePollInterval: cadence,
    );
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await tester.runAsync(
        () => controller.authorizeWorkspace(Directory.systemTemp.path));
    await tester.pump(cadence * 2);
    expect(api.devicePolls, 0);

    final grant = controller.reserveLocalWorkspace(LocalApprovalMode.full)!;
    controller.trackWorkspaceExecution(
      _agent,
      '项目任务',
      const ExecutionReceipt(
          executionId: 'exec-1', conversationId: 'conv-1', status: 'running'),
      localGrant: grant,
    );
    final inFlight = Completer<List<LocalToolCall>>();
    api.pendingDevicePoll = inFlight;
    await tester.pump(cadence);
    expect(api.devicePolls, 1);
    expect(api.executionReads, 0);

    final regularRefresh = controller.refresh();
    await tester.pump(cadence);
    expect(api.devicePolls, 1);
    expect(api.executionReads, 0);
    api.pendingDevicePoll = null;
    final delayedStatus = Completer<Map<String, dynamic>>();
    api.pendingExecution = delayedStatus;
    inFlight.complete([_call()]);
    await tester.pump();
    expect(api.devicePolls, 1);
    expect(api.executionReads, 1);
    expect(executor.automaticCalls, ['call-1']);
    expect(api.results.map((result) => result.callId), ['call-1']);

    await tester.pump(cadence);
    expect(api.devicePolls, 2);
    expect(api.executionReads, 1);
    delayedStatus.complete({'status': 'completed'});
    await regularRefresh;
    final pollsAtCompletion = api.devicePolls;
    await tester.pump(cadence);
    expect(api.devicePolls, pollsAtCompletion);
    await controller.disconnect();
  });

  testWidgets(
      'active device poll backs off after failure and cancels at logout',
      (tester) async {
    const cadence = Duration(milliseconds: 500);
    const regularCadence = Duration(seconds: 2);
    final api = _FakeApi()
      ..snapshot = {'status': 'running'}
      ..failDevicePollOnce = true;
    final controller = EnterpriseController(
      apiFactory: (_) => api,
      executorFactory: (_) => _FakeExecutor(),
      pollInterval: regularCadence,
      activeDevicePollInterval: cadence,
    );
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await tester.runAsync(
        () => controller.authorizeWorkspace(Directory.systemTemp.path));
    await controller.sendPrompt('项目任务');
    await tester.pump(cadence);
    expect(api.devicePolls, 1);
    await tester.pump(cadence * 2);
    expect(api.devicePolls, 1);

    final inFlight = Completer<List<LocalToolCall>>();
    api.pendingDevicePoll = inFlight;
    await tester.pump(regularCadence - cadence);
    expect(api.devicePolls, 2);
    await controller.disconnect();
    inFlight.complete([_call()]);
    await tester.pump(regularCadence);
    expect(controller.pendingTools, isEmpty);
    expect(api.devicePolls, 2);
  });

  testWidgets('employee connects, sends a real task and reads server output',
      (tester) async {
    final api = _FakeApi();
    final controller = _controller(api);
    addTearDown(controller.dispose);
    await tester.binding.setSurfaceSize(const Size(1200, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(SchemaPlexDesktopApp(controller: controller));
    await tester.enterText(find.byKey(const Key('username')), 'employee');
    await tester.enterText(find.byKey(const Key('password')), 'password');
    await tester.tap(find.byKey(const Key('connect')));
    await tester.pumpAndSettle();
    expect(find.text('研发同事'), findsOneWidget);
    expect(find.text('企业研发助手'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('taskPrompt')), '帮我运行测试');
    await tester.pump();
    await tester.tap(find.byKey(const Key('submitTask')));
    await tester.pumpAndSettle();
    expect(api.prompts, ['帮我运行测试']);
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.text('测试已完成：全部通过'), findsOneWidget);
    expect(find.text('已完成'), findsOneWidget);
    await controller.disconnect();
    await tester.pumpWidget(const SizedBox());
  });

  test('tool result retry never executes the same local request again',
      () async {
    final events = _captureTiming();
    final api = _FakeApi()..failResultOnce = true;
    final executor = _FakeExecutor();
    final controller = _controller(api, executor: executor);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.authorizeWorkspace(Directory.systemTemp.path);
    final call = _call(parentExecutionId: 'fixture-parent');
    api.calls = [call];
    await controller.refresh();
    expect(controller.pendingTools, hasLength(1));
    await controller.decide(call, approved: true);
    expect(controller.hasUnsentResults, isTrue);
    expect(controller.localOperations.single.delivery, '结果待回传');
    expect(executor.runs, 1);
    expect(events.any((event) => event['phase'] == 'receipt_ack'), isFalse);
    await controller.refresh();
    await controller.decide(call, approved: true);
    expect(api.resultAttempts, 2);
    expect(api.results, hasLength(1));
    expect(executor.runs, 1);
    expect(controller.pendingTools, isEmpty);
    expect(controller.localOperations.single.delivery, '已回传');
    expect(controller.localOperations.single.result.output, '执行结果');
    if (_toolTimingEnabled) {
      expect(events.map((event) => event['phase']), [
        'tool_observed',
        'tool_decision',
        'executor_start',
        'result_queued',
        'receipt_ack',
      ]);
      expect(events[1]['decisionSource'], 'human');
      expect(events[1]['decision'], 'approve');
      final ack = events.last;
      expect(ack, {
        'phase': 'receipt_ack',
        'callId': call.callId,
        'executionId': call.executionId,
        'parentExecutionId': 'fixture-parent',
        'timestamp': isA<String>(),
        'controllerElapsedMs': greaterThanOrEqualTo(
          events.first['controllerElapsedMs'] as int,
        ),
        'success': true,
      });
      expect(DateTime.parse(ack['timestamp'] as String).isUtc, isTrue);
    } else {
      expect(events, isEmpty);
    }
  });

  test('tool timing distinguishes a human denial from an expired request',
      () async {
    final events = _captureTiming();
    final denied = _call(callId: 'denied');
    final expired = _call(callId: 'expired');
    var now = DateTime.now();
    final stale = _call(callId: 'stale', expiresAt: now);
    final api = _FakeApi()..calls = [denied, expired, stale];
    final controller = _controller(api, now: () => now);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.authorizeWorkspace(Directory.systemTemp.path);
    await controller.refresh();
    await controller.decide(denied, approved: false);
    now = expired.expiresAt;
    await controller.decide(expired, approved: true);

    expect(api.validations, 0);
    expect(api.results.map((result) => result.callId), ['denied']);
    if (_toolTimingEnabled) {
      expect(events.map((event) => event['phase']), [
        'tool_observed',
        'tool_observed',
        'tool_decision',
        'result_queued',
        'receipt_ack'
      ]);
      expect(events.map((event) => event['callId']),
          ['denied', 'expired', 'denied', 'denied', 'denied']);
      expect(events[2]['decisionSource'], 'human');
      expect(events[2]['decision'], 'deny');
      expect(events.last['success'], isFalse);
    } else {
      expect(events, isEmpty);
    }
  });

  test('server restart renews the device without replaying local requests',
      () async {
    final api = _FakeApi()..failResultOnce = true;
    final executors = <_FakeExecutor>[];
    final controller = EnterpriseController(
      apiFactory: (_) => api,
      executorFactory: (_) {
        final executor = _FakeExecutor();
        executors.add(executor);
        return executor;
      },
      pollInterval: const Duration(days: 1),
    );
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.authorizeWorkspace(Directory.systemTemp.path);
    final workspace = controller.workspacePath;
    final call = _call();
    api.calls = [call];
    await controller.refresh();
    await controller.decide(call, approved: true);
    expect(controller.hasUnsentResults, isTrue);

    api.failResultOnce = true;
    api.unavailableDevice = 'device-1';
    api.renewedDevice = Completer<String>();
    final pending = controller.refresh();
    await Future<void>.delayed(Duration.zero);
    expect(controller.deviceId, isNull);
    expect(controller.localWorkspaceReady, isFalse);
    expect(controller.workspacePath, workspace);
    await controller.refresh();
    expect(api.registrations, 2);
    api.renewedDevice!.complete('device-2');
    await pending;

    expect(controller.deviceId, 'device-2');
    expect(controller.localWorkspaceReady, isTrue);
    expect(controller.hasUnsentResults, isFalse);
    expect(controller.localOperations.single.delivery, contains('会话已失效'));
    expect(executors.first.cancelled, isTrue);
    await controller.decide(call, approved: true);
    expect(executors.first.runs, 1);
    expect(executors.last.runs, 0);
  });

  test('disconnect clears identity and ignores a late execution response',
      () async {
    final api = _FakeApi();
    final executor = _FakeExecutor();
    final controller = _controller(api, executor: executor);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.authorizeWorkspace(Directory.systemTemp.path);
    await controller.sendPrompt('任务');
    api.pendingExecution = Completer<Map<String, dynamic>>();
    final pending = controller.refresh();
    await controller.disconnect();
    api.pendingExecution!
        .complete({'status': 'completed', 'outputResult': '旧账号产物'});
    await pending;
    expect(controller.session, isNull);
    expect(controller.tasks, isEmpty);
    expect(controller.workspacePath, isNull);
    expect(executor.cancelled, isTrue);
  });

  test(
      'directory cannot change while a task is running and stop reaches server',
      () async {
    final api = _FakeApi();
    final controller = _controller(api);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.authorizeWorkspace(Directory.systemTemp.path);
    final path = controller.workspacePath;
    await controller.sendPrompt('任务');
    await controller.authorizeWorkspace('/somewhere/else');
    expect(controller.workspacePath, path);
    expect(controller.localError, contains('先完成当前任务'));
    controller.revokeWorkspace();
    expect(controller.workspacePath, path);
    await controller.stopTask(controller.selectedTask!);
    expect(api.stops, 1);
    expect(controller.selectedTask!.running, isFalse);
  });

  test('conversation follows the selected task until a new conversation starts',
      () async {
    final api = _FakeApi();
    final controller = _controller(api);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.sendPrompt('第一个任务');
    await controller.refresh();
    await controller.sendPrompt('补充说明');
    await controller.refresh();
    controller.newConversation();
    await controller.sendPrompt('另一个任务');
    expect(api.conversationIds, [null, 'conversation-1', null]);
  });

  test('server history resumes approval and only allows advertised decisions',
      () async {
    final api = _FakeApi()
      ..history = [
        {
          'executionId': 'earlier-execution',
          'conversationId': 'earlier-conversation',
          'inputPrompt': '此前的任务',
          'status': 'interrupted',
        }
      ]
      ..snapshot = {
        'status': 'interrupted',
        'pendingApproval': {
          'approvalId': 'approval-1',
          'toolCode': 'sys.write',
          'arguments': {'path': 'file.txt'},
          'allowedDecisions': ['approve', 'deny']
        },
      };
    final controller = _controller(api);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    expect(controller.tasks.single.prompt, '此前的任务');
    await controller.refresh();
    final task = controller.tasks.single;
    expect(task.running, isFalse);
    expect(task.executionStatus.waiting, isTrue);
    expect(task.pendingApproval!['approvalId'], 'approval-1');
    await controller.decideServerApproval(task, 'approve_always');
    expect(api.approvals, isEmpty);
    await controller.decideServerApproval(task, 'approve');
    expect(api.approvals, [true]);
    expect(task.status, 'running');
    expect(task.pendingApproval, isNull);
  });

  test(
      'stopping a Team parent revokes child confirmation even during preflight',
      () async {
    final api = _FakeApi()..snapshot = {'status': 'running'};
    final executor = _FakeExecutor();
    final controller = _controller(api, executor: executor);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.authorizeWorkspace(Directory.systemTemp.path);
    await controller.sendPrompt('父任务');
    final child = _call(executionId: 'team-child-execution');
    api.calls = [child];
    await controller.refresh();
    await controller.preview(child);
    api.pendingValidation = Completer<void>();
    final deciding = controller.decide(child, approved: true);
    await controller.stopTask(controller.selectedTask!);
    api.pendingValidation!.complete();
    await deciding;
    await controller.decide(child, approved: true);
    expect(controller.pendingTools, isEmpty);
    expect(controller.isExecuting(child.callId), isFalse);
    expect(controller.hasUnsentResults, isFalse);
    expect(executor.cancelled, isTrue);
    expect(executor.runs, 0);
    expect(api.results, isEmpty);
  });

  test('401 revokes local authority and stale approval cannot write', () async {
    final api = _FakeApi();
    final executor = _FakeExecutor();
    final controller = _controller(api, executor: executor);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.authorizeWorkspace(Directory.systemTemp.path);
    final call = _call();
    api.calls = [call];
    await controller.refresh();
    await controller.preview(call);
    api.expireOnPoll = true;
    await controller.refresh();
    await controller.decide(call, approved: true);
    await expectLater(
        controller.preview(call), throwsA(isA<ServerApiException>()));
    expect(controller.connected, isFalse);
    expect(controller.pendingTools, isEmpty);
    expect(controller.workspacePath, isNull);
    expect(controller.localOperations, isEmpty);
    expect(controller.error, contains('登录已过期'));
    expect(executor.cancelled, isTrue);
    expect(executor.runs, 0);
  });

  test('字符串安全状态在后续轮询中仍进入类型化投影', () async {
    final api = _FakeApi()
      ..snapshot = {'status': 'paused', 'securityDecision': 'pause'};
    final controller = _controller(api);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.sendPrompt('需要安全复核的任务');

    await controller.refresh();

    expect(controller.selectedTask!.governanceDecision?.verdict, 'pause');
    expect(controller.selectedTask!.executionStatus.securityPaused, isTrue);
  });

  test('failed+block 后续轮询仍保留安全详情', () async {
    final api = _FakeApi()
      ..snapshot = {
        'status': 'blocked_by_security',
        'securityDecision': {
          'decision': 'block',
          'incidentId': 'incident-block',
          'message': '命中安全策略',
        },
      };
    final controller = _controller(api);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.sendPrompt('需要阻断的任务');
    await controller.refresh();

    api.snapshot = {'status': 'failed'};
    await controller.refresh();

    expect(controller.selectedTask!.governanceDecision?.verdict, 'block');
    expect(
        controller.selectedTask!.governanceDecision?.incidentId,
        'incident-block');
  });

  test('安全暂停撤销尚未执行的本机调用', () async {
    final api = _FakeApi()..snapshot = {'status': 'running'};
    final executor = _FakeExecutor();
    final controller = _controller(api, executor: executor);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.authorizeWorkspace(Directory.systemTemp.path);
    await controller.sendPrompt('写入受保护文件');
    final call = _call();
    api.calls = [call];
    await controller.refresh();
    await controller.preview(call);
    expect(controller.pendingTools, hasLength(1));

    api.snapshot = {
      'status': 'paused',
      'securityReview': {
        'decision': 'pause',
        'incidentId': 'incident-1',
        'pauseReason': 'SECURITY_REVIEW',
        'dispatchStatus': 'NOT_DISPATCHED',
      },
    };
    await controller.refresh();

    expect(controller.pendingTools, isEmpty);
    expect(executor.cancelled, isTrue);
    expect(executor.runs, 0);
    expect(controller.selectedTask!.executionStatus.securityPaused, isTrue);
    expect(
        controller.selectedTask!.governanceDecision?.incidentId, 'incident-1');
  });

  test('Web cancellation detected by preflight prevents a local write',
      () async {
    final api = _FakeApi();
    final executor = _FakeExecutor();
    final controller = _controller(api, executor: executor);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.authorizeWorkspace(Directory.systemTemp.path);
    final call = _call();
    api.calls = [call];
    await controller.refresh();
    await controller.preview(call);
    api.validationFailure = const ServerApiException('任务已停止', code: 404);
    await controller.decide(call, approved: true);
    expect(executor.runs, 0);
    expect(api.results, isEmpty);
    expect(controller.pendingTools, isEmpty);
    await controller.refresh();
    expect(controller.localError, contains('未执行'));
  });

  testWidgets('an open local tool confirmation expires without execution',
      (tester) async {
    final api = _FakeApi();
    final executor = _FakeExecutor();
    final call = _call();
    var now = call.expiresAt.subtract(const Duration(seconds: 1));
    final controller = _controller(api, executor: executor, now: () => now);
    addTearDown(controller.dispose);
    await tester.binding.setSurfaceSize(const Size(1200, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await controller.connect('http://localhost/api', 'employee', 'password');
    await tester.runAsync(
        () => controller.authorizeWorkspace(Directory.systemTemp.path));
    api.calls = [call];
    await controller.refresh();
    await tester.pumpWidget(SchemaPlexDesktopApp(controller: controller));
    await tester.tap(find.byKey(const Key('nav-operations')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看并确认'));
    await tester.pumpAndSettle();
    expect(find.text('批准本次操作'), findsOneWidget);

    now = call.expiresAt;
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.text('批准本次操作'), findsNothing);
    expect(find.text('本次本机操作已结束，请查看最新请求。'), findsOneWidget);
    expect(controller.pendingTools, isEmpty);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.text('本机操作已超过确认期限。'), findsOneWidget);
    await controller.decide(call, approved: true);
    expect(api.validations, 0);
    expect(executor.runs, 0);
    expect(api.results, isEmpty);
    await controller.disconnect();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'failed local preview disables approval while rejection remains available',
      (tester) async {
    final api = _FakeApi();
    final executor = _FakeExecutor()..failPreview = true;
    final controller = _controller(api, executor: executor);
    addTearDown(controller.dispose);
    await tester.binding.setSurfaceSize(const Size(1200, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await controller.connect('http://localhost/api', 'employee', 'password');
    await tester.runAsync(
        () => controller.authorizeWorkspace(Directory.systemTemp.path));
    api.calls = [_call()];
    await controller.refresh();
    await tester.pumpWidget(SchemaPlexDesktopApp(controller: controller));
    await tester.tap(find.byKey(const Key('nav-operations')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看并确认'));
    await tester.pumpAndSettle();
    expect(find.textContaining('无法生成操作预览'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '批准本次操作'))
            .onPressed,
        isNull);
    await tester.tap(find.text('拒绝'));
    await tester.pumpAndSettle();
    expect(api.results.single.success, isFalse);
    expect(controller.localOperations.single.approved, isFalse);
    expect(find.text('sys.write · 已拒绝'), findsOneWidget);
    expect(find.text('用户确认 · 已回传'), findsOneWidget);
    await controller.disconnect();
    await tester.pumpWidget(const SizedBox());
  });

  test(
      'directory revocation cannot discard a local result waiting for delivery',
      () async {
    final api = _FakeApi()..failResultOnce = true;
    final controller = _controller(api);
    addTearDown(controller.dispose);
    await controller.connect('http://localhost/api', 'employee', 'password');
    await controller.authorizeWorkspace(Directory.systemTemp.path);
    final path = controller.workspacePath;
    final call = _call();
    api.calls = [call];
    await controller.refresh();
    controller.revokeWorkspace();
    expect(controller.workspacePath, path);
    await controller.decide(call, approved: true);
    controller.revokeWorkspace();
    expect(controller.workspacePath, path);
    await controller.refresh();
    controller.revokeWorkspace();
    expect(controller.workspacePath, isNull);
    expect(controller.localOperations.single.delivery, '已回传');
  });
}
