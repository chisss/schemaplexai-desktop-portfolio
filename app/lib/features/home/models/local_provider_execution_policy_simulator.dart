import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_request_approval_gate.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_request_export_package_preview.dart';
import 'package:schemaplexai_desktop/features/settings/local_settings_store.dart';

class LocalProviderExecutionPolicySimulation {
  const LocalProviderExecutionPolicySimulation({
    required this.statusLabel,
    required this.readyForExecution,
    required this.blocked,
    required this.targetModelName,
    required this.checks,
    required this.safetyBoundary,
  });

  final String statusLabel;
  final bool readyForExecution;
  final bool blocked;
  final String targetModelName;
  final List<LocalProviderExecutionPolicyCheck> checks;
  final String safetyBoundary;

  LocalProviderExecutionPolicyCheck? checkByKey(String key) {
    for (final check in checks) {
      if (check.key == key) {
        return check;
      }
    }
    return null;
  }
}

class LocalProviderExecutionPolicyCheck {
  const LocalProviderExecutionPolicyCheck({
    required this.key,
    required this.label,
    required this.statusLabel,
    required this.summary,
    required this.source,
  });

  final String key;
  final String label;
  final String statusLabel;
  final String summary;
  final String source;
}

LocalProviderExecutionPolicySimulation
    buildLocalProviderExecutionPolicySimulation({
  required LocalProviderRequestExportPackagePreview exportPackage,
  required LocalProviderRequestApprovalGate approvalGate,
  required AiModelProfile? selectedModel,
  required LocalSettingsPreferences settings,
}) {
  const safetyBoundary =
      'Policy simulation only. No model request can leave this device in P2.';
  final statusLabel = _statusLabel(exportPackage, approvalGate);
  final blocked = statusLabel == 'Blocked by local policy';
  final waitingForPackage = statusLabel == 'Waiting for export package';
  final targetModel = selectedModel?.name ?? exportPackage.targetModelName;
  final checks = <LocalProviderExecutionPolicyCheck>[
    LocalProviderExecutionPolicyCheck(
      key: 'modelApproval',
      label: 'modelApproval',
      statusLabel: _modelApprovalStatus(
        blocked: blocked,
        waitingForPackage: waitingForPackage,
      ),
      summary: _modelApprovalSummary(
        blocked: blocked,
        waitingForPackage: waitingForPackage,
      ),
      source: 'Provider Request Approval Gate',
    ),
    LocalProviderExecutionPolicyCheck(
      key: 'providerNetwork',
      label: 'providerNetwork',
      statusLabel: _networkStatus(
        blocked: blocked,
        waitingForPackage: waitingForPackage,
      ),
      summary: _networkSummary(
        blocked: blocked,
        waitingForPackage: waitingForPackage,
      ),
      source: 'Desktop local policy',
    ),
    const LocalProviderExecutionPolicyCheck(
      key: 'providerSecrets',
      label: 'providerSecrets',
      statusLabel: 'Unavailable',
      summary: 'Provider secrets unavailable by policy.',
      source: 'Desktop local policy',
    ),
    const LocalProviderExecutionPolicyCheck(
      key: 'budgetAdmission',
      label: 'budgetAdmission',
      statusLabel: 'Preview only',
      summary: 'Budget admission preview only; no spend is reserved.',
      source: 'Local model runtime budget preview',
    ),
    const LocalProviderExecutionPolicyCheck(
      key: 'toolExecution',
      label: 'toolExecution',
      statusLabel: 'Disabled',
      summary: 'Tool execution disabled for model request preview.',
      source: 'Desktop local policy',
    ),
    const LocalProviderExecutionPolicyCheck(
      key: 'memoryWrite',
      label: 'memoryWrite',
      statusLabel: 'Disabled',
      summary: 'Memory write disabled for model request preview.',
      source: 'Desktop local policy',
    ),
    LocalProviderExecutionPolicyCheck(
      key: 'telemetry',
      label: 'telemetry',
      statusLabel: settings.enableTelemetry ? 'Local preference on' : 'Off',
      summary: settings.enableTelemetry
          ? 'Telemetry preference enabled locally; provider payload telemetry is still disabled in P2.'
          : 'Telemetry off locally.',
      source: 'Local Settings',
    ),
    LocalProviderExecutionPolicyCheck(
      key: 'indexing',
      label: 'indexing',
      statusLabel: settings.enableIndexing ? 'Local context only' : 'Off',
      summary: settings.enableIndexing
          ? 'Indexing enabled for local context only; provider payloads are not indexed.'
          : 'Indexing disabled locally.',
      source: 'Local Settings',
    ),
  ];

  return LocalProviderExecutionPolicySimulation(
    statusLabel: statusLabel,
    readyForExecution: false,
    blocked: blocked,
    targetModelName: targetModel,
    checks: List.unmodifiable(checks),
    safetyBoundary: safetyBoundary,
  );
}

String _statusLabel(
  LocalProviderRequestExportPackagePreview exportPackage,
  LocalProviderRequestApprovalGate approvalGate,
) {
  if (exportPackage.blocked || approvalGate.blocked) {
    return 'Blocked by local policy';
  }
  if (!exportPackage.ready) {
    return 'Waiting for export package';
  }
  return 'Waiting for model approval';
}

String _modelApprovalStatus({
  required bool blocked,
  required bool waitingForPackage,
}) {
  if (blocked) {
    return 'Blocked by provider gate';
  }
  if (waitingForPackage) {
    return 'Waiting for export package';
  }
  return 'Waiting for explicit approval';
}

String _modelApprovalSummary({
  required bool blocked,
  required bool waitingForPackage,
}) {
  if (blocked) {
    return 'Provider request cannot request approval until local policy passes.';
  }
  if (waitingForPackage) {
    return 'Model approval waits for a sanitized export package.';
  }
  return 'Model request approval remains non-actionable in P2.';
}

String _networkStatus({
  required bool blocked,
  required bool waitingForPackage,
}) {
  if (waitingForPackage) {
    return 'Waiting for export package';
  }
  return blocked ? 'Blocked' : 'Blocked in P2';
}

String _networkSummary({
  required bool blocked,
  required bool waitingForPackage,
}) {
  if (waitingForPackage) {
    return 'Provider network waits for a sanitized export package.';
  }
  if (blocked) {
    return 'Provider network is blocked by local policy.';
  }
  return 'Provider network blocked in P2.';
}
