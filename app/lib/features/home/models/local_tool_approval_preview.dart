import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/local_pending_approval.dart';
import 'package:schemaplexai_desktop/features/settings/local_config_discovery.dart';
import 'package:schemaplexai_desktop/features/settings/local_tool_trust_store.dart';

List<LocalPendingApprovalSource> buildLocalToolApprovalSources({
  required LocalConfigDiscoverySnapshot discovery,
  required LocalToolTrustPreferences trustPreferences,
}) {
  final sources = <LocalPendingApprovalSource>[];

  for (final server in discovery.mcpServers) {
    final trustId = localMcpServerTrustId(server);
    final trusted = trustPreferences.trustedMcpServerIds.contains(trustId);
    sources.add(
      LocalPendingApprovalSource(
        id: 'mcp_tool_approval_${_stableId(trustId)}',
        kind: LocalPendingApprovalKind.mcpSkill,
        title: 'MCP tool approval preview',
        summary: trusted
            ? 'Trusted MCP server would require per-tool approval before execution.'
            : 'MCP server must be trusted locally before tool approval can be requested.',
        risk: _mcpRisk(server),
        source: 'Local MCP discovery',
        blockedResource: '${server.name} ${server.transport}',
        evidenceSummary: _mcpEvidence(server),
        statusLabel: trusted ? 'Approval preview' : 'Trust required',
      ),
    );
  }

  for (final skill in discovery.skills) {
    final trustId = localSkillTrustId(skill);
    final trusted = trustPreferences.trustedSkillIds.contains(trustId);
    sources.add(
      LocalPendingApprovalSource(
        id: 'skill_tool_approval_${_stableId(trustId)}',
        kind: LocalPendingApprovalKind.mcpSkill,
        title: 'Skill execution approval preview',
        summary: trusted
            ? 'Trusted Skill would require per-use approval before execution.'
            : 'Skill must be trusted locally before execution approval can be requested.',
        risk: RiskLevel.medium,
        source: 'Local Skill discovery',
        blockedResource: '${skill.name} Skill',
        evidenceSummary: 'Skill execution remains disabled in P2 preview mode.',
        statusLabel: trusted ? 'Approval preview' : 'Trust required',
      ),
    );
  }

  return List<LocalPendingApprovalSource>.unmodifiable(sources);
}

RiskLevel _mcpRisk(LocalDiscoveredMcpServer server) {
  return server.riskLabel.toLowerCase() == 'high'
      ? RiskLevel.high
      : RiskLevel.medium;
}

String _mcpEvidence(LocalDiscoveredMcpServer server) {
  if (server.toolCount <= 0) {
    return 'No declared tools; no live MCP discovery in P2';
  }
  return '${server.toolCount} declared tool(s); no live MCP discovery in P2';
}

String _stableId(String value) {
  final normalized = value.trim();
  if (normalized.isEmpty) {
    return 'empty';
  }
  final sanitized = normalized
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
  if (sanitized.isEmpty) {
    return normalized.hashCode.abs().toString();
  }
  return sanitized.length > 64 ? sanitized.substring(0, 64) : sanitized;
}
