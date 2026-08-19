import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:schemaplexai_desktop/features/home/models/local_pending_approval.dart';

enum LocalApprovalDecision { approved, rejected }

class LocalApprovalDecisionRecord {
  const LocalApprovalDecisionRecord({
    required this.id,
    required this.approvalItemId,
    required this.kind,
    required this.title,
    required this.blockedResource,
    required this.decision,
    required this.reason,
    required this.decidedBy,
    required this.projectId,
    required this.conversationId,
    required this.createdAt,
    required this.source,
  });

  final String id;
  final String approvalItemId;
  final LocalPendingApprovalKind kind;
  final String title;
  final String blockedResource;
  final LocalApprovalDecision decision;
  final String reason;
  final String decidedBy;
  final String projectId;
  final String conversationId;
  final String createdAt;
  final String source;

  @override
  int get hashCode =>
      id.hashCode ^
      approvalItemId.hashCode ^
      kind.hashCode ^
      title.hashCode ^
      blockedResource.hashCode ^
      decision.hashCode ^
      reason.hashCode ^
      decidedBy.hashCode ^
      projectId.hashCode ^
      conversationId.hashCode ^
      createdAt.hashCode ^
      source.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LocalApprovalDecisionRecord &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          approvalItemId == other.approvalItemId &&
          kind == other.kind &&
          title == other.title &&
          blockedResource == other.blockedResource &&
          decision == other.decision &&
          reason == other.reason &&
          decidedBy == other.decidedBy &&
          projectId == other.projectId &&
          conversationId == other.conversationId &&
          createdAt == other.createdAt &&
          source == other.source;
}

class LocalApprovalDecisionStore {
  const LocalApprovalDecisionStore({this.filePath});

  static final Map<String, Future<void>> _fileQueues = {};

  final String? filePath;

  Future<List<LocalApprovalDecisionRecord>> load() async {
    final file = _file();
    if (!await file.exists()) {
      return const <LocalApprovalDecisionRecord>[];
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      return _recordsFromJson(decoded);
    } catch (error, stackTrace) {
      developer.log(
        'Unable to read local approval decisions; using an empty ledger.',
        name: 'schemaplexai.approvals',
        error: error,
        stackTrace: stackTrace,
      );
      return const <LocalApprovalDecisionRecord>[];
    }
  }

  Future<void> save(List<LocalApprovalDecisionRecord> records) async {
    await _withFileQueue(() => _saveUnlocked(records));
  }

  Future<void> _saveUnlocked(List<LocalApprovalDecisionRecord> records) async {
    final file = _file();
    await file.parent.create(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    final payload = '${encoder.convert({
          'approvals': _uniqueRecords(records)
              .map(_recordToJson)
              .toList(growable: false),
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

  Future<LocalApprovalDecisionRecord> recordDecision({
    required LocalPendingApprovalItem item,
    required LocalApprovalDecision decision,
    required String projectId,
    required String conversationId,
    String reason = '',
    String decidedBy = 'local-user',
    String? createdAt,
  }) async {
    return _withFileQueue(() async {
      final createdAtValue =
          createdAt ?? DateTime.now().toUtc().toIso8601String();
      final record = LocalApprovalDecisionRecord(
        id: 'approval_decision_${_stableId(item.id)}_${_stableId(createdAtValue)}',
        approvalItemId: item.id,
        kind: item.kind,
        title: item.title,
        blockedResource: item.blockedResource,
        decision: decision,
        reason: reason,
        decidedBy: decidedBy,
        projectId: projectId,
        conversationId: conversationId,
        createdAt: createdAtValue,
        source: item.source,
      );
      await _saveUnlocked([...await load(), record]);
      return record;
    });
  }

  Future<Map<String, LocalApprovalDecisionRecord>>
      latestByApprovalItemId() async {
    final records = await load();
    return Map<String, LocalApprovalDecisionRecord>.unmodifiable({
      for (final record in records) record.approvalItemId: record,
    });
  }

  File _file() {
    final overridePath = filePath;
    if (overridePath != null && overridePath.trim().isNotEmpty) {
      return File(overridePath);
    }
    return File('${_defaultConfigDirectory().path}/approvals.json');
  }

  Future<T> _withFileQueue<T>(Future<T> Function() action) async {
    final path = _file().path;
    final previous = _fileQueues[path] ?? Future<void>.value();
    final completer = Completer<void>();
    final next = previous.then(
      (_) => completer.future,
      onError: (_) => completer.future,
    );
    _fileQueues[path] = next;
    try {
      await previous.catchError((_) {});
      return await action();
    } finally {
      completer.complete();
      if (identical(_fileQueues[path], next)) {
        _fileQueues.remove(path);
      }
    }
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

String localApprovalDecisionLabel(LocalApprovalDecision decision) {
  return switch (decision) {
    LocalApprovalDecision.approved => 'Approved locally',
    LocalApprovalDecision.rejected => 'Rejected locally',
  };
}

List<LocalApprovalDecisionRecord> _recordsFromJson(Object? decoded) {
  final Object? value;
  if (decoded is Map<String, Object?>) {
    value = decoded['approvals'];
  } else if (decoded is Map) {
    value = decoded['approvals'];
  } else {
    value = decoded;
  }
  if (value is! List) {
    return const <LocalApprovalDecisionRecord>[];
  }
  return _uniqueRecords(
    value.map(_recordFromJson).whereType<LocalApprovalDecisionRecord>(),
  );
}

LocalApprovalDecisionRecord? _recordFromJson(Object? value) {
  final Map<String, Object?> json;
  if (value is Map<String, Object?>) {
    json = value;
  } else if (value is Map) {
    json = value.map((key, value) => MapEntry(key.toString(), value));
  } else {
    return null;
  }

  final id = _stringValue(json['id']);
  final approvalItemId = _stringValue(json['approvalItemId']);
  final kind = _kindValue(json['kind']);
  final title = _stringValue(json['title']);
  final blockedResource = _stringValue(json['blockedResource']);
  final decision = _decisionValue(json['decision']);
  final decidedBy = _stringValue(json['decidedBy']);
  final projectId = _stringValue(json['projectId']);
  final conversationId = _stringValue(json['conversationId']);
  final createdAt = _stringValue(json['createdAt']);
  final source = _stringValue(json['source']);
  if (id == null ||
      approvalItemId == null ||
      kind == null ||
      title == null ||
      blockedResource == null ||
      decision == null ||
      decidedBy == null ||
      projectId == null ||
      conversationId == null ||
      createdAt == null ||
      source == null) {
    return null;
  }

  return LocalApprovalDecisionRecord(
    id: id,
    approvalItemId: approvalItemId,
    kind: kind,
    title: title,
    blockedResource: blockedResource,
    decision: decision,
    reason: _stringValue(json['reason']) ?? '',
    decidedBy: decidedBy,
    projectId: projectId,
    conversationId: conversationId,
    createdAt: createdAt,
    source: source,
  );
}

Map<String, Object?> _recordToJson(LocalApprovalDecisionRecord record) {
  return {
    'id': record.id,
    'approvalItemId': record.approvalItemId,
    'kind': record.kind.name,
    'title': record.title,
    'blockedResource': record.blockedResource,
    'decision': record.decision.name,
    'reason': record.reason,
    'decidedBy': record.decidedBy,
    'projectId': record.projectId,
    'conversationId': record.conversationId,
    'createdAt': record.createdAt,
    'source': record.source,
  };
}

List<LocalApprovalDecisionRecord> _uniqueRecords(
  Iterable<LocalApprovalDecisionRecord> records,
) {
  final uniqueRecords = <LocalApprovalDecisionRecord>[];
  for (final record in records) {
    final existingIndex = uniqueRecords.indexWhere(
      (candidate) => candidate.approvalItemId == record.approvalItemId,
    );
    if (existingIndex >= 0) {
      final existingRecord = uniqueRecords[existingIndex];
      if (_compareCreatedAt(existingRecord, record) <= 0) {
        uniqueRecords[existingIndex] = record;
      }
    } else {
      uniqueRecords.add(record);
    }
  }
  uniqueRecords.sort(_compareCreatedAt);
  return List<LocalApprovalDecisionRecord>.unmodifiable(uniqueRecords);
}

int _compareCreatedAt(
  LocalApprovalDecisionRecord left,
  LocalApprovalDecisionRecord right,
) {
  final leftDate = DateTime.tryParse(left.createdAt);
  final rightDate = DateTime.tryParse(right.createdAt);
  if (leftDate != null && rightDate != null) {
    return leftDate.toUtc().compareTo(rightDate.toUtc());
  }
  if (leftDate != null) {
    return 1;
  }
  if (rightDate != null) {
    return -1;
  }
  return left.createdAt.compareTo(right.createdAt);
}

String? _stringValue(Object? value) {
  return value is String && value.isNotEmpty ? value : null;
}

LocalApprovalDecision? _decisionValue(Object? value) {
  final raw = _stringValue(value);
  if (raw == null) {
    return null;
  }
  for (final decision in LocalApprovalDecision.values) {
    if (decision.name == raw) {
      return decision;
    }
  }
  return null;
}

LocalPendingApprovalKind? _kindValue(Object? value) {
  final raw = _stringValue(value);
  if (raw == null) {
    return null;
  }
  for (final kind in LocalPendingApprovalKind.values) {
    if (kind.name == raw) {
      return kind;
    }
  }
  return null;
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
