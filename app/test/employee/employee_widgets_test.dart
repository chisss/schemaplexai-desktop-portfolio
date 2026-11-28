import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/desktop_theme.dart';
import 'package:schemaplexai_desktop/features/employee/employee_models.dart';
import 'package:schemaplexai_desktop/features/employee/employee_widgets.dart';

void main() {
  testWidgets('资源选择器加载期间输入的关键词不会丢失', (tester) async {
    final firstPage = Completer<Map<String, dynamic>>();
    final requestedQueries = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: DesktopTheme.create(Brightness.light),
      home: Scaffold(
        body: EmployeeResourcePicker(
          title: '选择资源',
          requireCapability: true,
          load: (page, query) {
            requestedQueries.add(query);
            if (query.isEmpty) return firstPage.future;
            return Future.value({
              'records': [
                {'id': 'beta', 'name': 'Beta', 'canUse': true},
              ],
              'total': 1,
              'current': 1,
              'size': 20,
              'pages': 1,
            });
          },
        ),
      ),
    ));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'beta');
    await tester.pump(const Duration(milliseconds: 320));
    firstPage.complete({
      'records': [],
      'total': 0,
      'current': 1,
      'size': 20,
      'pages': 1,
    });
    await tester.pumpAndSettle();
    expect(requestedQueries, ['', 'beta']);
    expect(find.text('Beta'), findsOneWidget);
  });

  testWidgets('能力状态未同步时不可选择并显示原因', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: DesktopTheme.create(Brightness.light),
      home: Scaffold(
        body: EmployeeResourcePicker(
          title: '选择资源',
          requireCapability: true,
          load: (page, query) async => {
            'records': [
              {'id': 'unknown', 'name': '状态未知资源'},
            ],
            'total': 1,
            'current': 1,
            'size': 20,
            'pages': 1,
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('能力状态未同步'), findsOneWidget);
    final tile = tester.widget<ListTile>(find.byType(ListTile));
    expect(tile.enabled, isFalse);
  });

  testWidgets('中文应用本地化后日期不显示英文月份', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: DesktopTheme.create(Brightness.light),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Builder(
        builder: (context) => Scaffold(
          body: Text(
            employeeDateTimeText(context, '2026-11-28T01:00:00Z'),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final text = tester.widget<Text>(find.byType(Text)).data!;
    expect(text, isNot(contains('Nov')));
    expect(text, anyOf(contains('年'), contains('月')));
  });
}
