import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';

const localRouteErrorRateUnhealthyBasisPoints = 2000;
const localRouteErrorRateAttentionBasisPoints = 500;
const localRouteP95LatencyUnhealthyMs = 30000;
const localRouteMissingLatencyPenaltyMs = 1 << 30;
const localReasoningEffortOrder = ['low', 'medium', 'high'];

enum LocalRoutePlanStatus {
  ready,
  rerouted,
  blocked,
}

class LocalRouteCandidate {
  const LocalRouteCandidate({
    required this.model,
    required this.originalIndex,
    required this.originalRole,
  });

  final AiModelProfile model;
  final int originalIndex;
  final String originalRole;
}

class LocalRoutePlan {
  const LocalRoutePlan({
    required this.route,
    required this.status,
    required this.selectedModel,
    required this.executionChain,
    required this.skippedDisabledModelNames,
    required this.skippedInactiveModelNames,
    required this.skippedMissingModelIds,
    required this.summary,
  });

  final AiModelRoutePlan route;
  final LocalRoutePlanStatus status;
  final AiModelProfile? selectedModel;
  final List<LocalRouteCandidate> executionChain;
  final List<String> skippedDisabledModelNames;
  final List<String> skippedInactiveModelNames;
  final List<String> skippedMissingModelIds;
  final String summary;

  String get statusLabel {
    return switch (status) {
      LocalRoutePlanStatus.ready => 'ready',
      LocalRoutePlanStatus.rerouted => 'rerouted locally',
      LocalRoutePlanStatus.blocked => 'blocked locally',
    };
  }

  String get chainLabel {
    if (executionChain.isEmpty) {
      return 'Execution chain: none';
    }
    return 'Execution chain: ${executionChain.map((candidate) => candidate.model.name).join(' -> ')}';
  }

  String get selectedLabel {
    final selectedModel = this.selectedModel;
    if (selectedModel == null) {
      return 'Selected: none';
    }
    return 'Selected: ${selectedModel.name}';
  }
}

class LocalReasoningEffortResolution {
  const LocalReasoningEffortResolution({
    required this.requestedEffort,
    required this.effectiveEffort,
    required this.supportedEfforts,
    required this.selectedModelName,
    required this.message,
  });

  final String requestedEffort;
  final String effectiveEffort;
  final List<String> supportedEfforts;
  final String? selectedModelName;
  final String? message;

  bool get isDowngraded => requestedEffort != effectiveEffort;
}

class LocalModelRoutePlanner {
  const LocalModelRoutePlanner._();

  static LocalRoutePlan plan({
    required AiModelRoutePlan route,
    required ModelRuntimeSnapshot snapshot,
    required Set<String> disabledModelIds,
  }) {
    final modelIds = <String>{
      route.primaryModelId,
      ...route.fallbackModelIds,
    }.toList(growable: false);
    final candidates = <LocalRouteCandidate>[];
    final skippedDisabledModelNames = <String>[];
    final skippedInactiveModelNames = <String>[];
    final skippedMissingModelIds = <String>[];

    for (var index = 0; index < modelIds.length; index += 1) {
      final modelId = modelIds[index];
      final model = _modelById(snapshot, modelId);
      if (model == null) {
        skippedMissingModelIds.add(modelId);
        continue;
      }
      if (disabledModelIds.contains(modelId)) {
        skippedDisabledModelNames.add(model.name);
        continue;
      }
      if (!_isActive(model)) {
        skippedInactiveModelNames.add(model.name);
        continue;
      }
      candidates.add(
        LocalRouteCandidate(
          model: model,
          originalIndex: index,
          originalRole: index == 0 ? 'Primary' : 'Fallback',
        ),
      );
    }

    if (candidates.isEmpty) {
      return LocalRoutePlan(
        route: route,
        status: LocalRoutePlanStatus.blocked,
        selectedModel: null,
        executionChain: const <LocalRouteCandidate>[],
        skippedDisabledModelNames: List.unmodifiable(skippedDisabledModelNames),
        skippedInactiveModelNames: List.unmodifiable(skippedInactiveModelNames),
        skippedMissingModelIds: List.unmodifiable(skippedMissingModelIds),
        summary:
            'No enabled local models remain for ${route.name}; enable a route model before execution.',
      );
    }

    final orderedCandidates = _orderCandidates(candidates);
    final selectedModel = orderedCandidates.first.model;
    final originalPrimary = _modelById(snapshot, route.primaryModelId);
    final status = selectedModel.id == route.primaryModelId
        ? LocalRoutePlanStatus.ready
        : LocalRoutePlanStatus.rerouted;

    return LocalRoutePlan(
      route: route,
      status: status,
      selectedModel: selectedModel,
      executionChain: List.unmodifiable(orderedCandidates),
      skippedDisabledModelNames: List.unmodifiable(skippedDisabledModelNames),
      skippedInactiveModelNames: List.unmodifiable(skippedInactiveModelNames),
      skippedMissingModelIds: List.unmodifiable(skippedMissingModelIds),
      summary: _summaryForPlan(
        route: route,
        selectedModel: selectedModel,
        originalPrimary: originalPrimary,
        disabledModelNames: skippedDisabledModelNames,
      ),
    );
  }

  static LocalReasoningEffortResolution resolveReasoningEffort({
    required AiModelProfile? selectedModel,
    required String requestedEffort,
  }) {
    final requested = _normalizeReasoningEffort(requestedEffort);
    final supported = _supportedReasoningEfforts(selectedModel);
    if (selectedModel == null ||
        supported.isEmpty ||
        supported.contains(requested)) {
      return LocalReasoningEffortResolution(
        requestedEffort: requested,
        effectiveEffort: requested,
        supportedEfforts: supported.isEmpty
            ? localReasoningEffortOrder
            : List.unmodifiable(supported),
        selectedModelName: selectedModel?.name,
        message: null,
      );
    }

    final effective = _nearestSupportedReasoningEffort(
      requested: requested,
      supported: supported,
    );
    return LocalReasoningEffortResolution(
      requestedEffort: requested,
      effectiveEffort: effective,
      supportedEfforts: List.unmodifiable(supported),
      selectedModelName: selectedModel.name,
      message:
          '${_reasoningEffortLabel(requested)} is not supported by ${selectedModel.name}; using ${_reasoningEffortLabel(effective)}.',
    );
  }
}

List<LocalRouteCandidate> _orderCandidates(
  List<LocalRouteCandidate> candidates,
) {
  if (candidates.length <= 1) {
    return candidates;
  }

  final primaryCandidate =
      candidates.where((candidate) => candidate.originalIndex == 0).firstOrNull;
  if (primaryCandidate != null &&
      _isRouteHealthy(primaryCandidate.model) &&
      _isConnectivityHealthy(primaryCandidate.model)) {
    return candidates;
  }

  final hasHealthyFallback = candidates
      .where((candidate) => candidate.originalIndex > 0)
      .any((candidate) => _isRouteHealthy(candidate.model));
  if (primaryCandidate != null && !hasHealthyFallback) {
    return candidates;
  }

  final ordered = [...candidates];
  ordered.sort((left, right) {
    final healthCompare = _runtimeHealthPriority(left.model)
        .compareTo(_runtimeHealthPriority(right.model));
    if (healthCompare != 0) {
      return healthCompare;
    }
    final errorCompare = left.model.runtimeErrorRateBasisPoints
        .compareTo(right.model.runtimeErrorRateBasisPoints);
    if (errorCompare != 0) {
      return errorCompare;
    }
    final latencyCompare =
        _runtimeLatency(left.model).compareTo(_runtimeLatency(right.model));
    if (latencyCompare != 0) {
      return latencyCompare;
    }
    final connectivityCompare = _connectivityPriority(left.model)
        .compareTo(_connectivityPriority(right.model));
    if (connectivityCompare != 0) {
      return connectivityCompare;
    }
    return left.originalIndex.compareTo(right.originalIndex);
  });
  return ordered;
}

String _summaryForPlan({
  required AiModelRoutePlan route,
  required AiModelProfile selectedModel,
  required AiModelProfile? originalPrimary,
  required List<String> disabledModelNames,
}) {
  final primaryName = originalPrimary?.name ?? route.primaryModelId;
  if (disabledModelNames.contains(primaryName)) {
    return 'Primary $primaryName is disabled locally; selected ${selectedModel.name} from the local fallback chain.';
  }
  if (selectedModel.id != route.primaryModelId) {
    final healthLabel = originalPrimary == null
        ? 'missing'
        : _isRouteHealthy(originalPrimary)
            ? 'available'
            : 'degraded';
    return 'Primary $primaryName is $healthLabel; selected ${selectedModel.name} from the local fallback chain.';
  }
  return 'Primary ${selectedModel.name} remains first in the local route plan.';
}

AiModelProfile? _modelById(ModelRuntimeSnapshot snapshot, String id) {
  for (final model in snapshot.models) {
    if (model.id == id) {
      return model;
    }
  }
  return null;
}

bool _isActive(AiModelProfile model) {
  return model.status.toLowerCase() == 'active';
}

bool _isRouteHealthy(AiModelProfile model) {
  if (model.healthStatus == AiModelHealthStatus.unavailable) {
    return false;
  }
  if (model.runtimeRequestCount1M > 0) {
    return model.runtimeErrorRateBasisPoints <
            localRouteErrorRateUnhealthyBasisPoints &&
        model.runtimeP95LatencyMs < localRouteP95LatencyUnhealthyMs;
  }
  return _isConnectivityHealthy(model);
}

bool _isConnectivityHealthy(AiModelProfile model) {
  if (model.healthStatus == AiModelHealthStatus.unavailable) {
    return false;
  }
  return model.healthStatus == AiModelHealthStatus.healthy ||
      model.lastTestStatus.toLowerCase() == 'success';
}

int _runtimeHealthPriority(AiModelProfile model) {
  if (model.runtimeRequestCount1M > 0) {
    if (model.runtimeErrorRateBasisPoints >=
            localRouteErrorRateUnhealthyBasisPoints ||
        model.runtimeP95LatencyMs >= localRouteP95LatencyUnhealthyMs ||
        model.healthStatus == AiModelHealthStatus.unavailable) {
      return 2;
    }
    if (model.runtimeErrorRateBasisPoints >=
            localRouteErrorRateAttentionBasisPoints ||
        model.healthStatus == AiModelHealthStatus.degraded) {
      return 1;
    }
    return 0;
  }
  return _isConnectivityHealthy(model) ? 1 : 2;
}

int _runtimeLatency(AiModelProfile model) {
  if (model.runtimeP95LatencyMs > 0) {
    return model.runtimeP95LatencyMs;
  }
  if (model.lastTestLatencyMs > 0) {
    return model.lastTestLatencyMs;
  }
  return localRouteMissingLatencyPenaltyMs;
}

int _connectivityPriority(AiModelProfile model) {
  if (model.lastTestStatus.toLowerCase() == 'success') {
    return 0;
  }
  if (model.lastTestStatus.isEmpty) {
    return 1;
  }
  return 2;
}

String _normalizeReasoningEffort(String value) {
  final normalized = value.trim().toLowerCase();
  return localReasoningEffortOrder.contains(normalized) ? normalized : 'medium';
}

List<String> _supportedReasoningEfforts(AiModelProfile? model) {
  if (model == null || model.supportedReasoningEfforts.trim().isEmpty) {
    return const <String>[];
  }
  return model.supportedReasoningEfforts
      .split(',')
      .map(_normalizeReasoningEffort)
      .where(localReasoningEffortOrder.contains)
      .toSet()
      .toList()
    ..sort(
      (left, right) => localReasoningEffortOrder
          .indexOf(left)
          .compareTo(localReasoningEffortOrder.indexOf(right)),
    );
}

String _nearestSupportedReasoningEffort({
  required String requested,
  required List<String> supported,
}) {
  final requestedIndex = localReasoningEffortOrder.indexOf(requested);
  for (var index = requestedIndex; index >= 0; index -= 1) {
    final candidate = localReasoningEffortOrder[index];
    if (supported.contains(candidate)) {
      return candidate;
    }
  }
  for (var index = requestedIndex + 1;
      index < localReasoningEffortOrder.length;
      index += 1) {
    final candidate = localReasoningEffortOrder[index];
    if (supported.contains(candidate)) {
      return candidate;
    }
  }
  return 'medium';
}

String _reasoningEffortLabel(String effort) {
  return switch (effort) {
    'low' => 'Quick',
    'high' => 'Deep',
    _ => 'Balanced',
  };
}
