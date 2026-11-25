import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

enum EmployeeGitArea {
  workingTree('工作区'),
  staged('暂存区');

  const EmployeeGitArea(this.label);
  final String label;
}

final class EmployeeGitChange {
  const EmployeeGitChange({
    required this.path,
    required this.indexCode,
    required this.worktreeCode,
    this.originalPath,
  });

  final String path;
  final String? originalPath;
  final String indexCode;
  final String worktreeCode;
  bool get untracked => worktreeCode == '?';

  List<EmployeeGitArea> get areas => [
        if (worktreeCode != '.') EmployeeGitArea.workingTree,
        if (indexCode != '.') EmployeeGitArea.staged,
      ];

  String status(EmployeeGitArea area) {
    final code = area == EmployeeGitArea.staged ? indexCode : worktreeCode;
    return switch (code) {
      'A' => '新增',
      'M' => '修改',
      'D' => '删除',
      'R' => '重命名',
      'C' => '复制',
      'T' => '类型变更',
      'U' => '冲突',
      '?' => '未跟踪',
      _ => '变更',
    };
  }
}

final class EmployeeGitSnapshot {
  const EmployeeGitSnapshot({
    required this.root,
    required this.directory,
    required this.branch,
    required this.changes,
    required this.truncated,
    this.revision,
    this.upstream,
    this.ahead = 0,
    this.behind = 0,
  });

  final String root;
  final String directory;
  final String branch;
  final String? revision;
  final String? upstream;
  final int ahead;
  final int behind;
  final List<EmployeeGitChange> changes;
  final bool truncated;
}

final class EmployeeGitPatch {
  const EmployeeGitPatch(this.text, {required this.truncated});

  final String text;
  final bool truncated;
}

final class EmployeeGitFailure implements Exception {
  const EmployeeGitFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

final class EmployeeGitRepository {
  const EmployeeGitRepository(this.directory);

  final String directory;

  Future<EmployeeGitSnapshot> read() async {
    final workspace = await _resolveDirectory(directory);
    final git = await _GitCommand.open(workspace);
    final location = await git.run(['rev-parse', '--show-toplevel']);
    if (location.code != 0 || location.truncated) {
      throw EmployeeGitFailure(
        location.error.contains('not a git repository')
            ? '所选目录没有 Git 仓库。请选择一个 Git 工作区。'
            : '无法打开 Git 工作区。 ${location.error.trim()}',
      );
    }
    final root = await _resolveDirectory(
      location.output.replaceFirst(RegExp(r'\r?\n$'), ''),
    );
    if (!_inside(workspace, root)) {
      throw const EmployeeGitFailure('Git 工作区位于所选目录之外。');
    }
    final filters = await git.disabledFilters();
    final status = await git.run(
      [
        'status',
        '--porcelain=v2',
        '--branch',
        '-z',
        '--untracked-files=all',
        '--ignore-submodules=dirty',
        '--',
        '.',
      ],
      config: filters,
    );
    status.requireSuccess('读取 Git 状态失败');
    return _parseStatus(status, root: root, directory: workspace);
  }

  Future<EmployeeGitPatch> diff(
    EmployeeGitSnapshot snapshot,
    EmployeeGitChange change,
    EmployeeGitArea area,
  ) async {
    if (!snapshot.changes.contains(change) || !change.areas.contains(area)) {
      throw const EmployeeGitFailure('此文件的比较方式已失效。请刷新 Git 状态。');
    }
    final workspace = await _resolveDirectory(directory);
    final root = await _resolveDirectory(snapshot.root);
    if (workspace != snapshot.directory ||
        root != snapshot.root ||
        !_inside(workspace, root)) {
      throw const EmployeeGitFailure('本机目录已变更。请刷新 Git 状态。');
    }
    await _requireScopedPath(change.path, root: root, workspace: workspace);
    final original = change.originalPath;
    if (original != null) {
      await _requireScopedPath(original, root: root, workspace: workspace);
    }
    final git = await _GitCommand.open(root);
    final filters = await git.disabledFilters();
    final result = await git.run(
      [
        'diff',
        if (change.untracked) '--no-index',
        if (area == EmployeeGitArea.staged) '--cached',
        '--no-ext-diff',
        '--no-textconv',
        '--no-color',
        '--patch',
        '--unified=3',
        '--no-relative',
        '--src-prefix=a/',
        '--dst-prefix=b/',
        '--submodule=short',
        if (!change.untracked) '--ignore-submodules=dirty',
        '--',
        if (change.untracked) '/dev/null',
        if (original != null) original,
        if (change.untracked) './${change.path}' else change.path,
      ],
      config: filters,
    );
    if (!result.truncated && !(change.untracked && result.code == 1)) {
      result.requireSuccess('读取文件差异失败');
    }
    return EmployeeGitPatch(result.output, truncated: result.truncated);
  }

  Future<void> _requireScopedPath(
    String path, {
    required String root,
    required String workspace,
  }) async {
    final parts = path.split('/');
    if (parts.any((part) => part.isEmpty || part == '.' || part == '..') ||
        (Platform.isWindows && (path.contains('\\') || path.contains(':')))) {
      throw const EmployeeGitFailure('无法安全打开此文件路径。');
    }
    final separator = Platform.pathSeparator;
    final absolute = _appendPath(root, parts.join(separator));
    if (!_inside(absolute, workspace)) {
      throw const EmployeeGitFailure('文件位于所选目录之外。');
    }

    // 文件本身可以是符号链接，Git 比较的是链接文字。逐层检查父目录以防跨出工作区。
    var parent = root;
    for (final part in parts.take(parts.length - 1)) {
      parent = _appendPath(parent, part);
      final kind = await FileSystemEntity.type(parent, followLinks: false);
      if (kind == FileSystemEntityType.notFound) return;
      if (kind != FileSystemEntityType.directory) {
        throw const EmployeeGitFailure('文件的父目录已变更。请刷新 Git 状态。');
      }
    }
  }
}

Future<String> _resolveDirectory(String path) async {
  try {
    return await Directory(path).resolveSymbolicLinks();
  } on FileSystemException {
    throw const EmployeeGitFailure('无法访问所选目录。请检查路径后重试。');
  }
}

String _appendPath(String directory, String name) {
  final separator = Platform.pathSeparator;
  return directory.endsWith(separator)
      ? '$directory$name'
      : '$directory$separator$name';
}

bool _inside(String path, String root) {
  final separator = Platform.pathSeparator;
  final candidate = Platform.isWindows ? path.toLowerCase() : path;
  final base = Platform.isWindows ? root.toLowerCase() : root;
  return candidate == base ||
      candidate.startsWith(base.endsWith(separator) ? base : '$base$separator');
}

final _ordinary = RegExp(r'^1 (\S{2}) (?:\S+ ){6}([\s\S]+)$');
final _rename = RegExp(r'^2 (\S{2}) (?:\S+ ){7}([\s\S]+)$');
final _unmerged = RegExp(r'^u (\S{2}) (?:\S+ ){8}([\s\S]+)$');
final _tracking = RegExp(r'^# branch\.ab \+(\d+) -(\d+)$');

EmployeeGitSnapshot _parseStatus(
  _GitResult result, {
  required String root,
  required String directory,
}) {
  final entries = result.output.split('\u0000')..removeLast();
  final changes = <EmployeeGitChange>[];
  var branch = '分离的 HEAD';
  String? revision;
  String? upstream;
  var ahead = 0;
  var behind = 0;
  for (var i = 0; i < entries.length; i++) {
    final row = entries[i];
    if (row.startsWith('# branch.')) {
      if (row.startsWith('# branch.head ')) {
        final value = row.substring('# branch.head '.length);
        if (value != '(detached)') branch = value;
      } else if (row.startsWith('# branch.oid ')) {
        final value = row.substring('# branch.oid '.length);
        if (value != '(initial)') revision = value;
      } else if (row.startsWith('# branch.upstream ')) {
        upstream = row.substring('# branch.upstream '.length);
      } else {
        final tracking = _tracking.firstMatch(row);
        ahead = int.tryParse(tracking?.group(1) ?? '') ?? 0;
        behind = int.tryParse(tracking?.group(2) ?? '') ?? 0;
      }
      continue;
    }
    if (row.startsWith('? ')) {
      changes.add(EmployeeGitChange(
        path: row.substring(2),
        indexCode: '.',
        worktreeCode: '?',
      ));
      continue;
    }
    final rename = _rename.firstMatch(row);
    final entry =
        rename ?? _ordinary.firstMatch(row) ?? _unmerged.firstMatch(row);
    if (entry == null || (rename != null && i + 1 == entries.length)) continue;
    final codes = entry.group(1)!;
    changes.add(EmployeeGitChange(
      path: entry.group(2)!,
      indexCode: codes[0],
      worktreeCode: codes[1],
      originalPath: rename == null ? null : entries[++i],
    ));
  }
  return EmployeeGitSnapshot(
    root: root,
    directory: directory,
    branch: branch,
    revision: revision,
    upstream: upstream,
    ahead: ahead,
    behind: behind,
    changes: List.unmodifiable(changes),
    truncated: result.truncated,
  );
}

final class _GitCommand {
  const _GitCommand(this.executable, this.directory);

  final String executable;
  final String directory;

  static Future<_GitCommand> open(String directory) async {
    final executable = Platform.isWindows ? 'git.exe' : 'git';
    final environment = Platform.environment;
    final path = environment['PATH'] ?? '';
    final folders = [
      if (Platform.isMacOS) '/usr/bin',
      ...path.split(Platform.isWindows ? ';' : ':'),
      if (Platform.isLinux) ...['/usr/bin', '/usr/local/bin'],
      if (Platform.isWindows) ...[
        for (final variable in [
          'ProgramFiles',
          'ProgramFiles(x86)',
          'LocalAppData'
        ])
          if (environment[variable] case final folder?)
            _appendPath(folder,
                variable == 'LocalAppData' ? r'Programs\Git\cmd' : r'Git\cmd'),
      ],
    ];
    for (final entry in folders.toSet()) {
      final candidate = entry.replaceAll('"', '');
      final absolute = Platform.isWindows
          ? RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(candidate)
          : candidate.startsWith('/');
      if (!absolute) continue;
      final file = File('$candidate${Platform.pathSeparator}$executable');
      try {
        final resolved = await file.resolveSymbolicLinks();
        if (!_inside(resolved, directory) && await File(resolved).exists()) {
          return _GitCommand(resolved, directory);
        }
      } on FileSystemException {
        continue;
      }
    }
    throw const EmployeeGitFailure('找不到 Git。安装 Git 并重新打开桌面端后重试。');
  }

  Future<List<String>> disabledFilters() async {
    // 工作区比较会执行 Git 的 clean filter，逐个覆盖子进程配置以禁止外部程序。
    final result = await run([
      'config',
      '--null',
      '--name-only',
      '--get-regexp',
      r'^filter\..*\.(clean|process|required)$',
    ]);
    if (result.truncated) {
      throw const EmployeeGitFailure('Git 过滤器配置过大，无法读取文件差异。');
    }
    if (result.code == 1) return [];
    result.requireSuccess('读取 Git 配置失败');
    return result.output
        .split('\u0000')
        .where((key) => key.startsWith('filter.'))
        .map((key) => key.endsWith('.required') ? '$key=false' : '$key=')
        .toSet()
        .toList(growable: false);
  }

  Future<_GitResult> run(List<String> arguments,
      {List<String> config = const []}) async {
    final environment = Map<String, String>.from(Platform.environment)
      ..removeWhere((key, _) => key.toUpperCase().startsWith('GIT_'))
      ..addAll({
        'LC_ALL': 'C',
        'GIT_TERMINAL_PROMPT': '0',
        'GIT_NO_LAZY_FETCH': '1',
      });
    late final Process process;
    try {
      process = await Process.start(
        executable,
        [
          '--no-pager',
          '--no-optional-locks',
          '--literal-pathspecs',
          '-c',
          'core.fsmonitor=false',
          '-c',
          'core.quotepath=false',
          for (final value in config) ...['-c', value],
          ...arguments,
        ],
        workingDirectory: directory,
        includeParentEnvironment: false,
        environment: environment,
      );
    } on ProcessException {
      throw const EmployeeGitFailure('无法运行 Git。请检查本机 Git 安装。');
    }
    unawaited(process.stdin.close());
    var truncated = false;
    final output = _capture(process.stdout, 256 * 1024, () {
      truncated = true;
      process.kill(ProcessSignal.sigkill);
    });
    final errors = _capture(process.stderr, 4096, () {});
    try {
      final [code as int, stdout as String, stderr as String] =
          await Future.wait<Object>([process.exitCode, output, errors])
              .timeout(const Duration(seconds: 8));
      return _GitResult(code, stdout, stderr, truncated);
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
      throw const EmployeeGitFailure('Git 读取超时。请刷新后重试。');
    }
  }

  Future<String> _capture(
    Stream<List<int>> stream,
    int limit,
    void Function() onLimit,
  ) async {
    final buffer = BytesBuilder(copy: false);
    var overflow = false;
    await for (final chunk in stream) {
      final remaining = limit - buffer.length;
      if (remaining > 0) {
        buffer.add(chunk.sublist(0, min(remaining, chunk.length)));
      }
      if (!overflow && chunk.length > remaining) {
        overflow = true;
        onLimit();
      }
    }
    return utf8.decode(buffer.takeBytes(), allowMalformed: true);
  }
}

final class _GitResult {
  const _GitResult(this.code, this.output, this.error, this.truncated);

  final int code;
  final String output;
  final String error;
  final bool truncated;

  void requireSuccess(String message) {
    if (code != 0 && !truncated) {
      final detail = error.trim();
      throw EmployeeGitFailure(
          detail.isEmpty ? '$message。' : '$message。 $detail');
    }
  }
}
