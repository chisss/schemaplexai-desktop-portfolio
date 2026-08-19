import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/local_prompt_request_draft_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_adapter_dry_run_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_request_approval_gate.dart';

class LocalProviderRequestExportPackagePreview {
  const LocalProviderRequestExportPackagePreview({
    required this.statusLabel,
    required this.ready,
    required this.blocked,
    required this.packageId,
    required this.requestKind,
    required this.targetModelName,
    required this.fields,
    required this.safetyBoundary,
  });

  final String statusLabel;
  final bool ready;
  final bool blocked;
  final String packageId;
  final String requestKind;
  final String targetModelName;
  final List<LocalProviderRequestExportPackageField> fields;
  final String safetyBoundary;

  LocalProviderRequestExportPackageField? fieldByKey(String key) {
    for (final field in fields) {
      if (field.key == key) {
        return field;
      }
    }
    return null;
  }
}

class LocalProviderRequestExportPackageField {
  const LocalProviderRequestExportPackageField({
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

LocalProviderRequestExportPackagePreview
    buildLocalProviderRequestExportPackagePreview({
  required LocalPromptRequestDraftPreview requestDraft,
  required LocalProviderAdapterDryRunPreview providerDryRun,
  required LocalProviderRequestApprovalGate approvalGate,
  required AiModelProfile? selectedModel,
}) {
  const safetyBoundary =
      'Export package preview only. No file is written and no provider request is sent in P2.';
  final statusLabel = _statusLabel(requestDraft, approvalGate);
  final targetModel =
      selectedModel?.name ?? requestDraft.targetModelName ?? 'Route pending';
  final conversationId = requestDraft.fieldByKey('conversationId')?.value ??
      'New local conversation';
  final packageId = _packageId(
    requestKind: requestDraft.requestKind,
    targetModel: targetModel,
    conversationId: conversationId,
  );
  final fields = <LocalProviderRequestExportPackageField>[
    LocalProviderRequestExportPackageField(
      key: 'packageId',
      label: 'packageId',
      value: packageId,
      source: 'Desktop package preview',
    ),
    LocalProviderRequestExportPackageField(
      key: 'requestKind',
      label: 'requestKind',
      value: requestDraft.requestKind,
      source: 'Prompt Request Draft',
    ),
    LocalProviderRequestExportPackageField(
      key: 'targetModel',
      label: 'targetModel',
      value: targetModel,
      source: 'Local model runtime',
    ),
    LocalProviderRequestExportPackageField(
      key: 'provider',
      label: 'provider',
      value: selectedModel?.provider ??
          providerDryRun.fieldByKey('provider')?.value ??
          'Route pending',
      source: 'Provider Adapter Dry Run',
    ),
    LocalProviderRequestExportPackageField(
      key: 'adapterFamily',
      label: 'adapterFamily',
      value: providerDryRun.adapterFamily,
      source: 'Provider Adapter Dry Run',
    ),
    LocalProviderRequestExportPackageField(
      key: 'reasoningStrength',
      label: 'reasoningStrength',
      value: requestDraft.fieldByKey('reasoningStrength')?.value ??
          'Route pending',
      source: 'Prompt Request Draft',
    ),
    LocalProviderRequestExportPackageField(
      key: 'conversationId',
      label: 'conversationId',
      value: conversationId,
      source: 'Prompt Request Draft',
    ),
    LocalProviderRequestExportPackageField(
      key: 'contextSectionIds',
      label: 'contextSectionIds',
      value: requestDraft.fieldByKey('contextSectionIds')?.value ?? '[]',
      source: 'Prompt Request Draft',
    ),
    LocalProviderRequestExportPackageField(
      key: 'visibleFieldCount',
      label: 'visibleFieldCount',
      value: requestDraft.fields.length.toString(),
      source: 'Prompt Request Draft',
    ),
    const LocalProviderRequestExportPackageField(
      key: 'sendProviderRequest',
      label: 'sendProviderRequest',
      value: 'false',
      source: 'Desktop local policy',
    ),
    const LocalProviderRequestExportPackageField(
      key: 'importProviderSecrets',
      label: 'importProviderSecrets',
      value: 'false',
      source: 'Desktop local policy',
    ),
    const LocalProviderRequestExportPackageField(
      key: 'executeTools',
      label: 'executeTools',
      value: 'false',
      source: 'Desktop local policy',
    ),
    const LocalProviderRequestExportPackageField(
      key: 'memoryWriteEnabled',
      label: 'memoryWriteEnabled',
      value: 'false',
      source: 'Desktop local policy',
    ),
  ];

  return LocalProviderRequestExportPackagePreview(
    statusLabel: statusLabel,
    ready: statusLabel == 'Export ready',
    blocked: approvalGate.blocked,
    packageId: packageId,
    requestKind: requestDraft.requestKind,
    targetModelName: targetModel,
    fields: List.unmodifiable(fields),
    safetyBoundary: safetyBoundary,
  );
}

String _statusLabel(
  LocalPromptRequestDraftPreview requestDraft,
  LocalProviderRequestApprovalGate approvalGate,
) {
  if (approvalGate.blocked) {
    return 'Blocked by local policy';
  }
  if (!requestDraft.ready || !approvalGate.readyForApproval) {
    return 'Waiting for approval gate';
  }
  return 'Export ready';
}

String _packageId({
  required String requestKind,
  required String targetModel,
  required String conversationId,
}) {
  return 'provider_package_'
      '${_stableId(requestKind)}_'
      '${_stableId(targetModel)}_'
      '${_stableId(conversationId)}';
}

String _stableId(String value) {
  final sanitized = value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
  if (sanitized.isEmpty) {
    return 'empty';
  }
  return sanitized.length > 48 ? sanitized.substring(0, 48) : sanitized;
}
