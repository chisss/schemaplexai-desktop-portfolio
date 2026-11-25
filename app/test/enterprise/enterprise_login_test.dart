import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/desktop_theme.dart';
import 'package:schemaplexai_desktop/features/enterprise/widgets/enterprise_login.dart';

void main() {
  late TextEditingController server;
  late TextEditingController username;
  late TextEditingController password;

  setUp(() {
    server = TextEditingController(text: 'http://localhost:8080/api');
    username = TextEditingController();
    password = TextEditingController();
  });

  tearDown(() {
    server.dispose();
    username.dispose();
    password.dispose();
  });

  Widget login({
    required VoidCallback onConnect,
    bool connecting = false,
    String? error,
    Brightness brightness = Brightness.light,
  }) {
    return MaterialApp(
      theme: DesktopTheme.create(brightness),
      home: EnterpriseLogin(
        server: server,
        username: username,
        password: password,
        connecting: connecting,
        error: error,
        onConnect: onConnect,
      ),
    );
  }

  testWidgets('桌面宽度展示品牌区，密码切换和回车提交有效', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var connects = 0;
    await tester.pumpWidget(login(onConnect: () => connects++));

    final passwordField = find.byKey(const Key('password'));
    expect(find.text('一个工作台，协同完成任务'), findsOneWidget);
    expect(tester.widget<TextField>(passwordField).obscureText, isTrue);

    await tester.enterText(passwordField, 'password');
    await tester.tap(find.byTooltip('显示密码'));
    await tester.pump();
    expect(tester.widget<TextField>(passwordField).obscureText, isFalse);

    await tester.showKeyboard(passwordField);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(connects, 1);
    expect(tester.widget<TextField>(passwordField).obscureText, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄窗口深色布局保留错误反馈和连接状态', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 580));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var connects = 0;
    await tester.pumpWidget(
      login(
        onConnect: () => connects++,
        error: '连接失败，请检查 Server 地址。',
        brightness: Brightness.dark,
      ),
    );
    expect(find.text('SchemaPlex Desktop'), findsOneWidget);
    expect(find.text('连接失败，请检查 Server 地址。'), findsOneWidget);

    await tester.pumpWidget(
      login(
        connecting: true,
        onConnect: () => connects++,
        brightness: Brightness.dark,
      ),
    );
    final connectButton =
        tester.widget<FilledButton>(find.byKey(const Key('connect')));
    expect(connectButton.onPressed, isNull);
    expect(find.text('正在连接…'), findsOneWidget);
    expect(connects, 0);
    expect(tester.takeException(), isNull);
  });
}
