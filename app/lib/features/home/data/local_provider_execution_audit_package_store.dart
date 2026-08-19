import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:schemaplexai_desktop/features/home/models/local_provider_execution_audit_package_preview.dart';

class LocalProviderExecutionAuditPackageRecord {
  const LocalProviderExecutionAuditPackageRecord({
    required this.id,
    required this.auditPackageId,
    required this.sourcePackageId,
    required this.statusLabel,
    required this.targetModelName,
    required this.modelDecision,
    required this.policyStatus,
    required this.projectId,
    required this.conversationId,
    required this.createdAt,
    required this.fields,
    required this.safetyBoundary,
  });

  final String id;
  final String auditPackageId;
  final String sourcePackageId;
  final String statusLabel;
  final String targetModelName;
  final String modelDecision;
  final String policyStatus;
  final String projectId;
  final String conversationId;
  final String createdAt;
  final List<LocalProviderExecutionAuditPackageField> fields;
  final String safetyBoundary;

  @override
  int get hashCode =>
      id.hashCode ^
      auditPackageId.hashCode ^
      sourcePackageId.hashCode ^
      statusLabel.hashCode ^
      targetModelName.hashCode ^
      modelDecision.hashCode ^
      policyStatus.hashCode ^
      projectId.hashCode ^
      conversationId.hashCode ^
      createdAt.hashCode ^
      Object.hashAll(fields.map(_fieldHash)) ^
      safetyBoundary.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LocalProviderExecutionAuditPackageRecord &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          auditPackageId == other.auditPackageId &&
          sourcePackageId == other.sourcePackageId &&
          statusLabel == other.statusLabel &&
          targetModelName == other.targetModelName &&
          modelDecision == other.modelDecision &&
          policyStatus == other.policyStatus &&
          projectId == other.projectId &&
          conversationId == other.conversationId &&
          createdAt == other.createdAt &&
          _fieldListsEqual(fields, other.fields) &&
          safetyBoundary == other.safetyBoundary;
}

class LocalProviderExecutionAuditPackageStore {
  const LocalProviderExecutionAuditPackageStore({this.filePath});

  final String? filePath;

  Future<List<LocalProviderExecutionAuditPackageRecord>> load() async {
    final file = _file();
    if (!await file.exists()) {
      return const <LocalProviderExecutionAuditPackageRecord>[];
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      return _recordsFromJson(decoded);
    } catch (error, stackTrace) {
      developer.log(
        'Unable to read local provider execution audit packages; using an empty ledger.',
        name: 'schemaplexai.provider_audits',
        error: error,
        stackTrace: stackTrace,
      );
      return const <LocalProviderExecutionAuditPackageRecord>[];
    }
  }

  Future<void> save(
    List<LocalProviderExecutionAuditPackageRecord> records,
  ) async {
    final file = _file();
    await file.parent.create(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    final payload = '${encoder.convert({
          'providerExecutionAudits': _uniqueRecords(records)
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

  Future<LocalProviderExecutionAuditPackageRecord> recordPreview({
    required LocalProviderExecutionAuditPackagePreview preview,
    required String projectId,
    required String conversationId,
    String? createdAt,
  }) async {
    final createdAtValue =
        createdAt ?? DateTime.now().toUtc().toIso8601String();
    final record = LocalProviderExecutionAuditPackageRecord(
      id: 'provider_execution_audit_${_stableId(preview.auditPackageId)}_${_stableId(createdAtValue)}',
      auditPackageId: preview.auditPackageId,
      sourcePackageId: preview.fieldByKey('sourcePackageId')?.value ?? '',
      statusLabel: preview.statusLabel,
      targetModelName: preview.targetModelName,
      modelDecision:
          preview.fieldByKey('modelDecision')?.value ?? 'Not recorded',
      policyStatus:
          preview.fieldByKey('policyStatus')?.value ?? preview.statusLabel,
      projectId: projectId,
      conversationId: conversationId,
      createdAt: createdAtValue,
      fields: _safeFields(preview.fields),
      safetyBoundary: preview.safetyBoundary,
    );
    final nextRecords = _uniqueRecords([...await load(), record]);
    await save(nextRecords);
    return record;
  }

  Future<Map<String, LocalProviderExecutionAuditPackageRecord>>
      latestByAuditPackageId() async {
    final records = await load();
    return Map<String, LocalProviderExecutionAuditPackageRecord>.unmodifiable({
      for (final record in records) record.auditPackageId: record,
    });
  }

  File _file() {
    final overridePath = filePath;
    if (overridePath != null && overridePath.trim().isNotEmpty) {
      return File(overridePath);
    }
    return File(
      '${_defaultConfigDirectory().path}/provider-execution-audits.json',
    );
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

List<LocalProviderExecutionAuditPackageRecord> _recordsFromJson(
  Object? decoded,
) {
  final Object? value;
  if (decoded is Map<String, Object?>) {
    value = decoded['providerExecutionAudits'];
  } else if (decoded is Map) {
    value = decoded['providerExecutionAudits'];
  } else {
    value = decoded;
  }
  if (value is! List) {
    return const <LocalProviderExecutionAuditPackageRecord>[];
  }
  return _uniqueRecords(
    value
        .map(_recordFromJson)
        .whereType<LocalProviderExecutionAuditPackageRecord>(),
  );
}

LocalProviderExecutionAuditPackageRecord? _recordFromJson(Object? value) {
  final Map<String, Object?> json;
  if (value is Map<String, Object?>) {
    json = value;
  } else if (value is Map) {
    json = value.map((key, value) => MapEntry(key.toString(), value));
  } else {
    return null;
  }

  final id = _stringValue(json['id']);
  final auditPackageId = _stringValue(json['auditPackageId']);
  final sourcePackageId = _stringValue(json['sourcePackageId']);
  final statusLabel = _stringValue(json['statusLabel']);
  final targetModelName = _stringValue(json['targetModelName']);
  final modelDecision = _stringValue(json['modelDecision']);
  final policyStatus = _stringValue(json['policyStatus']);
  final projectId = _stringValue(json['projectId']);
  final conversationId = _stringValue(json['conversationId']);
  final createdAt = _stringValue(json['createdAt']);
  final safetyBoundary = _stringValue(json['safetyBoundary']);
  if (id == null ||
      auditPackageId == null ||
      sourcePackageId == null ||
      statusLabel == null ||
      targetModelName == null ||
      modelDecision == null ||
      policyStatus == null ||
      projectId == null ||
      conversationId == null ||
      createdAt == null ||
      safetyBoundary == null) {
    return null;
  }

  return LocalProviderExecutionAuditPackageRecord(
    id: id,
    auditPackageId: auditPackageId,
    sourcePackageId: sourcePackageId,
    statusLabel: statusLabel,
    targetModelName: targetModelName,
    modelDecision: modelDecision,
    policyStatus: policyStatus,
    projectId: projectId,
    conversationId: conversationId,
    createdAt: createdAt,
    fields: _fieldsFromJson(json['fields']),
    safetyBoundary: safetyBoundary,
  );
}

Map<String, Object?> _recordToJson(
  LocalProviderExecutionAuditPackageRecord record,
) {
  return {
    'id': record.id,
    'auditPackageId': record.auditPackageId,
    'sourcePackageId': record.sourcePackageId,
    'statusLabel': record.statusLabel,
    'targetModelName': record.targetModelName,
    'modelDecision': record.modelDecision,
    'policyStatus': record.policyStatus,
    'projectId': record.projectId,
    'conversationId': record.conversationId,
    'createdAt': record.createdAt,
    'fields':
        _safeFields(record.fields).map(_fieldToJson).toList(growable: false),
    'safetyBoundary': record.safetyBoundary,
  };
}

List<LocalProviderExecutionAuditPackageField> _fieldsFromJson(Object? value) {
  if (value is! List) {
    return const <LocalProviderExecutionAuditPackageField>[];
  }
  return List<LocalProviderExecutionAuditPackageField>.unmodifiable(
    _safeFields(
      value
          .map(_fieldFromJson)
          .whereType<LocalProviderExecutionAuditPackageField>(),
    ),
  );
}

LocalProviderExecutionAuditPackageField? _fieldFromJson(Object? value) {
  final Map<String, Object?> json;
  if (value is Map<String, Object?>) {
    json = value;
  } else if (value is Map) {
    json = value.map((key, value) => MapEntry(key.toString(), value));
  } else {
    return null;
  }
  final key = _stringValue(json['key']);
  final label = _stringValue(json['label']);
  final fieldValue = _stringValue(json['value']);
  final source = _stringValue(json['source']);
  if (key == null || label == null || fieldValue == null || source == null) {
    return null;
  }
  return LocalProviderExecutionAuditPackageField(
    key: key,
    label: label,
    value: fieldValue,
    source: source,
  );
}

Map<String, Object?> _fieldToJson(
  LocalProviderExecutionAuditPackageField field,
) {
  return {
    'key': field.key,
    'label': field.label,
    'value': field.value,
    'source': field.source,
  };
}

List<LocalProviderExecutionAuditPackageRecord> _uniqueRecords(
  Iterable<LocalProviderExecutionAuditPackageRecord> records,
) {
  final uniqueRecords = <LocalProviderExecutionAuditPackageRecord>[];
  for (final record in records) {
    final existingIndex = uniqueRecords.indexWhere(
      (candidate) => candidate.auditPackageId == record.auditPackageId,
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
  return List<LocalProviderExecutionAuditPackageRecord>.unmodifiable(
    uniqueRecords,
  );
}

int _compareCreatedAt(
  LocalProviderExecutionAuditPackageRecord left,
  LocalProviderExecutionAuditPackageRecord right,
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

List<LocalProviderExecutionAuditPackageField> _safeFields(
  Iterable<LocalProviderExecutionAuditPackageField> fields,
) {
  return List<LocalProviderExecutionAuditPackageField>.unmodifiable(
    fields.where((field) => !_isSecretBearingKey(field.key)),
  );
}

bool _isSecretBearingKey(String key) {
  final normalized = key.toLowerCase();
  return normalized.contains('apikey') ||
      normalized.contains('baseurl') ||
      normalized.contains('headers') ||
      normalized.contains('auth') ||
      normalized.contains('env');
}

bool _fieldListsEqual(
  List<LocalProviderExecutionAuditPackageField> left,
  List<LocalProviderExecutionAuditPackageField> right,
) {
  if (left.length != right.length) {
    return false;
  }
  for (var index = 0; index < left.length; index += 1) {
    final leftField = left[index];
    final rightField = right[index];
    if (leftField.key != rightField.key ||
        leftField.label != rightField.label ||
        leftField.value != rightField.value ||
        leftField.source != rightField.source) {
      return false;
    }
  }
  return true;
}

int _fieldHash(LocalProviderExecutionAuditPackageField field) {
  return field.key.hashCode ^
      field.label.hashCode ^
      field.value.hashCode ^
      field.source.hashCode;
}

String? _stringValue(Object? value) {
  if (value is! String) {
    return null;
  }
  final normalized = value.trim();
  return normalized.isEmpty ? null : normalized;
}

String _stableId(String value) {
  final sanitized = value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
  if (sanitized.isEmpty) {
    return 'empty';
  }
  return sanitized.length > 64 ? sanitized.substring(0, 64) : sanitized;
}
