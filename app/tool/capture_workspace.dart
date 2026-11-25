import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/enterprise/enterprise_controller.dart';
import '../test/enterprise/workspace_test.dart' as fixture;

// 仅在测试工具中使用固定数据，生产入口始终连接真实 Server。
void main() {
  testWidgets('capture employee workspace with test fixtures', (tester) async {
    await tester.runAsync(() async {
      final fonts = {
        'Roboto': '/System/Library/Fonts/STHeiti Light.ttc',
        'MaterialIcons':
            'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
      };
      for (final font in fonts.entries) {
        final bytes = await File(font.value).readAsBytes();
        await (FontLoader(font.key)
              ..addFont(Future.value(ByteData.sublistView(bytes))))
            .load();
      }
    });
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = fixture.WorkspaceApi();
    final controller = EnterpriseController(
        apiFactory: (_) => api, pollInterval: const Duration(days: 1));
    await controller.connect('http://localhost/api', 'employee', 'password');
    final captureKey = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
        key: captureKey,
        child: fixture.ControllerFixture(controller: controller)));
    await tester.pumpAndSettle();
    Future<void> capture(String name) async {
      final boundary = captureKey.currentContext!.findRenderObject()!
          as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1.5);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        final output = File('../docs/screenshots/$name.png');
        await output.parent.create(recursive: true);
        await output.writeAsBytes(data!.buffer.asUint8List());
        image.dispose();
      });
    }

    await capture('workspace-start');
    await fixture.navigate(tester, 'tasks');
    await capture('workspace-tasks');
    await tester.tap(find.byKey(const Key('task-old-1')));
    await tester.pumpAndSettle();
    await capture('workspace-task-detail');
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpAndSettle();
    await capture('workspace-dark');
    await tester.pumpWidget(const SizedBox());
  });
}
