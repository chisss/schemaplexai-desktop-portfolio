import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:schemaplexai_desktop/features/settings/local_config_discovery.dart';

class LocalToolTrustPreferences {
  const LocalToolTrustPreferences({
    required this.trustedMcpServerIds,
    required this.trustedSkillIds,
  });

  factory LocalToolTrustPreferences.empty() {
    return const LocalToolTrustPreferences(
      trustedMcpServerIds: <String>{},
      trustedSkillIds: <String>{},
    );
  }

  factory LocalToolTrustPreferences.fromJson(Map<String, Object?> json) {
    return LocalToolTrustPreferences(
      trustedMcpServerIds: _stringSetValue(json['trustedMcpServerIds']),
      trustedSkillIds: _stringSetValue(json['trustedSkillIds']),
    );
  }

  final Set<String> trustedMcpServerIds;
  final Set<String> trustedSkillIds;

  Map<String, Object?> toJson() {
    return {
      'trustedMcpServerIds': trustedMcpServerIds.toList()..sort(),
      'trustedSkillIds': trustedSkillIds.toList()..sort(),
    };
  }

  LocalToolTrustPreferences copyWith({
    Set<String>? trustedMcpServerIds,
    Set<String>? trustedSkillIds,
  }) {
    return LocalToolTrustPreferences(
      trustedMcpServerIds:
          Set.unmodifiable(trustedMcpServerIds ?? this.trustedMcpServerIds),
      trustedSkillIds:
          Set.unmodifiable(trustedSkillIds ?? this.trustedSkillIds),
    );
  }
}

class LocalToolTrustStore {
  const LocalToolTrustStore({this.filePath});

  final String? filePath;

  Future<LocalToolTrustPreferences> load() {
    final file = _file();
    if (!file.existsSync()) {
      return Future.value(LocalToolTrustPreferences.empty());
    }
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map<String, Object?>) {
        return Future.value(LocalToolTrustPreferences.fromJson(decoded));
      }
      if (decoded is Map) {
        return Future.value(
          LocalToolTrustPreferences.fromJson(
            decoded.map((key, value) => MapEntry(key.toString(), value)),
          ),
        );
      }
    } catch (error, stackTrace) {
      developer.log(
        'Unable to read local tool trust; using empty trust preferences.',
        name: 'schemaplexai.tool_trust',
        error: error,
        stackTrace: stackTrace,
      );
    }
    return Future.value(LocalToolTrustPreferences.empty());
  }

  Future<void> save(LocalToolTrustPreferences preferences) {
    final file = _file();
    file.parent.createSync(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    file.writeAsStringSync('${encoder.convert(preferences.toJson())}\n');
    return Future<void>.value();
  }

  Future<LocalToolTrustPreferences> setMcpServerTrusted(
    String id,
    bool trusted,
  ) async {
    final preferences = await load();
    final nextIds = {...preferences.trustedMcpServerIds};
    if (trusted) {
      nextIds.add(id);
    } else {
      nextIds.remove(id);
    }
    final nextPreferences = preferences.copyWith(
      trustedMcpServerIds: nextIds,
    );
    await save(nextPreferences);
    return nextPreferences;
  }

  Future<LocalToolTrustPreferences> setSkillTrusted(
    String id,
    bool trusted,
  ) async {
    final preferences = await load();
    final nextIds = {...preferences.trustedSkillIds};
    if (trusted) {
      nextIds.add(id);
    } else {
      nextIds.remove(id);
    }
    final nextPreferences = preferences.copyWith(
      trustedSkillIds: nextIds,
    );
    await save(nextPreferences);
    return nextPreferences;
  }

  File _file() {
    final overridePath = filePath;
    if (overridePath != null && overridePath.trim().isNotEmpty) {
      return File(overridePath);
    }
    return File('${_defaultConfigDirectory().path}/tool-trust.json');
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

String localMcpServerTrustId(LocalDiscoveredMcpServer server) {
  return 'mcp|${server.name}|${server.sourcePath}';
}

String localSkillTrustId(LocalDiscoveredSkill skill) {
  return 'skill|${skill.name}|${skill.path}';
}

Set<String> _stringSetValue(Object? value) {
  if (value is List) {
    return Set.unmodifiable(
      value.whereType<String>().where((item) => item.isNotEmpty),
    );
  }
  return const <String>{};
}
