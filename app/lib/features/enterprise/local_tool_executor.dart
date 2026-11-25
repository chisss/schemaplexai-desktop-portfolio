import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'server_api.dart';

bool _isLowSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;

// 按 UTF-16 长度限制输出，截断时避开代理对中间。
String _utf16Prefix(String text, int limit) {
  if (text.length <= limit) return text;
  return text.substring(
      0, _isLowSurrogate(text.codeUnitAt(limit)) ? limit - 1 : limit);
}

class _PreparedCall {
  _PreparedCall(this.fingerprint, this.target, this.original, this.replacement,
      this.existed, this.automatic);
  final String fingerprint;
  final String? target;
  final String? original;
  final String? replacement;
  final bool existed;
  final bool automatic;
}

class _ShellOutput {
  static const _limit = 8000;
  static const _headLimit = 1400;
  static const _marker = '\n[中间输出已截断]\n';
  static final _tailLimit = _limit - _headLimit - _marker.length;

  String _head = '';
  String _tail = '';
  bool truncated = false;

  void add(String chunk) {
    if (!truncated) {
      if (chunk.length <= _limit - _head.length) {
        _head += chunk;
        return;
      }
      truncated = true;
      final saved = _head;
      _head = saved.length >= _headLimit
          ? _utf16Prefix(saved, _headLimit)
          : saved + _utf16Prefix(chunk, _headLimit - saved.length);
      _tail = _suffix(saved);
    }
    _tail = _suffix(chunk.length >= _tailLimit ? chunk : _tail + chunk);
  }

  static String _suffix(String text) {
    if (text.length <= _tailLimit) return text;
    final start = text.length - _tailLimit;
    return text
        .substring(_isLowSurrogate(text.codeUnitAt(start)) ? start + 1 : start);
  }

  String get text => truncated ? '$_head$_marker$_tail' : _head;
}

/// 设备能力适配器，不运行模型、Agent 循环或企业策略。
class LocalToolExecutor {
  LocalToolExecutor(this.workspace,
      {this.workspaceId = 'local',
      this.commandTimeout = const Duration(seconds: 60)});
  final Directory workspace;
  final String workspaceId;
  final Duration commandTimeout;
  static const _maxBytes = 1024 * 1024;
  static const _maxOutput = 24000;
  static final _sourceLine = RegExp(r'[^\r\n]*(?:\r\n?|\n)|[^\r\n]+$');
  final Map<String, _PreparedCall> _prepared = {};
  final Map<String, LocalToolResult> _results = {};
  final Set<String> _running = {};
  final Set<Process> _processes = {};
  Future<Directory>? _shellHome;
  bool _cancelled = false;
  static const _sandbox = '/usr/bin/sandbox-exec';

  bool get supportsAutomaticShell =>
      Platform.isMacOS && File(_sandbox).existsSync();

  Future<String> saveArtifact(String relativePath, String content) async {
    if (_cancelled) throw const FileSystemException('本机执行已停止');
    if (utf8.encode(content).length > _maxBytes) {
      throw const FileSystemException('产物超过 1 MiB');
    }
    final path = await _path(relativePath);
    if (_cancelled) throw const FileSystemException('本机执行已停止');
    final file = File(path);
    await file.create(exclusive: true);
    if (_cancelled) throw const FileSystemException('本机执行已停止');
    await file.writeAsString(content, flush: true);
    return path;
  }

  Future<String> saveArtifactBytes(String relativePath, List<int> bytes) async {
    if (_cancelled) throw const FileSystemException('本机执行已停止');
    if (bytes.length > 32 * 1024 * 1024) {
      throw const FileSystemException('产物超过 32 MiB');
    }
    final path = await _path(relativePath);
    if (_cancelled) throw const FileSystemException('本机执行已停止');
    final file = File(path);
    await file.create(exclusive: true);
    if (_cancelled) throw const FileSystemException('本机执行已停止');
    await file.writeAsBytes(bytes, flush: true);
    return path;
  }

  void _validate(LocalToolCall call) {
    if (_cancelled) throw const FileSystemException('本机执行已停止');
    if (call.workspaceId != workspaceId) {
      throw const FileSystemException('工作区不匹配');
    }
    if (!call.expiresAt.isAfter(DateTime.now())) {
      throw const FileSystemException('工具请求已过期');
    }
    if (call.callId.isEmpty || call.arguments.length > 20) {
      throw const FormatException('工具请求无效');
    }
  }

  void _validateRelativePath(String value) {
    if (value.contains('\u0000') ||
        value.contains('\\') ||
        value.startsWith('/') ||
        RegExp(r'^[A-Za-z]:').hasMatch(value) ||
        value.split('/').contains('..')) {
      throw const FileSystemException('工具路径必须是授权目录内的相对路径');
    }
  }

  Future<String> _path(String value, {bool allowRoot = false}) async {
    _validateRelativePath(value);
    final root = await workspace.resolveSymbolicLinks();
    var current = root;
    for (final segment
        in value.split('/').where((v) => v.isNotEmpty && v != '.')) {
      current = '$current${Platform.pathSeparator}$segment';
      final type = await FileSystemEntity.type(current, followLinks: false);
      if (type == FileSystemEntityType.link) {
        throw const FileSystemException('拒绝访问符号链接');
      }
    }
    if (!allowRoot && current == root) {
      throw const FileSystemException('请选择工作区内的文件');
    }
    return current;
  }

  Future<String> _callPath(LocalToolCall call) async {
    final workdir = _argument(call, 'workingDirectory', fallback: '.');
    _validateRelativePath(workdir);
    if (call.toolCode == 'sys.bash') return _path(workdir, allowRoot: true);
    final path = _argument(call, 'path', fallback: '.');
    _validateRelativePath(path);
    return _path('$workdir/$path',
        allowRoot:
            !['sys.read', 'sys.write', 'sys.edit'].contains(call.toolCode));
  }

  String _argument(LocalToolCall call, String key, {String? fallback}) {
    final value = call.arguments[key] ??
        (key == 'workingDirectory' ? call.arguments['workdir'] : null) ??
        fallback;
    if (value is! String) throw FormatException('缺少字符串参数 $key');
    if (utf8.encode(value).length > _maxBytes) {
      throw const FormatException('工具参数过大');
    }
    return value;
  }

  String _fingerprint(LocalToolCall call) => jsonEncode({
        'device': call.deviceId,
        'execution': call.executionId,
        'parentExecution': call.parentExecutionId,
        'agent': call.agentId,
        'workspace': call.workspaceId,
        'tool': call.toolCode,
        'args': call.arguments,
      });

  Future<String> _read(String path) async {
    final file = File(path);
    if (await file.length() > _maxBytes) {
      throw const FileSystemException('文件超过 1 MiB，请缩小读取范围');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in file.openRead()) {
      if (bytes.length + chunk.length > _maxBytes) {
        throw const FileSystemException('文件超过 1 MiB，请缩小读取范围');
      }
      bytes.add(chunk);
    }
    return utf8.decode(bytes.takeBytes());
  }

  ({int start, int? end})? _readRange(LocalToolCall call) {
    if (!call.arguments.containsKey('startLine') &&
        !call.arguments.containsKey('endLine')) {
      return null;
    }
    final start = _lineArgument(call, 'startLine') ?? 1;
    final end = _lineArgument(call, 'endLine');
    if (end != null && end < start) {
      throw const FormatException('endLine 必须大于或等于 startLine');
    }
    return (start: start, end: end);
  }

  int? _lineArgument(LocalToolCall call, String key) {
    if (!call.arguments.containsKey(key)) return null;
    final value = call.arguments[key];
    if (value is! int || value < 1) {
      throw FormatException('$key 必须为大于零的整数');
    }
    return value;
  }

  String _formatReadRange(String text, ({int start, int? end}) range) {
    final start = range.start;
    final end = range.end;
    final requested = end == null
        ? '[文件片段] 请求从第 $start 行到文件末尾'
        : '[文件片段] 请求第 $start 至 $end 行';
    if (text.isEmpty) return '$requested，文件为空。';
    final body = StringBuffer();
    var totalLines = 0;
    for (final line in _sourceLine.allMatches(text)) {
      totalLines++;
      if (totalLines >= start &&
          (end == null || totalLines <= end) &&
          body.length < _maxOutput) {
        // 保留每行的原始换行符，便于构造精确文本编辑参数。
        body.write('$totalLines: ${text.substring(line.start, line.end)}');
      }
    }
    if (start > totalLines) {
      return '$requested，起始行超出文件范围（共 $totalLines 行）。';
    }
    final selectedEnd = end?.clamp(start, totalLines) ?? totalLines;
    return _truncate(
        '$requested，选定第 $start 至 $selectedEnd 行（共 $totalLines 行）。\n$body');
  }

  Future<String> preview(LocalToolCall call) async {
    _validate(call);
    if (_results.containsKey(call.callId)) return '此请求已有执行结果，将只回传结果。';
    final prepared = await _prepare(call, automatic: false);
    final args = const JsonEncoder.withIndent('  ').convert(call.arguments);
    final detail = switch (call.toolCode) {
      'sys.write' ||
      'sys.edit' =>
        '\n--- 当前文件\n+++ 建议内容\n${_diff(prepared.original!, prepared.replacement!)}',
      'sys.read' || 'sys.stat' => '\n批准后将把读取结果传给企业 Server。',
      'sys.bash' => Platform.isMacOS
          ? '\n命令在 macOS 系统沙箱中运行，可读写授权目录和独立临时目录，可读取系统及已配置的工具链并联网。请检查完整命令后批准。'
          : '\n命令使用你的系统权限运行，可访问工作目录之外的资源。请检查完整命令后批准。',
      _ => '',
    };
    return '${call.toolCode}\n工作目录：${workspace.path}\n参数：$args$detail';
  }

  Future<void> prepareAutomatic(LocalToolCall call) async {
    if (_results.containsKey(call.callId)) return;
    await _prepare(call, automatic: true);
  }

  Future<_PreparedCall> _prepare(LocalToolCall call,
      {required bool automatic}) async {
    _validate(call);
    final target = await _callPath(call);
    String? original;
    String? replacement;
    var existed = false;
    switch (call.toolCode) {
      case 'sys.write':
      case 'sys.edit':
        existed = await File(target).exists();
        original = existed ? await _read(target) : '';
        replacement = call.toolCode == 'sys.edit'
            ? _editReplacement(call, original, existed)
            : _argument(call, 'content');
      case 'sys.read':
        _readRange(call);
      case 'sys.stat':
      case 'sys.ls':
      case 'sys.mkdir':
        break;
      case 'sys.glob':
      case 'sys.grep':
        _argument(call, 'pattern');
      case 'sys.bash':
        if (Platform.isMacOS && !supportsAutomaticShell) {
          throw UnsupportedError('当前 macOS 的命令隔离不可用，无法执行本机命令');
        }
        if (automatic && !supportsAutomaticShell) {
          throw UnsupportedError('当前设备需要逐次批准命令');
        }
        final command = _argument(call, 'command');
        if (command.trim().isEmpty || command.contains('\u0000')) {
          throw const FormatException('命令不能为空');
        }
        if (!await Directory(target).exists()) {
          throw const FileSystemException('命令工作目录不存在');
        }
      default:
        throw UnsupportedError('本机暂不支持工具 ${call.toolCode}');
    }
    _validate(call);
    return _prepared[call.callId] = _PreparedCall(
        _fingerprint(call), target, original, replacement, existed, automatic);
  }

  String _editReplacement(LocalToolCall call, String original, bool existed) {
    final hasTextReplacement = call.arguments.containsKey('oldText') ||
        call.arguments.containsKey('newText');
    if (!hasTextReplacement) return _argument(call, 'content');
    if (call.arguments.containsKey('content')) {
      throw const FormatException('请选择完整内容或精确文本替换其中一种');
    }
    final oldText = _argument(call, 'oldText');
    final newText = _argument(call, 'newText');
    if (oldText.isEmpty) throw const FormatException('oldText 不能为空');
    if (!existed) throw const FileSystemException('要编辑的文件不存在');
    final match = original.indexOf(oldText);
    if (match < 0) throw const FormatException('文件中没有匹配的 oldText');
    if (original.indexOf(oldText, match + 1) >= 0) {
      throw const FormatException('文件中有多处匹配的 oldText');
    }
    final replacement =
        original.replaceRange(match, match + oldText.length, newText);
    if (utf8.encode(replacement).length > _maxBytes) {
      throw const FormatException('编辑后的文件超过 1 MiB');
    }
    return replacement;
  }

  String _diff(String before, String after) {
    final oldLines = before.split('\n');
    final newLines = after.split('\n');
    var prefix = 0;
    while (prefix < oldLines.length &&
        prefix < newLines.length &&
        oldLines[prefix] == newLines[prefix]) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < oldLines.length - prefix &&
        suffix < newLines.length - prefix &&
        oldLines[oldLines.length - 1 - suffix] ==
            newLines[newLines.length - 1 - suffix]) {
      suffix++;
    }
    return [
      '@@ 第 ${prefix + 1} 行；删除 ${oldLines.length - prefix - suffix} 行；增加 ${newLines.length - prefix - suffix} 行 @@',
      ...oldLines.sublist(prefix, oldLines.length - suffix).map((v) => '- $v'),
      ...newLines.sublist(prefix, newLines.length - suffix).map((v) => '+ $v'),
    ].join('\n');
  }

  Future<LocalToolResult> execute(LocalToolCall call,
      {required bool approved, bool automatic = false}) async {
    final previous = _results[call.callId];
    if (previous != null) return previous;
    if (!_running.add(call.callId)) {
      return LocalToolResult(
          callId: call.callId,
          success: false,
          output: '',
          error: '此请求正在执行，禁止重复执行');
    }
    LocalToolResult result;
    try {
      _validate(call);
      if (!approved) throw const FileSystemException('用户拒绝本机操作');
      final prepared = _prepared.remove(call.callId);
      if (prepared == null ||
          prepared.automatic != automatic ||
          prepared.fingerprint != _fingerprint(call)) {
        throw const FileSystemException('必须先预览同一请求，再批准执行');
      }
      final checked = await _callPath(call);
      if (checked != prepared.target) {
        throw const FileSystemException('授权路径已变化');
      }
      final output = await _perform(call, prepared, checked);
      final exitCode = call.toolCode == 'sys.bash'
          ? (jsonDecode(output) as Map)['exitCode'] as int
          : 0;
      result = LocalToolResult(
          callId: call.callId,
          success: exitCode == 0,
          output: output,
          error: exitCode == 0 ? null : '命令退出码：$exitCode');
    } catch (error) {
      result = LocalToolResult(
          callId: call.callId,
          success: false,
          output: '',
          error: error.toString());
    } finally {
      _running.remove(call.callId);
    }
    // 有界去重；不自动重放工具，设备重连使用新设备标识。
    if (_results.length >= 2000) _results.remove(_results.keys.first);
    _results[call.callId] = result;
    return result;
  }

  Future<String> _perform(
      LocalToolCall call, _PreparedCall prepared, String target) async {
    switch (call.toolCode) {
      case 'sys.read':
        final text = await _read(target);
        final range = _readRange(call);
        return range == null ? _truncate(text) : _formatReadRange(text, range);
      case 'sys.write':
      case 'sys.edit':
        final file = File(target);
        if (await file.exists() != prepared.existed ||
            (prepared.existed && await _read(target) != prepared.original)) {
          throw const FileSystemException('文件在预览后已改变，请重新发起操作');
        }
        final parent = file.parent;
        if (!await parent.exists()) {
          throw const FileSystemException('父目录不存在，请先创建目录');
        }
        _validate(call);
        await file.writeAsString(prepared.replacement!, flush: true);
        return '已保存 ${call.arguments['path']}';
      case 'sys.mkdir':
        await Directory(target).create(recursive: true);
        return '目录已创建';
      case 'sys.stat':
        final stat = await FileStat.stat(target);
        if (stat.type == FileSystemEntityType.notFound) {
          throw const FileSystemException('文件不存在');
        }
        return jsonEncode({
          'type': stat.type.toString(),
          'size': stat.size,
          'modified': stat.modified.toIso8601String()
        });
      case 'sys.ls':
        final paths = <String>[];
        await for (final entry in Directory(target).list(followLinks: false)) {
          paths.add(entry.uri.pathSegments.where((v) => v.isNotEmpty).last);
          if (paths.length == 500) break;
        }
        paths.sort();
        return paths.join('\n');
      case 'sys.glob':
      case 'sys.grep':
        return _search(call, target);
      case 'sys.bash':
        return _command(call, target);
      default:
        throw UnsupportedError('不支持的工具');
    }
  }

  Future<String> _search(LocalToolCall call, String target) async {
    final pattern = _argument(call, 'pattern');
    if (pattern.length > 256) throw const FormatException('搜索模式过长');
    final glob = RegExp(
        '^${RegExp.escape(pattern).replaceAll(r'\*', '.*').replaceAll(r'\?', '.')}\$');
    final hits = <String>[];
    var scanned = 0;
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    // 默认一层，避免全盘扫描和把隐藏凭据递归上传。
    await for (final entry in Directory(target).list(followLinks: false)) {
      if (_cancelled || ++scanned > 500 || DateTime.now().isAfter(deadline)) {
        break;
      }
      final name = entry.uri.pathSegments.where((v) => v.isNotEmpty).last;
      if (name.startsWith('.') || entry is! File) continue;
      if (call.toolCode == 'sys.glob') {
        if (glob.hasMatch(name)) hits.add(name);
      } else {
        try {
          final lines = (await _read(entry.path)).split('\n');
          for (var i = 0; i < lines.length && hits.length < 100; i++) {
            if (lines[i].contains(pattern)) {
              hits.add('$name:${i + 1}: ${lines[i]}');
            }
          }
        } on FileSystemException {
          continue;
        } on FormatException {
          continue;
        }
      }
      if (hits.length >= 100) break;
    }
    return _truncate(hits.join('\n'));
  }

  Future<String> _command(LocalToolCall call, String target) async {
    final command = _argument(call, 'command');
    final process = Platform.isMacOS
        ? await _startSandbox(call, target, command)
        : await Process.start(
            Platform.isWindows ? 'powershell.exe' : '/bin/sh',
            Platform.isWindows
                ? ['-NoProfile', '-NonInteractive', '-Command', command]
                : ['-c', command],
            workingDirectory: target,
            runInShell: false);
    final remaining = call.expiresAt.difference(DateTime.now());
    final timeout = remaining < commandTimeout ? remaining : commandTimeout;
    _processes.add(process);
    if (_cancelled) {
      process.kill(ProcessSignal.sigkill);
      _processes.remove(process);
      throw const FileSystemException('本机执行已停止');
    }
    final out = _ShellOutput();
    final err = _ShellOutput();
    final stdout = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(out.add);
    final stderr = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(err.add);
    final stdoutDone = stdout.asFuture<void>();
    final stderrDone = stderr.asFuture<void>();
    try {
      final exit = await process.exitCode.timeout(timeout, onTimeout: () {
        process.kill(ProcessSignal.sigkill);
        throw TimeoutException('本机命令已超时');
      });
      await Future.wait([stdoutDone, stderrDone])
          .timeout(const Duration(seconds: 2));
      return jsonEncode({
        'exitCode': exit,
        'stdout': out.text,
        'stderr': err.text,
        'stdoutTruncated': out.truncated,
        'stderrTruncated': err.truncated,
      });
    } finally {
      await stdout.cancel();
      await stderr.cancel();
      _processes.remove(process);
    }
  }

  Future<Process> _startSandbox(
      LocalToolCall call, String target, String command) async {
    final root = await workspace.resolveSymbolicLinks();
    final home = await (_shellHome ??=
        Directory.systemTemp.createTemp('schemaplex-tool-'));
    final homePath = await home.resolveSymbolicLinks();
    final environment = <String, String>{
      'HOME': homePath,
      'TMPDIR': homePath,
      'LANG': 'en_US.UTF-8',
      'GIT_CONFIG_NOSYSTEM': '1',
      'GIT_CONFIG_GLOBAL': '/dev/null',
      'GIT_CEILING_DIRECTORIES': Directory(root).parent.path,
    };
    const toolchain = {
      'JAVA_HOME': 'SCHEMAPLEX_LOCAL_JAVA_HOME',
      'MAVEN_HOME': 'SCHEMAPLEX_LOCAL_MAVEN_HOME',
    };
    final executablePaths = <String>[];
    final readOnly = <String>[
      '/bin',
      '/sbin',
      '/usr/bin',
      '/usr/lib',
      '/usr/libexec',
      '/usr/share',
      '/System/Library',
      '/System/Volumes/Preboot/Cryptexes/OS',
      '/Library/Developer/CommandLineTools/usr',
      '/private/etc/ssl',
    ];
    for (final entry in toolchain.entries) {
      final configured = Platform.environment[entry.value];
      if (configured == null || !configured.startsWith('/')) continue;
      final path = await Directory(configured).resolveSymbolicLinks();
      final executable = entry.key == 'JAVA_HOME' ? 'java' : 'mvn';
      if (!await File('$path/bin/$executable').exists()) {
        throw FileSystemException('本机工具链目录无效：${entry.value}');
      }
      environment[entry.key] = path;
      executablePaths.add('$path/bin');
      readOnly.add(path);
    }
    if (environment.containsKey('JAVA_HOME')) {
      environment['JDK_JAVA_OPTIONS'] = '-Duser.home=${jsonEncode(homePath)}';
    }
    environment['PATH'] = [
      ...executablePaths,
      '/Library/Developer/CommandLineTools/usr/bin',
      '/usr/bin',
      '/bin',
      '/usr/sbin',
      '/sbin',
    ].join(':');
    final directories = [...readOnly, root, homePath]
        .map((path) => '(subpath ${jsonEncode(path)})')
        .join(' ');
    final writable = [root, homePath]
        .map((path) => '(subpath ${jsonEncode(path)})')
        .join(' ');
    // 子进程继承文件边界，命令不能通过切换目录访问上级仓库。
    final profile = '''
      (version 1)
      (deny default)
      (allow process-fork)
      (allow process-exec $directories)
      (allow sysctl-read)
      (allow file-read* $directories (literal "/") (literal "/dev/null")
        (literal "/dev/random") (literal "/dev/urandom")
        (literal "/private/etc/hosts") (literal "/private/etc/resolv.conf"))
      (allow file-read-metadata)
      (allow file-write* $writable (literal "/dev/null"))
      (allow network-outbound (remote ip))
      (allow network-outbound (remote unix-socket
        (path-literal "/private/var/run/mDNSResponder")))
      (allow mach-lookup
        (global-name "com.apple.mDNSResponder")
        (global-name "com.apple.SystemConfiguration.configd"))
    ''';
    _validate(call);
    if (await _callPath(call) != target) {
      throw const FileSystemException('授权路径已变化');
    }
    _validate(call);
    return Process.start(_sandbox, ['-p', profile, '/bin/sh', '-c', command],
        workingDirectory: target,
        environment: environment,
        includeParentEnvironment: false);
  }

  String _truncate(String text) => text.length <= _maxOutput
      ? text
      : '${_utf16Prefix(text, _maxOutput)}\n[已截断]';

  void cancelAll() {
    _cancelled = true;
    _prepared.clear();
    for (final process in _processes) {
      process.kill(ProcessSignal.sigkill);
    }
    final shellHome = _shellHome;
    if (shellHome != null) unawaited(_deleteShellHome(shellHome));
  }

  Future<void> _deleteShellHome(Future<Directory> shellHome) async {
    try {
      await (await shellHome).delete(recursive: true);
    } on FileSystemException {
      // 清理已删除或不可用的缓存目录时无需打断登录退出。
    }
  }
}
