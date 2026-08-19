import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/local_prompt_request_draft_preview.dart';
import 'package:schemaplexai_desktop/features/settings/local_config_discovery.dart';
import 'package:schemaplexai_desktop/features/settings/local_model_route_planner.dart';

class LocalProviderAdapterDryRunPreview {
  const LocalProviderAdapterDryRunPreview({
    required this.statusLabel,
    required this.ready,
    required this.adapterFamily,
    required this.fields,
    required this.safetyBoundary,
  });

  final String statusLabel;
  final bool ready;
  final String adapterFamily;
  final List<LocalProviderAdapterDryRunField> fields;
  final String safetyBoundary;

  LocalProviderAdapterDryRunField? fieldByKey(String key) {
    for (final field in fields) {
      if (field.key == key) {
        return field;
      }
    }
    return null;
  }
}

class LocalProviderAdapterDryRunField {
  const LocalProviderAdapterDryRunField({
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

LocalProviderAdapterDryRunPreview buildLocalProviderAdapterDryRunPreview({
  required LocalPromptRequestDraftPreview requestDraft,
  required AiModelProfile? selectedModel,
  required LocalConfigDiscoverySnapshot? localConfig,
  required LocalReasoningEffortResolution reasoningResolution,
}) {
  const safetyBoundary =
      'Provider adapter dry-run only. No provider request is sent in P2.';
  final adapterFamily = _adapterFamily(selectedModel?.protocol);
  final providerPointerKey = _providerPointerKey(selectedModel);
  final providerPointer = _providerPointerValue(
    localConfig: localConfig,
    providerPointerKey: providerPointerKey,
  );
  final statusLabel = _statusLabel(
    requestDraft: requestDraft,
    selectedModel: selectedModel,
    localConfig: localConfig,
    adapterFamily: adapterFamily,
    providerPointer: providerPointer,
  );

  return LocalProviderAdapterDryRunPreview(
    statusLabel: statusLabel,
    ready: statusLabel == 'Dry-run ready',
    adapterFamily: adapterFamily,
    fields: List.unmodifiable([
      LocalProviderAdapterDryRunField(
        key: 'requestDraft',
        label: 'requestDraft',
        value: requestDraft.statusLabel,
        source: 'Prompt Request Draft',
      ),
      LocalProviderAdapterDryRunField(
        key: 'adapterFamily',
        label: 'adapterFamily',
        value: adapterFamily,
        source: 'Local protocol mapping',
      ),
      LocalProviderAdapterDryRunField(
        key: 'provider',
        label: 'provider',
        value: selectedModel?.provider ?? 'Route pending',
        source: 'Local model runtime',
      ),
      LocalProviderAdapterDryRunField(
        key: 'protocol',
        label: 'protocol',
        value: selectedModel?.protocol ?? 'Route pending',
        source: 'Local model runtime',
      ),
      LocalProviderAdapterDryRunField(
        key: 'modelId',
        label: 'modelId',
        value: selectedModel?.modelId ?? 'Route pending',
        source: 'Local model runtime',
      ),
      LocalProviderAdapterDryRunField(
        key: 'providerPointer',
        label: 'providerPointer',
        value: providerPointer,
        source: 'Safe cc-switch metadata',
      ),
      LocalProviderAdapterDryRunField(
        key: 'reasoningStrength',
        label: 'reasoningStrength',
        value: reasoningResolution.effectiveEffort,
        source: 'Local reasoning effort resolution',
      ),
      LocalProviderAdapterDryRunField(
        key: 'configRoot',
        label: 'configRoot',
        value: _configRootValue(localConfig),
        source: 'Local configuration discovery',
      ),
      LocalProviderAdapterDryRunField(
        key: 'localProxy',
        label: 'localProxy',
        value: _onOff(localConfig?.localProxyEnabled),
        source: 'Safe cc-switch metadata',
      ),
      LocalProviderAdapterDryRunField(
        key: 'failover',
        label: 'failover',
        value: _onOff(localConfig?.failoverEnabled),
        source: 'Safe cc-switch metadata',
      ),
      LocalProviderAdapterDryRunField(
        key: 'providerSecrets',
        label: 'providerSecrets',
        value: 'Provider secrets are not imported.',
        source: 'Desktop local policy',
      ),
      LocalProviderAdapterDryRunField(
        key: 'providerRequest',
        label: 'providerRequest',
        value: 'No provider request is sent in P2.',
        source: 'Desktop local policy',
      ),
    ]),
    safetyBoundary: safetyBoundary,
  );
}

String _statusLabel({
  required LocalPromptRequestDraftPreview requestDraft,
  required AiModelProfile? selectedModel,
  required LocalConfigDiscoverySnapshot? localConfig,
  required String adapterFamily,
  required String providerPointer,
}) {
  if (!requestDraft.ready) {
    return 'Waiting for request draft';
  }
  if (selectedModel == null) {
    return 'Model route pending';
  }
  if (adapterFamily == 'Unsupported protocol') {
    return 'Unsupported protocol';
  }
  if (localConfig == null) {
    return 'Config discovery pending';
  }
  if (!localConfig.installed) {
    return 'Config missing';
  }
  if (providerPointer.endsWith('not configured')) {
    return 'Provider pointer missing';
  }
  return 'Dry-run ready';
}

String _adapterFamily(String? protocol) {
  final normalized = protocol?.trim().toLowerCase();
  return switch (normalized) {
    'openai' || 'openai-compatible' => 'OpenAI-compatible',
    'anthropic' => 'Anthropic',
    'gemini' || 'google' || 'google-ai' => 'Gemini',
    null || '' => 'Route pending',
    _ => 'Unsupported protocol',
  };
}

String _providerPointerKey(AiModelProfile? model) {
  final protocol = model?.protocol.trim().toLowerCase();
  final providerCode = model?.providerCode.trim().toLowerCase();
  if (protocol == 'anthropic' ||
      providerCode == 'anthropic' ||
      providerCode == 'claude') {
    return 'claude';
  }
  if (protocol == 'gemini' ||
      protocol == 'google' ||
      providerCode == 'gemini' ||
      providerCode == 'google') {
    return 'gemini';
  }
  return 'codex';
}

String _providerPointerValue({
  required LocalConfigDiscoverySnapshot? localConfig,
  required String providerPointerKey,
}) {
  if (localConfig == null) {
    return '$providerPointerKey: discovery pending';
  }
  if (!localConfig.installed) {
    return '$providerPointerKey: cc-switch not found';
  }
  final pointer = localConfig.currentProviders[providerPointerKey];
  if (pointer == null || pointer.trim().isEmpty) {
    return '$providerPointerKey: not configured';
  }
  return '$providerPointerKey: $pointer';
}

String _configRootValue(LocalConfigDiscoverySnapshot? localConfig) {
  if (localConfig == null) {
    return 'Discovery pending';
  }
  if (!localConfig.installed) {
    return 'cc-switch not found at ${localConfig.rootPath}';
  }
  return localConfig.rootPath;
}

String _onOff(bool? value) {
  return value == true ? 'on' : 'off';
}
