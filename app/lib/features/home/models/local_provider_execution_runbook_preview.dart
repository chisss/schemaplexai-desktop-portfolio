import 'package:schemaplexai_desktop/features/home/models/local_provider_execution_audit_package_preview.dart';

class LocalProviderExecutionRunbookPreview {
  const LocalProviderExecutionRunbookPreview({
    required this.statusLabel,
    required this.ready,
    required this.blocked,
    required this.steps,
    required this.safetyBoundary,
  });

  final String statusLabel;
  final bool ready;
  final bool blocked;
  final List<LocalProviderExecutionRunbookStep> steps;
  final String safetyBoundary;

  LocalProviderExecutionRunbookStep? stepByKey(String key) {
    for (final step in steps) {
      if (step.key == key) {
        return step;
      }
    }
    return null;
  }
}

class LocalProviderExecutionRunbookStep {
  const LocalProviderExecutionRunbookStep({
    required this.key,
    required this.title,
    required this.statusLabel,
    required this.detail,
    required this.source,
  });

  final String key;
  final String title;
  final String statusLabel;
  final String detail;
  final String source;
}

LocalProviderExecutionRunbookPreview buildLocalProviderExecutionRunbookPreview({
  required LocalProviderExecutionAuditPackagePreview auditPackage,
  required String? savedAuditId,
  required String? savedAuditCreatedAt,
}) {
  const safetyBoundary =
      'Runbook preview only. Provider requests, SDK creation, chat persistence, memory writes, and tool execution remain disabled in P2.';
  final statusLabel = _statusLabel(auditPackage, savedAuditId);
  final ready = statusLabel == 'Runbook ready';
  final blocked = statusLabel == 'Blocked by local policy';
  final modelDecision =
      auditPackage.fieldByKey('modelDecision')?.value ?? 'Not recorded';
  final policyStatus = auditPackage.fieldByKey('policyStatus')?.value ??
      auditPackage.statusLabel;
  final savedAuditDetail = savedAuditId == null
      ? 'No local audit ledger record is saved yet.'
      : 'Saved audit $savedAuditId at ${savedAuditCreatedAt ?? 'unknown time'}.';

  return LocalProviderExecutionRunbookPreview(
    statusLabel: statusLabel,
    ready: ready,
    blocked: blocked,
    steps: List.unmodifiable([
      LocalProviderExecutionRunbookStep(
        key: 'auditPackage',
        title: 'Audit package reviewed',
        statusLabel: auditPackage.ready ? 'Ready' : 'Waiting',
        detail:
            '${auditPackage.statusLabel}; auditPackageId=${auditPackage.auditPackageId}.',
        source: 'Provider Execution Audit Package',
      ),
      LocalProviderExecutionRunbookStep(
        key: 'localAuditLedger',
        title: 'Local audit ledger saved',
        statusLabel: savedAuditId == null ? 'Waiting' : 'Ready',
        detail: savedAuditDetail,
        source: 'Local Provider Execution Audit Store',
      ),
      LocalProviderExecutionRunbookStep(
        key: 'providerPolicy',
        title: 'Provider policy re-check',
        statusLabel: auditPackage.blocked ? 'Blocked' : 'Preview only',
        detail: 'policyStatus=$policyStatus; readyForExecution=false.',
        source: 'Provider Execution Policy Simulator',
      ),
      LocalProviderExecutionRunbookStep(
        key: 'modelDecision',
        title: 'Model request decision',
        statusLabel: _modelDecisionStatus(modelDecision),
        detail: 'modelDecision=$modelDecision.',
        source: 'Local Approval Decision Store',
      ),
      const LocalProviderExecutionRunbookStep(
        key: 'providerHandoff',
        title: 'Provider handoff boundary',
        statusLabel: 'Disabled in P2',
        detail:
            'sendProviderRequest=false; readProviderSecrets=false; instantiateProviderSdk=false.',
        source: 'Desktop local policy',
      ),
      const LocalProviderExecutionRunbookStep(
        key: 'chatPersistence',
        title: 'Chat persistence boundary',
        statusLabel: 'Disabled in P2',
        detail:
            'persistChatMessages=false; no user/assistant provider transcript is written.',
        source: 'Desktop local policy',
      ),
      const LocalProviderExecutionRunbookStep(
        key: 'memoryAndTools',
        title: 'Memory and tool boundary',
        statusLabel: 'Disabled in P2',
        detail: 'memoryWriteEnabled=false; executeTools=false.',
        source: 'Desktop local policy',
      ),
    ]),
    safetyBoundary: safetyBoundary,
  );
}

String _statusLabel(
  LocalProviderExecutionAuditPackagePreview auditPackage,
  String? savedAuditId,
) {
  if (auditPackage.blocked) {
    return 'Blocked by local policy';
  }
  if (auditPackage.statusLabel == 'Rejected locally') {
    return 'Rejected locally';
  }
  if (!auditPackage.ready) {
    return 'Waiting for audit package';
  }
  if (savedAuditId == null || savedAuditId.trim().isEmpty) {
    return 'Waiting for saved audit';
  }
  return 'Runbook ready';
}

String _modelDecisionStatus(String modelDecision) {
  return switch (modelDecision) {
    'Approved locally' => 'Ready',
    'Rejected locally' => 'Rejected',
    _ => 'Waiting',
  };
}
