import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_execution_audit_package_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_execution_runbook_preview.dart';

void main() {
  test('waits for audit package before runbook is ready', () {
    final runbook = buildLocalProviderExecutionRunbookPreview(
      auditPackage: _auditPackage(
        statusLabel: 'Waiting for export package',
        ready: false,
      ),
      savedAuditId: null,
      savedAuditCreatedAt: null,
    );

    expect(runbook.statusLabel, 'Waiting for audit package');
    expect(runbook.ready, isFalse);
    expect(runbook.blocked, isFalse);
    expect(runbook.stepByKey('auditPackage')?.statusLabel, 'Waiting');
  });

  test('waits for saved audit after audit package is ready', () {
    final runbook = buildLocalProviderExecutionRunbookPreview(
      auditPackage: _auditPackage(),
      savedAuditId: null,
      savedAuditCreatedAt: null,
    );

    expect(runbook.statusLabel, 'Waiting for saved audit');
    expect(runbook.ready, isFalse);
    expect(runbook.stepByKey('localAuditLedger')?.statusLabel, 'Waiting');
  });

  test('becomes runbook ready after audit package is saved locally', () {
    final runbook = buildLocalProviderExecutionRunbookPreview(
      auditPackage: _auditPackage(),
      savedAuditId: 'provider_execution_audit_provider_audit_package',
      savedAuditCreatedAt: '2026-06-10T12:00:00Z',
    );

    expect(runbook.statusLabel, 'Runbook ready');
    expect(runbook.ready, isTrue);
    expect(runbook.blocked, isFalse);
    expect(runbook.stepByKey('localAuditLedger')?.detail,
        contains('provider_execution_audit_provider_audit_package'));
    expect(runbook.stepByKey('modelDecision')?.detail,
        contains('Approved locally'));
    expect(runbook.stepByKey('providerHandoff')?.statusLabel, 'Disabled in P2');
  });

  test('does not become ready when local model request was rejected', () {
    final runbook = buildLocalProviderExecutionRunbookPreview(
      auditPackage: _auditPackage(
        statusLabel: 'Rejected locally',
        ready: false,
        modelDecision: 'Rejected locally',
      ),
      savedAuditId: 'provider_execution_audit_provider_audit_package',
      savedAuditCreatedAt: '2026-06-10T12:00:00Z',
    );

    expect(runbook.statusLabel, 'Rejected locally');
    expect(runbook.ready, isFalse);
    expect(runbook.blocked, isFalse);
    expect(runbook.stepByKey('modelDecision')?.statusLabel, 'Rejected');
  });

  test('blocks runbook when provider policy blocks execution', () {
    final runbook = buildLocalProviderExecutionRunbookPreview(
      auditPackage: _auditPackage(
        statusLabel: 'Blocked by local policy',
        ready: false,
        blocked: true,
        policyStatus: 'Blocked by local policy',
      ),
      savedAuditId: 'provider_execution_audit_provider_audit_package',
      savedAuditCreatedAt: '2026-06-10T12:00:00Z',
    );

    expect(runbook.statusLabel, 'Blocked by local policy');
    expect(runbook.ready, isFalse);
    expect(runbook.blocked, isTrue);
    expect(runbook.stepByKey('providerPolicy')?.statusLabel, 'Blocked');
  });

  test('keeps provider, chat, memory, and tool execution disabled in P2', () {
    final runbook = buildLocalProviderExecutionRunbookPreview(
      auditPackage: _auditPackage(),
      savedAuditId: 'provider_execution_audit_provider_audit_package',
      savedAuditCreatedAt: '2026-06-10T12:00:00Z',
    );

    expect(runbook.stepByKey('providerHandoff')?.detail,
        contains('sendProviderRequest=false'));
    expect(runbook.stepByKey('providerHandoff')?.detail,
        contains('readProviderSecrets=false'));
    expect(runbook.stepByKey('providerHandoff')?.detail,
        contains('instantiateProviderSdk=false'));
    expect(runbook.stepByKey('chatPersistence')?.detail,
        contains('persistChatMessages=false'));
    expect(runbook.stepByKey('memoryAndTools')?.detail,
        contains('memoryWriteEnabled=false'));
    expect(runbook.stepByKey('memoryAndTools')?.detail,
        contains('executeTools=false'));
    expect(runbook.safetyBoundary,
        'Runbook preview only. Provider requests, SDK creation, chat persistence, memory writes, and tool execution remain disabled in P2.');
  });
}

LocalProviderExecutionAuditPackagePreview _auditPackage({
  String statusLabel = 'Audit ready',
  bool ready = true,
  bool blocked = false,
  String modelDecision = 'Approved locally',
  String policyStatus = 'Waiting for model approval',
}) {
  return LocalProviderExecutionAuditPackagePreview(
    statusLabel: statusLabel,
    ready: ready,
    blocked: blocked,
    auditPackageId: 'provider_audit_provider_package_model_direct_gpt_4_1',
    targetModelName: 'GPT-4.1 Turbo',
    fields: [
      const LocalProviderExecutionAuditPackageField(
        key: 'auditPackageId',
        label: 'auditPackageId',
        value: 'provider_audit_provider_package_model_direct_gpt_4_1',
        source: 'Desktop audit package preview',
      ),
      LocalProviderExecutionAuditPackageField(
        key: 'modelDecision',
        label: 'modelDecision',
        value: modelDecision,
        source: 'Local Approval Decision Store',
      ),
      LocalProviderExecutionAuditPackageField(
        key: 'policyStatus',
        label: 'policyStatus',
        value: policyStatus,
        source: 'Provider Execution Policy Simulator',
      ),
      const LocalProviderExecutionAuditPackageField(
        key: 'sendProviderRequest',
        label: 'sendProviderRequest',
        value: 'false',
        source: 'Desktop local policy',
      ),
      const LocalProviderExecutionAuditPackageField(
        key: 'readyForExecution',
        label: 'readyForExecution',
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
    ],
    safetyBoundary:
        'Audit package preview only. No execution or provider request is performed in P2.',
  );
}
