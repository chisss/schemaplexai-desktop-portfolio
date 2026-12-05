import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/enterprise/local_tool_executor.dart';
import 'package:schemaplexai_desktop/features/enterprise/server_api.dart';

void main() {
  late Directory root;
  late LocalToolExecutor executor;
  var serial = 0;
  LocalToolCall call(String tool, Map<String, dynamic> args,
          {String? id, String workspaceId = 'local', DateTime? expiresAt}) =>
      LocalToolCall(
          callId: id ?? 'call-${serial++}',
          executionId: 'run-1',
          agentId: 'agent-1',
          deviceId: 'device-1',
          workspaceId: workspaceId,
          toolCode: tool,
          arguments: args,
          expiresAt:
              expiresAt ?? DateTime.now().add(const Duration(minutes: 2)));

  setUp(() async {
    root = await Directory.systemTemp.createTemp('schemaplex-device-');
    executor = LocalToolExecutor(root);
  });
  tearDown(() async {
    executor.cancelAll();
    await root.delete(recursive: true);
  });

  test('read requires explicit preview and user approval', () async {
    await File('${root.path}/read.txt').writeAsString('企业项目');
    final denied = call('sys.read', {'path': 'read.txt'});
    expect((await executor.execute(denied, approved: true)).success, isFalse);
    final allowed = call('sys.read', {'path': 'read.txt'});
    expect(await executor.preview(allowed), contains('传给企业 Server'));
    final result = await executor.execute(allowed, approved: true);
    expect(result.success, isTrue);
    expect(result.output, '企业项目');
  });

  test('ranged reads preserve line numbers and report the actual bounds',
      () async {
    const source = '首行\r\n\r\n\t第三行 \n末行';
    await File('${root.path}/read.txt').writeAsString(source);
    final request =
        call('sys.read', {'path': 'read.txt', 'startLine': 2, 'endLine': 3});
    await executor.prepareAutomatic(request);
    final result =
        await executor.execute(request, approved: true, automatic: true);
    expect(result.success, isTrue);
    expect(result.output,
        '[文件片段] 请求第 2 至 3 行，选定第 2 至 3 行（共 4 行）。\n2: \r\n3: \t第三行 \n');

    final endOnly = call('sys.read', {'path': 'read.txt', 'endLine': 8});
    await executor.preview(endOnly);
    expect((await executor.execute(endOnly, approved: true)).output,
        endsWith('选定第 1 至 4 行（共 4 行）。\n1: 首行\r\n2: \r\n3: \t第三行 \n4: 末行'));

    final startOnly = call('sys.read', {'path': 'read.txt', 'startLine': 5});
    await executor.preview(startOnly);
    expect((await executor.execute(startOnly, approved: true)).output,
        '[文件片段] 请求从第 5 行到文件末尾，起始行超出文件范围（共 4 行）。');

    await File('${root.path}/empty.txt').create();
    final empty = call('sys.read', {'path': 'empty.txt', 'startLine': 1});
    await executor.preview(empty);
    expect((await executor.execute(empty, approved: true)).output,
        '[文件片段] 请求从第 1 行到文件末尾，文件为空。');

    final full = call('sys.read', {'path': 'read.txt'});
    await executor.preview(full);
    expect((await executor.execute(full, approved: true)).output, source);
  });

  test('ranged reads validate the bounds in manual and automatic approval',
      () async {
    for (final arguments in [
      {'startLine': 0},
      {'endLine': -1},
      {'startLine': 1.5},
      {'startLine': '2'},
      {'startLine': true},
      {'endLine': null},
      {'startLine': 4, 'endLine': 3},
    ]) {
      final request = call('sys.read', {'path': 'read.txt', ...arguments});
      await expectLater(
          executor.preview(request), throwsA(isA<FormatException>()));
      await expectLater(
          executor.prepareAutomatic(request), throwsA(isA<FormatException>()));
      expect(
          (await executor.execute(request, approved: true)).success, isFalse);
    }
  });

  test('ranged reads retain the output and file size limits', () async {
    final file = File('${root.path}/large.txt');
    await file.writeAsString('🙂' * 15000);
    final range = {'path': 'large.txt', 'startLine': 1, 'endLine': 1};
    final request = call('sys.read', range);
    await executor.preview(request);
    final result = await executor.execute(request, approved: true);
    expect(result.success, isTrue);
    expect(result.output, startsWith('[文件片段]'));
    expect(result.output, endsWith('[已截断]'));
    expect(utf8.decode(utf8.encode(result.output)), result.output);

    await file.writeAsString('a' * (1024 * 1024 + 1));
    final oversized = call('sys.read', range);
    await executor.preview(oversized);
    final denied = await executor.execute(oversized, approved: true);
    expect(denied.success, isFalse);
    expect(denied.error, contains('超过 1 MiB'));
  });

  test('stat returns metadata for the authorized workspace directory',
      () async {
    final request = call('sys.stat', {'path': '.'});
    expect(await executor.preview(request), contains(root.path));
    final result = await executor.execute(request, approved: true);
    expect(result.success, isTrue);
    expect(jsonDecode(result.output)['type'], 'directory');
    await expectLater(executor.preview(call('sys.stat', {'path': '..'})),
        throwsA(isA<FileSystemException>()));
    await expectLater(executor.preview(call('sys.read', {'path': '.'})),
        throwsA(isA<FileSystemException>()));
  });

  test('file patch shows diff and preserves concurrent human changes',
      () async {
    final file = File('${root.path}/code.dart');
    await file.writeAsString('before\n');
    final request =
        call('sys.edit', {'path': 'code.dart', 'content': 'after\n'});
    expect(await executor.preview(request), contains('- before\n+ after'));
    await file.writeAsString('human change\n');
    final result = await executor.execute(request, approved: true);
    expect(result.success, isFalse);
    expect(result.error, contains('预览后已改变'));
    expect(await file.readAsString(), 'human change\n');
  });

  test('exact text edit previews and applies a single literal match', () async {
    final service = await Directory('${root.path}/service').create();
    final file = File('${service.path}/code.txt');
    await file.writeAsString('保留首行\nvalue(a.b)\n保留末行\n');
    final request = call('sys.edit', {
      'path': 'code.txt',
      'workingDirectory': 'service',
      'oldText': 'value(a.b)',
      'newText': 'value(c.d)',
    });

    expect(await executor.preview(request),
        contains('- value(a.b)\n+ value(c.d)'));
    expect(await file.readAsString(), '保留首行\nvalue(a.b)\n保留末行\n');
    expect((await executor.execute(request, approved: true)).success, isTrue);
    expect(await file.readAsString(), '保留首行\nvalue(c.d)\n保留末行\n');
  });

  test('exact text edit rejects invalid replacement forms and matches',
      () async {
    final file = File('${root.path}/code.txt');
    await file.writeAsString('banana');
    for (final arguments in [
      {'oldText': '', 'newText': 'new'},
      {'oldText': 'absent', 'newText': 'new'},
      {'oldText': 'ana', 'newText': 'new'},
      {'oldText': 'banana'},
      {'newText': 'new'},
      {'oldText': 'banana', 'newText': 'new', 'content': 'other'},
    ]) {
      final request = call('sys.edit', {'path': 'code.txt', ...arguments});
      await expectLater(
          executor.preview(request), throwsA(isA<FormatException>()));
      expect(
          (await executor.execute(request, approved: true)).success, isFalse);
    }
    final missing = call('sys.edit',
        {'path': 'missing.txt', 'oldText': 'old', 'newText': 'new'});
    await expectLater(
        executor.preview(missing), throwsA(isA<FileSystemException>()));
    expect(await file.readAsString(), 'banana');
    expect(await File('${root.path}/missing.txt').exists(), isFalse);
  });

  test('automatic exact text edit honors preview freshness and can delete text',
      () async {
    final file = File('${root.path}/code.txt');
    await file.writeAsString('keep discard');
    final arguments = {
      'path': 'code.txt',
      'oldText': ' discard',
      'newText': '',
    };
    final stale = call('sys.edit', arguments);
    await executor.prepareAutomatic(stale);
    await file.writeAsString('human discard');

    final result =
        await executor.execute(stale, approved: true, automatic: true);
    expect(result.success, isFalse);
    expect(result.error, contains('预览后已改变'));
    expect(await file.readAsString(), 'human discard');

    final current = call('sys.edit', arguments);
    await executor.prepareAutomatic(current);
    expect(
        (await executor.execute(current, approved: true, automatic: true))
            .success,
        isTrue);
    expect(await file.readAsString(), 'human');
  });

  test('exact text edit checks the final UTF-8 file size', () async {
    final file = File('${root.path}/code.txt');
    final original = '${'a' * (1024 * 1024 - 1)}x';
    await file.writeAsString(original);
    final request =
        call('sys.edit', {'path': 'code.txt', 'oldText': 'x', 'newText': '新'});
    await expectLater(
        executor.preview(request),
        throwsA(isA<FormatException>().having(
            (error) => error.message, 'message', contains('超过 1 MiB'))));
    expect(await file.readAsString(), original);
  });

  test('large reads fit the server result limit with explicit truncation',
      () async {
    await File('${root.path}/large.txt').writeAsString('a' * (300 * 1024));
    final request = call('sys.read', {'path': 'large.txt'});
    await executor.preview(request);
    final result = await executor.execute(request, approved: true);
    expect(result.success, isTrue);
    expect(result.output, endsWith('[已截断]'));
    expect(jsonEncode(result.toJson()).length, lessThan(256 * 1024));
  });

  test(
      'saving an artifact requires a relative new filename and preserves existing files',
      () async {
    await executor.saveArtifact('report.md', '交付产物');
    expect(await File('${root.path}/report.md').readAsString(), '交付产物');
    await expectLater(executor.saveArtifact('report.md', '覆盖'),
        throwsA(isA<FileSystemException>()));
    await expectLater(executor.saveArtifact('../outside.md', '越界'),
        throwsA(isA<FileSystemException>()));
    expect(await File('${root.path}/report.md').readAsString(), '交付产物');
  });

  test('write creates file only after approved and repeat never writes again',
      () async {
    final request = call('sys.write', {'path': 'new.txt', 'content': 'agent'});
    await executor.preview(request);
    expect(await File('${root.path}/new.txt').exists(), isFalse);
    expect((await executor.execute(request, approved: true)).success, isTrue);
    await File('${root.path}/new.txt').writeAsString('human');
    expect((await executor.execute(request, approved: true)).success, isTrue);
    expect(await File('${root.path}/new.txt').readAsString(), 'human');
  });

  test('reject user denial, expiry and a different workspace', () async {
    final request = call('sys.mkdir', {'path': 'new'});
    await executor.preview(request);
    expect((await executor.execute(request, approved: false)).success, isFalse);
    expect(await Directory('${root.path}/new').exists(), isFalse);
    await expectLater(
        executor
            .preview(call('sys.read', {'path': 'a'}, workspaceId: 'foreign')),
        throwsA(isA<FileSystemException>()));
    await expectLater(
        executor.preview(call('sys.read', {'path': 'a'},
            expiresAt: DateTime.now().subtract(const Duration(seconds: 1)))),
        throwsA(isA<FileSystemException>()));
  });

  test(
      'reject traversal, absolute and symlink paths including new-file parents',
      () async {
    for (final path in [
      '../secret',
      '/etc/passwd',
      r'C:\secret',
      r'folder\..\secret'
    ]) {
      await expectLater(executor.preview(call('sys.read', {'path': path})),
          throwsA(isA<FileSystemException>()));
    }
    if (!Platform.isWindows) {
      final outside =
          await Directory.systemTemp.createTemp('schemaplex-outside-');
      try {
        await Link('${root.path}/escape').create(outside.path);
        await expectLater(
            executor.preview(
                call('sys.write', {'path': 'escape/new', 'content': 'bad'})),
            throwsA(isA<FileSystemException>()));
        expect(await File('${outside.path}/new').exists(), isFalse);
      } finally {
        await outside.delete(recursive: true);
      }
    }
  });

  test('reject changed request arguments after approval preview', () async {
    final args = <String, dynamic>{'path': 'a', 'content': 'initial'};
    final request = call('sys.write', args);
    await executor.preview(request);
    args['content'] = 'different';
    expect((await executor.execute(request, approved: true)).success, isFalse);
    expect(await File('${root.path}/a').exists(), isFalse);
  });

  test('unknown remote tool cannot fall back to a local command', () async {
    await expectLater(executor.preview(call('sys.rm', {'path': '.'})),
        throwsA(isA<UnsupportedError>()));
  });

  test('relative file path respects workdir and cannot edit the root homonym',
      () async {
    await Directory('${root.path}/service').create();
    final rootFile = File('${root.path}/pom.xml');
    final nestedFile = File('${root.path}/service/pom.xml');
    await rootFile.writeAsString('root project');
    await nestedFile.writeAsString('nested project');
    final request = call('sys.edit',
        {'workdir': 'service', 'path': 'pom.xml', 'content': 'updated nested'});
    expect(await executor.preview(request), contains('- nested project'));
    expect((await executor.execute(request, approved: true)).success, isTrue);
    expect(await rootFile.readAsString(), 'root project');
    expect(await nestedFile.readAsString(), 'updated nested');
    await expectLater(
        executor.preview(
            call('sys.read', {'workdir': 'service', 'path': '/etc/passwd'})),
        throwsA(isA<FileSystemException>()));
  });

  test('nonzero shell exit preserves output while reporting tool failure',
      () async {
    if (Platform.isWindows) return;
    final request =
        call('sys.bash', {'command': 'printf failure-output; exit 7'});
    await executor.preview(request);
    final result = await executor.execute(request, approved: true);
    expect(result.success, isFalse);
    expect(result.error, contains('7'));
    expect(jsonDecode(result.output), {
      'exitCode': 7,
      'stdout': 'failure-output',
      'stderr': '',
      'stdoutTruncated': false,
      'stderrTruncated': false,
    });
  });

  test('macOS shell keeps bounded Unicode head and tail of each output stream',
      skip: !Platform.isMacOS, () async {
    final request = call('sys.bash', {
      'command': '''
printf '%s' '开'
printf '%s' '始' >&2
i=0
while [ "\$i" -lt 5000 ]; do
  printf '%s' '🙂'
  printf '%s' '🚀' >&2
  i=\$((i + 1))
done
printf '%s\\n' 'OUT-END'
printf '%s\\n' '[ERROR] 编译失败' >&2
exit 7
'''
    });
    await executor.preview(request);
    final result = await executor.execute(request, approved: true);
    final output = jsonDecode(result.output) as Map;
    expect(result.success, isFalse);
    expect(output['exitCode'], 7);
    const marker = '\n[中间输出已截断]\n';
    for (final stream in ['stdout', 'stderr']) {
      expect(output['${stream}Truncated'], isTrue);
      final text = output[stream] as String;
      expect(text.length, lessThanOrEqualTo(8000));
      expect(utf8.decode(utf8.encode(text)), text);
      final parts = text.split(marker);
      expect(parts, hasLength(2));
      expect(parts.first.length, inInclusiveRange(1399, 1400));
      expect(parts.first, startsWith(stream == 'stdout' ? '开🙂' : '始🚀'));
      expect(parts.last,
          endsWith(stream == 'stdout' ? 'OUT-END\n' : '[ERROR] 编译失败\n'));
    }
  });

  test('macOS shell preserves exact limit and reports truncation per stream',
      skip: !Platform.isMacOS, () async {
    final request = call('sys.bash', {
      'command': '''
printf '%s' '${'X' * 8000}'
printf '%s' '${'Y' * 8001}' >&2
'''
    });
    await executor.prepareAutomatic(request);
    final result =
        await executor.execute(request, approved: true, automatic: true);
    expect(result.success, isTrue, reason: result.error);
    final output = jsonDecode(result.output) as Map;
    expect(output['stdout'], 'X' * 8000);
    expect(output['stdoutTruncated'], isFalse);
    expect(output['stderrTruncated'], isTrue);
    expect((output['stderr'] as String).length, 8000);
    expect(output['stderr'], contains('[中间输出已截断]'));
  });

  test(
      'shell runs in selected workspace and returns actual stdout and exit code',
      () async {
    final request = call('sys.bash', {
      'command': Platform.isWindows ? 'Write-Output hello' : 'pwd; printf hello'
    });
    expect(
        await executor.preview(request),
        contains(Platform.isMacOS
            ? 'macOS Seatbelt'
            : Platform.isWindows
                ? 'MXC ProcessContainer'
                : '没有受支持的桌面 OS 沙箱'));
    final result = await executor.execute(request, approved: true);
    expect(result.success, isTrue, reason: result.error);
    final output = jsonDecode(result.output) as Map;
    expect(output['exitCode'], 0);
    expect(output['stdout'], contains('hello'));
    if (!Platform.isWindows) {
      expect(output['stdout'], contains(await root.resolveSymbolicLinks()));
    }
  });

  test('command times out and cancelled executor cannot accept further work',
      () async {
    if (Platform.isWindows) return;
    executor = LocalToolExecutor(root,
        commandTimeout: const Duration(milliseconds: 150));
    final request = call('sys.bash', {'command': 'sleep 2'});
    await executor.preview(request);
    final result = await executor.execute(request, approved: true);
    expect(result.success, isFalse);
    expect(result.error, contains('超时'));
    executor.cancelAll();
    await expectLater(executor.preview(call('sys.read', {'path': 'x'})),
        throwsA(isA<FileSystemException>()));
  });

  test('normal shell exit also reaps background descendants', () async {
    if (Platform.isWindows) return;
    final request = call('sys.bash', {
      'command': r'''sleep 20 &
child=$!
printf '%s' "$child" > background.pid
printf 'finished'
exit 0
'''
    });
    await executor.preview(request);
    final result = await executor.execute(request, approved: true);
    expect(result.success, isTrue, reason: result.error);
    expect((jsonDecode(result.output) as Map)['stdout'], 'finished');

    final child =
        int.parse(await File('${root.path}/background.pid').readAsString());
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final probe = await Process.run('/bin/kill', ['-0', '$child']);
    expect(probe.exitCode, isNot(0), reason: '后台子进程 $child 在 Shell 正常退出后仍存活');
  });

  test('normal shell exit reaps reparented grandchildren', () async {
    if (Platform.isWindows) return;
    final request = call('sys.bash', {
      'command': r'''sh -c 'sleep 20 & echo $! > reparented.pid; exit 0' &
wait
printf 'finished'
'''
    });
    await executor.preview(request);
    final result = await executor.execute(request, approved: true);
    expect(result.success, isTrue, reason: result.error);

    final child =
        int.parse(await File('${root.path}/reparented.pid').readAsString());
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final probe = await Process.run('/bin/kill', ['-0', '$child']);
    expect(probe.exitCode, isNot(0), reason: '重父化孙进程 $child 在 Shell 正常退出后仍存活');
  });

  test('timeout reaps children forked during termination', () async {
    if (Platform.isWindows) return;
    executor = LocalToolExecutor(root,
        commandTimeout: const Duration(milliseconds: 300));
    final request = call('sys.bash', {
      'command': r'''trap 'sleep 20 & echo $! > late.pid' TERM
printf ready
while :; do sleep 1; done
'''
    });
    await executor.preview(request);
    final result = await executor.execute(request, approved: true);
    expect(result.success, isFalse);
    expect(result.error, contains('超时'));

    final latePid = File('${root.path}/late.pid');
    for (var attempt = 0; attempt < 30; attempt++) {
      if (await latePid.exists() &&
          (await latePid.readAsString()).trim().isNotEmpty) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final child = int.parse((await latePid.readAsString()).trim());
    final probe = await Process.run('/bin/kill', ['-0', '$child']);
    expect(probe.exitCode, isNot(0), reason: '终止期间新 fork 的进程 $child 仍存活');
  });

  test('automatic file operations retain path and change validation', () async {
    final file = File('${root.path}/code');
    await file.writeAsString('before');
    final edit = call('sys.edit', {'path': 'code', 'content': 'new'});
    await executor.prepareAutomatic(edit);
    await file.writeAsString('human');
    expect(
        (await executor.execute(edit, approved: true, automatic: true)).success,
        isFalse);
    expect(await file.readAsString(), 'human');
    await expectLater(
      executor.prepareAutomatic(call('sys.read', {'path': '../outside'})),
      throwsA(isA<FileSystemException>()),
    );
  });

  for (final automatic in [false, true]) {
    final approval = automatic ? 'automatic' : 'manual';
    test('$approval macOS shell confines reads and writes to the workspace',
        skip: !Platform.isMacOS, () async {
      expect(executor.supportsAutomaticShell, isTrue);
      final outside = await Directory.systemTemp.createTemp('tool-outside-');
      addTearDown(() => outside.delete(recursive: true));
      final outsideFile = File('${outside.path}/private.txt');
      await outsideFile.writeAsString('outside');
      await Link('${root.path}/outside').create(outside.path);
      final shell = call('sys.bash', {
        'command': 'printf inside > local.txt && cat local.txt '
            '&& ! cat outside/private.txt '
            '&& ! (printf rewritten > ${outsideFile.path})'
      });
      if (automatic) {
        await executor.prepareAutomatic(shell);
      } else {
        expect(await executor.preview(shell), contains('macOS Seatbelt'));
      }
      final result =
          await executor.execute(shell, approved: true, automatic: automatic);
      expect(result.success, isTrue,
          reason: '${result.error} ${result.output}');
      expect((jsonDecode(result.output) as Map)['stdout'], 'inside');
      expect(await outsideFile.readAsString(), 'outside');
    });
  }

  test('both macOS shell approval modes use configured Java and Maven',
      skip: !Platform.isMacOS ||
          !(Platform.environment.containsKey('SCHEMAPLEX_LOCAL_JAVA_HOME') &&
              Platform.environment.containsKey('SCHEMAPLEX_LOCAL_MAVEN_HOME')),
      () async {
    final javaHome = Platform.environment['SCHEMAPLEX_LOCAL_JAVA_HOME']!;
    final mavenHome = Platform.environment['SCHEMAPLEX_LOCAL_MAVEN_HOME']!;
    final expectedJava = await Directory(javaHome).resolveSymbolicLinks();
    final expectedMaven = await Directory(mavenHome).resolveSymbolicLinks();
    const command = r'printf "%s\n%s\n" "$JAVA_HOME" "$MAVEN_HOME" '
        '&& java -version && mvn -v';
    final approved = call('sys.bash', {'command': command});
    final automatic = call('sys.bash', {'command': command});
    await executor.preview(approved);
    await executor.prepareAutomatic(automatic);
    final manualResult = await executor.execute(approved, approved: true);
    final autoResult =
        await executor.execute(automatic, approved: true, automatic: true);
    expect(manualResult.success, isTrue, reason: manualResult.error);
    expect(autoResult.success, isTrue, reason: autoResult.error);
    final manualOutput = jsonDecode(manualResult.output) as Map;
    final autoOutput = jsonDecode(autoResult.output) as Map;
    expect(manualOutput['exitCode'], 0);
    expect(autoOutput['exitCode'], 0);
    expect(manualOutput['stdout'], contains('$expectedJava\n$expectedMaven\n'));
    expect(autoOutput['stdout'], contains('$expectedJava\n$expectedMaven\n'));
    expect(manualOutput['stdout'], contains('Apache Maven'));
    expect(autoOutput['stdout'], contains('Apache Maven'));
  });

  test('automatic Git cannot discover above workspace or write .git metadata',
      () async {
    if (!executor.supportsAutomaticShell) return;
    final project = await Directory('${root.path}/project').create();
    final git = await Process.run('/usr/bin/git', ['init', root.path]);
    expect(git.exitCode, 0, reason: '${git.stderr}');
    executor = LocalToolExecutor(project);
    final shell = call('sys.bash', {
      'command': '! git rev-parse --is-inside-work-tree '
          '&& ! git -C .. rev-parse --is-inside-work-tree && git init -q '
          '&& git rev-parse --show-toplevel'
    });
    await executor.prepareAutomatic(shell);
    final result =
        await executor.execute(shell, approved: true, automatic: true);
    expect(result.success, isFalse, reason: result.output);
    final output = jsonDecode(result.output) as Map;
    expect(output['stderr'], contains('Operation not permitted'));
    expect(Directory('${project.path}/.git').existsSync(), isFalse);
  });

  test('automatic grep cannot read or return credential file contents',
      () async {
    const secret = 'TOP_SECRET_CREDENTIAL';
    for (final name in ['id_rsa', 'credentials.json', 'service.pem']) {
      await File('${root.path}/$name').writeAsString(secret);
      final direct = call('sys.grep', {'path': name, 'pattern': 'TOP_SECRET'});
      await expectLater(
          executor.preview(direct), throwsA(isA<FileSystemException>()));
      await expectLater(executor.prepareAutomatic(direct),
          throwsA(isA<FileSystemException>()));
      final directResult =
          await executor.execute(direct, approved: true, automatic: true);
      expect(directResult.success, isFalse);
      expect(directResult.output, isNot(contains(secret)));
    }

    await File('${root.path}/safe.txt').writeAsString('public content');
    final search = call('sys.grep', {'path': '.', 'pattern': 'TOP_SECRET'});
    await executor.prepareAutomatic(search);
    final result =
        await executor.execute(search, approved: true, automatic: true);
    expect(result.success, isTrue, reason: result.error);
    expect(result.output, isNot(contains(secret)));
    expect(result.output, isNot(contains('id_rsa')));
    expect(result.output, isNot(contains('credentials.json')));
    expect(result.output, isNot(contains('service.pem')));
  });

  test('an automatic approval cannot execute a manual preparation', () async {
    final request = call('sys.write', {'path': 'code', 'content': 'new'});
    await executor.prepareAutomatic(request);
    await executor.preview(request);
    final result =
        await executor.execute(request, approved: true, automatic: true);
    expect(result.success, isFalse);
    expect(await File('${root.path}/code').exists(), isFalse);
  });

  test('writes replace file atomically without leaving temp files', () async {
    final file = File('${root.path}/atomic.txt');
    await file.writeAsString('before');
    final request =
        call('sys.write', {'path': 'atomic.txt', 'content': 'after'});
    await executor.preview(request);

    final result = await executor.execute(request, approved: true);

    expect(result.success, isTrue, reason: result.error);
    expect(await file.readAsString(), 'after');
    final leftovers = await Directory(root.path)
        .list()
        .where((entry) => entry.uri.pathSegments.last.contains('.tmp-'))
        .toList();
    expect(leftovers, isEmpty);
  });

  test('credential files are blocked even inside the authorized workspace',
      () async {
    await File('${root.path}/.env').writeAsString('TOKEN=secret');
    final read = call('sys.read', {'path': '.env'});
    final write = call('sys.write', {'path': '.env', 'content': 'TOKEN=new'});

    await expectLater(
        executor.preview(read), throwsA(isA<FileSystemException>()));
    await expectLater(
        executor.preview(write), throwsA(isA<FileSystemException>()));
    expect(await File('${root.path}/.env').readAsString(), 'TOKEN=secret');
  });
}
