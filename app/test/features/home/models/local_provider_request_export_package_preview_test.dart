import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/local_prompt_request_draft_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_adapter_dry_run_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_request_approval_gate.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_request_export_package_preview.dart';

void main() {
  test('waits until the provider request approval gate is ready', () {
    final preview = buildLocalProviderRequestExportPackagePreview(
      requestDraft: _waitingDraft(),
      providerDryRun: _dryRun(statusLabel: 'Waiting for request draft'),
      approvalGate: _gate(
        statusLabel: 'Waiting for provider readiness',
        readyForApproval: false,
        blocked: false,
      ),
      selectedModel: _model(),
    );

    expect(preview.statusLabel, 'Waiting for approval gate');
    expect(preview.ready, isFalse);
    expect(preview.blocked, isFalse);
    expect(preview.fieldByKey('sendProviderRequest')?.value, 'false');
    expect(preview.safetyBoundary, contains('No file is written'));
  });

  test('blocks export package preview when the provider gate is blocked', () {
    final preview = buildLocalProviderRequestExportPackagePreview(
      requestDraft: _readyDraft(),
      providerDryRun: _dryRun(statusLabel: 'Unsupported protocol'),
      approvalGate: _gate(
        statusLabel: 'Blocked by local policy',
        readyForApproval: false,
        blocked: true,
      ),
      selectedModel: _model(protocol: 'local_magic'),
    );

    expect(preview.statusLabel, 'Blocked by local policy');
    expect(preview.ready, isFalse);
    expect(preview.blocked, isTrue);
    expect(preview.fieldByKey('provider')?.value, 'OpenAI');
    expect(preview.fieldByKey('adapterFamily')?.value, 'Unsupported protocol');
  });

  test('builds an export-ready sanitized package summary', () {
    final preview = buildLocalProviderRequestExportPackagePreview(
      requestDraft: _readyDraft(),
      providerDryRun: _dryRun(statusLabel: 'Dry-run ready'),
      approvalGate: _gate(
        statusLabel: 'Approval required',
        readyForApproval: true,
        blocked: false,
      ),
      selectedModel: _model(),
    );

    expect(preview.statusLabel, 'Export ready');
    expect(preview.ready, isTrue);
    expect(preview.blocked, isFalse);
    expect(preview.packageId,
        'provider_package_model_direct_gpt_4_1_turbo_conv_refactor');
    expect(preview.requestKind, 'model_direct');
    expect(preview.targetModelName, 'GPT-4.1 Turbo');
    expect(preview.fieldByKey('packageId')?.value, preview.packageId);
    expect(preview.fieldByKey('provider')?.value, 'OpenAI');
    expect(preview.fieldByKey('adapterFamily')?.value, 'OpenAI-compatible');
    expect(preview.fieldByKey('reasoningStrength')?.value, 'medium');
    expect(preview.fieldByKey('conversationId')?.value, 'conv_refactor');
    expect(preview.fieldByKey('contextSectionIds')?.value, '[]');
    expect(preview.fieldByKey('visibleFieldCount')?.value, '4');
    expect(preview.fieldByKey('sendProviderRequest')?.value, 'false');
    expect(preview.fieldByKey('importProviderSecrets')?.value, 'false');
    expect(preview.fieldByKey('executeTools')?.value, 'false');
    expect(preview.fieldByKey('memoryWriteEnabled')?.value, 'false');
    expect(preview.safetyBoundary,
        'Export package preview only. No file is written and no provider request is sent in P2.');
  });

  test('does not expose secret-bearing package fields', () {
    final preview = buildLocalProviderRequestExportPackagePreview(
      requestDraft: _readyDraft(),
      providerDryRun: _dryRun(statusLabel: 'Dry-run ready'),
      approvalGate: _gate(
        statusLabel: 'Approval required',
        readyForApproval: true,
        blocked: false,
      ),
      selectedModel: _model(),
    );

    final keys = preview.fields.map((field) => field.key.toLowerCase());

    expect(keys, isNot(contains('apikey')));
    expect(keys, isNot(contains('baseurl')));
    expect(keys, isNot(contains('headers')));
    expect(keys, isNot(contains('auth')));
    expect(keys, isNot(contains('env')));
  });
}

LocalPromptRequestDraftPreview _readyDraft() {
  return const LocalPromptRequestDraftPreview(
    requestKind: 'model_direct',
    statusLabel: 'Draft ready',
    ready: true,
    targetModelName: 'GPT-4.1 Turbo',
    fields: [
      LocalPromptRequestDraftField(
        key: 'userMessage',
        label: 'userMessage',
        value: 'Refactor order API safely',
        source: 'Prompt Composer',
      ),
      LocalPromptRequestDraftField(
        key: 'conversationId',
        label: 'conversationId',
        value: 'conv_refactor',
        source: 'Local conversation summary',
      ),
      LocalPromptRequestDraftField(
        key: 'reasoningStrength',
        label: 'reasoningStrength',
        value: 'medium',
        source: 'Local model capability resolution',
      ),
      LocalPromptRequestDraftField(
        key: 'outputFormat',
        label: 'outputFormat',
        value: 'markdown',
        source: 'Desktop default',
      ),
    ],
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

LocalProviderAdapterDryRunPreview _dryRun({required String statusLabel}) {
  return LocalProviderAdapterDryRunPreview(
    statusLabel: statusLabel,
    ready: statusLabel == 'Dry-run ready',
    adapterFamily: statusLabel == 'Unsupported protocol'
        ? statusLabel
        : 'OpenAI-compatible',
    fields: const [
      LocalProviderAdapterDryRunField(
        key: 'provider',
        label: 'provider',
        value: 'OpenAI',
        source: 'Local model runtime',
      ),
      LocalProviderAdapterDryRunField(
        key: 'modelId',
        label: 'modelId',
        value: 'gpt-4.1',
        source: 'Local model runtime',
      ),
    ],
    safetyBoundary:
        'Provider adapter dry-run only. No provider request is sent in P2.',
  );
}

LocalProviderRequestApprovalGate _gate({
  required String statusLabel,
  required bool readyForApproval,
  required bool blocked,
}) {
  return LocalProviderRequestApprovalGate(
    statusLabel: statusLabel,
    readyForApproval: readyForApproval,
    blocked: blocked,
    risk: RiskLevel.high,
    fields: const [],
    safetyBoundary:
        'No provider request is sent before a future explicit approval flow.',
    pendingApprovalSource: null,
  );
}

AiModelProfile _model({String protocol = 'openai'}) {
  return AiModelProfile(
    id: 'model-gpt-41',
    name: 'GPT-4.1 Turbo',
    provider: 'OpenAI',
    providerCode: 'openai',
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
