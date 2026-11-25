import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/desktop_preferences.dart';
import 'package:schemaplexai_desktop/app/desktop_theme.dart';
import 'package:schemaplexai_desktop/features/employee/employee_settings.dart';
import 'package:schemaplexai_desktop/features/enterprise/enterprise_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<(DesktopPreferences, List<String>)> openSettings(
    WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({});
  final preferences = DesktopPreferences();
  await preferences.ready;
  final controller = EnterpriseController();
  final actions = <String>[];
  await tester.pumpWidget(DesktopPreferenceScope(
    preferences: preferences,
    child: MaterialApp(
      theme: DesktopTheme.create(Brightness.light),
      home: Scaffold(
        body: EmployeeSettingsPage(
          controller: controller,
          onAuthorize: () => actions.add('authorize'),
          onImportProject: () => actions.add('import'),
          onOpenArchives: () => actions.add('archived'),
          onReviewGit: () => actions.add('git'),
          onLocalOperations: () => actions.add('local'),
          onOpenCatalog: () => actions.add('catalog'),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  addTearDown(() {
    preferences.dispose();
    controller.dispose();
  });
  return (preferences, actions);
}

void main() {
  testWidgets('搜索设置项、更新偏好并保留真实操作入口', (tester) async {
    final (prefs, actions) = await openSettings(tester, const Size(1200, 760));
    await tester.enterText(find.byType(TextField), '改动');
    await tester.pumpAndSettle();
    expect(find.text('打开 Git'), findsOneWidget);
    expect(find.text('回车发送'), findsNothing);
    await tester.tap(find.text('打开 Git'));
    expect(actions, ['git']);

    await tester.tap(find.byTooltip('清除搜索'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(prefs.sendWithEnter, isFalse);

    await tester.tap(find.byKey(const ValueKey('settings-nav-appearance')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('跟随系统'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('深色').last);
    await tester.pumpAndSettle();
    expect(prefs.themeMode, ThemeMode.dark);
    await tester.enterText(find.byType(TextField), '无匹配路径xyz');
    await tester.pumpAndSettle();
    expect(find.text('没有匹配的设置'), findsOneWidget);
  });

  testWidgets('窄窗可往返分类和详情并用快捷键搜索', (tester) async {
    final (_, actions) = await openSettings(tester, const Size(390, 590));
    await tester.tap(find.byKey(const ValueKey('settings-nav-projects')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择目录'));
    expect(actions, ['import']);
    await tester.tap(find.text('返回设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-nav-archives')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看已归档'));
    expect(actions, ['import', 'archived']);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    final input = tester.widget<TextField>(find.byType(TextField));
    expect(input.focusNode!.hasFocus, isTrue);
    expect(tester.takeException(), isNull);
  });
}
