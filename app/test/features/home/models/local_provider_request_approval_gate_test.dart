import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/local_pending_approval.dart';
import 'package:schemaplexai_desktop/features/home/models/local_prompt_request_draft_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_adapter_dry_run_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_request_approval_gate.dart';

void main() {
  test('waits until a provider adapter dry-run is ready', () {
    final gate = buildLocalProviderRequestApprovalGate(
      requestDraft: _waitingDraft(),
      providerDryRun: _dryRun(
        statusLabel: 'Waiting for request draft',
        ready: false,
      ),
      selectedModel: _model(),
    );

    expect(gate.statusLabel, 'Waiting for provider readiness');
    expect(gate.readyForApproval, isFalse);
    expect(gate.blocked, isFalse);
    expect(gate.pendingApprovalSource, isNull);
    expect(gate.fieldByKey('providerRequest')?.value,
        'No provider request is sent before approval.');
  });

  test('blocks provider requests when the adapter is policy blocked', () {
    final gate = buildLocalProviderRequestApprovalGate(
      requestDraft: _readyDraft(),
      providerDryRun: _dryRun(
        statusLabel: 'Unsupported protocol',
        ready: false,
      ),
      selectedModel: _model(protocol: 'local_magic'),
    );

    expect(gate.statusLabel, 'Blocked by local policy');
    expect(gate.readyForApproval, isFalse);
    expect(gate.blocked, isTrue);
    expect(gate.risk, RiskLevel.high);
    expect(gate.pendingApprovalSource?.kind,
        LocalPendingApprovalKind.modelRequest);
    expect(gate.pendingApprovalSource?.statusLabel, 'Blocked by policy');
  });

  test('creates a model request approval preview for ready dry-runs', () {
    final gate = buildLocalProviderRequestApprovalGate(
      requestDraft: _readyDraft(),
      providerDryRun: _dryRun(statusLabel: 'Dry-run ready', ready: true),
      selectedModel: _model(),
    );

    expect(gate.statusLabel, 'Approval required');
    expect(gate.readyForApproval, isTrue);
    expect(gate.blocked, isFalse);
    expect(gate.risk, RiskLevel.high);
    expect(gate.fieldByKey('networkAccess')?.value,
        'Provider HTTPS request requires explicit future approval.');
    expect(gate.fieldByKey('projectedCost')?.value,
        'Input \$0.0100 / Output \$0.0300 per 1K tokens');
    expect(gate.pendingApprovalSource?.kind,
        LocalPendingApprovalKind.modelRequest);
    expect(gate.pendingApprovalSource?.title, 'Model request approval preview');
    expect(gate.pendingApprovalSource?.statusLabel, 'Approval required');
    expect(gate.pendingApprovalSource?.blockedResource, 'GPT-4.1 Turbo');
  });

  test('keeps route pending evidence when selected model is unavailable', () {
    final gate = buildLocalProviderRequestApprovalGate(
      requestDraft: _readyDraft(),
      providerDryRun: _dryRun(statusLabel: 'Dry-run ready', ready: true),
      selectedModel: null,
    );

    expect(gate.statusLabel, 'Approval required');
    expect(gate.fieldByKey('projectedCost')?.value, 'Route pending');
    expect(gate.pendingApprovalSource?.blockedResource, 'GPT-4.1 Turbo');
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
        key: 'reasoningStrength',
        label: 'reasoningStrength',
        value: 'medium',
        source: 'Local model capability resolution',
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

LocalProviderAdapterDryRunPreview _dryRun({
  required String statusLabel,
  required bool ready,
}) {
  return LocalProviderAdapterDryRunPreview(
    statusLabel: statusLabel,
    ready: ready,
    adapterFamily: ready ? 'OpenAI-compatible' : 'Unsupported protocol',
    fields: const [
      LocalProviderAdapterDryRunField(
        key: 'provider',
        label: 'provider',
        value: 'OpenAI',
        source: 'Local model runtime',
      ),
      LocalProviderAdapterDryRunField(
        key: 'providerPointer',
        label: 'providerPointer',
        value: 'codex: openai-codex',
        source: 'Safe cc-switch metadata',
      ),
    ],
    safetyBoundary:
        'Provider adapter dry-run only. No provider request is sent in P2.',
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
