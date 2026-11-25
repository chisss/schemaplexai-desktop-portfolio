import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/schema_plex_desktop_app.dart';
import 'package:schemaplexai_desktop/features/enterprise/enterprise_controller.dart';
import 'package:schemaplexai_desktop/features/enterprise/server_api.dart';

const agent = AgentSummary(
    id: 'research', name: '企业协作助手', description: '结合团队知识，协助整理需求与交付。');

class WorkspaceApi extends ServerApi {
  WorkspaceApi() : super(Uri.parse('http://localhost/api'));
  AuthSession? auth;
  @override
  AuthSession? get session => auth;
  bool emptyAgents = false;
  bool failHistory = false;
  int historyReads = 0;
  int detailReads = 0;
  int submissions = 0;
  String? conversation;
  List<Map<String, dynamic>> history = [
    {
      'executionId': 'old-1',
      'inputPrompt': '整理发布说明',
      'status': 'completed',
      'conversationId': 'thread-1',
      'outputResult': '发布说明初稿'
    },
    {'executionId': 'old-2', 'inputPrompt': '分析季度业务', 'status': 'running'},
    {'executionId': 'old-3', 'inputPrompt': '核对本地修改', 'status': 'interrupted'},
  ];
  Completer<ExecutionReceipt>? pendingSend;
  @override
  Future<AuthSession> login(String username, String password) async =>
      auth = const AuthSession(
          accessToken: 'test-session',
          userId: 'employee',
          tenantId: 'enterprise',
          displayName: '测试员工');
  @override
  Future<List<AgentSummary>> listAgents() async => emptyAgents ? [] : [agent];
  @override
  Future<List<Map<String, dynamic>>> listExecutions(String agentId) async {
    historyReads++;
    if (failHistory) throw const ServerApiException('历史暂不可用');
    return history;
  }

  @override
  Future<String> registerDevice() async => 'device';
  @override
  Future<List<LocalToolCall>> pendingTools(String deviceId) async => [];
  @override
  Future<Map<String, dynamic>> execution(
      String agentId, String executionId) async {
    detailReads++;
    if (executionId == 'new-task') {
      return {'status': 'completed', 'outputResult': '新任务产出'};
    }
    return history.firstWhere((row) => row['executionId'] == executionId);
  }

  @override
  Future<List<Map<String, dynamic>>> executionLogs(
          String agentId, String executionId) async =>
      [
        {'message': '服务端核对完成'}
      ];
  @override
  Future<ExecutionReceipt> executeAgent(String agentId, String prompt,
      {String? conversationId, String? deviceId, String? workspaceId}) async {
    submissions++;
    conversation = conversationId;
    if (pendingSend != null) return await pendingSend!.future;
    return const ExecutionReceipt(
        executionId: 'new-task',
        conversationId: 'new-thread',
        status: 'running');
  }

  @override
  Future<void> unregisterDevice(String deviceId) async {}
  @override
  Future<void> logout() async => auth = null;
  @override
  void close() {
    auth = null;
    super.close();
  }
}

class ControllerFixture extends StatefulWidget {
  const ControllerFixture({super.key, required this.controller});
  final EnterpriseController controller;
  @override
  State<ControllerFixture> createState() => _ControllerFixtureState();
}

class _ControllerFixtureState extends State<ControllerFixture> {
  @override
  Widget build(BuildContext context) =>
      SchemaPlexDesktopApp(controller: widget.controller);
  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }
}

Future<EnterpriseController> mount(WidgetTester tester, WorkspaceApi api,
    {Size size = const Size(1200, 850)}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final controller = EnterpriseController(
      apiFactory: (_) => api, pollInterval: const Duration(days: 1));
  await controller.connect('http://localhost/api', 'employee', 'password');
  await tester.pumpWidget(ControllerFixture(controller: controller));
  await tester.pumpAndSettle();
  return controller;
}

Future<void> navigate(WidgetTester tester, String section,
    {bool narrow = false}) async {
  if (narrow) {
    await tester.tap(find.byKey(const Key('workspaceMenu')));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(Key('nav-$section')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('task search and filters operate on loaded history',
      (tester) async {
    await mount(tester, WorkspaceApi());
    await navigate(tester, 'tasks');
    expect(find.byKey(const Key('task-old-1')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('taskSearch')), '季度');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('task-old-1')), findsNothing);
    expect(find.byKey(const Key('task-old-2')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('taskSearch')), '');
    await tester.tap(find.widgetWithText(ChoiceChip, '需处理'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('task-old-3')), findsOneWidget);
    expect(find.byKey(const Key('task-old-2')), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, '已结束'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('task-old-1')), findsOneWidget);
    expect(find.byKey(const Key('task-old-3')), findsNothing);
  });

  testWidgets(
      'completed history reloads detail and logs and continues its conversation',
      (tester) async {
    final api = WorkspaceApi();
    await mount(tester, api);
    await navigate(tester, 'tasks');
    await tester.tap(find.byKey(const Key('task-old-1')));
    await tester.pumpAndSettle();
    expect(api.detailReads, greaterThan(0));
    expect(find.text('发布说明初稿'), findsOneWidget);
    await tester.tap(find.text('执行记录 (1)'));
    await tester.pumpAndSettle();
    expect(find.text('服务端核对完成'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('taskPrompt')), '补充版本变化');
    await tester.pump();
    await tester.tap(find.byKey(const Key('submitTask')));
    await tester.pumpAndSettle();
    expect(api.conversation, 'thread-1');
  });

  testWidgets('history error is visible and explicit reload recovers',
      (tester) async {
    final api = WorkspaceApi()..failHistory = true;
    await mount(tester, api);
    expect(find.textContaining('历史任务读取失败'), findsOneWidget);
    await navigate(tester, 'tasks');
    await tester.tap(find.byKey(const Key('reloadHistory')));
    await tester.pumpAndSettle();
    expect(find.textContaining('历史任务读取失败'), findsOneWidget);
    api.failHistory = false;
    await tester.tap(find.byKey(const Key('reloadHistory')));
    await tester.pumpAndSettle();
    expect(api.historyReads, 3);
    expect(find.byKey(const Key('task-old-1')), findsOneWidget);
    expect(find.textContaining('历史任务读取失败'), findsNothing);
  });

  testWidgets('draft survives navigation but clears on identity change',
      (tester) async {
    final api = WorkspaceApi()..history = [];
    final controller = await mount(tester, api);
    await tester.enterText(find.byKey(const Key('taskPrompt')), '当前身份的草稿');
    await navigate(tester, 'artifacts');
    await navigate(tester, 'start');
    expect(find.text('当前身份的草稿'), findsOneWidget);
    await controller.disconnect();
    await tester.pumpAndSettle();
    await controller.connect('http://localhost/api', 'another', 'password');
    await tester.pumpAndSettle();
    expect(find.text('当前身份的草稿'), findsNothing);
    expect(controller.localOperations, isEmpty);
  });

  testWidgets('Ctrl Enter submits once and empty prompt stays disabled',
      (tester) async {
    final api = WorkspaceApi()..history = [];
    await mount(tester, api);
    expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('submitTask')))
            .onPressed,
        isNull);
    await tester.enterText(find.byKey(const Key('taskPrompt')), '整理交付清单');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(api.submissions, 1);
    expect(find.text('整理交付清单'), findsOneWidget);
  });

  testWidgets('pending request disables duplicates and keeps newer draft',
      (tester) async {
    final api = WorkspaceApi()..history = [];
    api.pendingSend = Completer<ExecutionReceipt>();
    await mount(tester, api);
    await tester.enterText(find.byKey(const Key('taskPrompt')), '发送中的任务');
    await tester.pump();
    await tester.tap(find.byKey(const Key('submitTask')));
    await tester.pump();
    expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('submitTask')))
            .onPressed,
        isNull);
    await tester.enterText(find.byKey(const Key('taskPrompt')), '尚未提交的补充');
    api.pendingSend!.complete(const ExecutionReceipt(
        executionId: 'new-task', conversationId: 'thread', status: 'running'));
    await tester.pumpAndSettle();
    expect(api.submissions, 1);
    expect(find.text('尚未提交的补充'), findsOneWidget);
  });

  testWidgets('artifacts link back to originating task', (tester) async {
    await mount(tester, WorkspaceApi());
    await navigate(tester, 'artifacts');
    expect(find.text('发布说明初稿'), findsOneWidget);
    await tester.tap(find.text('回到任务'));
    await tester.pumpAndSettle();
    expect(find.text('执行编号：old-1'), findsOneWidget);
  });

  testWidgets('empty Agent list never exposes sample capability',
      (tester) async {
    await mount(tester, WorkspaceApi()..emptyAgents = true);
    expect(find.text('当前没有可用 Agent'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('taskPrompt')), '任务');
    expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('submitTask')))
            .onPressed,
        isNull);
    expect(find.text('开发与测试'), findsNothing);
  });

  for (final width in [640.0, 900.0, 1440.0]) {
    testWidgets('all sections remain accessible at width $width',
        (tester) async {
      await mount(tester, WorkspaceApi(),
          size: Size(width, width == 640 ? 600 : 900));
      for (final section in [
        'tasks',
        'operations',
        'artifacts',
        'device',
        'start'
      ]) {
        await navigate(tester, section, narrow: width < 900);
        expect(tester.takeException(), isNull);
      }
      if (width >= 1280) expect(find.text('工作上下文'), findsOneWidget);
    });
  }

  testWidgets('dark theme and enlarged text preserve narrow navigation',
      (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await mount(tester, WorkspaceApi(), size: const Size(640, 1000));
    for (final section in ['tasks', 'operations', 'artifacts', 'device']) {
      await navigate(tester, section, narrow: true);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('idle directory revocation preserves cloud work', (tester) async {
    final controller = await mount(tester, WorkspaceApi()..history = []);
    await tester.runAsync(
        () => controller.authorizeWorkspace(Directory.systemTemp.path));
    await navigate(tester, 'device');
    expect(controller.workspacePath, isNotNull);
    await tester.tap(find.byKey(const Key('revokeWorkspace')));
    await tester.pumpAndSettle();
    expect(controller.workspacePath, isNull);
    expect(controller.canSend, isTrue);
    expect(find.text('尚未授权本机工作目录'), findsOneWidget);
  });
}
