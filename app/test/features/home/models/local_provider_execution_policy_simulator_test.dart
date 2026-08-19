import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_execution_policy_simulator.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_request_approval_gate.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_request_export_package_preview.dart';
import 'package:schemaplexai_desktop/features/settings/local_settings_store.dart';

void main() {
  test('waits until an export package is ready', () {
    final simulation = buildLocalProviderExecutionPolicySimulation(
      exportPackage: _exportPackage(
        statusLabel: 'Waiting for approval gate',
        ready: false,
        blocked: false,
      ),
      approvalGate: _gate(readyForApproval: false, blocked: false),
      selectedModel: _model(),
      settings: LocalSettingsPreferences.defaults(),
    );

    expect(simulation.statusLabel, 'Waiting for export package');
    expect(simulation.readyForExecution, isFalse);
    expect(simulation.blocked, isFalse);
    expect(simulation.checkByKey('providerNetwork')?.statusLabel,
        'Waiting for export package');
  });

  test('blocks when package or provider gate is policy blocked', () {
    final simulation = buildLocalProviderExecutionPolicySimulation(
      exportPackage: _exportPackage(
        statusLabel: 'Blocked by local policy',
        ready: false,
        blocked: true,
      ),
      approvalGate: _gate(readyForApproval: false, blocked: true),
      selectedModel: _model(protocol: 'local_magic'),
      settings: LocalSettingsPreferences.defaults(),
    );

    expect(simulation.statusLabel, 'Blocked by local policy');
    expect(simulation.readyForExecution, isFalse);
    expect(simulation.blocked, isTrue);
    expect(simulation.checkByKey('modelApproval')?.statusLabel,
        'Blocked by provider gate');
    expect(simulation.checkByKey('providerNetwork')?.summary,
        'Provider network is blocked by local policy.');
  });

  test('waits for model approval for export-ready packages', () {
    final simulation = buildLocalProviderExecutionPolicySimulation(
      exportPackage: _exportPackage(
        statusLabel: 'Export ready',
        ready: true,
        blocked: false,
      ),
      approvalGate: _gate(readyForApproval: true, blocked: false),
      selectedModel: _model(),
      settings: LocalSettingsPreferences.defaults(),
    );

    expect(simulation.statusLabel, 'Waiting for model approval');
    expect(simulation.readyForExecution, isFalse);
    expect(simulation.blocked, isFalse);
    expect(simulation.targetModelName, 'GPT-4.1 Turbo');
    expect(simulation.checkByKey('modelApproval')?.statusLabel,
        'Waiting for explicit approval');
    expect(simulation.checkByKey('providerNetwork')?.summary,
        'Provider network blocked in P2.');
    expect(simulation.checkByKey('providerSecrets')?.summary,
        'Provider secrets unavailable by policy.');
    expect(simulation.checkByKey('budgetAdmission')?.summary,
        'Budget admission preview only; no spend is reserved.');
    expect(simulation.checkByKey('toolExecution')?.summary,
        'Tool execution disabled for model request preview.');
    expect(simulation.checkByKey('memoryWrite')?.summary,
        'Memory write disabled for model request preview.');
    expect(simulation.safetyBoundary,
        'Policy simulation only. No model request can leave this device in P2.');
  });

  test('reflects local telemetry and indexing preferences', () {
    final settings = LocalSettingsPreferences(
      modelProvider: 'model-gpt-41',
      reasoningEffort: 'medium',
      riskThreshold: 'Medium and above',
      inlineExecution: true,
      bridgeFallback: true,
      requireFileApproval: true,
      requireShellApproval: true,
      requireSqlApproval: true,
      enableIndexing: false,
      enableTelemetry: true,
      disabledModelIds: const {},
    );

    final simulation = buildLocalProviderExecutionPolicySimulation(
      exportPackage: _exportPackage(
        statusLabel: 'Export ready',
        ready: true,
        blocked: false,
      ),
      approvalGate: _gate(readyForApproval: true, blocked: false),
      selectedModel: _model(),
      settings: settings,
    );

    expect(simulation.checkByKey('telemetry')?.summary,
        'Telemetry preference enabled locally; provider payload telemetry is still disabled in P2.');
    expect(simulation.checkByKey('indexing')?.summary,
        'Indexing disabled locally.');
  });

  test('does not expose secret-bearing policy keys', () {
    final simulation = buildLocalProviderExecutionPolicySimulation(
      exportPackage: _exportPackage(
        statusLabel: 'Export ready',
        ready: true,
        blocked: false,
      ),
      approvalGate: _gate(readyForApproval: true, blocked: false),
      selectedModel: _model(),
      settings: LocalSettingsPreferences.defaults(),
    );

    final keys = simulation.checks.map((check) => check.key.toLowerCase());

    expect(keys, isNot(contains('apikey')));
    expect(keys, isNot(contains('baseurl')));
    expect(keys, isNot(contains('headers')));
    expect(keys, isNot(contains('auth')));
    expect(keys, isNot(contains('env')));
  });
}

LocalProviderRequestExportPackagePreview _exportPackage({
  required String statusLabel,
  required bool ready,
  required bool blocked,
}) {
  return LocalProviderRequestExportPackagePreview(
    statusLabel: statusLabel,
    ready: ready,
    blocked: blocked,
    packageId: 'provider_package_model_direct_gpt_4_1_turbo_conv_refactor',
    requestKind: 'model_direct',
    targetModelName: 'GPT-4.1 Turbo',
    fields: const [
      LocalProviderRequestExportPackageField(
        key: 'packageId',
        label: 'packageId',
        value: 'provider_package_model_direct_gpt_4_1_turbo_conv_refactor',
        source: 'Desktop package preview',
      ),
      LocalProviderRequestExportPackageField(
        key: 'sendProviderRequest',
        label: 'sendProviderRequest',
        value: 'false',
        source: 'Desktop local policy',
      ),
    ],
    safetyBoundary:
        'Export package preview only. No file is written and no provider request is sent in P2.',
  );
}

LocalProviderRequestApprovalGate _gate({
  required bool readyForApproval,
  required bool blocked,
}) {
  return LocalProviderRequestApprovalGate(
    statusLabel: blocked ? 'Blocked by local policy' : 'Approval required',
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
