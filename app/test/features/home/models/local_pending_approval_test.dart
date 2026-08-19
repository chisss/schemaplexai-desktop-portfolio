import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/local_pending_approval.dart';

void main() {
  test('builds local pending approvals from desktop approval fragments', () {
    final home = HomeSnapshot(
      projects: const [],
      conversations: const [],
      pendingActions: [
        PendingAction(
          id: 'legacy_review',
          title: 'Review local result',
          scope: 'manual checkpoint',
          risk: RiskLevel.low,
        ),
      ],
      roleWorkflows: const [],
    );
    final diff = DiffPreviewSnapshot(
      projectId: 'project_billing',
      conversationId: 'conv_refactor_order_api',
      title: 'Order API validation patch',
      summary: 'Clarify validation errors and add focused unit coverage.',
      approvalId: 'approval_order_validation_patch',
      approvalStatus: DiffApprovalStatus.pending,
      approvalRequired: true,
      riskLevel: RiskLevel.medium,
      files: [
        DiffFile(
          path: 'lib/orders/orders_service.dart',
          changeKind: DiffChangeKind.modified,
          riskLevel: RiskLevel.medium,
          additions: 1,
          deletions: 1,
          hunks: const [],
        ),
      ],
      totalAdditions: 1,
      totalDeletions: 1,
      createdAt: '2026-05-22T10:00:31+08:00',
      updatedAt: '2026-05-22T10:00:45+08:00',
    );
    final plan = TestCommandExecutionPlan(
      projectPath: '/workspace/billing',
      workingDirectory: '/workspace/billing',
      command: 'flutter test test/orders_service_test.dart',
      normalizedCommand: 'flutter test test/orders_service_test.dart',
      decision: TestCommandPlanDecision.requiresApproval,
      riskLevel: RiskLevel.medium,
      approvalRequired: true,
      reason: 'Test command requires approval before execution.',
    );
    final draft = Text2SqlDraftSnapshot(
      projectId: 'project_billing',
      conversationId: 'conv_schema_drift',
      draftId: 'draft_update_orders',
      question: 'Fix order status',
      sql: 'UPDATE orders SET status = "paid"',
      status: Text2SqlDraftStatus.blocked,
      riskLevel: RiskLevel.high,
      explanation: 'Write SQL is blocked by local policy.',
      referencedTables: const ['orders'],
      warnings: const ['Write statement detected'],
      createdAt: '2026-05-22T10:03:00+08:00',
      updatedAt: '2026-05-22T10:03:12+08:00',
    );

    final items = buildLocalPendingApprovalItems(
      homeSnapshot: home,
      diff: diff,
      testPlan: plan,
      sqlDraft: draft,
    );

    expect(items.map((item) => item.kind), [
      LocalPendingApprovalKind.sqlWrite,
      LocalPendingApprovalKind.fileWrite,
      LocalPendingApprovalKind.shellTest,
      LocalPendingApprovalKind.legacy,
    ]);
    expect(items.every((item) => item.previewOnly), isTrue);
    expect(items.first.statusLabel, 'Blocked');
    expect(items.first.blockedResource, 'orders');
    expect(
      items.any(
        (item) =>
            item.summary.contains('chain-of-thought') ||
            item.evidenceSummary.contains('chain-of-thought'),
      ),
      isFalse,
    );
  });

  test('keeps optional local policy sources in the unified approval shape', () {
    final items = buildLocalPendingApprovalItems(
      homeSnapshot: const HomeSnapshot(
        projects: [],
        conversations: [],
        pendingActions: [],
        roleWorkflows: [],
      ),
      localPolicySources: const [
        LocalPendingApprovalSource(
          id: 'mcp_server_filesystem',
          kind: LocalPendingApprovalKind.mcpSkill,
          title: 'Trust filesystem MCP server',
          summary: 'Stdio server is discovered but not enabled.',
          risk: RiskLevel.medium,
          source: 'LocalConfigDiscovery',
          blockedResource: '~/.cc-switch/mcp.json',
          evidenceSummary: 'Transport: stdio',
          statusLabel: 'Preview',
        ),
      ],
    );

    expect(items, hasLength(1));
    expect(items.single.kind, LocalPendingApprovalKind.mcpSkill);
    expect(items.single.previewOnly, isTrue);
    expect(items.single.statusLabel, 'Preview');
  });

  test('keeps model request approvals as preview-only local evidence', () {
    final items = buildLocalPendingApprovalItems(
      homeSnapshot: const HomeSnapshot(
        projects: [],
        conversations: [],
        pendingActions: [],
        roleWorkflows: [],
      ),
      localPolicySources: const [
        LocalPendingApprovalSource(
          id: 'model_request_gpt_41',
          kind: LocalPendingApprovalKind.modelRequest,
          title: 'Model request approval preview',
          summary: 'Provider request requires explicit approval before send.',
          risk: RiskLevel.high,
          source: 'ProviderRequestGate',
          blockedResource: 'GPT-4.1 Turbo',
          evidenceSummary: 'Draft ready; provider dry-run ready',
          statusLabel: 'Approval required',
        ),
      ],
    );

    expect(items, hasLength(1));
    expect(items.single.kind, LocalPendingApprovalKind.modelRequest);
    expect(localPendingApprovalKindLabel(items.single.kind), 'Model request');
    expect(items.single.previewOnly, isTrue);
    expect(items.single.statusLabel, 'Approval required');
  });

  test('deduplicates repeated local policy sources by id', () {
    const source = LocalPendingApprovalSource(
      id: 'model_request_gpt_41',
      kind: LocalPendingApprovalKind.modelRequest,
      title: 'Model request approval preview',
      summary: 'Provider request requires explicit approval before send.',
      risk: RiskLevel.high,
      source: 'ProviderRequestGate',
      blockedResource: 'GPT-4.1 Turbo',
      evidenceSummary: 'Draft ready; provider dry-run ready',
      statusLabel: 'Approval required',
    );

    final items = buildLocalPendingApprovalItems(
      homeSnapshot: const HomeSnapshot(
        projects: [],
        conversations: [],
        pendingActions: [],
        roleWorkflows: [],
      ),
      localPolicySources: const [source, source],
    );

    expect(items, hasLength(1));
    expect(items.single.id, 'model_request_gpt_41');
  });
}
