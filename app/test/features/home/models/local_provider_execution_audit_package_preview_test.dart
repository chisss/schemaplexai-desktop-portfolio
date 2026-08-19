import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/data/local_approval_decision_store.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/local_pending_approval.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_execution_audit_package_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_execution_policy_simulator.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_request_approval_gate.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_request_export_package_preview.dart';

void main() {
  test('waits for export package before audit package is ready', () {
    final preview = buildLocalProviderExecutionAuditPackagePreview(
      exportPackage: _exportPackage(ready: false),
      approvalGate: _gate(),
      policySimulation: _policySimulation(
        statusLabel: 'Waiting for export package',
      ),
      modelRequestDecision: null,
    );

    expect(preview.statusLabel, 'Waiting for export package');
    expect(preview.ready, isFalse);
    expect(preview.blocked, isFalse);
    expect(preview.fieldByKey('sendProviderRequest')?.value, 'false');
    expect(preview.fieldByKey('readyForExecution')?.value, 'false');
  });

  test('waits for local model request decision after export package is ready',
      () {
    final preview = buildLocalProviderExecutionAuditPackagePreview(
      exportPackage: _exportPackage(),
      approvalGate: _gate(),
      policySimulation: _policySimulation(),
      modelRequestDecision: null,
    );

    expect(preview.statusLabel, 'Waiting for local model decision');
    expect(preview.ready, isFalse);
    expect(preview.fieldByKey('modelDecision')?.value, 'Not recorded');
    expect(preview.fieldByKey('policyStatus')?.value,
        'Waiting for model approval');
  });

  test('reports rejected local model request decision', () {
    final preview = buildLocalProviderExecutionAuditPackagePreview(
      exportPackage: _exportPackage(),
      approvalGate: _gate(),
      policySimulation: _policySimulation(),
      modelRequestDecision: _decision(LocalApprovalDecision.rejected),
    );

    expect(preview.statusLabel, 'Rejected locally');
    expect(preview.ready, isFalse);
    expect(preview.fieldByKey('modelDecision')?.value, 'Rejected locally');
    expect(preview.fieldByKey('readyForExecution')?.value, 'false');
  });

  test('becomes audit ready after local model approval', () {
    final preview = buildLocalProviderExecutionAuditPackagePreview(
      exportPackage: _exportPackage(),
      approvalGate: _gate(),
      policySimulation: _policySimulation(),
      modelRequestDecision: _decision(LocalApprovalDecision.approved),
    );

    expect(preview.statusLabel, 'Audit ready');
    expect(preview.ready, isTrue);
    expect(preview.blocked, isFalse);
    expect(preview.auditPackageId,
        'provider_audit_provider_package_model_direct_gpt_4_1_turbo_conv_refactor');
    expect(preview.targetModelName, 'GPT-4.1 Turbo');
    expect(preview.fieldByKey('sourcePackageId')?.value,
        'provider_package_model_direct_gpt_4_1_turbo_conv_refactor');
    expect(preview.fieldByKey('modelDecision')?.value, 'Approved locally');
    expect(preview.fieldByKey('policyStatus')?.value,
        'Waiting for model approval');
    expect(preview.fieldByKey('readyForExecution')?.value, 'false');
    expect(preview.fieldByKey('writeAuditFile')?.value, 'false');
    expect(preview.safetyBoundary,
        'Audit package preview only. No execution or provider request is performed in P2.');
  });

  test('blocks audit package when provider policy blocks', () {
    final preview = buildLocalProviderExecutionAuditPackagePreview(
      exportPackage: _exportPackage(blocked: true),
      approvalGate: _gate(blocked: true),
      policySimulation:
          _policySimulation(statusLabel: 'Blocked by local policy'),
      modelRequestDecision: _decision(LocalApprovalDecision.approved),
    );

    expect(preview.statusLabel, 'Blocked by local policy');
    expect(preview.ready, isFalse);
    expect(preview.blocked, isTrue);
    expect(
        preview.fieldByKey('policyStatus')?.value, 'Blocked by local policy');
  });

  test('does not expose secret-bearing audit field keys', () {
    final preview = buildLocalProviderExecutionAuditPackagePreview(
      exportPackage: _exportPackage(),
      approvalGate: _gate(),
      policySimulation: _policySimulation(),
      modelRequestDecision: _decision(LocalApprovalDecision.approved),
    );

    final keys = preview.fields.map((field) => field.key.toLowerCase());

    expect(keys, isNot(contains('apikey')));
    expect(keys, isNot(contains('baseurl')));
    expect(keys, isNot(contains('headers')));
    expect(keys, isNot(contains('auth')));
    expect(keys, isNot(contains('env')));
  });
}

LocalProviderRequestExportPackagePreview _exportPackage({
  bool ready = true,
  bool blocked = false,
}) {
  return LocalProviderRequestExportPackagePreview(
    statusLabel: blocked
        ? 'Blocked by local policy'
        : ready
            ? 'Export ready'
            : 'Waiting for approval gate',
    ready: ready,
    blocked: blocked,
    packageId: 'provider_package_model_direct_gpt_4_1_turbo_conv_refactor',
    requestKind: 'model_direct',
    targetModelName: 'GPT-4.1 Turbo',
    fields: const [
      LocalProviderRequestExportPackageField(
        key: 'packageId',
        label: 'packageId',
        value: 'provider_package_model_direct_gpt_4_1_turbo_conv_refactor',
        source: 'Desktop package preview',
      ),
      LocalProviderRequestExportPackageField(
        key: 'sendProviderRequest',
        label: 'sendProviderRequest',
        value: 'false',
        source: 'Desktop local policy',
      ),
    ],
    safetyBoundary:
        'Export package preview only. No file is written and no provider request is sent in P2.',
  );
}

LocalProviderRequestApprovalGate _gate({bool blocked = false}) {
  return LocalProviderRequestApprovalGate(
    statusLabel: blocked ? 'Blocked by local policy' : 'Approval required',
    readyForApproval: !blocked,
    blocked: blocked,
    risk: RiskLevel.high,
    fields: const [],
    safetyBoundary:
        'No provider request is sent before a future explicit approval flow.',
    pendingApprovalSource: const LocalPendingApprovalSource(
      id: 'model_request_gpt_4_1_turbo',
      kind: LocalPendingApprovalKind.modelRequest,
      title: 'Model request approval preview',
      summary: 'Provider request would require explicit approval before send.',
      risk: RiskLevel.high,
      source: 'ProviderRequestGate',
      blockedResource: 'GPT-4.1 Turbo',
      evidenceSummary: 'Dry-run ready; 4 visible request field(s)',
      statusLabel: 'Approval required',
    ),
  );
}

LocalProviderExecutionPolicySimulation _policySimulation({
  String statusLabel = 'Waiting for model approval',
}) {
  return LocalProviderExecutionPolicySimulation(
    statusLabel: statusLabel,
    readyForExecution: false,
    blocked: statusLabel == 'Blocked by local policy',
    targetModelName: 'GPT-4.1 Turbo',
    checks: const [
      LocalProviderExecutionPolicyCheck(
        key: 'providerNetwork',
        label: 'providerNetwork',
        statusLabel: 'Blocked in P2',
        summary: 'Provider network blocked in P2.',
        source: 'Desktop local policy',
      ),
    ],
    safetyBoundary:
        'Policy simulation only. No model request can leave this device in P2.',
  );
}

LocalApprovalDecisionRecord _decision(LocalApprovalDecision decision) {
  return LocalApprovalDecisionRecord(
    id: 'approval_decision_model_request_${decision.name}',
    approvalItemId: 'model_request_gpt_4_1_turbo',
    kind: LocalPendingApprovalKind.modelRequest,
    title: 'Model request approval preview',
    blockedResource: 'GPT-4.1 Turbo',
    decision: decision,
    reason: 'Recorded from Home Pending Approvals rail.',
    decidedBy: 'local-user',
    projectId: 'project_billing',
    conversationId: 'conv_refactor',
    createdAt: '2026-06-10T10:00:00+08:00',
    source: 'ProviderRequestGate',
  );
}
