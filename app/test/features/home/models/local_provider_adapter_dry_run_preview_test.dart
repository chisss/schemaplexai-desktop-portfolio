import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/local_prompt_request_draft_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_adapter_dry_run_preview.dart';
import 'package:schemaplexai_desktop/features/settings/local_config_discovery.dart';
import 'package:schemaplexai_desktop/features/settings/local_model_route_planner.dart';

void main() {
  test('builds a ready OpenAI-compatible provider dry-run', () {
    final preview = buildLocalProviderAdapterDryRunPreview(
      requestDraft: _readyDraft(),
      selectedModel: _model(protocol: 'openai', providerCode: 'openai'),
      localConfig: _installedConfig(),
      reasoningResolution: _reasoningResolution(),
    );

    expect(preview.ready, isTrue);
    expect(preview.statusLabel, 'Dry-run ready');
    expect(preview.adapterFamily, 'OpenAI-compatible');
    expect(preview.fieldByKey('provider')?.value, 'OpenAI');
    expect(preview.fieldByKey('protocol')?.value, 'openai');
    expect(preview.fieldByKey('modelId')?.value, 'gpt-4.1');
    expect(preview.fieldByKey('providerPointer')?.value, 'codex: openai-codex');
    expect(preview.fieldByKey('reasoningStrength')?.value, 'medium');
    expect(preview.fieldByKey('providerSecrets')?.value,
        'Provider secrets are not imported.');
    expect(preview.fieldByKey('providerRequest')?.value,
        'No provider request is sent in P2.');
  });

  test('waits when request draft is not ready', () {
    final preview = buildLocalProviderAdapterDryRunPreview(
      requestDraft: _waitingDraft(),
      selectedModel: _model(protocol: 'openai', providerCode: 'openai'),
      localConfig: _installedConfig(),
      reasoningResolution: _reasoningResolution(),
    );

    expect(preview.ready, isFalse);
    expect(preview.statusLabel, 'Waiting for request draft');
    expect(preview.fieldByKey('requestDraft')?.value, 'Waiting for prompt');
  });

  test('blocks dry-run when local config is missing', () {
    final preview = buildLocalProviderAdapterDryRunPreview(
      requestDraft: _readyDraft(),
      selectedModel: _model(protocol: 'openai', providerCode: 'openai'),
      localConfig: _missingConfig(),
      reasoningResolution: _reasoningResolution(),
    );

    expect(preview.ready, isFalse);
    expect(preview.statusLabel, 'Config missing');
    expect(preview.fieldByKey('configRoot')?.value, contains('not found'));
  });

  test('blocks unsupported adapter protocols', () {
    final preview = buildLocalProviderAdapterDryRunPreview(
      requestDraft: _readyDraft(),
      selectedModel: _model(protocol: 'local_magic', providerCode: 'magic'),
      localConfig: _installedConfig(),
      reasoningResolution: _reasoningResolution(),
    );

    expect(preview.ready, isFalse);
    expect(preview.statusLabel, 'Unsupported protocol');
    expect(preview.adapterFamily, 'Unsupported protocol');
  });
}

LocalPromptRequestDraftPreview _readyDraft() {
  return const LocalPromptRequestDraftPreview(
    requestKind: 'model_direct',
    statusLabel: 'Draft ready',
    ready: true,
    targetModelName: 'GPT-4.1 Turbo',
    fields: [],
    safetyBoundary: 'Request draft is local only.',
  );
}

LocalPromptRequestDraftPreview _waitingDraft() {
  return const LocalPromptRequestDraftPreview(
    requestKind: 'model_direct',
    statusLabel: 'Waiting for prompt',
    ready: false,
    targetModelName: 'GPT-4.1 Turbo',
    fields: [],
    safetyBoundary: 'Request draft is local only.',
  );
}

AiModelProfile _model({
  required String protocol,
  required String providerCode,
}) {
  return AiModelProfile(
    id: 'model-gpt-41',
    name: 'GPT-4.1 Turbo',
    provider: 'OpenAI',
    providerCode: providerCode,
    protocol: protocol,
    modelId: 'gpt-4.1',
    useCase: 'general_reasoning',
    status: 'active',
    healthStatus: AiModelHealthStatus.healthy,
    lastTestStatus: 'success',
    lastTestLatencyMs: 842,
    runtimeRequestCount1M: 18,
    runtimeErrorRateBasisPoints: 120,
    runtimeP95LatencyMs: 1480,
    inputPricePerThousandTokensMicros: 10000,
    outputPricePerThousandTokensMicros: 30000,
    maxTokens: 4096,
    contextWindowTokens: 32768,
    timeoutSeconds: 60,
    retryCount: 2,
    supportedReasoningEfforts: 'low,medium,high',
    multimodal: true,
  );
}

LocalConfigDiscoverySnapshot _installedConfig() {
  return const LocalConfigDiscoverySnapshot(
    sourceLabel: 'cc-switch',
    rootPath: '/Users/test/.cc-switch',
    installed: true,
    currentProviders: {
      'claude': 'anthropic-main',
      'codex': 'openai-codex',
      'gemini': 'gemini-lab',
    },
    localProxyEnabled: true,
    failoverEnabled: true,
    skillStorageLocation: '/Users/test/.cc-switch/skills',
    databaseCatalogPresent: true,
    skills: [],
    mcpServers: [],
    warnings: [],
  );
}

LocalConfigDiscoverySnapshot _missingConfig() {
  return const LocalConfigDiscoverySnapshot(
    sourceLabel: 'cc-switch',
    rootPath: '/Users/test/.cc-switch',
    installed: false,
    currentProviders: {},
    localProxyEnabled: false,
    failoverEnabled: false,
    skillStorageLocation: null,
    databaseCatalogPresent: false,
    skills: [],
    mcpServers: [],
    warnings: ['cc-switch settings.json not found.'],
  );
}

LocalReasoningEffortResolution _reasoningResolution() {
  return const LocalReasoningEffortResolution(
    requestedEffort: 'high',
    effectiveEffort: 'medium',
    supportedEfforts: ['low', 'medium'],
    selectedModelName: 'GPT-4.1 Turbo',
    message: 'Deep is not supported by GPT-4.1 Turbo; using Balanced.',
  );
}
