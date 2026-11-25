import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/employee/employee_git_review.dart';

void main() {
  testWidgets('审阅窗口切换 Git 与 Diff，并适配窄窗口', (tester) async {
    final root = await tester.runAsync(() async {
      final root = await Directory.systemTemp.createTemp('git-review-widget-');
      await _git(root, ['init', '-q', '-b', 'main']);
      final file = File('${root.path}${Platform.pathSeparator}review.dart');
      await file.writeAsString('const oldValue = 1;\n');
      await _git(root, ['add', '--', 'review.dart']);
      await file.writeAsString('const newValue = 2;\n');
      return root;
    });
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
      await root!.delete(recursive: true);
    });
    await tester.binding.setSurfaceSize(const Size(1000, 660));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showEmployeeGitReview(
                context,
                directory: root!.path,
              ),
              child: const Text('打开审阅'),
            ),
          ),
        ),
      ),
    );

    await tester.runAsync(() async {
      await tester.tap(find.text('打开审阅'));
      await _pumpUntil(tester, find.text('main'));
      expect(find.text('已暂存 1'), findsOneWidget);
      expect(find.text('未暂存 1'), findsOneWidget);

      await tester.tap(find.text('review.dart'));
      await tester.pump(const Duration(milliseconds: 350));
      await _pumpUntil(tester, find.text('+const newValue = 2;').hitTestable());
      expect(find.text('-const oldValue = 1;'), findsOneWidget);

      await tester.tap(find.text('暂存区'));
      await _pumpUntil(tester, find.text('+const oldValue = 1;'));
      expect(find.text('+const newValue = 2;'), findsNothing);

      await tester.binding.setSurfaceSize(const Size(580, 430));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Diff'), findsOneWidget);

      await tester.tap(find.byTooltip('关闭代码审阅'));
      await tester.pumpAndSettle();
      expect(find.text('代码审阅'), findsNothing);
    });
  });
}

Future<void> _git(Directory root, List<String> args) async {
  final result = await Process.run('git', args, workingDirectory: root.path);
  expect(result.exitCode, 0, reason: result.stderr.toString());
}

Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    if (finder.evaluate().isNotEmpty) return;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(finder, findsWidgets);
}
