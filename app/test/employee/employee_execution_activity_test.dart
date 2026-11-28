import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/desktop_theme.dart';
import 'package:schemaplexai_desktop/features/employee/employee_api.dart';
import 'package:schemaplexai_desktop/features/employee/employee_execution_activity.dart';

import 'employee_workspace_test.dart' show EmployeeWorkspaceApi;

class DelayedActivityApi extends EmployeeWorkspaceApi {
  final activity = <String, Completer<List<Map<String, dynamic>>>>{};

  @override
  Future<dynamic> workspaceRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) {
    requestedPaths.add('$method $path');
    if (method == 'GET' && path.endsWith('/activity')) {
      final id = path.split('/')[4];
      return activity
          .putIfAbsent(id, Completer<List<Map<String, dynamic>>>.new)
          .future;
    }
    if (method == 'GET' && path.endsWith('/logs')) {
      return Future.value({'records': [], 'total': 0});
    }
    return super.workspaceRequest(method, path, body: body, query: query);
  }
}

void main() {
  testWidgets('历史完成执行折叠时不预取活动，展开后才读取详情', (tester) async {
    final api = EmployeeWorkspaceApi();
    await tester.pumpWidget(MaterialApp(
      theme: DesktopTheme.create(Brightness.light),
      home: Scaffold(
        body: EmployeeExecutionActivity(
          api: EmployeeApi(api),
          agentId: 'assistant-1',
          executionId: 'parent-1',
          active: false,
          state: 'completed',
          onStateChanged: () {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(
      api.requestedPaths,
      isNot(contains(
        'GET /agents/assistant-1/executions/parent-1/activity',
      )),
    );

    await tester.tap(find.byIcon(Icons.timeline_rounded));
    await tester.pumpAndSettle();
    expect(
      api.requestedPaths
          .where((path) =>
              path == 'GET /agents/assistant-1/executions/parent-1/activity')
          .length,
      1,
    );
  });

  testWidgets('执行身份切换后丢弃旧活动，只展示新执行步骤', (tester) async {
    final api = DelayedActivityApi();
    var executionId = 'parent-1';
    late StateSetter updateHost;
    await tester.pumpWidget(MaterialApp(
      theme: DesktopTheme.create(Brightness.light),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) {
            updateHost = setState;
            return EmployeeExecutionActivity(
              api: EmployeeApi(api),
              agentId: 'assistant-1',
              executionId: executionId,
              active: true,
              state: 'running',
              initiallyExpanded: true,
              onStateChanged: () {},
            );
          },
        ),
      ),
    ));
    await tester.pump();

    updateHost(() => executionId = 'parent-2');
    await tester.pump();
    expect(api.activity.keys, containsAll(['parent-1', 'parent-2']));

    api.activity['parent-2']!.complete([
      {
        'id': 'step-b',
        'kind': 'ANALYSIS',
        'status': 'RUNNING',
        'title': '步骤 B',
        'summary': '新执行',
        'startedAt': '2026-11-28T02:00:00Z',
        'updatedAt': '2026-11-28T02:00:01Z',
      },
    ]);
    await tester.pumpAndSettle();
    expect(find.text('步骤 B · 新执行'), findsOneWidget);

    api.activity['parent-1']!.complete([
      {
        'id': 'step-a',
        'kind': 'ANALYSIS',
        'status': 'RUNNING',
        'title': '步骤 A',
        'summary': '旧执行',
        'startedAt': '2026-11-28T01:00:00Z',
        'updatedAt': '2026-11-28T01:00:01Z',
      },
    ]);
    await tester.pumpAndSettle();
    expect(find.text('步骤 A · 旧执行'), findsNothing);
    expect(find.text('步骤 B · 新执行'), findsOneWidget);
  });
}
