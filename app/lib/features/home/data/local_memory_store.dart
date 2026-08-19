import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

class LocalMemoryEntry {
  const LocalMemoryEntry({
    required this.id,
    required this.projectId,
    required this.projectName,
    required this.conversationId,
    required this.scope,
    required this.kind,
    required this.sourceType,
    required this.status,
    required this.sensitivity,
    required this.content,
    required this.pinned,
    required this.createdAt,
  });

  factory LocalMemoryEntry.projectConversation({
    required String projectId,
    required String projectName,
    required String conversationId,
    required String conversationTitle,
    String? createdAt,
  }) {
    return LocalMemoryEntry(
      id: 'memory_${_stableId(projectId)}_${_stableId(conversationId)}',
      projectId: projectId,
      projectName: projectName,
      conversationId: conversationId,
      scope: 'USER_PROJECT',
      kind: 'EPISODIC_SUMMARY',
      sourceType: 'EXPLICIT',
      status: 'ACTIVE',
      sensitivity: 'NORMAL',
      content: 'Visible conversation summary: ${conversationTitle.trim()}',
      pinned: false,
      createdAt: createdAt ?? DateTime.now().toIso8601String(),
    );
  }

  final String id;
  final String projectId;
  final String projectName;
  final String conversationId;
  final String scope;
  final String kind;
  final String sourceType;
  final String status;
  final String sensitivity;
  final String content;
  final bool pinned;
  final String createdAt;

  LocalMemoryEntry copyWith({
    String? content,
  }) {
    return LocalMemoryEntry(
      id: id,
      projectId: projectId,
      projectName: projectName,
      conversationId: conversationId,
      scope: scope,
      kind: kind,
      sourceType: sourceType,
      status: status,
      sensitivity: sensitivity,
      content: content ?? this.content,
      pinned: pinned,
      createdAt: createdAt,
    );
  }

  @override
  int get hashCode =>
      id.hashCode ^
      projectId.hashCode ^
      projectName.hashCode ^
      conversationId.hashCode ^
      scope.hashCode ^
      kind.hashCode ^
      sourceType.hashCode ^
      status.hashCode ^
      sensitivity.hashCode ^
      content.hashCode ^
      pinned.hashCode ^
      createdAt.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LocalMemoryEntry &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          projectId == other.projectId &&
          projectName == other.projectName &&
          conversationId == other.conversationId &&
          scope == other.scope &&
          kind == other.kind &&
          sourceType == other.sourceType &&
          status == other.status &&
          sensitivity == other.sensitivity &&
          content == other.content &&
          pinned == other.pinned &&
          createdAt == other.createdAt;
}

class LocalMemoryStore {
  const LocalMemoryStore({this.filePath});

  final String? filePath;

  Future<List<LocalMemoryEntry>> load() async {
    final file = _file();
    if (!await file.exists()) {
      return const <LocalMemoryEntry>[];
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      return _entriesFromJson(decoded);
    } catch (error, stackTrace) {
      developer.log(
        'Unable to read local memory store; using an empty memory list.',
        name: 'schemaplexai.memory',
        error: error,
        stackTrace: stackTrace,
      );
      return const <LocalMemoryEntry>[];
    }
  }

  Future<void> save(List<LocalMemoryEntry> entries) async {
    final file = _file();
    await file.parent.create(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    final payload = '${encoder.convert({
          'memories': _uniqueEntries(entries).map(_entryToJson).toList(),
        })}\n';
    final tempFile = File('${file.path}.tmp');
    await tempFile.writeAsString(payload, flush: true);
    try {
      await tempFile.rename(file.path);
    } on FileSystemException {
      if (await file.exists()) {
        await file.delete();
      }
      await tempFile.rename(file.path);
    }
  }

  Future<List<LocalMemoryEntry>> promote(LocalMemoryEntry entry) async {
    final nextEntries = _uniqueEntries([...await load(), entry]);
    await save(nextEntries);
    return nextEntries;
  }

  Future<List<LocalMemoryEntry>> listProjectMemories(String projectId) async {
    final entries = await load();
    return List<LocalMemoryEntry>.unmodifiable(
      entries.where((entry) => entry.projectId == projectId),
    );
  }

  Future<List<LocalMemoryEntry>> updateContent(
    String id,
    String content,
  ) async {
    final normalizedContent = content.trim();
    if (normalizedContent.isEmpty) {
      throw ArgumentError('memory content is required');
    }
    final entries = await load();
    var updated = false;
    final nextEntries = entries.map((entry) {
      if (entry.id != id) {
        return entry;
      }
      updated = true;
      return entry.copyWith(content: normalizedContent);
    }).toList(growable: false);
    if (!updated) {
      return entries;
    }
    await save(nextEntries);
    return List<LocalMemoryEntry>.unmodifiable(nextEntries);
  }

  Future<List<LocalMemoryEntry>> deleteById(String id) async {
    final entries = await load();
    final nextEntries =
        entries.where((entry) => entry.id != id).toList(growable: false);
    if (nextEntries.length == entries.length) {
      return entries;
    }
    await save(nextEntries);
    return List<LocalMemoryEntry>.unmodifiable(nextEntries);
  }

  Future<List<LocalMemoryEntry>> searchProjectMemories(
    String projectId,
    String query,
  ) async {
    final projectMemories = await listProjectMemories(projectId);
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) {
      return projectMemories;
    }
    return List<LocalMemoryEntry>.unmodifiable(
      projectMemories.where(
        (entry) => _entryMatchesQuery(entry, normalizedQuery),
      ),
    );
  }

  File _file() {
    final overridePath = filePath;
    if (overridePath != null && overridePath.trim().isNotEmpty) {
      return File(overridePath);
    }
    return File('${_defaultConfigDirectory().path}/memory.json');
  }

  Directory _defaultConfigDirectory() {
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return Directory('$appData/SchemaPlexAI Desktop');
      }
      final userProfile = Platform.environment['USERPROFILE'];
      if (userProfile != null && userProfile.isNotEmpty) {
        return Directory('$userProfile/AppData/Roaming/SchemaPlexAI Desktop');
      }
    }
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      return Directory('$home/.schemaplexai-desktop');
    }
    return Directory('${Directory.current.path}/.schemaplexai-desktop');
  }
}

List<LocalMemoryEntry> _entriesFromJson(Object? decoded) {
  final Object? value;
  if (decoded is Map<String, Object?>) {
    value = decoded['memories'];
  } else if (decoded is Map) {
    value = decoded['memories'];
  } else {
    value = decoded;
  }
  if (value is! List) {
    return const <LocalMemoryEntry>[];
  }
  return _uniqueEntries(
    value.map(_entryFromJson).whereType<LocalMemoryEntry>(),
  );
}

LocalMemoryEntry? _entryFromJson(Object? value) {
  final Map<String, Object?> json;
  if (value is Map<String, Object?>) {
    json = value;
  } else if (value is Map) {
    json = value.map((key, value) => MapEntry(key.toString(), value));
  } else {
    return null;
  }

  final id = _stringValue(json['id']);
  final projectId = _stringValue(json['projectId']);
  final projectName = _stringValue(json['projectName']);
  final conversationId = _stringValue(json['conversationId']);
  final content = _stringValue(json['content']);
  final createdAt = _stringValue(json['createdAt']);
  if (id == null ||
      projectId == null ||
      projectName == null ||
      conversationId == null ||
      content == null ||
      createdAt == null) {
    return null;
  }

  return LocalMemoryEntry(
    id: id,
    projectId: projectId,
    projectName: projectName,
    conversationId: conversationId,
    scope: _stringValue(json['scope']) ?? 'USER_PROJECT',
    kind: _stringValue(json['kind']) ?? 'EPISODIC_SUMMARY',
    sourceType: _stringValue(json['sourceType']) ?? 'EXPLICIT',
    status: _stringValue(json['status']) ?? 'ACTIVE',
    sensitivity: _stringValue(json['sensitivity']) ?? 'NORMAL',
    content: content,
    pinned: json['pinned'] == true,
    createdAt: createdAt,
  );
}

Map<String, Object?> _entryToJson(LocalMemoryEntry entry) {
  return {
    'id': entry.id,
    'projectId': entry.projectId,
    'projectName': entry.projectName,
    'conversationId': entry.conversationId,
    'scope': entry.scope,
    'kind': entry.kind,
    'sourceType': entry.sourceType,
    'status': entry.status,
    'sensitivity': entry.sensitivity,
    'content': entry.content,
    'pinned': entry.pinned,
    'createdAt': entry.createdAt,
  };
}

List<LocalMemoryEntry> _uniqueEntries(Iterable<LocalMemoryEntry> entries) {
  final uniqueEntries = <LocalMemoryEntry>[];
  for (final entry in entries) {
    final existingIndex = uniqueEntries.indexWhere(
      (candidate) => candidate.id == entry.id,
    );
    if (existingIndex >= 0) {
      uniqueEntries[existingIndex] = entry;
    } else {
      uniqueEntries.add(entry);
    }
  }
  return List<LocalMemoryEntry>.unmodifiable(uniqueEntries);
}

String? _stringValue(Object? value) {
  return value is String && value.isNotEmpty ? value : null;
}

bool _entryMatchesQuery(LocalMemoryEntry entry, String normalizedQuery) {
  final haystack = [
    entry.content,
    entry.kind,
    entry.scope,
    entry.status,
    entry.sourceType,
    entry.sensitivity,
  ].join(' ').toLowerCase();
  return haystack.contains(normalizedQuery);
}

String _stableId(String value) {
  final sanitized = value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
  return sanitized.isEmpty ? 'local' : sanitized;
}
