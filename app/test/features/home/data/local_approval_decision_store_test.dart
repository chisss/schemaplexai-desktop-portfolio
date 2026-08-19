import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/data/local_approval_decision_store.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/local_pending_approval.dart';

void main() {
  test('saves loads and indexes local approval decisions', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'schemaplex-local-approvals-',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final store = LocalApprovalDecisionStore(
      filePath: '${tempDir.path}/approvals.json',
    );
    const record = LocalApprovalDecisionRecord(
      id: 'approval_decision_file_write_patch_20260602',
      approvalItemId: 'file_write_approval_order_validation_patch',
      kind: LocalPendingApprovalKind.fileWrite,
      title: 'File write approval',
      blockedResource: 'lib/orders/orders_service.dart',
      decision: LocalApprovalDecision.approved,
      reason: 'Reviewed local diff preview.',
      decidedBy: 'local-user',
      projectId: 'project_billing',
      conversationId: 'conv_refactor_order_api',
      createdAt: '2026-06-02T10:00:00+08:00',
      source: 'DiffPreview',
    );

    await store.save([record]);

    expect(await store.load(), [record]);
    expect(
      (await store.latestByApprovalItemId())[record.approvalItemId],
      record,
    );
    expect(
      await File('${tempDir.path}/approvals.json').readAsString(),
      contains('"approved"'),
    );
  });

  test('saves and loads model request approval decisions', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'schemaplex-model-request-approvals-',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final store = LocalApprovalDecisionStore(
      filePath: '${tempDir.path}/approvals.json',
    );
    const record = LocalApprovalDecisionRecord(
      id: 'approval_decision_model_request_openai_codex',
      approvalItemId: 'model_request_project_billing_conv_refactor_order_api',
      kind: LocalPendingApprovalKind.modelRequest,
      title: 'Model request approval preview',
      blockedResource: 'openai-codex / gpt-4.1',
      decision: LocalApprovalDecision.approved,
      reason: 'Reviewed local provider request package.',
      decidedBy: 'local-user',
      projectId: 'project_billing',
      conversationId: 'conv_refactor_order_api',
      createdAt: '2026-06-09T11:00:00+08:00',
      source: 'ProviderRequestGate',
    );

    await store.save([record]);

    expect(await store.load(), [record]);
    expect(
      (await store.latestByApprovalItemId())[record.approvalItemId],
      record,
    );
    expect(
      await File('${tempDir.path}/approvals.json').readAsString(),
      allOf(contains('"modelRequest"'), contains('"ProviderRequestGate"')),
    );
  });

  test('records one latest local decision per approval item', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'schemaplex-local-approvals-',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final store = LocalApprovalDecisionStore(
      filePath: '${tempDir.path}/approvals.json',
    );
    const item = LocalPendingApprovalItem(
      id: 'shell_test_flutter_test_orders',
      kind: LocalPendingApprovalKind.shellTest,
      title: 'Test command approval',
      summary: 'Test command requires approval before execution.',
      statusLabel: 'Waiting',
      risk: RiskLevel.medium,
      source: 'TestCommandPlan',
      blockedResource: 'flutter test test/orders_service_test.dart',
      evidenceSummary: '/workspace/billing',
    );

    await store.recordDecision(
      item: item,
      decision: LocalApprovalDecision.approved,
      projectId: 'project_billing',
      conversationId: 'conv_refactor_order_api',
      reason: 'Safe focused test.',
      createdAt: '2026-06-02T10:00:00+08:00',
    );
    final latest = await store.recordDecision(
      item: item,
      decision: LocalApprovalDecision.rejected,
      projectId: 'project_billing',
      conversationId: 'conv_refactor_order_api',
      reason: 'Needs narrower command.',
      createdAt: '2026-06-02T10:05:00+08:00',
    );

    expect(await store.load(), [latest]);
    expect(latest.decision, LocalApprovalDecision.rejected);
    expect(latest.reason, 'Needs narrower command.');
    expect(latest.kind, LocalPendingApprovalKind.shellTest);
  });

  test('keeps the latest decision by parsed timestamp', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'schemaplex-local-approvals-',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final store = LocalApprovalDecisionStore(
      filePath: '${tempDir.path}/approvals.json',
    );
    const newer = LocalApprovalDecisionRecord(
      id: 'newer',
      approvalItemId: 'file_write_approval_order_validation_patch',
      kind: LocalPendingApprovalKind.fileWrite,
      title: 'File write approval',
      blockedResource: 'lib/orders/orders_service.dart',
      decision: LocalApprovalDecision.approved,
      reason: 'Newer absolute time.',
      decidedBy: 'local-user',
      projectId: 'project_billing',
      conversationId: 'conv_refactor_order_api',
      createdAt: '2026-06-02T03:00:00+00:00',
      source: 'DiffPreview',
    );
    const older = LocalApprovalDecisionRecord(
      id: 'older',
      approvalItemId: 'file_write_approval_order_validation_patch',
      kind: LocalPendingApprovalKind.fileWrite,
      title: 'File write approval',
      blockedResource: 'lib/orders/orders_service.dart',
      decision: LocalApprovalDecision.rejected,
      reason: 'Older absolute time despite larger local hour.',
      decidedBy: 'local-user',
      projectId: 'project_billing',
      conversationId: 'conv_refactor_order_api',
      createdAt: '2026-06-02T10:00:00+08:00',
      source: 'DiffPreview',
    );

    await store.save([newer, older]);

    expect(await store.load(), [newer]);
    expect(
      (await store.latestByApprovalItemId())[newer.approvalItemId],
      newer,
    );
  });

  test('serializes concurrent decisions for different approval items',
      () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'schemaplex-local-approvals-',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final store = LocalApprovalDecisionStore(
      filePath: '${tempDir.path}/approvals.json',
    );
    const fileItem = LocalPendingApprovalItem(
      id: 'file_write_approval_order_validation_patch',
      kind: LocalPendingApprovalKind.fileWrite,
      title: 'File write approval',
      summary: 'Patch requires approval.',
      statusLabel: 'Waiting',
      risk: RiskLevel.medium,
      source: 'DiffPreview',
      blockedResource: 'lib/orders/orders_service.dart',
      evidenceSummary: '1 file',
    );
    const shellItem = LocalPendingApprovalItem(
      id: 'shell_test_flutter_test_orders',
      kind: LocalPendingApprovalKind.shellTest,
      title: 'Test command approval',
      summary: 'Test command requires approval before execution.',
      statusLabel: 'Waiting',
      risk: RiskLevel.medium,
      source: 'TestCommandPlan',
      blockedResource: 'flutter test test/orders_service_test.dart',
      evidenceSummary: '/workspace/billing',
    );

    await Future.wait([
      store.recordDecision(
        item: fileItem,
        decision: LocalApprovalDecision.approved,
        projectId: 'project_billing',
        conversationId: 'conv_refactor_order_api',
        createdAt: '2026-06-02T10:00:00Z',
      ),
      store.recordDecision(
        item: shellItem,
        decision: LocalApprovalDecision.rejected,
        projectId: 'project_billing',
        conversationId: 'conv_refactor_order_api',
        createdAt: '2026-06-02T10:01:00Z',
      ),
    ]);

    final decisions = await store.latestByApprovalItemId();
    expect(decisions.keys, {
      'file_write_approval_order_validation_patch',
      'shell_test_flutter_test_orders',
    });
  });
}
