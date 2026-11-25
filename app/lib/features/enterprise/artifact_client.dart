import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'server_api.dart';

class ArtifactReference {
  const ArtifactReference._(this.id, this.uri);
  final String id;
  final Uri uri;
}

class ServerArtifact {
  const ServerArtifact(
      {required this.reference,
      required this.title,
      required this.filename,
      required this.artifactType,
      required this.format,
      required this.mimeType,
      required this.contentText,
      required this.versions});
  final ArtifactReference reference;
  final String title;
  final String filename;
  final String artifactType;
  final String format;
  final String mimeType;
  final String contentText;
  final int versions;
}

class ArtifactDownload {
  const ArtifactDownload(
      {required this.bytes, required this.mimeType, required this.filename});
  final Uint8List bytes;
  final String mimeType;
  final String filename;
}

class _ArtifactResponse {
  const _ArtifactResponse(this.bytes, this.mimeType, this.disposition);
  final Uint8List bytes;
  final String mimeType;
  final String? disposition;
}

/// 产物请求仅使用本次企业会话，不跟随跳转或访问其他站点。
class ArtifactClient {
  ArtifactClient(this._api, {HttpClient? httpClient, this.onSessionInvalid})
      : _session = _api.session,
        _http = httpClient ?? HttpClient() {
    _http.connectionTimeout = const Duration(seconds: 15);
    if (_session == null) {
      _http.close(force: true);
      throw const ServerApiException('请先连接企业 Server。', code: 401);
    }
  }

  static const maxDownloadBytes = 32 * 1024 * 1024;
  final ServerApi _api;
  final AuthSession? _session;
  final HttpClient _http;
  final void Function()? onSessionInvalid;
  bool _closed = false;

  bool get isActive => !_closed && identical(_api.session, _session);
  bool belongsTo(ServerApi api) => identical(api, _api) && isActive;

  void ensureActive() {
    if (!isActive) {
      throw const ServerApiException('产物会话已结束，请重新登录后打开产物。', code: 401);
    }
  }

  static ArtifactReference parseLink(Uri serverBase, String link) {
    final uri = Uri.tryParse(link.trim());
    if (uri == null ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.hasAuthority && !uri.hasScheme)) {
      throw const ServerApiException('请输入当前企业 Server 的产物链接。');
    }
    if (uri.hasScheme &&
        (uri.scheme != serverBase.scheme ||
            uri.host != serverBase.host ||
            uri.port != serverBase.port)) {
      throw const ServerApiException('产物链接必须来自当前企业 Server。');
    }
    final basePath = serverBase.path.replaceFirst(RegExp(r'/+$'), '');
    final prefixes = <String>{'$basePath/artifacts/', '/artifacts/'};
    String? id;
    for (final prefix in prefixes) {
      if (!uri.path.startsWith(prefix)) continue;
      var tail = uri.path.substring(prefix.length);
      if (tail.endsWith('/download')) tail = tail.substring(0, tail.length - 9);
      if (RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(tail)) id = tail;
    }
    if (id == null) {
      throw const ServerApiException('链接不是可识别的企业产物地址。');
    }
    return ArtifactReference._(
        id,
        serverBase.replace(
            path: '$basePath/artifacts/${Uri.encodeComponent(id)}'));
  }

  static List<ArtifactReference> extractLinks(Uri serverBase, String output) {
    final basePath =
        RegExp.escape(serverBase.path.replaceFirst(RegExp(r'/+$'), ''));
    final pattern = RegExp(
        '(?:[A-Za-z][A-Za-z0-9+.-]*:)?//[^\\s<>()\\[\\]"\']+|(?<![A-Za-z0-9_./:-])(?:$basePath|)/artifacts/[A-Za-z0-9_-]+(?:/download)?');
    final found = <String, ArtifactReference>{};
    for (final match in pattern.allMatches(output)) {
      final link =
          match.group(0)!.replaceFirst(RegExp(r'[.,;:!?，。；：！？]+$'), '');
      try {
        final reference = parseLink(serverBase, link);
        found.putIfAbsent(reference.id, () => reference);
      } on ServerApiException {
        // 外部链接和普通文字不进入产物访问通道。
      }
      if (found.length >= 12) break;
    }
    return List.unmodifiable(found.values);
  }

  Future<ServerArtifact> load(ArtifactReference reference) async {
    final target = parseLink(_api.baseUrl, reference.uri.toString());
    final response = await _get(target.uri, 4 * 1024 * 1024);
    final envelope = jsonDecode(utf8.decode(response.bytes)) as Map;
    if (envelope['code'] == 401) _invalidate();
    if (envelope['code'] != 200 || envelope['data'] is! Map) {
      throw ServerApiException((envelope['message'] ?? '产物读取失败。').toString());
    }
    final data = envelope['data'] as Map;
    if (data['id']?.toString() != reference.id) {
      throw const ServerApiException('Server 返回的产物与请求不一致。');
    }
    ensureActive();
    final format = (data['format'] ?? '').toString();
    final name = (data['name'] ?? '').toString();
    return ServerArtifact(
        reference: target,
        title: (data['title'] ?? (name.isEmpty ? 'Agent 产物' : name)).toString(),
        filename: _filename(name.isEmpty ? 'agent-artifact.$format' : name),
        artifactType: (data['artifactType'] ?? '').toString(),
        format: format,
        mimeType: (data['mimeType'] ?? 'application/octet-stream').toString(),
        contentText: (data['contentText'] ?? '').toString(),
        versions:
            data['versions'] is List ? (data['versions'] as List).length : 0);
  }

  Future<ArtifactDownload> download(ServerArtifact artifact) async {
    final target = parseLink(_api.baseUrl, artifact.reference.uri.toString());
    final response = await _get(
        target.uri.replace(path: '${target.uri.path}/download'),
        maxDownloadBytes);
    ensureActive();
    var filename = artifact.filename;
    final disposition = response.disposition;
    if (disposition != null) {
      final encoded = RegExp("filename\\*=UTF-8''([^;]+)", caseSensitive: false)
          .firstMatch(disposition)
          ?.group(1);
      final plain = RegExp('filename="?([^";]+)', caseSensitive: false)
          .firstMatch(disposition)
          ?.group(1);
      if (encoded != null) {
        try {
          filename = Uri.decodeComponent(encoded);
        } on FormatException {
          filename = artifact.filename;
        }
      } else if (plain != null) {
        filename = plain;
      }
    }
    return ArtifactDownload(
        bytes: response.bytes,
        mimeType: response.mimeType,
        filename: _filename(filename));
  }

  Future<_ArtifactResponse> _get(Uri uri, int limit) async {
    ensureActive();
    HttpClientRequest? request;
    try {
      request = await _http.getUrl(uri).timeout(const Duration(seconds: 20));
      ensureActive();
      request.followRedirects = false;
      request.headers.set(
          HttpHeaders.authorizationHeader, 'Bearer ${_session!.accessToken}');
      final response =
          await request.close().timeout(const Duration(seconds: 30));
      if (response.statusCode == 401) _invalidate();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ServerApiException('产物请求失败（HTTP ${response.statusCode}）。',
            code: response.statusCode);
      }
      if (response.contentLength > limit) {
        throw const ServerApiException('产物超过允许的下载大小（32 MiB）。');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        ensureActive();
        if (bytes.length + chunk.length > limit) {
          throw const ServerApiException('产物超过允许的下载大小（32 MiB）。');
        }
        bytes.add(chunk);
      }
      ensureActive();
      return _ArtifactResponse(
          bytes.takeBytes(),
          response.headers.contentType?.mimeType ?? 'application/octet-stream',
          response.headers.value('content-disposition'));
    } catch (failure) {
      request?.abort();
      if (failure is ServerApiException) rethrow;
      if (!isActive) ensureActive();
      throw const ServerApiException('无法读取企业产物，请检查连接后重试。');
    }
  }

  Never _invalidate() {
    _api.close();
    onSessionInvalid?.call();
    throw const ServerApiException('登录已过期，请重新连接。', code: 401);
  }

  static String _filename(String value) {
    final basename = value
        .split(RegExp(r'[/\\]'))
        .last
        .replaceAll(RegExp(r'[\x00-\x1f<>:"|?*]'), '_')
        .trim();
    return basename.isEmpty || basename == '.' || basename == '..'
        ? 'agent-artifact.bin'
        : basename;
  }

  void close() {
    _closed = true;
    _http.close(force: true);
  }
}
