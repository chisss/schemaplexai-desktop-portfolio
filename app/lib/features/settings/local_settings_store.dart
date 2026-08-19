import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

class LocalSettingsPreferences {
  const LocalSettingsPreferences({
    required this.modelProvider,
    required this.reasoningEffort,
    required this.riskThreshold,
    required this.inlineExecution,
    required this.bridgeFallback,
    required this.requireFileApproval,
    required this.requireShellApproval,
    required this.requireSqlApproval,
    required this.enableIndexing,
    required this.enableTelemetry,
    required this.disabledModelIds,
  }) : assert(
          reasoningEffort == 'low' ||
              reasoningEffort == 'medium' ||
              reasoningEffort == 'high',
          'reasoningEffort must be low, medium, or high',
        );

  factory LocalSettingsPreferences.defaults() {
    return const LocalSettingsPreferences(
      modelProvider: 'model-gpt-41',
      reasoningEffort: 'medium',
      riskThreshold: 'Medium and above',
      inlineExecution: true,
      bridgeFallback: true,
      requireFileApproval: true,
      requireShellApproval: true,
      requireSqlApproval: true,
      enableIndexing: true,
      enableTelemetry: false,
      disabledModelIds: <String>{},
    );
  }

  factory LocalSettingsPreferences.fromJson(Map<String, Object?> json) {
    final defaults = LocalSettingsPreferences.defaults();
    return LocalSettingsPreferences(
      modelProvider:
          _stringValue(json['modelProvider'], defaults.modelProvider),
      reasoningEffort: _reasoningEffortValue(
        json['reasoningEffort'],
        defaults.reasoningEffort,
      ),
      riskThreshold:
          _stringValue(json['riskThreshold'], defaults.riskThreshold),
      inlineExecution:
          _boolValue(json['inlineExecution'], defaults.inlineExecution),
      bridgeFallback:
          _boolValue(json['bridgeFallback'], defaults.bridgeFallback),
      requireFileApproval:
          _boolValue(json['requireFileApproval'], defaults.requireFileApproval),
      requireShellApproval: _boolValue(
          json['requireShellApproval'], defaults.requireShellApproval),
      requireSqlApproval:
          _boolValue(json['requireSqlApproval'], defaults.requireSqlApproval),
      enableIndexing:
          _boolValue(json['enableIndexing'], defaults.enableIndexing),
      enableTelemetry:
          _boolValue(json['enableTelemetry'], defaults.enableTelemetry),
      disabledModelIds:
          _stringSetValue(json['disabledModelIds'], defaults.disabledModelIds),
    );
  }

  final String modelProvider;
  final String reasoningEffort;
  final String riskThreshold;
  final bool inlineExecution;
  final bool bridgeFallback;
  final bool requireFileApproval;
  final bool requireShellApproval;
  final bool requireSqlApproval;
  final bool enableIndexing;
  final bool enableTelemetry;
  final Set<String> disabledModelIds;

  Map<String, Object?> toJson() {
    return {
      'modelProvider': modelProvider,
      'reasoningEffort': reasoningEffort,
      'riskThreshold': riskThreshold,
      'inlineExecution': inlineExecution,
      'bridgeFallback': bridgeFallback,
      'requireFileApproval': requireFileApproval,
      'requireShellApproval': requireShellApproval,
      'requireSqlApproval': requireSqlApproval,
      'enableIndexing': enableIndexing,
      'enableTelemetry': enableTelemetry,
      'disabledModelIds': disabledModelIds.toList()..sort(),
    };
  }
}

class LocalSettingsStore {
  const LocalSettingsStore({this.filePath});

  final String? filePath;

  Future<LocalSettingsPreferences> load() {
    final file = _file();
    if (!file.existsSync()) {
      return Future.value(LocalSettingsPreferences.defaults());
    }
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map<String, Object?>) {
        return Future.value(LocalSettingsPreferences.fromJson(decoded));
      }
      if (decoded is Map) {
        return Future.value(
          LocalSettingsPreferences.fromJson(
            decoded.map((key, value) => MapEntry(key.toString(), value)),
          ),
        );
      }
    } catch (error, stackTrace) {
      developer.log(
        'Unable to read local settings; using defaults.',
        name: 'schemaplexai.settings',
        error: error,
        stackTrace: stackTrace,
      );
      return Future.value(LocalSettingsPreferences.defaults());
    }
    return Future.value(LocalSettingsPreferences.defaults());
  }

  Future<void> save(LocalSettingsPreferences preferences) {
    final file = _file();
    file.parent.createSync(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    file.writeAsStringSync('${encoder.convert(preferences.toJson())}\n');
    return Future<void>.value();
  }

  File _file() {
    final overridePath = filePath;
    if (overridePath != null && overridePath.trim().isNotEmpty) {
      return File(overridePath);
    }
    return File('${_defaultConfigDirectory().path}/settings.json');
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

String _stringValue(Object? value, String fallback) {
  return value is String && value.isNotEmpty ? value : fallback;
}

bool _boolValue(Object? value, bool fallback) {
  return value is bool ? value : fallback;
}

Set<String> _stringSetValue(Object? value, Set<String> fallback) {
  if (value is List) {
    return Set.unmodifiable(
      value.whereType<String>().where((item) => item.isNotEmpty),
    );
  }
  return fallback;
}

String _reasoningEffortValue(Object? value, String fallback) {
  final effort = _stringValue(value, fallback).trim().toLowerCase();
  return switch (effort) {
    'low' || 'medium' || 'high' => effort,
    _ => fallback,
  };
}
