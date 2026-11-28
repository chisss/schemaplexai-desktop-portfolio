import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/desktop_preferences.dart';
import 'package:schemaplexai_desktop/app/schema_plex_desktop_app.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('快速连续修改后可恢复最后一次主题、字号与聊天偏好', () async {
    SharedPreferences.setMockInitialValues({});
    final first = DesktopPreferences();
    await Future.wait([
      first.setThemeMode(ThemeMode.light),
      first.setTextScale(1.15),
      first.setSendWithEnter(false),
      first.setShowSuggestions(false),
      first.setShowGitActions(false),
      first.setSidebarWidth(284),
      first.setSidebarCollapsed(true),
      first.setProjectsExpanded(false),
      first.setRecentExpanded(false),
      first.setThemeMode(ThemeMode.dark),
    ]);
    first.dispose();

    final restored = DesktopPreferences();
    await restored.ready;
    expect(restored.themeMode, ThemeMode.dark);
    expect(restored.textScale, 1.15);
    expect(restored.sendWithEnter, isFalse);
    expect(restored.showSuggestions, isFalse);
    expect(restored.showGitActions, isFalse);
    expect(restored.sidebarWidth, 284);
    expect(restored.sidebarCollapsed, isTrue);
    expect(restored.projectsExpanded, isFalse);
    expect(restored.recentExpanded, isFalse);
    restored.dispose();
  });

  test('陈旧或异常的本机偏好使用当前默认值', () async {
    SharedPreferences.setMockInitialValues({
      'schemaplex.desktop.ui.themeMode': 'unknown',
      'schemaplex.desktop.ui.textScale': 7.0,
      'schemaplex.desktop.ui.sendWithEnter': 'false',
    });
    final prefs = DesktopPreferences();
    await prefs.ready;
    expect(prefs.themeMode, ThemeMode.system);
    expect(prefs.textScale, 1);
    expect(prefs.sendWithEnter, isTrue);
    expect(() => prefs.setTextScale(0), throwsArgumentError);
    prefs.dispose();
  });

  testWidgets('主题和字号切换保留打开的对话框并叠加系统字体缩放', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.platformDispatcher.textScaleFactorTestValue = 1.25;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const SchemaPlexDesktopApp());
    await tester.pumpAndSettle();

    final page = tester.element(find.byKey(const Key('connect')));
    final prefs = DesktopPreferences.of(page);
    expect(MediaQuery.textScalerOf(page).scale(16), 20);
    showDialog<void>(
      context: page,
      builder: (context) => const AlertDialog(title: Text('字体预览')),
    );
    await tester.pumpAndSettle();
    await prefs.setThemeMode(ThemeMode.dark);
    await prefs.setTextScale(1.3);
    await tester.pumpAndSettle();
    final dialog = tester.element(find.text('字体预览'));
    expect(Theme.of(dialog).brightness, Brightness.dark);
    expect(MediaQuery.textScalerOf(dialog).scale(16), 26);
    expect(MediaQuery.textScalerOf(page).scale(16), 26);
  });
}
