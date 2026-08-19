import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';

enum WorkSessionActivityKind {
  planStep,
  thinkingSummary,
  toolProgress,
  approvalRequired,
  ledgerEvent,
}

class WorkSessionActivityItem {
  const WorkSessionActivityItem({
    required this.id,
    required this.kind,
    required this.label,
    required this.summary,
    required this.detail,
    required this.timestamp,
    required this.riskLabel,
    required this.scope,
  });

  final String id;
  final WorkSessionActivityKind kind;
  final String label;
  final String summary;
  final String detail;
  final String timestamp;
  final String riskLabel;
  final String scope;
}

List<WorkSessionActivityItem> buildWorkSessionActivityItems({
  required ExecutionTraceSnapshot trace,
  required DiffPreviewSnapshot diff,
  required List<ExecutionLedgerEvent> ledgerEvents,
}) {
  final items = <WorkSessionActivityItem>[];
  final planningStep = _firstTraceStep(trace, ExecutionTracePhase.planning);
  if (planningStep != null) {
    items.add(
      WorkSessionActivityItem(
        id: 'activity_plan_${planningStep.id}',
        kind: WorkSessionActivityKind.planStep,
        label: 'Plan Step',
        summary: planningStep.summary,
        detail: planningStep.detail,
        timestamp: planningStep.startedAt,
        riskLabel: _riskLabel(planningStep.riskLevel),
        scope: _tracePhaseLabel(planningStep.phase),
      ),
    );
    items.add(
      WorkSessionActivityItem(
        id: 'activity_thinking_${planningStep.id}',
        kind: WorkSessionActivityKind.thinkingSummary,
        label: 'Thinking Summary',
        summary: planningStep.summary,
        detail: 'Visible reasoning summary only',
        timestamp: planningStep.finishedAt.isEmpty
            ? planningStep.startedAt
            : planningStep.finishedAt,
        riskLabel: _riskLabel(planningStep.riskLevel),
        scope: 'Local summary',
      ),
    );
  }

  final toolStep = _firstTraceStep(trace, ExecutionTracePhase.toolExecution);
  final toolLedger = _firstToolLedgerEvent(ledgerEvents);
  if (toolStep != null || toolLedger != null || diff.files.isNotEmpty) {
    items.add(
      WorkSessionActivityItem(
        id: toolStep != null
            ? 'activity_tool_${toolStep.id}'
            : toolLedger != null
                ? 'activity_tool_${toolLedger.id}'
                : 'activity_tool_diff_${diff.approvalId}',
        kind: WorkSessionActivityKind.toolProgress,
        label: 'Tool Progress',
        summary: toolStep?.summary ??
            toolLedger?.summary ??
            'Prepared local diff preview',
        detail:
            toolStep?.detail ?? _toolLedgerDetail(toolLedger) ?? 'Diff preview',
        timestamp: toolStep?.startedAt ??
            toolLedger?.createdAt ??
            (diff.updatedAt.isEmpty ? diff.createdAt : diff.updatedAt),
        riskLabel: _riskLabel(toolStep?.riskLevel ?? diff.riskLevel),
        scope: toolStep != null
            ? _tracePhaseLabel(toolStep.phase)
            : toolLedger != null
                ? 'Ledger'
                : 'Diff preview',
      ),
    );
  }

  if (diff.approvalRequired &&
      diff.approvalStatus == DiffApprovalStatus.pending) {
    items.add(
      WorkSessionActivityItem(
        id: 'activity_approval_${diff.approvalId}',
        kind: WorkSessionActivityKind.approvalRequired,
        label: 'Approval Required',
        summary: 'File write approval is waiting',
        detail: diff.summary,
        timestamp: diff.updatedAt,
        riskLabel: _riskLabel(diff.riskLevel),
        scope: diff.approvalId,
      ),
    );
  }

  for (final event in ledgerEvents) {
    items.add(
      WorkSessionActivityItem(
        id: 'activity_ledger_${event.id}',
        kind: WorkSessionActivityKind.ledgerEvent,
        label: 'Ledger Event',
        summary: event.summary,
        detail: _ledgerKindLabel(event.kind),
        timestamp: event.createdAt,
        riskLabel: 'Local',
        scope: event.projectId,
      ),
    );
  }

  return List<WorkSessionActivityItem>.unmodifiable(items);
}

ExecutionTraceStep? _firstTraceStep(
  ExecutionTraceSnapshot trace,
  ExecutionTracePhase phase,
) {
  for (final step in trace.steps) {
    if (step.phase == phase) {
      return step;
    }
  }
  return null;
}

ExecutionLedgerEvent? _firstToolLedgerEvent(List<ExecutionLedgerEvent> events) {
  for (final event in events) {
    if (event.kind == ExecutionEventKind.toolPlan ||
        event.kind == ExecutionEventKind.toolExecuted) {
      return event;
    }
  }
  return null;
}

String? _toolLedgerDetail(ExecutionLedgerEvent? event) {
  if (event == null) {
    return null;
  }
  return _ledgerKindLabel(event.kind);
}

String _riskLabel(RiskLevel risk) {
  return switch (risk) {
    RiskLevel.low => 'Low',
    RiskLevel.medium => 'Medium',
    RiskLevel.high => 'High',
  };
}

String _tracePhaseLabel(ExecutionTracePhase phase) {
  return switch (phase) {
    ExecutionTracePhase.notStarted => 'Not started',
    ExecutionTracePhase.planning => 'Planning',
    ExecutionTracePhase.contextGathering => 'Context gathering',
    ExecutionTracePhase.toolExecution => 'Tool execution',
    ExecutionTracePhase.approvalGate => 'Approval gate',
    ExecutionTracePhase.verification => 'Verification',
    ExecutionTracePhase.completed => 'Completed',
    ExecutionTracePhase.failed => 'Failed',
  };
}

String _ledgerKindLabel(ExecutionEventKind kind) {
  return switch (kind) {
    ExecutionEventKind.userPrompt => 'User prompt',
    ExecutionEventKind.contextRead => 'Context read',
    ExecutionEventKind.toolPlan => 'Tool plan',
    ExecutionEventKind.approvalRequested => 'Approval requested',
    ExecutionEventKind.toolExecuted => 'Tool executed',
    ExecutionEventKind.diffGenerated => 'Diff generated',
    ExecutionEventKind.testResult => 'Test result',
    ExecutionEventKind.finalAnswer => 'Final answer',
  };
}
