import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_execution_runbook_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_response_capture_preview.dart';

void main() {
  test('waits for runbook before capture plan is ready', () {
    final preview = buildLocalProviderResponseCapturePreview(
      runbook: _runbook(statusLabel: 'Waiting for saved audit', ready: false),
    );

    expect(preview.statusLabel, 'Waiting for runbook');
    expect(preview.ready, isFalse);
    expect(preview.blocked, isFalse);
    expect(preview.stageByKey('providerResponseStream')?.statusLabel,
        'Waiting');
  });

  test('blocks response capture when runbook is policy blocked', () {
    final preview = buildLocalProviderResponseCapturePreview(
      runbook: _runbook(
        statusLabel: 'Blocked by local policy',
        ready: false,
        blocked: true,
      ),
    );

    expect(preview.statusLabel, 'Blocked by local policy');
    expect(preview.ready, isFalse);
    expect(preview.blocked, isTrue);
    expect(preview.stageByKey('outputSafetyReview')?.statusLabel, 'Blocked');
  });

  test('rejects response capture when model request was rejected locally', () {
    final preview = buildLocalProviderResponseCapturePreview(
      runbook: _runbook(statusLabel: 'Rejected locally', ready: false),
    );

    expect(preview.statusLabel, 'Rejected locally');
    expect(preview.ready, isFalse);
    expect(preview.blocked, isFalse);
    expect(preview.stageByKey('providerResponseStream')?.statusLabel,
        'Rejected');
  });

  test('becomes capture plan ready after runbook is ready', () {
    final preview = buildLocalProviderResponseCapturePreview(
      runbook: _runbook(),
    );

    expect(preview.statusLabel, 'Capture plan ready');
    expect(preview.ready, isTrue);
    expect(preview.blocked, isFalse);
    expect(preview.stageByKey('outputSafetyReview')?.detail,
        contains('evaluateOutputSecurity=preview-only'));
  });

  test('keeps streaming, persistence, memory, and token usage disabled', () {
    final preview = buildLocalProviderResponseCapturePreview(
      runbook: _runbook(),
    );

    expect(preview.stageByKey('providerResponseStream')?.detail,
        contains('streamProviderResponse=false'));
    expect(preview.stageByKey('providerResponseStream')?.detail,
        contains('captureProviderChunks=false'));
    expect(preview.stageByKey('transcriptPersistence')?.detail,
        contains('persistChatMessages=false'));
    expect(preview.stageByKey('memoryExtraction')?.detail,
        contains('memoryExtraction=false'));
    expect(preview.stageByKey('tokenCostAccounting')?.detail,
        contains('recordTokenUsage=false'));
    expect(preview.safetyBoundary,
        'Response capture preview only. Provider streaming, transcript persistence, memory extraction, and token usage recording remain disabled in P2.');
  });
}

LocalProviderExecutionRunbookPreview _runbook({
  String statusLabel = 'Runbook ready',
  bool ready = true,
  bool blocked = false,
}) {
  return LocalProviderExecutionRunbookPreview(
    statusLabel: statusLabel,
    ready: ready,
    blocked: blocked,
    steps: const [
      LocalProviderExecutionRunbookStep(
        key: 'providerHandoff',
        title: 'Provider handoff boundary',
        statusLabel: 'Disabled in P2',
        detail:
            'sendProviderRequest=false; readProviderSecrets=false; instantiateProviderSdk=false.',
        source: 'Desktop local policy',
      ),
    ],
    safetyBoundary:
        'Runbook preview only. Provider requests, SDK creation, chat persistence, memory writes, and tool execution remain disabled in P2.',
  );
}
