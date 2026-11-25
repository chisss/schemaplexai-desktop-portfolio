import 'dart:math';

import '../enterprise/server_api.dart';

typedef Json = Map<String, dynamic>;

Json object(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

List<Json> items(dynamic value) {
  final list = value is Map ? value['records'] : value;
  return list is List ? list.whereType<Map>().map(object).toList() : [];
}

String keyOf(Json item) => Uri.encodeComponent('${item['id']}');
String requestId() {
  final random = Random.secure();
  return List.generate(
      24, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

class EmployeeApi {
  EmployeeApi(this.session);
  final ServerApi session;
  Future<dynamic> get(String path, [Map<String, String>? query]) =>
      session.workspaceRequest('GET', path, query: query);
  Future<Json> post(String path, [Json? body]) async =>
      object(await session.workspaceRequest('POST', path, body: body));
  Future<Json> patch(String path, Json body) async =>
      object(await session.workspaceRequest('PATCH', path, body: body));
  Future<Json> put(String path,
          [Json? body, Map<String, String>? query]) async =>
      object(await session.workspaceRequest('PUT', path,
          body: body, query: query));
  Future<void> delete(String path) async {
    await session.workspaceRequest('DELETE', path);
  }
}
