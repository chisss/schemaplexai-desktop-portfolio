import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/desktop_theme.dart';
import 'package:schemaplexai_desktop/features/employee/employee_api.dart';
import 'package:schemaplexai_desktop/features/employee/employee_repository.dart';
import 'package:schemaplexai_desktop/features/employee/employee_schedule.dart';

import 'employee_workspace_test.dart' show EmployeeWorkspaceApi;

class ScheduleApi extends EmployeeWorkspaceApi {
  @override
  Future<dynamic> workspaceRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    requestedPaths.add('$method $path');
    if (method == 'GET' && path == '/desktop/schedules') {
      return {
        'records': [
          {
            'id': 'schedule-31',
            'enabled': true,
            'revision': 1,
            'nextRunAt': '2026-12-31T01:00:00Z',
            'definition': {
              'name': '月末总结',
              'prompt': '汇总月度进展',
              'target': {'type': 'agent', 'id': 'assistant-1'},
              'schedule': {
                'kind': 'cron',
                'expression': '0 0 9 31 * *',
                'timezone': 'Asia/Shanghai',
              },
            },
          },
        ],
        'total': 1,
        'current': 1,
        'size': 20,
        'pages': 1,
      };
    }
    if (method == 'GET' && path == '/desktop/catalog/experts') {
      return [
        {'id': 'assistant-1', 'name': '企业助手', 'canUse': true},
      ];
    }
    if (method == 'GET' &&
        (path == '/desktop/workflows' ||
            path == '/desktop/workbenches' ||
            path == '/employee-projects')) {
      return [];
    }
    return super.workspaceRequest(method, path, body: body, query: query);
  }
}

void main() {
  testWidgets('编辑每月 31 日规则时可正常展示且无下拉断言', (tester) async {
    const channel = MethodChannel('flutter_timezone');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getLocalTimezone') return 'Asia/Shanghai';
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
    await tester.binding.setSurfaceSize(const Size(900, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = ScheduleApi();
    final page = await EmployeeRepository(EmployeeApi(api)).schedules();
    expect(page.records, hasLength(1));
    await tester.pumpWidget(MaterialApp(
      theme: DesktopTheme.create(Brightness.light),
      home: Scaffold(body: EmployeeSchedulePage(api: EmployeeApi(api))),
    ));
    await tester.pumpAndSettle();
    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((text) => text.data)
        .whereType<String>()
        .toList();
    expect(texts, contains('月末总结'));

    await tester.tap(find.text('月末总结'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsOneWidget);
    final dialogTexts = tester
        .widgetList<Text>(find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(Text),
        ))
        .map((text) => text.data)
        .whereType<String>()
        .toList();
    expect(dialogTexts, contains('每月日期'));
    expect(find.text('每月日期'), findsOneWidget);
    expect(find.text('31 日'), findsOneWidget);
    expect(find.textContaining('短月无此日期时跳过'), findsWidgets);
  });
}
