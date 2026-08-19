import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';

enum LocalPendingApprovalKind {
  fileWrite,
  shellTest,
  sqlWrite,
  mcpSkill,
  modelRequest,
  modelConfig,
  memory,
  legacy,
}

class LocalPendingApprovalItem {
  const LocalPendingApprovalItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.summary,
    required this.statusLabel,
    required this.risk,
    required this.source,
    required this.blockedResource,
    required this.evidenceSummary,
    this.previewOnly = true,
  });

  final String id;
  final LocalPendingApprovalKind kind;
  final String title;
  final String summary;
  final String statusLabel;
  final RiskLevel risk;
  final String source;
  final String blockedResource;
  final String evidenceSummary;
  final bool previewOnly;
}

class LocalPendingApprovalSource {
  const LocalPendingApprovalSource({
    required this.id,
    required this.kind,
    required this.title,
    required this.summary,
    required this.risk,
    required this.source,
    required this.blockedResource,
    required this.evidenceSummary,
    required this.statusLabel,
  });

  final String id;
  final LocalPendingApprovalKind kind;
  final String title;
  final String summary;
  final RiskLevel risk;
  final String source;
  final String blockedResource;
  final String evidenceSummary;
  final String statusLabel;
}

List<LocalPendingApprovalItem> buildLocalPendingApprovalItems({
  required HomeSnapshot homeSnapshot,
  DiffPreviewSnapshot? diff,
  TestCommandExecutionPlan? testPlan,
  Text2SqlDraftSnapshot? sqlDraft,
  List<LocalPendingApprovalSource> localPolicySources = const [],
}) {
  final items = <LocalPendingApprovalItem>[];

  if (diff != null &&
      diff.approvalRequired &&
      diff.approvalStatus == DiffApprovalStatus.pending) {
    items.add(
      LocalPendingApprovalItem(
        id: localFileWriteApprovalItemId(diff),
        kind: LocalPendingApprovalKind.fileWrite,
        title: 'File write approval',
        summary: diff.summary,
        statusLabel: 'Waiting',
        risk: diff.riskLevel,
        source: 'DiffPreview',
        blockedResource: _diffBlockedResource(diff),
        evidenceSummary:
            '${diff.files.length} file(s), +${diff.totalAdditions}/-${diff.totalDeletions}',
      ),
    );
  }

  if (testPlan != null && testPlan.approvalRequired) {
    items.add(
      LocalPendingApprovalItem(
        id: localShellTestApprovalItemId(testPlan),
        kind: LocalPendingApprovalKind.shellTest,
        title: 'Test command approval',
        summary: testPlan.reason,
        statusLabel: 'Waiting',
        risk: testPlan.riskLevel,
        source: 'TestCommandPlan',
        blockedResource: testPlan.normalizedCommand.isEmpty
            ? testPlan.command
            : testPlan.normalizedCommand,
        evidenceSummary: testPlan.workingDirectory,
      ),
    );
  }

  if (sqlDraft != null && _requiresSqlApproval(sqlDraft)) {
    items.add(
      LocalPendingApprovalItem(
        id: 'sql_write_${sqlDraft.draftId}',
        kind: LocalPendingApprovalKind.sqlWrite,
        title: 'SQL write review',
        summary: sqlDraft.explanation,
        statusLabel: sqlDraft.status == Text2SqlDraftStatus.blocked
            ? 'Blocked'
            : 'Review',
        risk: sqlDraft.riskLevel,
        source: 'Text2SQL',
        blockedResource: sqlDraft.referencedTables.isEmpty
            ? 'SQL draft'
            : sqlDraft.referencedTables.join(', '),
        evidenceSummary: sqlDraft.warnings.isEmpty
            ? 'Local SQL risk policy'
            : sqlDraft.warnings.join('; '),
      ),
    );
  }

  final localPolicySourceIds = <String>{};
  for (final source in localPolicySources) {
    if (!localPolicySourceIds.add(source.id)) {
      continue;
    }
    items.add(
      LocalPendingApprovalItem(
        id: source.id,
        kind: source.kind,
        title: source.title,
        summary: source.summary,
        statusLabel: source.statusLabel,
        risk: source.risk,
        source: source.source,
        blockedResource: source.blockedResource,
        evidenceSummary: source.evidenceSummary,
      ),
    );
  }

  final explicitKinds = items.map((item) => item.kind).toSet();
  for (final action in homeSnapshot.pendingActions) {
    final kind = _legacyKind(action);
    if (kind != LocalPendingApprovalKind.legacy &&
        explicitKinds.contains(kind)) {
      continue;
    }
    items.add(
      LocalPendingApprovalItem(
        id: 'legacy_${action.id}',
        kind: kind,
        title: action.title,
        summary: action.scope,
        statusLabel: action.risk == RiskLevel.high ? 'Blocked' : 'Waiting',
        risk: action.risk,
        source: 'HomeSnapshot',
        blockedResource: action.scope,
        evidenceSummary: 'Legacy pending action',
      ),
    );
    explicitKinds.add(kind);
  }

  items.sort(_compareApprovalItems);
  return List<LocalPendingApprovalItem>.unmodifiable(items);
}

String localPendingApprovalKindLabel(LocalPendingApprovalKind kind) {
  return switch (kind) {
    LocalPendingApprovalKind.fileWrite => 'File write',
    LocalPendingApprovalKind.shellTest => 'Shell/Test',
    LocalPendingApprovalKind.sqlWrite => 'SQL write',
    LocalPendingApprovalKind.mcpSkill => 'MCP/Skill',
    LocalPendingApprovalKind.modelRequest => 'Model request',
    LocalPendingApprovalKind.modelConfig => 'Model config',
    LocalPendingApprovalKind.memory => 'Memory',
    LocalPendingApprovalKind.legacy => 'Local action',
  };
}

String localFileWriteApprovalItemId(DiffPreviewSnapshot diff) {
  return 'file_write_${diff.approvalId}';
}

String localShellTestApprovalItemId(TestCommandExecutionPlan plan) {
  return 'shell_test_${_stableId(plan.normalizedCommand)}';
}

bool _requiresSqlApproval(Text2SqlDraftSnapshot draft) {
  return draft.status == Text2SqlDraftStatus.blocked ||
      draft.riskLevel == RiskLevel.high ||
      _hasWriteSqlVerb(draft.sql);
}

bool _hasWriteSqlVerb(String sql) {
  return RegExp(
    r'\b(insert|update|delete|drop|alter|truncate|create|merge|grant|revoke)\b',
    caseSensitive: false,
  ).hasMatch(sql);
}

String _diffBlockedResource(DiffPreviewSnapshot diff) {
  if (diff.files.isEmpty) {
    return diff.approvalId;
  }
  if (diff.files.length == 1) {
    return diff.files.first.path;
  }
  return '${diff.files.length} files';
}

LocalPendingApprovalKind _legacyKind(PendingAction action) {
  final text = '${action.title} ${action.scope}'.toLowerCase();
  if (text.contains('sql')) {
    return LocalPendingApprovalKind.sqlWrite;
  }
  if (text.contains('shell') ||
      text.contains('command') ||
      text.contains('test output')) {
    return LocalPendingApprovalKind.shellTest;
  }
  if (text.contains('file') || text.contains('patch')) {
    return LocalPendingApprovalKind.fileWrite;
  }
  return LocalPendingApprovalKind.legacy;
}

int _compareApprovalItems(
  LocalPendingApprovalItem left,
  LocalPendingApprovalItem right,
) {
  final riskCompare = _riskRank(left.risk).compareTo(_riskRank(right.risk));
  if (riskCompare != 0) {
    return riskCompare;
  }
  final kindCompare = _kindRank(left.kind).compareTo(_kindRank(right.kind));
  if (kindCompare != 0) {
    return kindCompare;
  }
  return left.id.compareTo(right.id);
}

int _riskRank(RiskLevel risk) {
  return switch (risk) {
    RiskLevel.high => 0,
    RiskLevel.medium => 1,
    RiskLevel.low => 2,
  };
}

int _kindRank(LocalPendingApprovalKind kind) {
  return switch (kind) {
    LocalPendingApprovalKind.sqlWrite => 0,
    LocalPendingApprovalKind.fileWrite => 1,
    LocalPendingApprovalKind.shellTest => 2,
    LocalPendingApprovalKind.mcpSkill => 3,
    LocalPendingApprovalKind.modelRequest => 4,
    LocalPendingApprovalKind.modelConfig => 5,
    LocalPendingApprovalKind.memory => 6,
    LocalPendingApprovalKind.legacy => 7,
  };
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
  return sanitized.length > 48 ? sanitized.substring(0, 48) : sanitized;
}
