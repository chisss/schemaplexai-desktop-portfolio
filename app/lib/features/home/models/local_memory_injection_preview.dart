import 'package:schemaplexai_desktop/features/home/data/local_memory_store.dart';

class LocalMemoryInjectionPreview {
  const LocalMemoryInjectionPreview({
    required this.projectId,
    required this.conversationId,
    required this.includedMemories,
    required this.candidates,
    required this.excludedCount,
    required this.estimatedCharacterCount,
    required this.safetyBoundary,
  });

  final String projectId;
  final String conversationId;
  final List<LocalMemoryInjectionCandidate> includedMemories;
  final List<LocalMemoryInjectionCandidate> candidates;
  final int excludedCount;
  final int estimatedCharacterCount;
  final String safetyBoundary;
}

class LocalMemoryInjectionCandidate {
  const LocalMemoryInjectionCandidate({
    required this.memoryId,
    required this.content,
    required this.scope,
    required this.kind,
    required this.sourceType,
    required this.sensitivity,
    required this.reason,
    required this.included,
  });

  final String memoryId;
  final String content;
  final String scope;
  final String kind;
  final String sourceType;
  final String sensitivity;
  final String reason;
  final bool included;
}

LocalMemoryInjectionPreview buildLocalMemoryInjectionPreview({
  required String projectId,
  required String conversationId,
  required List<LocalMemoryEntry> memories,
  int limit = 3,
}) {
  final safeLimit = limit < 0 ? 0 : limit;
  final excludedCandidates = <LocalMemoryInjectionCandidate>[];
  final eligibleMemories = <LocalMemoryEntry>[];

  for (final memory in memories) {
    final excludedReason = _excludedReason(memory, projectId);
    if (excludedReason == null) {
      eligibleMemories.add(memory);
    } else {
      excludedCandidates.add(_candidate(memory, excludedReason, false));
    }
  }

  eligibleMemories.sort(_comparePreviewOrder);
  final includedCandidates = <LocalMemoryInjectionCandidate>[];
  final overLimitCandidates = <LocalMemoryInjectionCandidate>[];

  for (var index = 0; index < eligibleMemories.length; index += 1) {
    final memory = eligibleMemories[index];
    if (index < safeLimit) {
      includedCandidates.add(
        _candidate(memory, 'Included: same project explicit memory', true),
      );
    } else {
      overLimitCandidates.add(
        _candidate(memory, 'Excluded: outside preview limit', false),
      );
    }
  }

  final candidates = <LocalMemoryInjectionCandidate>[
    ...includedCandidates,
    ...excludedCandidates,
    ...overLimitCandidates,
  ];

  return LocalMemoryInjectionPreview(
    projectId: projectId,
    conversationId: conversationId,
    includedMemories: List.unmodifiable(includedCandidates),
    candidates: List.unmodifiable(candidates),
    excludedCount: candidates.where((candidate) => !candidate.included).length,
    estimatedCharacterCount: includedCandidates.fold<int>(
      0,
      (total, candidate) => total + candidate.content.length,
    ),
    safetyBoundary:
        'Attribution preview only; no prompt is sent and no hidden reasoning is stored.',
  );
}

String? _excludedReason(LocalMemoryEntry memory, String projectId) {
  if (memory.projectId != projectId) {
    return 'Excluded: different project';
  }
  if (memory.scope != 'USER_PROJECT') {
    return 'Excluded: unsupported scope';
  }
  if (memory.status != 'ACTIVE') {
    return 'Excluded: inactive memory';
  }
  if (memory.sourceType != 'EXPLICIT') {
    return 'Excluded: non-explicit source';
  }
  if (memory.sensitivity != 'NORMAL') {
    return 'Excluded: sensitive memory blocked';
  }
  return null;
}

LocalMemoryInjectionCandidate _candidate(
  LocalMemoryEntry memory,
  String reason,
  bool included,
) {
  return LocalMemoryInjectionCandidate(
    memoryId: memory.id,
    content: memory.content,
    scope: memory.scope,
    kind: memory.kind,
    sourceType: memory.sourceType,
    sensitivity: memory.sensitivity,
    reason: reason,
    included: included,
  );
}

int _comparePreviewOrder(LocalMemoryEntry left, LocalMemoryEntry right) {
  if (left.pinned != right.pinned) {
    return left.pinned ? -1 : 1;
  }
  final rightCreatedAt = DateTime.tryParse(right.createdAt);
  final leftCreatedAt = DateTime.tryParse(left.createdAt);
  if (leftCreatedAt != null && rightCreatedAt != null) {
    return rightCreatedAt.compareTo(leftCreatedAt);
  }
  return right.createdAt.compareTo(left.createdAt);
}
