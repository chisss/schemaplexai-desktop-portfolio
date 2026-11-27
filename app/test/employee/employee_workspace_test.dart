import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:schemaplexai_desktop/app/schema_plex_desktop_app.dart';
import 'package:schemaplexai_desktop/features/enterprise/enterprise_controller.dart';
import 'package:schemaplexai_desktop/features/enterprise/server_api.dart';

class EmployeeWorkspaceApi extends ServerApi {
  EmployeeWorkspaceApi() : super(Uri.parse('http://localhost/api'));

  AuthSession? auth;
  final requestedPaths = <String>[];
  final submittedPrompts = <String>[];
  String? completedTurnState;
  List<Map<String, dynamic>> executionActivity = [];
  Stream<String> Function()? eventStream;
  List<LocalToolCall> deviceCalls = [];
  Completer<String>? replacementDevice;
  final decisions = <(String, String, String, bool)>[];
  final approval = <String, Object>{
    'approvalId': 'child-approval',
    'toolCode': 'sys_ls',
    'riskLevel': 'low',
    'arguments': {'path': '.'},
    'allowedDecisions': ['approve', 'deny'],
  };
  final template = <String, dynamic>{
    'id': 'engineering-delivery',
    'version': 1,
    'name': '研发交付',
    'category': '研发',
    'icon': 'code',
    'welcome': '从问题定位到可验证交付',
    'starterPrompts': ['排查缺陷'],
    'available': true,
  };

  @override
  AuthSession? get session => auth;

  @override
  Future<AuthSession> login(String username, String password) async =>
      auth = const AuthSession(
        accessToken: 'test-session',
        userId: 'employee-1',
        tenantId: 'tenant-1',
        displayName: '测试员工',
      );

  @override
  Future<String> registerDevice() async =>
      replacementDevice == null ? 'device-1' : await replacementDevice!.future;

  @override
  Future<List<LocalToolCall>> pendingTools(String deviceId) async {
    if (replacementDevice != null && deviceId == 'device-1') {
      throw const ServerApiException('桌面设备已离线，请重新登记', code: 403);
    }
    return deviceCalls;
  }

  @override
  Future<void> completeTool(String deviceId, LocalToolResult result) async {}

  @override
  Stream<String> workspaceEvents(String agentId, String executionId) =>
      eventStream?.call() ?? const Stream.empty();

  @override
  Future<Map<String, dynamic>> execution(
          String agentId, String executionId) async =>
      {
        'status': decisions.isEmpty ? 'paused' : 'running',
        if (decisions.isEmpty) 'pendingApproval': approval,
      };

  @override
  Future<List<Map<String, dynamic>>> executionLogs(
          String agentId, String executionId) async =>
      [];

  @override
  Future<void> submitExecutionInput(String agentId, String executionId,
      {required String approvalId, required bool approved}) async {
    decisions.add((agentId, executionId, approvalId, approved));
  }

  @override
  Future<dynamic> workspaceRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    requestedPaths.add('$method $path');
    if (method == 'GET' && path == '/desktop/bootstrap') {
      return {
        'userId': 'employee-1',
        'tenantId': 'tenant-1',
        'defaultAgent': {
          'id': 'assistant-1',
          'name': '企业助手',
          'canUse': true,
        },
        'canCreateSkill': false,
        'canCreateExpert': false,
        'canRunWorkflow': false,
        'canManageWorkflow': false,
      };
    }
    if (method == 'GET' && path == '/employee-projects') {
      return {'records': [], 'total': 0};
    }
    if (method == 'GET' && path == '/desktop/conversations') {
      return {'records': [], 'total': 0};
    }
    if (method == 'POST' && path == '/desktop/conversations') {
      return {'id': 'desktop-team', 'agentId': 'assistant-1', 'revision': 1};
    }
    if (path == '/desktop/conversations/desktop-team/messages') {
      if (method == 'POST') {
        submittedPrompts.add(body!['text'] as String);
        return {
          'executionId': 'parent-1',
          'status': completedTurnState ?? 'paused',
        };
      }
      return {
        'records': [
          {
            'prompt': '生成采购清单',
            'executionId': 'parent-1',
            'state': completedTurnState ??
                (decisions.isEmpty ? 'paused' : 'running'),
            if (completedTurnState != null) 'output': '采购清单已生成',
            if (completedTurnState != null) 'elapsedMs': 65000,
          }
        ],
        'total': 1,
      };
    }
    if (method == 'GET' && path == '/agents/assistant-1/executions/parent-1') {
      return execution('assistant-1', 'parent-1');
    }
    if (method == 'GET' &&
        path == '/agents/assistant-1/executions/parent-1/activity') {
      return executionActivity;
    }
    if (method == 'GET' &&
        path == '/agents/assistant-1/executions/parent-1/logs') {
      return {'records': [], 'total': 0};
    }
    if (method == 'GET' && path == '/in-app-messages/unread-count') return 0;
    if (method == 'GET' && path == '/desktop/workbench-templates') {
      return [template];
    }
    if (method == 'POST' && path == '/desktop/workbenches') {
      return {
        'id': 'workbench-1',
        'name': '研发交付工作台',
        'agentId': 'assistant-1',
        'templateId': 'engineering-delivery',
        'templateVersion': 1,
        'revision': 1,
        'archived': false,
        'template': template,
      };
    }
    if (method == 'GET' &&
        path == '/desktop/conversations/workbench-1/messages') {
      return {'records': [], 'total': 0};
    }
    if (method == 'GET' && path == '/desktop/workflows') {
      return {'records': [], 'total': 0};
    }
    if (method == 'GET' && path == '/desktop/schedules') {
      return {'records': [], 'total': 0};
    }
    if (method == 'GET' && path == '/desktop/data/catalog') return [];
    if (method == 'GET' && path == '/desktop/approvals') {
      return {'records': [], 'total': 0};
    }
    if (method == 'GET' && path == '/in-app-messages/inbox') {
      return {'records': [], 'total': 0};
    }
    throw ServerApiException('未配置的员工工作区测试请求: $method $path');
  }

  @override
  Future<void> logout() async {
    auth = null;
  }

  @override
  Future<void> unregisterDevice(String deviceId) async {}
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('聊天实时展示步骤，展开详情并在重连时补齐记录', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const analysis = {
      'id': 'analysis-1',
      'kind': 'ANALYSIS',
      'status': 'COMPLETED',
      'title': '分析任务',
      'summary': '计划调用 1 个工具',
      'detail': '先核对配置文件',
      'startedAt': '2026-11-24T01:00:00Z',
      'updatedAt': '2026-11-24T01:00:01Z',
    };
    const command = {
      'id': 'command-1',
      'kind': 'COMMAND',
      'status': 'RUNNING',
      'title': '执行命令',
      'summary': 'mvn',
      'startedAt': '2026-11-24T01:00:02Z',
      'updatedAt': '2026-11-24T01:00:02Z',
      'fields': {'program': 'mvn'},
    };
    final streams = <StreamController<String>>[];
    final api = EmployeeWorkspaceApi()
      ..executionActivity = [analysis]
      ..eventStream = () {
        final stream = StreamController<String>();
        streams.add(stream);
        return stream.stream;
      };
    final controller = EnterpriseController(
      employeeWorkspace: true,
      apiFactory: (_) => api,
      pollInterval: const Duration(days: 1),
    );
    await controller.connect('http://localhost/api', 'employee', 'password');
    await tester.pumpWidget(
      SchemaPlexDesktopApp(controller: controller, employeeWorkspace: true),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('employeePrompt')), '检查配置');
    await tester.pump();
    await tester.tap(find.byKey(const Key('employeeSend')));
    await tester.pumpAndSettle();
    expect(find.text('分析任务 · 计划调用 1 个工具'), findsOneWidget);
    expect(find.text('先核对配置文件'), findsNothing);

    final event = jsonEncode({
      'eventType': 'ACTIVITY_STEP',
      'executionId': 'parent-1',
      'payload': command,
    });
    final split = event.indexOf(',"payload"') + 1;
    streams.single
      ..add(': keep-alive')
      ..add('data: ${event.substring(0, split)}')
      ..add('data: ${event.substring(split)}')
      ..add('');
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.terminal_rounded), findsOneWidget);
    expect(find.text('分析任务 · 计划调用 1 个工具'), findsNothing);
    await tester.tap(find.text('执行命令 · mvn'));
    await tester.pumpAndSettle();
    expect(find.text('程序  mvn'), findsOneWidget);

    api.executionActivity = [
      analysis,
      {
        ...command,
        'status': 'COMPLETED',
        'updatedAt': '2026-11-24T01:00:03Z',
        'fields': {'program': 'mvn', 'exitCode': '0'},
      },
    ];
    streams.single.addError(StateError('connection dropped'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(streams, hasLength(2));
    expect(find.text('程序  mvn\n退出码  0'), findsOneWidget);

    streams.last
      ..add('data: $event')
      ..add('');
    await tester.pumpAndSettle();
    expect(find.text('程序  mvn\n退出码  0'), findsOneWidget);
    expect(find.text('进行中'), findsNothing);
    await tester.tap(find.byIcon(Icons.timeline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('分析任务 · 计划调用 1 个工具'), findsOneWidget);
    await tester.tap(find.text('分析任务 · 计划调用 1 个工具'));
    await tester.pumpAndSettle();
    expect(find.text('先核对配置文件'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    for (final stream in streams) {
      unawaited(stream.close());
    }
  });

  testWidgets('用长中文内容替换已有草稿后完整提交', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = EmployeeWorkspaceApi()..completedTurnState = 'completed';
    final controller = EnterpriseController(
      employeeWorkspace: true,
      apiFactory: (_) => api,
      pollInterval: const Duration(days: 1),
    );
    await controller.connect('http://localhost/api', 'employee', 'password');
    await tester.pumpWidget(
      SchemaPlexDesktopApp(controller: controller, employeeWorkspace: true),
    );
    await tester.pumpAndSettle();

    const marker = 'JAVA-85-TEAM-01';
    const prompt = '$marker\n'
        '在当前授权目录内，由需求、编码、测试成员协作创建 Java 17 Maven 项目。\n'
        '生成 QuoteCli.java 和 QuoteCalculator.java，使用 BigDecimal 计算并保留两位。\n'
        '运行 mvn -B --no-transfer-progress package，核对测试数和 JAR 运行结果。';
    final editor = find.byKey(const Key('employeePrompt'));
    await tester.enterText(editor, marker);
    await tester.pump();
    await tester.enterText(editor, prompt);
    await tester.pump();
    await tester.tap(find.byKey(const Key('employeeSend')));
    await tester.pumpAndSettle();

    expect(api.submittedPrompts, [prompt]);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump();
  });

  for (final state in ['completed', 'completed_with_fallback']) {
    testWidgets('聊天按执行终态展示交付结果 $state', (tester) async {
      const prefix = 'SCHEMAPLEX_CHAT_TIMING ';
      final logs = <Map<String, dynamic>>[];
      final previousPrint = debugPrint;
      addTearDown(() => debugPrint = previousPrint);
      debugPrint = (message, {wrapWidth}) {
        if (message != null && message.startsWith(prefix)) {
          logs.add(jsonDecode(message.substring(prefix.length))
              as Map<String, dynamic>);
        } else {
          previousPrint(message, wrapWidth: wrapWidth);
        }
      };
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = EmployeeWorkspaceApi()..completedTurnState = state;
      final controller = EnterpriseController(
        employeeWorkspace: true,
        apiFactory: (_) => api,
        pollInterval: const Duration(days: 1),
      );
      await controller.connect('http://localhost/api', 'employee', 'password');
      await tester.pumpWidget(
        SchemaPlexDesktopApp(controller: controller, employeeWorkspace: true),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('employeePrompt')), '生成采购清单');
      await tester.pump();
      await tester.tap(find.byKey(const Key('employeeSend')));
      await tester.pumpAndSettle();
      await tester.pump();
      debugPrint = previousPrint;

      expect(find.text('采购清单已生成', findRichText: true), findsOneWidget);
      expect(find.text('用时 1分5秒'), findsOneWidget);
      expect(find.text('企业审批 · sys_ls'), findsNothing);
      expect(find.text('降级完成'),
          state == 'completed_with_fallback' ? findsOneWidget : findsNothing);
      expect(find.text('正在处理'), findsNothing);
      if (const bool.fromEnvironment('SCHEMAPLEX_DEBUG_CHAT_TIMING')) {
        expect(logs, hasLength(2));
        expect(logs[0], {
          'phase': 'execution_receipt',
          'executionId': 'parent-1',
          'elapsedMs': isNonNegative,
        });
        expect(logs[1], {
          'phase': 'terminal_paint_frame',
          'executionId': 'parent-1',
          'elapsedMs': greaterThanOrEqualTo(logs[0]['elapsedMs'] as int),
          'status': state,
        });
      } else {
        expect(logs, isEmpty);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await tester.pump();
    });
  }

  testWidgets('员工会话提交 Team 成员审批到父执行', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = EmployeeWorkspaceApi();
    final controller = EnterpriseController(
      employeeWorkspace: true,
      apiFactory: (_) => api,
      pollInterval: const Duration(days: 1),
    );
    await controller.connect('http://localhost/api', 'employee', 'password');
    await tester.pumpWidget(
      SchemaPlexDesktopApp(controller: controller, employeeWorkspace: true),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('employeePrompt')), '生成采购清单');
    await tester.pump();
    await tester.tap(find.byKey(const Key('employeeSend')));
    await tester.pumpAndSettle();
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.text('企业审批 · sys_ls'), findsOneWidget);

    await tester.tap(find.text('查看参数'));
    await tester.pumpAndSettle();
    expect(find.text('企业策略审批'), findsOneWidget);
    expect(find.text('工具：sys_ls · 风险：low'), findsOneWidget);
    expect(find.textContaining('"path": "."'), findsOneWidget);
    expect(find.text('拒绝此调用'), findsOneWidget);
    await tester.tap(find.text('批准此调用'));
    await tester.pumpAndSettle();
    expect(
        api.decisions, [('assistant-1', 'parent-1', 'child-approval', true)]);
    expect(find.text('企业审批 · sys_ls'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump();
  });

  testWidgets('设备重新登记时保留本机任务草稿并暂停发送', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = EmployeeWorkspaceApi();
    final controller = EnterpriseController(
      employeeWorkspace: true,
      apiFactory: (_) => api,
      pollInterval: const Duration(days: 1),
    );
    await controller.connect('http://localhost/api', 'employee', 'password');
    await tester.runAsync(
        () => controller.authorizeWorkspace(Directory.systemTemp.path));
    await tester.pumpWidget(
      SchemaPlexDesktopApp(controller: controller, employeeWorkspace: true),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilterChip));
    const draft = '在本机工作区运行 Maven 测试';
    final prompt = find.byKey(const Key('employeePrompt'));
    final send = find.byKey(const Key('employeeSend'));
    await tester.enterText(prompt, draft);
    await tester.pump();
    expect(tester.widget<FilledButton>(send).onPressed, isNotNull);

    api.replacementDevice = Completer<String>();
    final recovering = controller.refresh();
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    expect(tester.widget<TextField>(prompt).controller?.text, draft);
    expect(find.text('正在恢复本机工具连接…'), findsOneWidget);
    expect(
        api.requestedPaths.where((path) => path.startsWith('POST ')), isEmpty);

    api.replacementDevice!.complete('device-2');
    await recovering;
    await tester.pumpAndSettle();
    expect(controller.deviceId, 'device-2');
    expect(tester.widget<FilledButton>(send).onPressed, isNotNull);
    expect(tester.widget<TextField>(prompt).controller?.text, draft);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump();
  });

  testWidgets('聊天中可浏览目录并原地处理本机请求', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = EmployeeWorkspaceApi();
    final controller = EnterpriseController(
      employeeWorkspace: true,
      apiFactory: (_) => api,
      pollInterval: const Duration(days: 1),
    );
    await controller.connect('http://localhost/api', 'employee', 'password');
    await tester.pumpWidget(
      SchemaPlexDesktopApp(controller: controller, employeeWorkspace: true),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilterChip, '本机目录'));
    await tester.pumpAndSettle();
    expect(find.text('浏览目录…'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(controller.workspacePath, isNull);

    final call = LocalToolCall(
      callId: 'workspace-list',
      executionId: 'desktop-test',
      agentId: 'assistant-1',
      deviceId: 'device-1',
      workspaceId: 'local',
      toolCode: 'sys.ls',
      arguments: {'path': '.'},
      expiresAt: DateTime.now().add(const Duration(minutes: 2)),
    );
    api.deviceCalls = [call];
    await controller.refresh();
    await tester.pumpAndSettle();
    await tester.tap(find.text('本机待确认 1'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('查看并确认'), findsOneWidget);

    await tester.tap(find.text('查看并确认'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('拒绝'));
    await tester.pumpAndSettle();
    expect(find.text('没有待确认操作'), findsOneWidget);
    expect(find.text('sys.ls · 已拒绝'), findsOneWidget);
    expect(find.text('用户确认 · 已回传'), findsOneWidget);
    Navigator.of(tester.element(find.byType(Dialog))).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('employeePrompt')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump();
  });

  testWidgets('员工工作区导航并打开专属工作台对话', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final api = EmployeeWorkspaceApi();
    final controller = EnterpriseController(
      employeeWorkspace: true,
      apiFactory: (_) => api,
      pollInterval: const Duration(days: 1),
    );
    await controller.connect('http://localhost/api', 'employee', 'password');
    await tester.pumpWidget(
      SchemaPlexDesktopApp(controller: controller, employeeWorkspace: true),
    );
    await tester.pumpAndSettle();

    expect(find.text('有什么工作需要一起完成？'), findsOneWidget);
    expect(find.text('企业工作台'), findsOneWidget);

    await tester.tap(find.text('企业工作台').first);
    await tester.pumpAndSettle();
    expect(find.text('选择一个工作台，开始专属工作'), findsOneWidget);
    expect(find.text('研发交付'), findsWidgets);

    await tester.tap(find.text('使用工作台'));
    await tester.pumpAndSettle();
    expect(find.text('从问题定位到可验证交付'), findsOneWidget);
    expect(find.text('研发交付工作台'), findsWidgets);
    expect(
      api.requestedPaths,
      contains('POST /desktop/workbenches'),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump();
  });
}
