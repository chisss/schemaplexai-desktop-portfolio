import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/settings/local_config_discovery.dart';
import 'package:schemaplexai_desktop/features/settings/local_tool_trust_store.dart';

void main() {
  test('defaults to empty local tool trust preferences', () async {
    final root = await Directory.systemTemp.createTemp('tool-trust-store-');
    addTearDown(() => root.delete(recursive: true));
    final store = LocalToolTrustStore(filePath: '${root.path}/tool-trust.json');

    final preferences = await store.load();

    expect(preferences.trustedMcpServerIds, isEmpty);
    expect(preferences.trustedSkillIds, isEmpty);
  });

  test('round trips MCP and Skill trust preferences', () async {
    final root = await Directory.systemTemp.createTemp('tool-trust-store-');
    addTearDown(() => root.delete(recursive: true));
    final store = LocalToolTrustStore(filePath: '${root.path}/tool-trust.json');

    await store.save(
      const LocalToolTrustPreferences(
        trustedMcpServerIds: {'mcp|filesystem|/workspace/mcp.json'},
        trustedSkillIds: {'skill|review|/workspace/skills/review'},
      ),
    );

    final preferences = await store.load();

    expect(preferences.trustedMcpServerIds,
        {'mcp|filesystem|/workspace/mcp.json'});
    expect(
        preferences.trustedSkillIds, {'skill|review|/workspace/skills/review'});
  });

  test('toggles individual MCP and Skill trust entries', () async {
    final root = await Directory.systemTemp.createTemp('tool-trust-store-');
    addTearDown(() => root.delete(recursive: true));
    final store = LocalToolTrustStore(filePath: '${root.path}/tool-trust.json');
    const mcpId = 'mcp|filesystem|/workspace/mcp.json';
    const skillId = 'skill|review|/workspace/skills/review';

    await store.setMcpServerTrusted(mcpId, true);
    await store.setSkillTrusted(skillId, true);

    var preferences = await store.load();
    expect(preferences.trustedMcpServerIds, {mcpId});
    expect(preferences.trustedSkillIds, {skillId});

    await store.setMcpServerTrusted(mcpId, false);
    await store.setSkillTrusted(skillId, false);

    preferences = await store.load();
    expect(preferences.trustedMcpServerIds, isEmpty);
    expect(preferences.trustedSkillIds, isEmpty);
  });

  test('falls back to empty preferences when trust JSON is invalid', () async {
    final root = await Directory.systemTemp.createTemp('tool-trust-store-');
    addTearDown(() => root.delete(recursive: true));
    final file = File('${root.path}/tool-trust.json');
    await file.writeAsString('{not json');
    final store = LocalToolTrustStore(filePath: file.path);

    final preferences = await store.load();

    expect(preferences.trustedMcpServerIds, isEmpty);
    expect(preferences.trustedSkillIds, isEmpty);
  });

  test('derives stable local trust ids from discovered tools', () {
    const server = LocalDiscoveredMcpServer(
      name: 'filesystem',
      transport: 'stdio',
      commandLabel: 'npx',
      urlHost: null,
      toolCount: 2,
      riskLabel: 'Medium',
      sourcePath: '/workspace/mcp.json',
    );
    const skill = LocalDiscoveredSkill(
      name: 'review',
      description: 'Review code changes before landing.',
      path: '/workspace/skills/review',
    );

    expect(localMcpServerTrustId(server), 'mcp|filesystem|/workspace/mcp.json');
    expect(localSkillTrustId(skill), 'skill|review|/workspace/skills/review');
  });
}
