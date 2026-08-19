import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/work_session_activity.dart';

void main() {
  test('builds local activity items without hidden chain-of-thought', () {
    final trace = ExecutionTraceSnapshot(
      projectId: 'project_billing',
      conversationId: 'conv_refactor_order_api',
      currentPhase: ExecutionTracePhase.approvalGate,
      steps: [
        ExecutionTraceStep(
          id: 'trace_plan',
          phase: ExecutionTracePhase.planning,
          status: ExecutionTraceStepStatus.done,
          summary: 'Prepared implementation plan',
          detail: 'Mapped files, risks, and verification steps.',
          riskLevel: RiskLevel.low,
          approvalRequired: false,
          startedAt: '2026-05-22T10:00:00+08:00',
          finishedAt: '2026-05-22T10:00:06+08:00',
          durationMs: 6000,
        ),
        ExecutionTraceStep(
          id: 'trace_tool',
          phase: ExecutionTracePhase.toolExecution,
          status: ExecutionTraceStepStatus.running,
          summary: 'Previewed local patch',
          detail: 'Generated diff preview only.',
          riskLevel: RiskLevel.medium,
          approvalRequired: false,
          startedAt: '2026-05-22T10:00:10+08:00',
          finishedAt: '',
          durationMs: 0,
        ),
        ExecutionTraceStep(
          id: 'trace_approval',
          phase: ExecutionTracePhase.approvalGate,
          status: ExecutionTraceStepStatus.blocked,
          summary: 'Waiting for file patch approval',
          detail: 'Medium-risk file patch requires explicit approval.',
          riskLevel: RiskLevel.medium,
          approvalRequired: true,
          startedAt: '2026-05-22T10:00:26+08:00',
          finishedAt: '',
          durationMs: 0,
        ),
      ],
      totalDurationMs: 16000,
      approvalRequiredCount: 1,
      highRiskCount: 0,
      createdAt: '2026-05-22T10:00:00+08:00',
      updatedAt: '2026-05-22T10:00:26+08:00',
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
      files: const [],
      totalAdditions: 1,
      totalDeletions: 1,
      createdAt: '2026-05-22T10:00:20+08:00',
      updatedAt: '2026-05-22T10:00:26+08:00',
    );
    final ledgerEvents = [
      ExecutionLedgerEvent(
        id: 'evt_tool_plan',
        projectId: 'project_billing',
        conversationId: 'conv_refactor_order_api',
        kind: ExecutionEventKind.toolPlan,
        summary: 'Prepared a safe patch plan',
        createdAt: '2026-05-22T10:00:12+08:00',
      ),
      ExecutionLedgerEvent(
        id: 'evt_tool_done',
        projectId: 'project_billing',
        conversationId: 'conv_refactor_order_api',
        kind: ExecutionEventKind.toolExecuted,
        summary: 'Generated local diff preview',
        createdAt: '2026-05-22T10:00:20+08:00',
      ),
    ];

    final items = buildWorkSessionActivityItems(
      trace: trace,
      diff: diff,
      ledgerEvents: ledgerEvents,
    );

    expect(items.map((item) => item.label), [
      'Plan Step',
      'Thinking Summary',
      'Tool Progress',
      'Approval Required',
      'Ledger Event',
      'Ledger Event',
    ]);
    expect(items[1].summary, 'Prepared implementation plan');
    expect(items[1].detail, 'Visible reasoning summary only');
    expect(items[3].scope, 'approval_order_validation_patch');
    expect(
      items.any((item) => item.detail.contains('chain-of-thought')),
      isFalse,
    );
  });
}
