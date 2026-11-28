import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/desktop_theme.dart';
import 'package:schemaplexai_desktop/features/employee/employee_components.dart';

void main() {
  testWidgets('最后一页满 20 条时不显示可点击下一页', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: DesktopTheme.create(Brightness.light),
      home: Scaffold(
        body: EmployeeList(
          title: '测试列表',
          search: false,
          load: (page, _) async => {
            'records': [
              for (var index = 0; index < 20; index++) {'id': '$index'},
            ],
            'total': 20,
            'current': 1,
            'size': 20,
            'pages': 1,
          },
          tile: (_, row, __) => ListTile(title: Text('记录 ${row['id']}')),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('下一页', skipOffstage: false), findsNothing);
  });

  testWidgets('存在第 21 条时下一页可用', (tester) async {
    var requestedPage = 0;
    await tester.pumpWidget(MaterialApp(
      theme: DesktopTheme.create(Brightness.light),
      home: Scaffold(
        body: EmployeeList(
          title: '测试列表',
          search: false,
          load: (page, _) async {
            requestedPage = page;
            return {
              'records': [
                for (var index = 0; index < (page == 1 ? 20 : 1); index++)
                  {'id': '$page-$index'},
              ],
              'total': 21,
              'current': page,
              'size': 20,
              'pages': 2,
            };
          },
          tile: (_, row, __) => ListTile(title: Text('记录 ${row['id']}')),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -2200));
    await tester.pumpAndSettle();
    final nextFinder = find.widgetWithText(
      TextButton,
      '下一页',
      skipOffstage: false,
    );
    expect(tester.widget<TextButton>(nextFinder).onPressed, isNotNull);
    await tester.ensureVisible(nextFinder);
    await tester.tap(nextFinder);
    await tester.pumpAndSettle();
    expect(requestedPage, 2);
    expect(find.text('第 2 / 2 页 · 共 21 条'), findsOneWidget);
  });

  testWidgets('最近分组使用 lastActivityAt', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: DesktopTheme.create(Brightness.light),
      home: Scaffold(
        body: EmployeeList(
          title: '最近',
          search: false,
          groupByDate: true,
          load: (page, _) async => {
            'records': [
              {
                'id': 'conversation-1',
                'title': '今天的工作',
                'lastActivityAt': DateTime.now().toUtc().toIso8601String(),
              },
            ],
            'total': 1,
            'current': 1,
            'size': 20,
            'pages': 1,
          },
          tile: (_, row, __) => ListTile(title: Text('${row['title']}')),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('今天'), findsOneWidget);
    expect(find.text('今天的工作'), findsOneWidget);
  });
}
