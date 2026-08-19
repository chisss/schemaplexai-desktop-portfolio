import 'package:schemaplexai_desktop/features/home/data/local_approval_decision_store.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_execution_policy_simulator.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_request_approval_gate.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_request_export_package_preview.dart';

class LocalProviderExecutionAuditPackagePreview {
  const LocalProviderExecutionAuditPackagePreview({
    required this.statusLabel,
    required this.ready,
    required this.blocked,
    required this.auditPackageId,
    required this.targetModelName,
    required this.fields,
    required this.safetyBoundary,
  });

  final String statusLabel;
  final bool ready;
  final bool blocked;
  final String auditPackageId;
  final String targetModelName;
  final List<LocalProviderExecutionAuditPackageField> fields;
  final String safetyBoundary;

  LocalProviderExecutionAuditPackageField? fieldByKey(String key) {
    for (final field in fields) {
      if (field.key == key) {
        return field;
      }
    }
    return null;
  }
}

class LocalProviderExecutionAuditPackageField {
  const LocalProviderExecutionAuditPackageField({
    required this.key,
    required this.label,
    required this.value,
    required this.source,
  });

  final String key;
  final String label;
  final String value;
  final String source;
}

LocalProviderExecutionAuditPackagePreview
    buildLocalProviderExecutionAuditPackagePreview({
  required LocalProviderRequestExportPackagePreview exportPackage,
  required LocalProviderRequestApprovalGate approvalGate,
  required LocalProviderExecutionPolicySimulation policySimulation,
  required LocalApprovalDecisionRecord? modelRequestDecision,
}) {
  const safetyBoundary =
      'Audit package preview only. No execution or provider request is performed in P2.';
  final statusLabel = _statusLabel(
    exportPackage: exportPackage,
    approvalGate: approvalGate,
    policySimulation: policySimulation,
    modelRequestDecision: modelRequestDecision,
  );
  final blocked = statusLabel == 'Blocked by local policy';
  final ready = statusLabel == 'Audit ready';
  final auditPackageId = 'provider_audit_${exportPackage.packageId}';
  final decisionLabel = modelRequestDecision == null
      ? 'Not recorded'
      : localApprovalDecisionLabel(modelRequestDecision.decision);
  final fields = <LocalProviderExecutionAuditPackageField>[
    LocalProviderExecutionAuditPackageField(
      key: 'auditPackageId',
      label: 'auditPackageId',
      value: auditPackageId,
      source: 'Desktop audit package preview',
    ),
    LocalProviderExecutionAuditPackageField(
      key: 'sourcePackageId',
      label: 'sourcePackageId',
      value: exportPackage.packageId,
      source: 'Provider Request Export Package',
    ),
    LocalProviderExecutionAuditPackageField(
      key: 'requestKind',
      label: 'requestKind',
      value: exportPackage.requestKind,
      source: 'Provider Request Export Package',
    ),
    LocalProviderExecutionAuditPackageField(
      key: 'targetModel',
      label: 'targetModel',
      value: exportPackage.targetModelName,
      source: 'Local model runtime',
    ),
    LocalProviderExecutionAuditPackageField(
      key: 'modelDecision',
      label: 'modelDecision',
      value: decisionLabel,
      source: modelRequestDecision == null
          ? 'Local Approval Decision Store'
          : modelRequestDecision.source,
    ),
    LocalProviderExecutionAuditPackageField(
      key: 'policyStatus',
      label: 'policyStatus',
      value: policySimulation.statusLabel,
      source: 'Provider Execution Policy Simulator',
    ),
    LocalProviderExecutionAuditPackageField(
      key: 'providerGateStatus',
      label: 'providerGateStatus',
      value: approvalGate.statusLabel,
      source: 'Provider Request Approval Gate',
    ),
    const LocalProviderExecutionAuditPackageField(
      key: 'readyForExecution',
      label: 'readyForExecution',
      value: 'false',
      source: 'Desktop local policy',
    ),
    const LocalProviderExecutionAuditPackageField(
      key: 'sendProviderRequest',
      label: 'sendProviderRequest',
      value: 'false',
      source: 'Desktop local policy',
    ),
    const LocalProviderExecutionAuditPackageField(
      key: 'writeAuditFile',
      label: 'writeAuditFile',
      value: 'false',
      source: 'Desktop local policy',
    ),
    const LocalProviderExecutionAuditPackageField(
      key: 'executeTools',
      label: 'executeTools',
      value: 'false',
      source: 'Desktop local policy',
    ),
    const LocalProviderExecutionAuditPackageField(
      key: 'memoryWriteEnabled',
      label: 'memoryWriteEnabled',
      value: 'false',
      source: 'Desktop local policy',
    ),
  ];

  return LocalProviderExecutionAuditPackagePreview(
    statusLabel: statusLabel,
    ready: ready,
    blocked: blocked,
    auditPackageId: auditPackageId,
    targetModelName: exportPackage.targetModelName,
    fields: List.unmodifiable(fields),
    safetyBoundary: safetyBoundary,
  );
}

String _statusLabel({
  required LocalProviderRequestExportPackagePreview exportPackage,
  required LocalProviderRequestApprovalGate approvalGate,
  required LocalProviderExecutionPolicySimulation policySimulation,
  required LocalApprovalDecisionRecord? modelRequestDecision,
}) {
  if (exportPackage.blocked ||
      approvalGate.blocked ||
      policySimulation.blocked) {
    return 'Blocked by local policy';
  }
  if (!exportPackage.ready) {
    return 'Waiting for export package';
  }
  final decision = modelRequestDecision?.decision;
  if (decision == null) {
    return 'Waiting for local model decision';
  }
  return switch (decision) {
    LocalApprovalDecision.approved => 'Audit ready',
    LocalApprovalDecision.rejected => 'Rejected locally',
  };
}
