import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/home_task_intent.dart';
import 'package:schemaplexai_desktop/features/home/models/local_memory_injection_preview.dart';
import 'package:schemaplexai_desktop/features/settings/local_model_route_planner.dart';

class LocalPromptContextAssemblyPreview {
  const LocalPromptContextAssemblyPreview({
    required this.sections,
    required this.includedSectionCount,
    required this.estimatedCharacterCount,
    required this.safetyBoundary,
  });

  final List<LocalPromptContextSection> sections;
  final int includedSectionCount;
  final int estimatedCharacterCount;
  final String safetyBoundary;

  bool get readyForModelRequest {
    final userPrompt = sectionById('user_prompt');
    final project = sectionById('project_context');
    return userPrompt?.included == true && project?.included == true;
  }

  LocalPromptContextSection? sectionById(String id) {
    for (final section in sections) {
      if (section.id == id) {
        return section;
      }
    }
    return null;
  }
}

class LocalPromptContextSection {
  const LocalPromptContextSection({
    required this.id,
    required this.title,
    required this.source,
    required this.statusLabel,
    required this.evidenceSummary,
    required this.included,
    required this.estimatedCharacterCount,
  });

  final String id;
  final String title;
  final String source;
  final String statusLabel;
  final String evidenceSummary;
  final bool included;
  final int estimatedCharacterCount;
}

LocalPromptContextAssemblyPreview buildLocalPromptContextAssemblyPreview({
  required HomeTaskIntent? intent,
  required ProjectSummary? selectedProject,
  required ConversationSummary? selectedConversation,
  required LocalMemoryInjectionPreview memoryPreview,
  required LocalReasoningEffortResolution reasoningResolution,
}) {
  const safetyBoundary =
      'No prompt is sent in P2 preview mode. No tools execute and no hidden reasoning is stored.';
  final prompt = intent?.prompt.trim() ?? '';
  final sections = <LocalPromptContextSection>[
    LocalPromptContextSection(
      id: 'user_prompt',
      title: 'User Prompt',
      source: 'Prompt Composer',
      statusLabel: prompt.isEmpty ? 'Waiting for prompt' : 'Staged',
      evidenceSummary: prompt.isEmpty
          ? 'No user prompt has been staged yet.'
          : _truncateEvidence(prompt),
      included: prompt.isNotEmpty,
      estimatedCharacterCount: prompt.length,
    ),
    LocalPromptContextSection(
      id: 'project_context',
      title: 'Project Context',
      source: 'Local project catalog/native snapshot',
      statusLabel: selectedProject == null ? 'No project selected' : 'Included',
      evidenceSummary: selectedProject == null
          ? 'Select or import a local project before execution.'
          : '${selectedProject.name} · ${selectedProject.path} · ${selectedProject.status}',
      included: selectedProject != null,
      estimatedCharacterCount:
          selectedProject == null ? 0 : selectedProject.name.length,
    ),
    LocalPromptContextSection(
      id: 'conversation_context',
      title: 'Conversation Context',
      source: 'Local conversation summary',
      statusLabel: selectedConversation == null
          ? 'No conversation selected'
          : 'Included',
      evidenceSummary: selectedConversation == null
          ? 'No local conversation summary is selected.'
          : '${selectedConversation.title} · ${selectedConversation.updatedAt}',
      included: selectedConversation != null,
      estimatedCharacterCount:
          selectedConversation == null ? 0 : selectedConversation.title.length,
    ),
    LocalPromptContextSection(
      id: 'memory_context',
      title: 'Memory Context',
      source: 'Local memory attribution preview',
      statusLabel: memoryPreview.includedMemories.isEmpty
          ? 'No eligible memories'
          : 'Attribution preview',
      evidenceSummary:
          'Would reference ${memoryPreview.includedMemories.length} local ${_plural(memoryPreview.includedMemories.length, 'memory', 'memories')}; ${memoryPreview.excludedCount} excluded.',
      included: memoryPreview.includedMemories.isNotEmpty,
      estimatedCharacterCount: memoryPreview.estimatedCharacterCount,
    ),
    LocalPromptContextSection(
      id: 'model_reasoning',
      title: 'Model & Reasoning',
      source: 'Local model route planner',
      statusLabel: reasoningResolution.selectedModelName == null
          ? 'Route pending'
          : reasoningResolution.isDowngraded
              ? 'Adjusted locally'
              : 'Ready',
      evidenceSummary: _reasoningEvidence(reasoningResolution),
      included: true,
      estimatedCharacterCount:
          reasoningResolution.selectedModelName?.length ?? 0,
    ),
    const LocalPromptContextSection(
      id: 'p2_safety_boundary',
      title: 'P2 Safety Boundary',
      source: 'Desktop local policy',
      statusLabel: 'Context preview',
      evidenceSummary: safetyBoundary,
      included: true,
      estimatedCharacterCount: safetyBoundary.length,
    ),
  ];

  return LocalPromptContextAssemblyPreview(
    sections: List.unmodifiable(sections),
    includedSectionCount: sections.where((section) => section.included).length,
    estimatedCharacterCount: sections.fold<int>(
      0,
      (total, section) => total + section.estimatedCharacterCount,
    ),
    safetyBoundary: safetyBoundary,
  );
}

String _reasoningEvidence(LocalReasoningEffortResolution resolution) {
  final model = resolution.selectedModelName ?? 'Model selection pending';
  final base =
      '$model · Reasoning effort: ${_effortLabel(resolution.effectiveEffort)}';
  final requested = resolution.requestedEffort == resolution.effectiveEffort
      ? ''
      : ' · requested ${_effortLabel(resolution.requestedEffort)}';
  final message = resolution.message == null ? '' : ' · ${resolution.message}';
  return '$base$requested$message';
}

String _effortLabel(String effort) {
  return switch (effort) {
    'low' => 'Quick',
    'high' => 'Deep',
    _ => 'Balanced',
  };
}

String _plural(int count, String singular, String plural) {
  return count == 1 ? singular : plural;
}

String _truncateEvidence(String value) {
  if (value.length <= 160) {
    return value;
  }
  return '${value.substring(0, 157)}...';
}
