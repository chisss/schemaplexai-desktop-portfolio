import 'dart:convert';
import 'dart:io';

class LocalDiscoveredSkill {
  const LocalDiscoveredSkill({
    required this.name,
    required this.description,
    required this.path,
  });

  final String name;
  final String description;
  final String path;
}

class LocalDiscoveredMcpServer {
  const LocalDiscoveredMcpServer({
    required this.name,
    required this.transport,
    required this.commandLabel,
    required this.urlHost,
    required this.toolCount,
    required this.riskLabel,
    required this.sourcePath,
  });

  final String name;
  final String transport;
  final String? commandLabel;
  final String? urlHost;
  final int toolCount;
  final String riskLabel;
  final String sourcePath;
}

class LocalConfigDiscoverySnapshot {
  const LocalConfigDiscoverySnapshot({
    required this.sourceLabel,
    required this.rootPath,
    required this.installed,
    required this.currentProviders,
    required this.localProxyEnabled,
    required this.failoverEnabled,
    required this.skillStorageLocation,
    required this.databaseCatalogPresent,
    required this.skills,
    required this.mcpServers,
    required this.warnings,
  });

  final String sourceLabel;
  final String rootPath;
  final bool installed;
  final Map<String, String> currentProviders;
  final bool localProxyEnabled;
  final bool failoverEnabled;
  final String? skillStorageLocation;
  final bool databaseCatalogPresent;
  final List<LocalDiscoveredSkill> skills;
  final List<LocalDiscoveredMcpServer> mcpServers;
  final List<String> warnings;
}

class LocalConfigDiscovery {
  const LocalConfigDiscovery({this.rootPath});

  final String? rootPath;

  Future<LocalConfigDiscoverySnapshot> discover() async {
    final root = Directory(rootPath ?? _defaultCcSwitchRoot());
    final warnings = <String>[];
    final installed = root.existsSync();
    final settings = installed
        ? _readSafeSettings(File('${root.path}/settings.json'), warnings)
        : <String, Object?>{};
    final skillStorageLocation = _stringValue(settings['skillStorageLocation']);
    final skillRoot = Directory(
      skillStorageLocation != null && skillStorageLocation.isNotEmpty
          ? skillStorageLocation
          : '${root.path}/skills',
    );

    return LocalConfigDiscoverySnapshot(
      sourceLabel: 'cc-switch',
      rootPath: root.path,
      installed: installed,
      currentProviders: _currentProviders(settings),
      localProxyEnabled: settings['enableLocalProxy'] == true,
      failoverEnabled: settings['enableFailoverToggle'] == true,
      skillStorageLocation: skillStorageLocation,
      databaseCatalogPresent: File('${root.path}/cc-switch.db').existsSync(),
      skills: _discoverSkills(skillRoot, warnings),
      mcpServers: _discoverMcpServers(root, settings, warnings),
      warnings: List.unmodifiable(warnings),
    );
  }

  Map<String, Object?> _readSafeSettings(
    File file,
    List<String> warnings,
  ) {
    if (!file.existsSync()) {
      warnings.add('cc-switch settings.json not found.');
      return <String, Object?>{};
    }
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map<String, Object?>) {
        return decoded;
      }
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    } catch (_) {
      warnings.add('Unable to parse cc-switch settings.json.');
    }
    return <String, Object?>{};
  }

  Map<String, String> _currentProviders(Map<String, Object?> settings) {
    return Map.unmodifiable({
      if (_stringValue(settings['currentProviderClaude']) != null)
        'claude': _stringValue(settings['currentProviderClaude'])!,
      if (_stringValue(settings['currentProviderCodex']) != null)
        'codex': _stringValue(settings['currentProviderCodex'])!,
      if (_stringValue(settings['currentProviderGemini']) != null)
        'gemini': _stringValue(settings['currentProviderGemini'])!,
    });
  }

  List<LocalDiscoveredSkill> _discoverSkills(
    Directory skillRoot,
    List<String> warnings,
  ) {
    if (!skillRoot.existsSync()) {
      return const <LocalDiscoveredSkill>[];
    }
    final skills = <LocalDiscoveredSkill>[];
    for (final entity in skillRoot.listSync()) {
      if (entity is! Directory) {
        continue;
      }
      final skillFile = File('${entity.path}/SKILL.md');
      if (!skillFile.existsSync()) {
        continue;
      }
      try {
        final metadata = _readSkillMetadata(skillFile.readAsStringSync());
        skills.add(
          LocalDiscoveredSkill(
            name: metadata.name ?? _basename(entity.path),
            description: metadata.description ?? '',
            path: entity.path,
          ),
        );
      } catch (_) {
        warnings.add('Unable to parse skill metadata at ${skillFile.path}.');
      }
    }
    skills.sort((left, right) => left.name.compareTo(right.name));
    return List.unmodifiable(skills);
  }

  _SkillMetadata _readSkillMetadata(String content) {
    final lines = content.split('\n');
    if (lines.isEmpty || lines.first.trim() != '---') {
      return const _SkillMetadata();
    }
    String? name;
    String? description;
    for (final line in lines.skip(1)) {
      final trimmed = line.trim();
      if (trimmed == '---') {
        break;
      }
      final separator = trimmed.indexOf(':');
      if (separator <= 0) {
        continue;
      }
      final key = trimmed.substring(0, separator).trim();
      final value = trimmed.substring(separator + 1).trim();
      if (key == 'name' && value.isNotEmpty) {
        name = value;
      }
      if (key == 'description' && value.isNotEmpty) {
        description = value;
      }
    }
    return _SkillMetadata(name: name, description: description);
  }

  List<LocalDiscoveredMcpServer> _discoverMcpServers(
    Directory root,
    Map<String, Object?> settings,
    List<String> warnings,
  ) {
    final serversByName = <String, LocalDiscoveredMcpServer>{};
    _addMcpServersFromMap(
      settings['mcpServers'],
      '${root.path}/settings.json',
      serversByName,
    );

    for (final fileName in const ['mcp.json', 'mcp-servers.json']) {
      final file = File('${root.path}/$fileName');
      if (!file.existsSync()) {
        continue;
      }
      final decoded = _readMcpManifest(file, warnings);
      if (decoded == null) {
        continue;
      }
      _addMcpServersFromMap(
        decoded['mcpServers'] ?? decoded,
        file.path,
        serversByName,
      );
    }

    final servers = serversByName.values.toList()
      ..sort((left, right) => left.name.compareTo(right.name));
    return List.unmodifiable(servers);
  }

  Map<String, Object?>? _readMcpManifest(
    File file,
    List<String> warnings,
  ) {
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map<String, Object?>) {
        return decoded;
      }
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    } catch (_) {
      warnings.add('Unable to parse MCP manifest at ${file.path}.');
    }
    return null;
  }

  void _addMcpServersFromMap(
    Object? value,
    String sourcePath,
    Map<String, LocalDiscoveredMcpServer> serversByName,
  ) {
    if (value is! Map) {
      return;
    }
    for (final entry in value.entries) {
      final config = entry.value;
      if (config is! Map) {
        continue;
      }
      final normalizedConfig =
          config.map((key, value) => MapEntry(key.toString(), value));
      final fallbackName = entry.key.toString();
      final name = _stringValue(normalizedConfig['name']) ?? fallbackName;
      if (name.trim().isEmpty) {
        continue;
      }
      final commandLabel = _commandLabel(normalizedConfig);
      final url = _stringValue(normalizedConfig['url']) ??
          _stringValue(normalizedConfig['serverUrl']);
      final transport = _transportLabel(
        explicit: _stringValue(normalizedConfig['transport']) ??
            _stringValue(normalizedConfig['transportType']),
        commandLabel: commandLabel,
        url: url,
      );
      serversByName[name] = LocalDiscoveredMcpServer(
        name: name,
        transport: transport,
        commandLabel: commandLabel,
        urlHost: _urlHost(url),
        toolCount: _toolCount(normalizedConfig['tools']),
        riskLabel: _mcpRiskLabel(transport),
        sourcePath: sourcePath,
      );
    }
  }

  String _defaultCcSwitchRoot() {
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      return '$home/.cc-switch';
    }
    final userProfile = Platform.environment['USERPROFILE'];
    if (userProfile != null && userProfile.isNotEmpty) {
      return '$userProfile/.cc-switch';
    }
    return '${Directory.current.path}/.cc-switch';
  }
}

class _SkillMetadata {
  const _SkillMetadata({this.name, this.description});

  final String? name;
  final String? description;
}

String? _stringValue(Object? value) {
  if (value is String && value.trim().isNotEmpty) {
    return value.trim();
  }
  return null;
}

String? _commandLabel(Map<String, Object?> config) {
  final directCommand = _stringValue(config['command']);
  if (directCommand != null) {
    return _basename(directCommand);
  }
  final transportConfig = config['transportConfig'];
  if (transportConfig is Map) {
    final command = transportConfig['command'];
    if (command is List && command.isNotEmpty) {
      return _stringValue(command.first);
    }
    return _stringValue(command);
  }
  return null;
}

String _transportLabel({
  required String? explicit,
  required String? commandLabel,
  required String? url,
}) {
  final normalized = explicit?.trim().toLowerCase().replaceAll('-', '_');
  if (normalized == 'stdio') {
    return 'stdio';
  }
  if (normalized == 'sse') {
    return 'sse';
  }
  if (normalized == 'streamable_http' || normalized == 'http') {
    return 'http';
  }
  if (commandLabel != null) {
    return 'stdio';
  }
  final lowerUrl = url?.toLowerCase() ?? '';
  if (lowerUrl.contains('/sse')) {
    return 'sse';
  }
  if (lowerUrl.startsWith('http://') || lowerUrl.startsWith('https://')) {
    return 'http';
  }
  return 'unknown';
}

String? _urlHost(String? url) {
  if (url == null) {
    return null;
  }
  return Uri.tryParse(url)?.host;
}

int _toolCount(Object? value) {
  if (value is List) {
    return value
        .where(
          (tool) =>
              _stringValue(tool) != null ||
              (tool is Map && _stringValue(tool['name']) != null),
        )
        .length;
  }
  if (value is Map) {
    return value.length;
  }
  return 0;
}

String _mcpRiskLabel(String transport) {
  return switch (transport) {
    'stdio' => 'Medium',
    'http' || 'sse' => 'High',
    _ => 'Medium',
  };
}

String _basename(String path) {
  final normalized = path.replaceAll('\\', '/').replaceAll(RegExp('/+\$'), '');
  final parts = normalized.split('/').where((part) => part.isNotEmpty).toList();
  if (parts.isEmpty) {
    return path;
  }
  return parts.last;
}
