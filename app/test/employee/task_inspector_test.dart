import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/desktop_theme.dart';
import 'package:schemaplexai_desktop/features/employee/employee_api.dart';
import 'package:schemaplexai_desktop/features/employee/task_inspector.dart';
import 'package:schemaplexai_desktop/features/enterprise/artifact_client.dart';
import 'package:schemaplexai_desktop/features/enterprise/enterprise_controller.dart';

import 'employee_workspace_test.dart' show EmployeeWorkspaceApi;

class InspectorApi extends EmployeeWorkspaceApi {
  @override
  Future<dynamic> workspaceRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    requestedPaths.add('$method $path');
    if (method == 'GET' && path == '/agents/assistant-1/executions/root-1') {
      return {
        'id': 'root-1',
        'status': 'completed',
        'outputResult': '[根产物](http://localhost/api/artifacts/root-artifact)',
        'childExecutions': [
          {
            'executionId': 'child-1',
            'agentId': 'assistant-2',
            'status': 'running',
            'teamMemberRoleName': '成员',
          },
        ],
      };
    }
    if (method == 'GET' && path == '/agents/assistant-2/executions/child-1') {
      return {
        'id': 'child-1',
        'status': 'completed',
        'outputResult': '[子产物](http://localhost/api/artifacts/child-artifact)',
        'childExecutions': [],
      };
    }
    if (path.endsWith('/activity')) return [];
    if (path.endsWith('/logs')) return {'records': [], 'total': 0};
    return super.workspaceRequest(method, path, body: body, query: query);
  }
}

void main() {
  testWidgets('切换子执行后状态、产物和检查器身份同步更新', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = InspectorApi();
    final controller = EnterpriseController(
      employeeWorkspace: true,
      apiFactory: (_) => api,
      pollInterval: const Duration(days: 1),
    );
    await controller.connect('http://localhost/api', 'employee', 'password');

    await tester.pumpWidget(MaterialApp(
      theme: DesktopTheme.create(Brightness.light),
      home: Scaffold(
        body: EmployeeTaskInspector(
          api: EmployeeApi(api),
          controller: controller,
          agentId: 'assistant-1',
          executionId: 'root-1',
          active: false,
          state: 'completed',
          output: '[根产物](http://localhost/api/artifacts/root-artifact)',
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('执行 root-1'), findsOneWidget);

    await tester.tap(find.text('成员'));
    await tester.pumpAndSettle();
    expect(find.text('执行 child-1'), findsOneWidget);
    expect(find.text('执行 root-1'), findsNothing);

    final chips = tester
        .widgetList<ChoiceChip>(find.byType(ChoiceChip))
        .map((chip) => (chip.label as Text).data)
        .toList();
    expect(controller.serverBaseUrl, isNotNull);
    expect(
      ArtifactClient.extractLinks(
        controller.serverBaseUrl!,
        '[子产物](http://localhost/api/artifacts/child-artifact)',
      ),
      hasLength(1),
    );
    expect(chips, contains('产物 · 1'));
    await tester.tap(find.text('产物 · 1'));
    await tester.pumpAndSettle();
    expect(find.text('企业产物 · child-artifact'), findsOneWidget);
    expect(find.text('企业产物 · root-artifact'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump();
  });
}
