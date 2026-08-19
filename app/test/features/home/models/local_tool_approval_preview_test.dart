import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/local_pending_approval.dart';
import 'package:schemaplexai_desktop/features/home/models/local_tool_approval_preview.dart';
import 'package:schemaplexai_desktop/features/settings/local_config_discovery.dart';
import 'package:schemaplexai_desktop/features/settings/local_tool_trust_store.dart';

void main() {
  test('builds untrusted MCP and Skill approval request previews', () {
    final sources = buildLocalToolApprovalSources(
      discovery: _discovery(),
      trustPreferences: LocalToolTrustPreferences.empty(),
    );

    expect(sources, hasLength(3));
    expect(sources.map((source) => source.kind).toSet(),
        {LocalPendingApprovalKind.mcpSkill});
    expect(sources.map((source) => source.statusLabel).toSet(),
        {'Trust required'});
    expect(
      sources.singleWhere((source) => source.blockedResource == 'figma sse')
        ..risk,
      isA<LocalPendingApprovalSource>(),
    );
    expect(
      sources
          .singleWhere((source) => source.blockedResource == 'figma sse')
          .risk,
      RiskLevel.high,
    );
    expect(
      sources
          .singleWhere((source) => source.blockedResource == 'filesystem stdio')
          .evidenceSummary,
      '2 declared tool(s); no live MCP discovery in P2',
    );
    expect(
      sources.singleWhere((source) => source.blockedResource == 'review Skill')
        ..source,
      isA<LocalPendingApprovalSource>(),
    );
    expect(
      sources
          .singleWhere((source) => source.blockedResource == 'review Skill')
          .source,
      'Local Skill discovery',
    );
  });

  test('marks trusted MCP and Skill rows as approval previews', () {
    final discovery = _discovery();
    final sources = buildLocalToolApprovalSources(
      discovery: discovery,
      trustPreferences: LocalToolTrustPreferences(
        trustedMcpServerIds: {
          localMcpServerTrustId(discovery.mcpServers.first),
        },
        trustedSkillIds: {
          localSkillTrustId(discovery.skills.single),
        },
      ),
    );

    final filesystem = sources.singleWhere(
      (source) => source.blockedResource == 'filesystem stdio',
    );
    final review = sources.singleWhere(
      (source) => source.blockedResource == 'review Skill',
    );
    final figma = sources.singleWhere(
      (source) => source.blockedResource == 'figma sse',
    );

    expect(filesystem.statusLabel, 'Approval preview');
    expect(filesystem.title, 'MCP tool approval preview');
    expect(filesystem.summary,
        'Trusted MCP server would require per-tool approval before execution.');
    expect(review.statusLabel, 'Approval preview');
    expect(review.title, 'Skill execution approval preview');
    expect(review.evidenceSummary,
        'Skill execution remains disabled in P2 preview mode.');
    expect(figma.statusLabel, 'Trust required');
    expect(sources.map((source) => source.id).toSet(), hasLength(3));
  });
}

LocalConfigDiscoverySnapshot _discovery() {
  return const LocalConfigDiscoverySnapshot(
    sourceLabel: 'cc-switch',
    rootPath: '/workspace/.cc-switch',
    installed: true,
    currentProviders: {},
    localProxyEnabled: false,
    failoverEnabled: false,
    skillStorageLocation: '/workspace/skills',
    databaseCatalogPresent: false,
    skills: [
      LocalDiscoveredSkill(
        name: 'review',
        description: 'Review code changes before landing.',
        path: '/workspace/skills/review',
      ),
    ],
    mcpServers: [
      LocalDiscoveredMcpServer(
        name: 'filesystem',
        transport: 'stdio',
        commandLabel: 'npx',
        urlHost: null,
        toolCount: 2,
        riskLabel: 'Medium',
        sourcePath: '/workspace/mcp.json',
      ),
      LocalDiscoveredMcpServer(
        name: 'figma',
        transport: 'sse',
        commandLabel: null,
        urlHost: 'mcp.figma.com',
        toolCount: 1,
        riskLabel: 'High',
        sourcePath: '/workspace/mcp.json',
      ),
    ],
    warnings: [],
  );
}
