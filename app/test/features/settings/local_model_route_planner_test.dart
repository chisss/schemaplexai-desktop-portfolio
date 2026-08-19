import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/sample_home_data.dart';
import 'package:schemaplexai_desktop/features/settings/local_model_route_planner.dart';

void main() {
  final snapshot = sampleModelRuntimeSnapshot;
  final generalRoute = snapshot.routes.firstWhere(
    (route) => route.id == 'route-general-reasoning',
  );
  final costRoute = snapshot.routes.firstWhere(
    (route) => route.id == 'route-cost-budget',
  );

  test('keeps healthy primary model first in the local route plan', () {
    final plan = LocalModelRoutePlanner.plan(
      route: generalRoute,
      snapshot: snapshot,
      disabledModelIds: const <String>{},
    );

    expect(plan.status, LocalRoutePlanStatus.ready);
    expect(plan.selectedModel?.name, 'GPT-4.1 Turbo');
    expect(
      plan.executionChain.map((candidate) => candidate.model.name),
      ['GPT-4.1 Turbo', 'Claude Sonnet', 'DeepSeek Coder'],
    );
    expect(plan.summary, contains('Primary GPT-4.1 Turbo remains first'));
  });

  test('promotes healthy fallback when route primary is degraded', () {
    final plan = LocalModelRoutePlanner.plan(
      route: costRoute,
      snapshot: snapshot,
      disabledModelIds: const <String>{},
    );

    expect(plan.status, LocalRoutePlanStatus.rerouted);
    expect(plan.selectedModel?.name, 'Claude Sonnet');
    expect(
      plan.executionChain.map((candidate) => candidate.model.name),
      ['Claude Sonnet', 'GPT-4.1 Turbo', 'DeepSeek Coder'],
    );
    expect(plan.summary, contains('Primary DeepSeek Coder is degraded'));
  });

  test('removes locally disabled primary and selects first usable fallback',
      () {
    final plan = LocalModelRoutePlanner.plan(
      route: costRoute,
      snapshot: snapshot,
      disabledModelIds: const <String>{'model-deepseek-coder'},
    );

    expect(plan.status, LocalRoutePlanStatus.rerouted);
    expect(plan.selectedModel?.name, 'Claude Sonnet');
    expect(plan.skippedDisabledModelNames, ['DeepSeek Coder']);
    expect(plan.summary, contains('disabled locally'));
  });

  test('returns blocked plan when no route candidates remain locally usable',
      () {
    final plan = LocalModelRoutePlanner.plan(
      route: costRoute,
      snapshot: snapshot,
      disabledModelIds: const <String>{
        'model-deepseek-coder',
        'model-claude-sonnet',
        'model-gpt-41',
      },
    );

    expect(plan.status, LocalRoutePlanStatus.blocked);
    expect(plan.selectedModel, isNull);
    expect(plan.executionChain, isEmpty);
    expect(plan.summary, contains('No enabled local models remain'));
  });

  test('does not promote unavailable fallback with clean runtime metrics', () {
    const route = AiModelRoutePlan(
      id: 'route-boundary',
      name: 'Boundary route',
      matchDimension: 'task_type',
      primaryModelId: 'model-primary',
      fallbackModelIds: ['model-unavailable-fallback'],
      triggerSummary: 'Fallback on unhealthy primary.',
      status: 'active',
    );
    final snapshot = _snapshotWithModels(
      route: route,
      models: [
        _model(
          id: 'model-primary',
          name: 'Primary At Error Threshold',
          healthStatus: AiModelHealthStatus.degraded,
          lastTestStatus: 'timeout',
          runtimeRequestCount1M: 12,
          runtimeErrorRateBasisPoints: localRouteErrorRateUnhealthyBasisPoints,
          runtimeP95LatencyMs: 1500,
        ),
        _model(
          id: 'model-unavailable-fallback',
          name: 'Unavailable Fallback',
          healthStatus: AiModelHealthStatus.unavailable,
          lastTestStatus: 'failed',
          runtimeRequestCount1M: 12,
          runtimeErrorRateBasisPoints: 0,
          runtimeP95LatencyMs: 900,
        ),
      ],
    );

    final plan = LocalModelRoutePlanner.plan(
      route: route,
      snapshot: snapshot,
      disabledModelIds: const <String>{},
    );

    expect(plan.status, LocalRoutePlanStatus.ready);
    expect(plan.selectedModel?.name, 'Primary At Error Threshold');
    expect(
      plan.executionChain.map((candidate) => candidate.model.name),
      ['Primary At Error Threshold', 'Unavailable Fallback'],
    );
  });

  test('promotes fallback when primary error rate equals threshold', () {
    const route = AiModelRoutePlan(
      id: 'route-error-threshold',
      name: 'Error threshold route',
      matchDimension: 'task_type',
      primaryModelId: 'model-primary',
      fallbackModelIds: ['model-healthy-fallback'],
      triggerSummary: 'Fallback on unhealthy primary.',
      status: 'active',
    );
    final snapshot = _snapshotWithModels(
      route: route,
      models: [
        _model(
          id: 'model-primary',
          name: 'Primary At Error Threshold',
          healthStatus: AiModelHealthStatus.degraded,
          lastTestStatus: 'timeout',
          runtimeRequestCount1M: 12,
          runtimeErrorRateBasisPoints: localRouteErrorRateUnhealthyBasisPoints,
          runtimeP95LatencyMs: 1500,
        ),
        _model(
          id: 'model-healthy-fallback',
          name: 'Healthy Fallback',
          healthStatus: AiModelHealthStatus.healthy,
          lastTestStatus: 'success',
          runtimeRequestCount1M: 12,
          runtimeErrorRateBasisPoints: 0,
          runtimeP95LatencyMs: 900,
        ),
      ],
    );

    final plan = LocalModelRoutePlanner.plan(
      route: route,
      snapshot: snapshot,
      disabledModelIds: const <String>{},
    );

    expect(plan.status, LocalRoutePlanStatus.rerouted);
    expect(plan.selectedModel?.name, 'Healthy Fallback');
  });

  test('promotes fallback when primary p95 latency equals threshold', () {
    const route = AiModelRoutePlan(
      id: 'route-latency-threshold',
      name: 'Latency threshold route',
      matchDimension: 'task_type',
      primaryModelId: 'model-primary',
      fallbackModelIds: ['model-healthy-fallback'],
      triggerSummary: 'Fallback on unhealthy primary.',
      status: 'active',
    );
    final snapshot = _snapshotWithModels(
      route: route,
      models: [
        _model(
          id: 'model-primary',
          name: 'Primary At Latency Threshold',
          healthStatus: AiModelHealthStatus.degraded,
          lastTestStatus: 'timeout',
          runtimeRequestCount1M: 12,
          runtimeErrorRateBasisPoints: 0,
          runtimeP95LatencyMs: localRouteP95LatencyUnhealthyMs,
        ),
        _model(
          id: 'model-healthy-fallback',
          name: 'Healthy Fallback',
          healthStatus: AiModelHealthStatus.healthy,
          lastTestStatus: 'success',
          runtimeRequestCount1M: 12,
          runtimeErrorRateBasisPoints: 0,
          runtimeP95LatencyMs: 900,
        ),
      ],
    );

    final plan = LocalModelRoutePlanner.plan(
      route: route,
      snapshot: snapshot,
      disabledModelIds: const <String>{},
    );

    expect(plan.status, LocalRoutePlanStatus.rerouted);
    expect(plan.selectedModel?.name, 'Healthy Fallback');
  });

  test('downgrades unsupported high effort to medium for selected model', () {
    final model = _model(
      id: 'model-deepseek-coder',
      name: 'DeepSeek Coder',
      healthStatus: AiModelHealthStatus.healthy,
      lastTestStatus: 'success',
      runtimeRequestCount1M: 4,
      runtimeErrorRateBasisPoints: 0,
      runtimeP95LatencyMs: 900,
    );

    final resolution = LocalModelRoutePlanner.resolveReasoningEffort(
      selectedModel: model,
      requestedEffort: 'high',
    );

    expect(resolution.effectiveEffort, 'medium');
    expect(resolution.isDowngraded, isTrue);
    expect(
      resolution.message,
      'Deep is not supported by DeepSeek Coder; using Balanced.',
    );
  });

  test('keeps supported reasoning effort on selected model', () {
    final model = _model(
      id: 'model-gpt-41',
      name: 'GPT-4.1 Turbo',
      healthStatus: AiModelHealthStatus.healthy,
      lastTestStatus: 'success',
      runtimeRequestCount1M: 18,
      runtimeErrorRateBasisPoints: 0,
      runtimeP95LatencyMs: 1200,
    );

    final resolution = LocalModelRoutePlanner.resolveReasoningEffort(
      selectedModel: model,
      requestedEffort: 'medium',
    );

    expect(resolution.effectiveEffort, 'medium');
    expect(resolution.isDowngraded, isFalse);
    expect(resolution.message, isNull);
  });
}

ModelRuntimeSnapshot _snapshotWithModels({
  required AiModelRoutePlan route,
  required List<AiModelProfile> models,
}) {
  return ModelRuntimeSnapshot(
    defaultModelId: route.primaryModelId,
    activeRouteId: route.id,
    models: models,
    groups: const [],
    routes: [route],
    budget: sampleModelRuntimeSnapshot.budget,
    updatedAt: '2026-05-30T13:10:00+08:00',
  );
}

AiModelProfile _model({
  required String id,
  required String name,
  required AiModelHealthStatus healthStatus,
  required String lastTestStatus,
  required int runtimeRequestCount1M,
  required int runtimeErrorRateBasisPoints,
  required int runtimeP95LatencyMs,
}) {
  return AiModelProfile(
    id: id,
    name: name,
    provider: 'Local',
    providerCode: 'local',
    protocol: 'openai',
    modelId: id,
    useCase: 'general_reasoning',
    status: 'active',
    healthStatus: healthStatus,
    lastTestStatus: lastTestStatus,
    lastTestLatencyMs: runtimeP95LatencyMs,
    runtimeRequestCount1M: runtimeRequestCount1M,
    runtimeErrorRateBasisPoints: runtimeErrorRateBasisPoints,
    runtimeP95LatencyMs: runtimeP95LatencyMs,
    inputPricePerThousandTokensMicros: 1000,
    outputPricePerThousandTokensMicros: 3000,
    maxTokens: 4096,
    contextWindowTokens: 32768,
    timeoutSeconds: 60,
    retryCount: 2,
    supportedReasoningEfforts: 'low,medium',
    multimodal: false,
  );
}
