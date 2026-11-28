import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/desktop_theme.dart';
import 'package:schemaplexai_desktop/features/employee/employee_api.dart';
import 'package:schemaplexai_desktop/features/employee/employee_inbox.dart';

import 'employee_workspace_test.dart' show EmployeeWorkspaceApi;

class InboxApi extends EmployeeWorkspaceApi {
  final rows = <Map<String, dynamic>>[
    {
      'id': 'approval-1',
      'type': 'review',
      'title': '审批 A',
      'state': 'pending',
      'createdAt': '2026-11-28T01:00:00Z',
      'revision': 1,
    },
    {
      'id': 'approval-2',
      'type': 'review',
      'title': '审批 B',
      'state': 'pending',
      'createdAt': '2026-11-28T02:00:00Z',
      'revision': 1,
    },
  ];
  final decidedIds = <String>[];
  Completer<Map<String, dynamic>>? delayedA;
  Completer<Map<String, dynamic>>? delayedB;

  Map<String, dynamic> detailFor(String id) {
    final row = rows.firstWhere((item) => item['id'] == id);
    return {
      ...row,
      'content': id == 'approval-1' ? '证据 A' : '证据 B',
      'allowedActions': ['approve', 'reject'],
      'applicantName': '申请人',
      'assigneeName': '审批人',
    };
  }

  @override
  Future<dynamic> workspaceRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    requestedPaths.add('$method $path');
    if (method == 'GET' && path == '/desktop/approvals') {
      return {
        'records': rows,
        'total': rows.length,
        'current': 1,
        'size': 20,
        'pages': 1,
      };
    }
    if (method == 'GET' && path.startsWith('/desktop/approvals/review/')) {
      final id = path.split('/').last;
      if (id == 'approval-1' && delayedA != null) return delayedA!.future;
      if (id == 'approval-2' && delayedB != null) return delayedB!.future;
      return detailFor(id);
    }
    if (method == 'POST' && path.endsWith('/decisions')) {
      final id = path.split('/')[4];
      decidedIds.add(id);
      rows.removeWhere((item) => item['id'] == id);
      return {'ok': true};
    }
    return super.workspaceRequest(
      method,
      path,
      body: body,
      query: query,
    );
  }
}

void main() {
  testWidgets('宽屏审批连续处理，决策后列表保留并自动选中下一项', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = InboxApi();
    await tester.pumpWidget(MaterialApp(
      theme: DesktopTheme.create(Brightness.light),
      home: Scaffold(
        body: EmployeeInboxPage(
          api: EmployeeApi(api),
          onActivity: () {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('审批 A'), findsOneWidget);
    expect(find.text('审批 B'), findsOneWidget);

    await tester.tap(find.text('审批 A'));
    await tester.pumpAndSettle();
    expect(find.text('证据 A'), findsOneWidget);
    expect(find.text('审批 B'), findsOneWidget);

    await tester.tap(find.text('批准'));
    await tester.pumpAndSettle();
    expect(api.decidedIds, ['approval-1']);
    expect(find.text('证据 B'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('快速切换审批时不会显示或提交上一条详情', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = InboxApi()
      ..delayedA = Completer<Map<String, dynamic>>()
      ..delayedB = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(MaterialApp(
      theme: DesktopTheme.create(Brightness.light),
      home: Scaffold(
        body: EmployeeInboxPage(
          api: EmployeeApi(api),
          onActivity: () {},
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('审批 A'));
    await tester.pump();
    await tester.tap(find.text('审批 B'));
    await tester.pump();
    expect(find.text('证据 A'), findsNothing);
    expect(find.text('批准'), findsNothing);

    api.delayedB!.complete(api.detailFor('approval-2'));
    await tester.pumpAndSettle();
    expect(find.text('证据 B'), findsOneWidget);

    api.delayedA!.complete(api.detailFor('approval-1'));
    await tester.pumpAndSettle();
    expect(find.text('证据 B'), findsOneWidget);
    expect(find.text('证据 A'), findsNothing);

    await tester.tap(find.text('批准'));
    await tester.pumpAndSettle();
    expect(api.decidedIds, ['approval-2']);
  });
}
