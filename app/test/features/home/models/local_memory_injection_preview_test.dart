import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/data/local_memory_store.dart';
import 'package:schemaplexai_desktop/features/home/models/local_memory_injection_preview.dart';

void main() {
  test('includes active explicit normal project memories with attribution', () {
    final preview = buildLocalMemoryInjectionPreview(
      projectId: 'project_billing',
      conversationId: 'conv_refactor_order_api',
      memories: [
        _memory(
          id: 'memory_billing_refactor',
          content: 'Visible conversation summary: Refactor order API',
        ),
      ],
    );

    expect(preview.projectId, 'project_billing');
    expect(preview.conversationId, 'conv_refactor_order_api');
    expect(preview.includedMemories, hasLength(1));
    expect(preview.includedMemories.single.memoryId, 'memory_billing_refactor');
    expect(
      preview.includedMemories.single.reason,
      'Included: same project explicit memory',
    );
    expect(preview.excludedCount, 0);
    expect(preview.estimatedCharacterCount,
        'Visible conversation summary: Refactor order API'.length);
    expect(
      preview.safetyBoundary,
      'Attribution preview only; no prompt is sent and no hidden reasoning is stored.',
    );
  });

  test('excludes memories that are outside the desktop preview policy', () {
    final preview = buildLocalMemoryInjectionPreview(
      projectId: 'project_billing',
      conversationId: 'conv_refactor_order_api',
      memories: [
        _memory(id: 'different_project', projectId: 'project_qa'),
        _memory(id: 'inactive', status: 'ARCHIVED'),
        _memory(id: 'implicit', sourceType: 'IMPLICIT'),
        _memory(id: 'sensitive', sensitivity: 'HIGH'),
        _memory(id: 'included'),
      ],
    );

    expect(preview.includedMemories.map((memory) => memory.memoryId),
        ['included']);
    expect(preview.excludedCount, 4);
    expect(
      preview.candidates
          .where((candidate) => !candidate.included)
          .map((candidate) => candidate.reason),
      containsAll([
        'Excluded: different project',
        'Excluded: inactive memory',
        'Excluded: non-explicit source',
        'Excluded: sensitive memory blocked',
      ]),
    );
  });

  test('sorts pinned first then newest and applies preview limit', () {
    final preview = buildLocalMemoryInjectionPreview(
      projectId: 'project_billing',
      conversationId: 'conv_refactor_order_api',
      limit: 3,
      memories: [
        _memory(id: 'old', createdAt: '2026-06-01T09:00:00+08:00'),
        _memory(id: 'newest', createdAt: '2026-06-03T09:00:00+08:00'),
        _memory(
          id: 'pinned_old',
          pinned: true,
          createdAt: '2026-05-31T09:00:00+08:00',
        ),
        _memory(id: 'over_limit', createdAt: '2026-05-30T09:00:00+08:00'),
      ],
    );

    expect(
      preview.includedMemories.map((memory) => memory.memoryId),
      ['pinned_old', 'newest', 'old'],
    );
    expect(preview.excludedCount, 1);
    expect(
      preview.candidates
          .singleWhere(
            (candidate) => candidate.memoryId == 'over_limit',
          )
          .reason,
      'Excluded: outside preview limit',
    );
  });
}

LocalMemoryEntry _memory({
  required String id,
  String projectId = 'project_billing',
  String scope = 'USER_PROJECT',
  String status = 'ACTIVE',
  String sourceType = 'EXPLICIT',
  String sensitivity = 'NORMAL',
  String content = 'Visible conversation summary: Refactor order API',
  bool pinned = false,
  String createdAt = '2026-06-02T09:00:00+08:00',
}) {
  return LocalMemoryEntry(
    id: id,
    projectId: projectId,
    projectName: 'Billing Service',
    conversationId: 'conv_refactor_order_api',
    scope: scope,
    kind: 'EPISODIC_SUMMARY',
    sourceType: sourceType,
    status: status,
    sensitivity: sensitivity,
    content: content,
    pinned: pinned,
    createdAt: createdAt,
  );
}
