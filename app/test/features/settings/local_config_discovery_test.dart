import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/settings/local_config_discovery.dart';

void main() {
  test('discovers cc-switch settings and local skill metadata', () async {
    final root = await Directory.systemTemp.createTemp('cc-switch-discovery-');
    addTearDown(() => root.delete(recursive: true));

    await File('${root.path}/settings.json').writeAsString('''
{
  "currentProviderClaude": "anthropic-main",
  "currentProviderCodex": "openai-codex",
  "currentProviderGemini": "gemini-lab",
  "enableLocalProxy": true,
  "enableFailoverToggle": true,
  "skillStorageLocation": "${root.path}/skills"
}
''');
    await Directory('${root.path}/skills/review').create(recursive: true);
    await File('${root.path}/skills/review/SKILL.md').writeAsString('''
---
name: review
description: Review code changes before landing.
---
''');
    await Directory('${root.path}/skills/test-cases').create(recursive: true);
    await File('${root.path}/skills/test-cases/SKILL.md').writeAsString('''
---
name: test-cases
description: Generate regression test cases.
---
''');
    await File('${root.path}/cc-switch.db').writeAsString('not-opened-in-p2');
    await File('${root.path}/mcp.json').writeAsString('''
{
  "mcpServers": {
    "filesystem": {
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-filesystem", "/workspace"],
      "tools": ["read_file", "list_directory"]
    },
    "figma": {
      "url": "https://mcp.figma.com/sse",
      "transport": "sse",
      "tools": [{"name": "get_file"}]
    }
  }
}
''');

    final snapshot = await LocalConfigDiscovery(rootPath: root.path).discover();

    expect(snapshot.sourceLabel, 'cc-switch');
    expect(snapshot.currentProviders['claude'], 'anthropic-main');
    expect(snapshot.currentProviders['codex'], 'openai-codex');
    expect(snapshot.currentProviders['gemini'], 'gemini-lab');
    expect(snapshot.localProxyEnabled, isTrue);
    expect(snapshot.failoverEnabled, isTrue);
    expect(snapshot.databaseCatalogPresent, isTrue);
    expect(snapshot.skills.map((skill) => skill.name), [
      'review',
      'test-cases',
    ]);
    expect(snapshot.mcpServers.map((server) => server.name), [
      'figma',
      'filesystem',
    ]);
    expect(snapshot.mcpServers.first.transport, 'sse');
    expect(snapshot.mcpServers.first.riskLabel, 'High');
    expect(snapshot.mcpServers.last.transport, 'stdio');
    expect(snapshot.mcpServers.last.commandLabel, 'npx');
    expect(snapshot.mcpServers.last.toolCount, 2);
    expect(snapshot.mcpServers.last.riskLabel, 'Medium');
  });

  test('labels unknown MCP transport as medium risk', () async {
    final root = await Directory.systemTemp.createTemp('cc-switch-discovery-');
    addTearDown(() => root.delete(recursive: true));
    await File('${root.path}/settings.json').writeAsString('{}');
    await File('${root.path}/mcp.json').writeAsString('''
{
  "mcpServers": {
    "mystery": {
      "transport": "local_bridge"
    }
  }
}
''');

    final snapshot = await LocalConfigDiscovery(rootPath: root.path).discover();

    expect(snapshot.mcpServers.single.name, 'mystery');
    expect(snapshot.mcpServers.single.transport, 'unknown');
    expect(snapshot.mcpServers.single.riskLabel, 'Medium');
  });
}
