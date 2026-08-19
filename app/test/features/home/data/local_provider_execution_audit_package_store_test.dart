import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/data/local_provider_execution_audit_package_store.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_execution_audit_package_preview.dart';

void main() {
  test('saves loads and indexes provider execution audit packages', () async {
    final (tempDir, store) = await _createStore();
    final record = await store.recordPreview(
      preview: _preview(),
      projectId: 'project_billing',
      conversationId: 'conv_refactor',
      createdAt: '2026-06-10T12:00:00+08:00',
    );

    expect(await store.load(), [record]);
    expect(
      (await store.latestByAuditPackageId())[record.auditPackageId],
      record,
    );
    expect(
      await File('${tempDir.path}/provider-execution-audits.json')
          .readAsString(),
      allOf(
        contains('"providerExecutionAudits"'),
        contains('"sendProviderRequest"'),
        contains('"false"'),
      ),
    );
  });

  test('keeps the latest audit package record per package id', () async {
    final (_, store) = await _createStore();

    final older = await store.recordPreview(
      preview: _preview(statusLabel: 'Audit ready'),
      projectId: 'project_billing',
      conversationId: 'conv_refactor',
      createdAt: '2026-06-10T10:00:00Z',
    );
    final newer = await store.recordPreview(
      preview: _preview(statusLabel: 'Saved locally'),
      projectId: 'project_billing',
      conversationId: 'conv_refactor',
      createdAt: '2026-06-10T10:05:00Z',
    );

    expect(older.auditPackageId, newer.auditPackageId);
    expect(await store.load(), [newer]);
    expect(newer.statusLabel, 'Saved locally');
  });

  test('returns empty list when audit JSON is invalid', () async {
    final (tempDir, store) = await _createStore();
    await File('${tempDir.path}/provider-execution-audits.json')
        .writeAsString('{not json');

    expect(
        await store.load(), const <LocalProviderExecutionAuditPackageRecord>[]);
  });

  test('does not persist secret-bearing field keys', () async {
    final (tempDir, store) = await _createStore();
    await store.recordPreview(
      preview: _preview(),
      projectId: 'project_billing',
      conversationId: 'conv_refactor',
      createdAt: '2026-06-10T12:00:00+08:00',
    );

    final json = await File('${tempDir.path}/provider-execution-audits.json')
        .readAsString();
    final normalized = json.toLowerCase();

    expect(normalized, isNot(contains('apikey')));
    expect(normalized, isNot(contains('baseurl')));
    expect(normalized, isNot(contains('headers')));
    expect(normalized, isNot(contains('auth')));
    expect(normalized, isNot(contains('env')));
  });
}

Future<(Directory, LocalProviderExecutionAuditPackageStore)>
    _createStore() async {
  final tempDir =
      await Directory.systemTemp.createTemp('schemaplex-provider-audits-');
  addTearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });
  return (
    tempDir,
    LocalProviderExecutionAuditPackageStore(
      filePath: '${tempDir.path}/provider-execution-audits.json',
    ),
  );
}

LocalProviderExecutionAuditPackagePreview _preview({
  String statusLabel = 'Audit ready',
}) {
  return LocalProviderExecutionAuditPackagePreview(
    statusLabel: statusLabel,
    ready: statusLabel == 'Audit ready',
    blocked: false,
    auditPackageId:
        'provider_audit_provider_package_model_direct_gpt_4_1_turbo_conv_refactor',
    targetModelName: 'GPT-4.1 Turbo',
    fields: const [
      LocalProviderExecutionAuditPackageField(
        key: 'sourcePackageId',
        label: 'sourcePackageId',
        value: 'provider_package_model_direct_gpt_4_1_turbo_conv_refactor',
        source: 'Provider Request Export Package',
      ),
      LocalProviderExecutionAuditPackageField(
        key: 'modelDecision',
        label: 'modelDecision',
        value: 'Approved locally',
        source: 'ProviderRequestGate',
      ),
      LocalProviderExecutionAuditPackageField(
        key: 'sendProviderRequest',
        label: 'sendProviderRequest',
        value: 'false',
        source: 'Desktop local policy',
      ),
      LocalProviderExecutionAuditPackageField(
        key: 'readyForExecution',
        label: 'readyForExecution',
        value: 'false',
        source: 'Desktop local policy',
      ),
    ],
    safetyBoundary:
        'Audit package preview only. No execution or provider request is performed in P2.',
  );
}
