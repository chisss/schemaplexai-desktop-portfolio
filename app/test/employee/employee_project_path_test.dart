import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/employee/employee_project_path.dart';
import 'package:schemaplexai_desktop/features/enterprise/server_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ProjectServer extends ServerApi {
  _ProjectServer(String address, {String user = 'u1', String tenant = 't1'})
      : _identity = AuthSession(
          accessToken: 'token',
          userId: user,
          tenantId: tenant,
          displayName: user,
        ),
        super(Uri.parse(address));

  final AuthSession _identity;

  @override
  AuthSession get session => _identity;
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  const interval = Duration(milliseconds: 10);
  for (var attempt = 0; attempt < 100; attempt++) {
    await tester.pump(interval);
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(() => Future<void>.delayed(interval));
  }
  expect(finder, findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('项目目录按 Server、租户、账号和项目隔离，并支持清除', () async {
    SharedPreferences.setMockInitialValues({});
    EmployeeProjectPaths paths(
      String address, {
      String user = 'u1',
      String tenant = 't1',
    }) {
      final server = _ProjectServer(address, user: user, tenant: tenant);
      addTearDown(server.close);
      return EmployeeProjectPaths(server);
    }

    final first = paths('https://example.test/');
    await first.write('p1', '/projects/alpha');
    expect(
      await paths('https://example.test/api').read('p1'),
      '/projects/alpha',
    );
    expect(await first.read('p2'), isNull);
    expect(await paths('https://example.test').read('p2'), isNull);
    expect(await paths('https://second.test').read('p1'), isNull);
    expect(
        await paths('https://example.test', tenant: 't2').read('p1'), isNull);
    expect(await paths('https://example.test', user: 'u2').read('p1'), isNull);

    await first.write('p1', null);
    expect(await first.read('p1'), isNull);
  });

  test('目录校验拒绝文件、相对路径和已删除目录', () async {
    final directory = await Directory.systemTemp.createTemp('project-path-');
    final path = directory.path;
    final child = await File('$path${Platform.pathSeparator}child').create();
    expect(
      await resolveEmployeeProjectDirectory(path),
      await directory.resolveSymbolicLinks(),
    );
    await expectLater(
      resolveEmployeeProjectDirectory(child.path),
      throwsA(isA<FileSystemException>()),
    );
    await expectLater(
      resolveEmployeeProjectDirectory('.'),
      throwsA(isA<FileSystemException>()),
    );

    await directory.delete(recursive: true);
    await expectLater(
      resolveEmployeeProjectDirectory(path),
      throwsA(isA<FileSystemException>()),
    );
  });

  testWidgets('导入要求选择目录，选择后推荐名称并单独返回本机路径', (tester) async {
    final directory = Directory.systemTemp.createTempSync('project-import-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final canonicalPath = directory.resolveSymbolicLinksSync();
    final folder = directory.uri.pathSegments.where((part) => part.isNotEmpty);
    EmployeeProjectFormResult? result;
    var picks = 0;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                result = await showEmployeeProjectForm(
                  context,
                  importing: true,
                  pickDirectory: ({initialDirectory, confirmButtonText}) async {
                    picks++;
                    return picks == 1 ? null : directory.path;
                  },
                );
              },
              child: const Text('打开项目表单'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('打开项目表单'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('导入项目'));
    await tester.pumpAndSettle();
    expect(find.text('请选择要导入的本机目录。'), findsOneWidget);
    expect(result, isNull);

    await tester.tap(find.text('选择目录…'));
    await tester.pumpAndSettle();
    expect(find.text('尚未选择目录'), findsOneWidget);

    await tester.tap(find.text('选择目录…'));
    await _waitFor(tester, find.text(canonicalPath));
    expect(find.widgetWithText(TextFormField, folder.last), findsOneWidget);
    await tester.tap(find.text('导入项目'));
    await _waitFor(tester, find.text('打开项目表单').hitTestable());
    await tester.pumpAndSettle();

    expect(result?.directory, canonicalPath);
    expect(result?.metadata, {'name': folder.last, 'description': ''});
  });

  testWidgets('编辑项目时可清除现有目录并保留项目元数据', (tester) async {
    EmployeeProjectFormResult? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await showEmployeeProjectForm(
                context,
                project: {'id': 'p1', 'name': '原项目', 'description': '原说明'},
                directory: '/projects/alpha',
              );
            },
            child: const Text('打开项目表单'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('打开项目表单'));
    await tester.pumpAndSettle();
    expect(find.text('/projects/alpha'), findsOneWidget);

    await tester.tap(find.text('清除目录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(result?.directory, isNull);
    expect(result?.metadata, {'name': '原项目', 'description': '原说明'});
  });
}
