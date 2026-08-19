import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/local_pending_approval.dart';
import 'package:schemaplexai_desktop/features/home/models/local_prompt_request_draft_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_adapter_dry_run_preview.dart';

class LocalProviderRequestApprovalGate {
  const LocalProviderRequestApprovalGate({
    required this.statusLabel,
    required this.readyForApproval,
    required this.blocked,
    required this.risk,
    required this.fields,
    required this.safetyBoundary,
    required this.pendingApprovalSource,
  });

  final String statusLabel;
  final bool readyForApproval;
  final bool blocked;
  final RiskLevel risk;
  final List<LocalProviderRequestApprovalField> fields;
  final String safetyBoundary;
  final LocalPendingApprovalSource? pendingApprovalSource;

  LocalProviderRequestApprovalField? fieldByKey(String key) {
    for (final field in fields) {
      if (field.key == key) {
        return field;
      }
    }
    return null;
  }
}

class LocalProviderRequestApprovalField {
  const LocalProviderRequestApprovalField({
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

LocalProviderRequestApprovalGate buildLocalProviderRequestApprovalGate({
  required LocalPromptRequestDraftPreview requestDraft,
  required LocalProviderAdapterDryRunPreview providerDryRun,
  required AiModelProfile? selectedModel,
}) {
  const safetyBoundary =
      'No provider request is sent before a future explicit approval flow.';
  final status = _gateStatus(requestDraft, providerDryRun);
  final statusLabel = _statusLabel(status);
  final blocked = status == _ProviderRequestGateStatus.blocked;
  final readyForApproval =
      status == _ProviderRequestGateStatus.approvalRequired;
  final risk = requestDraft.ready ? RiskLevel.high : RiskLevel.medium;
  final targetModel = selectedModel?.name ??
      requestDraft.targetModelName ??
      providerDryRun.fieldByKey('modelId')?.value ??
      'Route pending';

  final fields = <LocalProviderRequestApprovalField>[
    LocalProviderRequestApprovalField(
      key: 'requestDraft',
      label: 'requestDraft',
      value: requestDraft.statusLabel,
      source: 'Prompt Request Draft',
    ),
    LocalProviderRequestApprovalField(
      key: 'providerReadiness',
      label: 'providerReadiness',
      value: providerDryRun.statusLabel,
      source: 'Provider Adapter Dry Run',
    ),
    LocalProviderRequestApprovalField(
      key: 'networkAccess',
      label: 'networkAccess',
      value: requestDraft.ready
          ? 'Provider HTTPS request requires explicit future approval.'
          : 'Provider network access is not staged.',
      source: 'Desktop local policy',
    ),
    LocalProviderRequestApprovalField(
      key: 'projectedCost',
      label: 'projectedCost',
      value: _projectedCost(selectedModel),
      source: 'Local model runtime pricing',
    ),
    LocalProviderRequestApprovalField(
      key: 'visibleContext',
      label: 'visibleContext',
      value: _visibleContextSummary(requestDraft),
      source: 'Prompt Request Draft',
    ),
    LocalProviderRequestApprovalField(
      key: 'providerRequest',
      label: 'providerRequest',
      value: 'No provider request is sent before approval.',
      source: 'Desktop local policy',
    ),
  ];

  return LocalProviderRequestApprovalGate(
    statusLabel: statusLabel,
    readyForApproval: readyForApproval,
    blocked: blocked,
    risk: risk,
    fields: List.unmodifiable(fields),
    safetyBoundary: safetyBoundary,
    pendingApprovalSource: requestDraft.ready
        ? LocalPendingApprovalSource(
            id: 'model_request_${_stableId(targetModel)}',
            kind: LocalPendingApprovalKind.modelRequest,
            title: 'Model request approval preview',
            summary: blocked
                ? 'Provider request is blocked until local adapter policy passes.'
                : 'Provider request would require explicit approval before sending.',
            risk: risk,
            source: 'ProviderRequestGate',
            blockedResource: targetModel,
            evidenceSummary:
                '${providerDryRun.statusLabel}; ${_visibleContextSummary(requestDraft)}',
            statusLabel: blocked ? 'Blocked by policy' : 'Approval required',
          )
        : null,
  );
}

enum _ProviderRequestGateStatus {
  waiting,
  blocked,
  approvalRequired,
}

_ProviderRequestGateStatus _gateStatus(
  LocalPromptRequestDraftPreview requestDraft,
  LocalProviderAdapterDryRunPreview providerDryRun,
) {
  if (!requestDraft.ready) {
    return _ProviderRequestGateStatus.waiting;
  }
  if (!providerDryRun.ready) {
    return _ProviderRequestGateStatus.blocked;
  }
  return _ProviderRequestGateStatus.approvalRequired;
}

String _statusLabel(_ProviderRequestGateStatus status) {
  return switch (status) {
    _ProviderRequestGateStatus.waiting => 'Waiting for provider readiness',
    _ProviderRequestGateStatus.blocked => 'Blocked by local policy',
    _ProviderRequestGateStatus.approvalRequired => 'Approval required',
  };
}

String _projectedCost(AiModelProfile? selectedModel) {
  if (selectedModel == null) {
    return 'Route pending';
  }
  return 'Input ${_formatMicros(selectedModel.inputPricePerThousandTokensMicros)} / '
      'Output ${_formatMicros(selectedModel.outputPricePerThousandTokensMicros)} per 1K tokens';
}

String _formatMicros(int micros) {
  return '\$${(micros / 1000000).toStringAsFixed(4)}';
}

String _visibleContextSummary(LocalPromptRequestDraftPreview requestDraft) {
  if (!requestDraft.ready) {
    return 'No visible prompt context staged';
  }
  return '${requestDraft.fields.length} visible request field(s)';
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
