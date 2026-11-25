import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/employee/employee_git.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('employee-git-test-');
    await _git(root, ['init', '-q', '-b', 'main']);
    await _git(root, ['config', 'user.name', 'Desktop Test']);
    await _git(root, ['config', 'user.email', 'desktop@example.test']);
    await _git(root, ['config', 'commit.gpgSign', 'false']);
  });

  tearDown(() => root.delete(recursive: true));

  test('读取中文路径、暂存区和工作区以及未跟踪文件的差异', () async {
    final tracked = _file(root, '前后变化.txt');
    await tracked.writeAsString('提交内容\n');
    await _file(root, '需要重命名.txt').writeAsString('重命名内容\n');
    await _file(root, 'old.binary').writeAsBytes([0, 1, 2, 3]);
    await _git(root, ['add', '--', '.']);
    await _git(root, ['commit', '-qm', 'initial']);

    await tracked.writeAsString('暂存内容\n');
    await _git(root, ['add', '--', '前后变化.txt']);
    await tracked.writeAsString('工作区内容\n');
    await _git(root, ['mv', '需要重命名.txt', '已重新命名.txt']);
    await _file(root, 'new file.md').writeAsString('新文件\n');
    await _file(root, 'old.binary').writeAsBytes([0, 1, 3, 4]);

    final repo = EmployeeGitRepository(root.path);
    final snapshot = await repo.read();
    expect(snapshot.branch, 'main');
    expect(snapshot.revision, isNotEmpty);
    expect(snapshot.changes, hasLength(4));
    final modified = snapshot.changes.singleWhere(
      (entry) => entry.path == '前后变化.txt',
    );
    expect(modified.areas, [
      EmployeeGitArea.workingTree,
      EmployeeGitArea.staged,
    ]);
    final staged = await repo.diff(snapshot, modified, EmployeeGitArea.staged);
    expect(staged.text, contains('-提交内容\n+暂存内容'));
    final working = await repo.diff(
      snapshot,
      modified,
      EmployeeGitArea.workingTree,
    );
    expect(working.text, contains('-暂存内容\n+工作区内容'));

    final renamed = snapshot.changes.singleWhere(
      (entry) => entry.path == '已重新命名.txt',
    );
    expect(renamed.originalPath, '需要重命名.txt');
    expect(
      (await repo.diff(snapshot, renamed, EmployeeGitArea.staged)).text,
      contains('rename to 已重新命名.txt'),
    );

    final untracked = snapshot.changes.singleWhere((entry) => entry.untracked);
    expect(untracked.path, 'new file.md');
    expect(
      (await repo.diff(snapshot, untracked, EmployeeGitArea.workingTree)).text,
      contains('+新文件'),
    );

    final binary = snapshot.changes.singleWhere(
      (entry) => entry.path == 'old.binary',
    );
    expect(
      (await repo.diff(snapshot, binary, EmployeeGitArea.workingTree)).text,
      contains('Binary files '),
    );
  });

  test('仓库子目录仅列出所选目录下的改动', () async {
    final subdir = await Directory(
      '${root.path}${Platform.pathSeparator}sub',
    ).create();
    await _file(root, 'outside.txt').writeAsString('外部内容\n');
    await _file(subdir, 'inside.txt').writeAsString('内部内容\n');

    final repo = EmployeeGitRepository(subdir.path);
    final snapshot = await repo.read();
    expect(snapshot.revision, isNull);
    expect(snapshot.changes.single.path, 'sub/inside.txt');
    expect(
      (await repo.diff(
        snapshot,
        snapshot.changes.single,
        EmployeeGitArea.workingTree,
      ))
          .text,
      contains('+内部内容'),
    );
  });

  test('未跟踪的符号链接显示链接变更而不读取目标文件', () async {
    final outside = await Directory.systemTemp.createTemp('employee-outside-');
    addTearDown(() => outside.delete(recursive: true));
    final private = await _file(outside, 'private.txt').writeAsString(
      '不应读取的文件内容\n',
    );
    await Link(
      '${root.path}${Platform.pathSeparator}link.txt',
    ).create(private.path);
    final repo = EmployeeGitRepository(root.path);
    final snapshot = await repo.read();
    final patch = await repo.diff(
      snapshot,
      snapshot.changes.single,
      EmployeeGitArea.workingTree,
    );
    expect(patch.text, contains(private.path));
    expect(patch.text, isNot(contains('不应读取的文件内容')));
  }, skip: Platform.isWindows ? 'Windows 创建符号链接需要系统权限' : false);

  test('状态和差异读取不会运行仓库的 clean filter', () async {
    final document = _file(root, 'review.txt');
    await document.writeAsString('旧内容\n');
    await _git(root, ['add', '--', '.']);
    await _git(root, ['commit', '-qm', 'initial']);
    await _file(root, '.gitattributes')
        .writeAsString('review.txt filter=probe\n');
    await _git(root, ['config', 'filter.probe.clean', 'touch filter-ran; cat']);
    await _git(root, ['config', 'filter.probe.required', 'true']);
    await document.writeAsString('新内容\n');

    final repo = EmployeeGitRepository(root.path);
    final status = await repo.read();
    await repo.diff(
      status,
      status.changes.singleWhere((change) => change.path == 'review.txt'),
      EmployeeGitArea.workingTree,
    );
    expect(await _file(root, 'filter-ran').exists(), isFalse);
  });

  test('超大文本差异限制显示字节数', () async {
    await _file(root, 'large.txt').writeAsString('changed line\n' * 30000);
    final repo = EmployeeGitRepository(root.path);
    final status = await repo.read();
    final patch = await repo.diff(
      status,
      status.changes.single,
      EmployeeGitArea.workingTree,
    );
    expect(patch.truncated, isTrue);
    expect(patch.text.length, lessThanOrEqualTo(256 * 1024));
  });
}

File _file(Directory root, String name) =>
    File('${root.path}${Platform.pathSeparator}$name');

Future<void> _git(Directory root, List<String> args) async {
  final result = await Process.run('git', args, workingDirectory: root.path);
  expect(result.exitCode, 0, reason: result.stderr.toString());
}
