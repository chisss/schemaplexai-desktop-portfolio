import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/enterprise/artifact_client.dart';
import 'package:schemaplexai_desktop/features/enterprise/enterprise_controller.dart';
import 'package:schemaplexai_desktop/features/enterprise/server_api.dart';

class _ArtifactServer {
  _ArtifactServer(this.server)
      : api = ServerApi(Uri.parse('http://127.0.0.1:${server.port}/api'));
  final HttpServer server;
  final ServerApi api;
  late ArtifactClient client;
  final requests = <({String path, String? bearer})>[];
  late Future<void> Function(HttpRequest) respond;

  static Future<_ArtifactServer> start() async {
    final fixture =
        _ArtifactServer(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    fixture.respond = (request) => _json(request, _metadata());
    fixture.server.listen((request) async {
      fixture.requests.add((
        path: request.uri.path,
        bearer: request.headers.value(HttpHeaders.authorizationHeader)
      ));
      await request.drain<void>();
      try {
        if (request.uri.path == '/api/auth/login') {
          await _json(request, {
            'accessToken': 'enterprise-session',
            'userInfo': {
              'id': 'employee',
              'tenantId': 'enterprise',
              'nickname': '员工'
            }
          });
        } else if (request.uri.path == '/api/auth/logout') {
          await _json(request, null);
        } else {
          await fixture.respond(request);
        }
      } on HttpException {
        // 测试中的客户端会在超限时主动关闭响应。
      } on SocketException {
        // 测试中的客户端会在退出会话时关闭连接。
      }
    });
    await fixture.api.login('employee', 'login-only');
    fixture.client = ArtifactClient(fixture.api);
    return fixture;
  }

  ArtifactReference get reference =>
      ArtifactClient.parseLink(api.baseUrl, '/artifacts/document-1');
  Future<void> close() async {
    client.close();
    api.close();
    await server.close(force: true);
  }
}

Map<String, dynamic> _metadata(
        {String mimeType = 'application/pdf', String content = '企业需求文档'}) =>
    {
      'id': 'document-1',
      'name': '需求.pdf',
      'title': '需求说明',
      'artifactType': 'document',
      'format': 'pdf',
      'mimeType': mimeType,
      'contentText': content,
      'metadataJson': '{}',
      'versions': [
        {'version': 1}
      ],
    };

Future<void> _json(HttpRequest request, Object? data) async {
  request.response.headers.contentType = ContentType.json;
  request.response
      .write(jsonEncode({'code': 200, 'message': 'success', 'data': data}));
  await request.response.close();
}

void main() {
  late _ArtifactServer server;
  setUp(() async => server = await _ArtifactServer.start());
  tearDown(() async => server.close());

  test(
      'metadata uses the current enterprise Bearer and preserves artifact details',
      () async {
    final artifact = await server.client.load(server.reference);
    expect(server.requests.last.path, '/api/artifacts/document-1');
    expect(server.requests.last.bearer, 'Bearer enterprise-session');
    expect(artifact.title, '需求说明');
    expect(artifact.contentText, '企业需求文档');
    expect(artifact.mimeType, 'application/pdf');
    expect(artifact.versions, 1);
  });

  test(
      'only same-origin artifact links are recognized and external URL suffixes stay excluded',
      () {
    final base = server.api.baseUrl;
    final full = '${base.origin}/api/artifacts/document-1';
    final found = ArtifactClient.extractLinks(
        base,
        '[需求]($full) /artifacts/image-2 '
        'HTTPS://example.org/api/artifacts/private '
        '//example.org/api/artifacts/other '
        'ftp://example.org/api/artifacts/secret '
        'example.org/api/artifacts/not-local');
    expect(found.map((item) => item.id), ['document-1', 'image-2']);
    expect(
        ArtifactClient.parseLink(base, '$full/download').uri.toString(), full);
    for (final link in [
      'https://example.org/artifacts/document-1',
      '${base.origin}/api/artifacts/../secret',
      '/api/artifacts/%2fsecret',
      '$full?token=sensitive',
      '$full#fragment',
      '/api/agents/private',
      '//example.org/artifacts/document-1',
      'http://user:secret@127.0.0.1:${server.server.port}/api/artifacts/document-1'
    ]) {
      expect(() => ArtifactClient.parseLink(base, link),
          throwsA(isA<ServerApiException>()));
    }
  });

  test('binary download preserves bytes, MIME and a safe UTF-8 filename',
      () async {
    final artifact = await server.client.load(server.reference);
    final bytes = utf8.encode('%PDF-1.7\n企业产物');
    server.respond = (request) async {
      request.response.headers.contentType = ContentType('application', 'pdf');
      request.response.headers.set('content-disposition',
          "attachment; filename*=UTF-8''${Uri.encodeComponent('../../需求报告.pdf')}");
      request.response.add(bytes);
      await request.response.close();
    };
    final download = await server.client.download(artifact);
    expect(server.requests.last.path, '/api/artifacts/document-1/download');
    expect(server.requests.last.bearer, 'Bearer enterprise-session');
    expect(download.bytes, bytes);
    expect(download.mimeType, 'application/pdf');
    expect(download.filename, '需求报告.pdf');
  });

  test('redirects never receive the enterprise credential', () async {
    final artifact = await server.client.load(server.reference);
    var redirected = false;
    server.respond = (request) async {
      if (request.uri.path == '/credential-trap') redirected = true;
      request.response.statusCode = HttpStatus.found;
      request.response.headers.set(HttpHeaders.locationHeader,
          '${server.api.baseUrl.origin}/credential-trap');
      await request.response.close();
    };
    await expectLater(
        server.client.download(artifact), throwsA(isA<ServerApiException>()));
    expect(redirected, isFalse);
    expect(server.requests.any((request) => request.path == '/credential-trap'),
        isFalse);
  });

  test('download rejects a response declaring more than 32 MiB', () async {
    final artifact = await server.client.load(server.reference);
    server.respond = (request) async {
      request.response.contentLength = ArtifactClient.maxDownloadBytes + 1;
      request.response.add([0]);
      await request.response.flush();
      await request.response.close();
    };
    await expectLater(
        server.client.download(artifact),
        throwsA(isA<ServerApiException>()
            .having((error) => error.message, 'message', contains('32 MiB'))));
  });

  test('chunked download enforces the same 32 MiB limit', () async {
    final artifact = await server.client.load(server.reference);
    server.respond = (request) async {
      final chunk = List<int>.filled(1024 * 1024, 42);
      for (var index = 0; index < 33; index++) {
        request.response.add(chunk);
        await request.response.flush();
      }
      await request.response.close();
    };
    await expectLater(
        server.client.download(artifact),
        throwsA(isA<ServerApiException>()
            .having((error) => error.message, 'message', contains('32 MiB'))));
  });

  test('logout during a download discards the late binary result', () async {
    final artifact = await server.client.load(server.reference);
    final started = Completer<void>();
    final release = Completer<void>();
    server.respond = (request) async {
      request.response.add([1]);
      await request.response.flush();
      started.complete();
      await release.future;
      request.response.add([2]);
      await request.response.close();
    };
    final downloading = server.client.download(artifact);
    await started.future;
    server.api.close();
    release.complete();
    await expectLater(downloading, throwsA(isA<ServerApiException>()));
    expect(server.client.isActive, isFalse);
    expect(
        () => server.client.ensureActive(), throwsA(isA<ServerApiException>()));
  });

  test(
      '401 invalidates the shared enterprise session and signals the controller',
      () async {
    var revoked = false;
    server.client.close();
    server.client =
        ArtifactClient(server.api, onSessionInvalid: () => revoked = true);
    server.respond = (request) async {
      request.response.statusCode = HttpStatus.unauthorized;
      await request.response.close();
    };
    await expectLater(server.client.load(server.reference),
        throwsA(isA<ServerApiException>()));
    expect(server.api.session, isNull);
    expect(revoked, isTrue);
    expect(server.client.isActive, isFalse);
  });

  test('completed_with_fallback is a terminal execution state', () {
    final task = EnterpriseTask(
        agent: const AgentSummary(id: 'agent', name: '企业助手'),
        prompt: '任务',
        receipt: const ExecutionReceipt(
            executionId: 'execution',
            conversationId: 'conversation',
            status: 'completed_with_fallback'));
    expect(task.running, isFalse);
  });

  test(
      'saving is bound to the original session even after reconnecting to the same Server',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('schemaplex-artifact-session-');
    final controller = EnterpriseController(
        apiFactory: (base) => ServerApi(base),
        pollInterval: const Duration(days: 1));
    ArtifactClient? source;
    try {
      server.respond = (request) async {
        if (request.uri.path == '/api/agents') {
          await _json(request, {'records': [], 'total': 0});
        } else if (request.method == 'POST' &&
            request.uri.path == '/api/desktop/devices') {
          await _json(request, {'deviceId': 'desktop-session'});
        } else {
          await _json(request, null);
        }
      };
      await controller.connect(
          server.api.baseUrl.toString(), 'employee', 'password');
      await controller.authorizeWorkspace(directory.path);
      source = controller.createArtifactClient();
      await controller.saveArtifactBytes('original.pdf', [37, 80, 68, 70],
          source: source);
      expect(await File('${directory.path}/original.pdf').exists(), isTrue);
      await controller.disconnect();
      await controller.connect(
          server.api.baseUrl.toString(), 'employee', 'password');
      await controller.authorizeWorkspace(directory.path);
      await expectLater(
          controller.saveArtifactBytes('stale.pdf', [37, 80, 68, 70],
              source: source),
          throwsA(isA<ServerApiException>()));
      expect(await File('${directory.path}/stale.pdf').exists(), isFalse);
    } finally {
      source?.close();
      controller.dispose();
      await directory.delete(recursive: true);
    }
  });
}
