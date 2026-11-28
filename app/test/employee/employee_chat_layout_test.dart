import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:schemaplexai_desktop/app/desktop_preferences.dart';
import 'package:schemaplexai_desktop/app/desktop_theme.dart';
import 'package:schemaplexai_desktop/features/employee/employee_api.dart';
import 'package:schemaplexai_desktop/features/employee/employee_chat.dart';
import 'package:schemaplexai_desktop/features/enterprise/enterprise_controller.dart';
import 'employee_workspace_test.dart' show EmployeeWorkspaceApi;

Future<({EmployeeWorkspaceApi api, DesktopPreferences prefs, ChatDraft draft})>
    mountChat(WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({});
  final api = EmployeeWorkspaceApi();
  final controller = EnterpriseController(apiFactory: (_) => api);
  final prefs = DesktopPreferences();
  final draft = ChatDraft();
  await prefs.ready;
  await tester.pumpWidget(DesktopPreferenceScope(
    preferences: prefs,
    child: MaterialApp(
      theme: DesktopTheme.create(Brightness.light),
      home: Scaffold(
        body: EmployeeChat(
          api: EmployeeApi(api),
          controller: controller,
          draft: draft,
          bootstrap: const {
            'defaultAgent': {'id': 'a'}
          },
          onActivity: () {},
          onAuthorize: () {},
          onTools: () {},
          onProjectChanged: () {},
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    prefs.dispose();
  });
  return (api: api, prefs: prefs, draft: draft);
}

void main() {
  final field = find.byKey(const Key('employeePrompt'));
  final composer = find.byKey(const Key('employeeComposer'));
  testWidgets('新会话与有消息的会话保持输入区底边和焦点一致', (tester) async {
    final fixture = await mountChat(tester, const Size(1220, 800));
    final before = tester.getRect(composer);
    expect(before.bottom, closeTo(784, 1));
    expect(before.width, lessThanOrEqualTo(820));
    expect(before.center.dx, closeTo(610, 1));

    final suggestion = find.widgetWithText(ActionChip, '整理工作计划');
    final suggestionRect = tester.getRect(suggestion);
    expect(suggestionRect.left, closeTo(before.left, 1));
    expect(before.top - suggestionRect.bottom, inInclusiveRange(0, 12));
    await tester.tap(suggestion);
    await tester.pump();
    expect(fixture.draft.text, '整理工作计划');
    final focus = tester.widget<TextField>(field).focusNode!;
    expect(focus.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(fixture.api.requestedPaths,
        contains('POST /desktop/conversations/desktop-team/messages'));
    expect(tester.getRect(composer).bottom, before.bottom);
    expect(focus.hasFocus, isTrue);
  });

  testWidgets('小窗收拢工具，可隐藏推荐并设置回车换行，组合输入不误发', (tester) async {
    final fixture = await mountChat(tester, const Size(380, 310));
    await fixture.prefs.setShowSuggestions(false);
    await fixture.prefs.setSendWithEnter(false);
    await tester.pumpAndSettle();
    expect(find.byType(ActionChip), findsNothing);
    expect(find.byTooltip('任务工具'), findsOneWidget);
    expect(tester.getRect(composer).bottom, closeTo(302, 1));
    await tester.enterText(field, '第一行');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(fixture.draft.text, '第一行\n');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(fixture.draft.text, '第一行\n\n');

    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: 'pin',
      selection: TextSelection.collapsed(offset: 3),
      composing: TextRange(start: 0, end: 3),
    ));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(
        fixture.api.requestedPaths.where((p) => p.startsWith('POST')), isEmpty);
    await tester.enterText(field, '拼音');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();
    expect(fixture.api.requestedPaths,
        contains('POST /desktop/conversations/desktop-team/messages'));
    expect(tester.takeException(), isNull);
  });
}
