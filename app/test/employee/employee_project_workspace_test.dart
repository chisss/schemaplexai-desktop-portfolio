import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/schema_plex_desktop_app.dart';
import 'package:schemaplexai_desktop/features/employee/employee_workspace.dart';
import 'package:schemaplexai_desktop/features/enterprise/enterprise_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'employee_workspace_test.dart';

class ProjectWorkspaceApi extends EmployeeWorkspaceApi {
  Map<String, dynamic>? project;
  Map<String, dynamic>? createBody;

  @override
  Future<dynamic> workspaceRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    if (path == '/employee-projects') {
      if (method == 'POST') {
        createBody = Map.of(body!);
        return project = {
          'id': 'code-project',
          'name': body['name'],
          'description': body['description'],
          'revision': 1,
        };
      }
      return {
        'records': [if (project != null) project],
        'total': project == null ? 0 : 1,
      };
    }
    if (method == 'GET' &&
        path == '/employee-projects/code-project/resources') {
      return [];
    }
    return super.workspaceRequest(method, path, body: body, query: query);
  }
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  const interval = Duration(milliseconds: 10);
  for (var attempt = 0; attempt < 200; attempt++) {
    await tester.pump(interval);
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(() => Future<void>.delayed(interval));
  }
  expect(finder, findsWidgets);
}

void main() {
  testWidgets('项目导入恢复本机目录，代码审阅保留独立的 Agent 目录授权', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final repo = Directory.systemTemp.createTempSync('schemaplex-code-');
    final prior = Directory.systemTemp.createTempSync('schemaplex-authorized-');
    addTearDown(() => repo.deleteSync(recursive: true));
    addTearDown(() => prior.deleteSync(recursive: true));
    final projectPath = repo.resolveSymbolicLinksSync();
    final priorPath = prior.resolveSymbolicLinksSync();
    final name = repo.uri.pathSegments.where((part) => part.isNotEmpty).last;
    final git = Process.runSync('git', ['init', '--quiet', '--template='],
        workingDirectory: projectPath);
    expect(git.exitCode, 0, reason: '${git.stderr}');
    File('$projectPath${Platform.pathSeparator}review_example.dart')
        .writeAsStringSync('const projectName = "SchemaPlex";\n');

    const fileSelector = MethodChannel('plugins.flutter.io/file_selector');
    final pickerCalls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(fileSelector, (call) async {
      pickerCalls.add(call);
      return repo.path;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(fileSelector, null));

    final api = ProjectWorkspaceApi();
    final controller = EnterpriseController(
      apiFactory: (_) => api,
      employeeWorkspace: true,
      pollInterval: const Duration(days: 1),
    );
    await controller.connect('http://localhost/api', 'employee', 'password');
    await tester.runAsync(() => controller.authorizeWorkspace(priorPath));
    expect(controller.workspacePath, priorPath);

    Future<void> mountWorkspace() async {
      await tester.pumpWidget(SchemaPlexDesktopApp(
        controller: controller,
        employeeWorkspace: true,
      ));
      await tester.pumpAndSettle();
    }

    await mountWorkspace();
    await tester.tap(find.byTooltip('添加项目'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入本地项目'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择目录…'));
    await _waitFor(tester, find.text(projectPath));
    expect(pickerCalls.single.method, 'getDirectoryPath');

    await tester.tap(find.text('导入项目'));
    await _waitFor(tester, find.text('本机项目目录'));
    await tester.pumpAndSettle();
    expect(api.createBody, {
      'name': name,
      'description': '',
      'clientRequestId': isA<String>(),
    });
    expect(find.text(projectPath), findsOneWidget);
    expect(controller.workspacePath, priorPath);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await mountWorkspace();
    await tester.tap(find.widgetWithText(ListTile, name));
    await tester.pumpAndSettle();
    expect(find.text(projectPath), findsOneWidget);

    await tester.tap(find.descendant(
      of: find.byType(EmployeeProjectDetail),
      matching: find.widgetWithText(FilledButton, '新工作任务'),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('employeePrompt')), findsOneWidget);
    await tester.tap(find.text('Diff'));
    await _waitFor(tester, find.text('review_example.dart'));
    expect(find.text('代码审阅'), findsOneWidget);
    expect(find.text(projectPath), findsOneWidget);
    expect(pickerCalls, hasLength(1));
    expect(controller.workspacePath, priorPath);

    await tester.tap(find.byTooltip('关闭代码审阅'));
    await tester.pumpAndSettle();
    final localWorkspace = find.byType(FilterChip);
    await tester.tap(localWorkspace);
    await tester.pumpAndSettle();
    expect(find.text('授权项目目录'), findsOneWidget);
    expect(controller.workspacePath, priorPath);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(localWorkspace).selected, isFalse);
    expect(controller.workspacePath, priorPath);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump();
  });
}
