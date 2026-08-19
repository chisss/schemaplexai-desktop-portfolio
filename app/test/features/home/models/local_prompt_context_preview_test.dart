import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/home_task_intent.dart';
import 'package:schemaplexai_desktop/features/home/models/local_memory_injection_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_prompt_context_preview.dart';
import 'package:schemaplexai_desktop/features/settings/local_model_route_planner.dart';

void main() {
  test('assembles staged local prompt context sections', () {
    final preview = buildLocalPromptContextAssemblyPreview(
      intent: const HomeTaskIntent(
        mode: HomeTaskMode.project,
        prompt: 'Refactor order API safely',
        projectId: 'project_billing',
        projectName: 'Billing Service',
        projectPath: '/workspace/billing',
        reasoningEffort: 'high',
      ),
      selectedProject: _project(),
      selectedConversation: _conversation(),
      memoryPreview: _memoryPreview(),
      reasoningResolution: const LocalReasoningEffortResolution(
        requestedEffort: 'high',
        effectiveEffort: 'medium',
        supportedEfforts: ['low', 'medium'],
        selectedModelName: 'DeepSeek Coder',
        message: 'Deep is not supported by DeepSeek Coder; using Balanced.',
      ),
    );

    expect(
        preview.sections.map((section) => section.title),
        containsAll([
          'User Prompt',
          'Project Context',
          'Conversation Context',
          'Memory Context',
          'Model & Reasoning',
          'P2 Safety Boundary',
        ]));
    expect(preview.sectionById('user_prompt')?.statusLabel, 'Staged');
    expect(preview.sectionById('memory_context')?.statusLabel,
        'Attribution preview');
    expect(preview.sectionById('memory_context')?.evidenceSummary,
        contains('Would reference 1 local memory'));
    expect(preview.sectionById('model_reasoning')?.evidenceSummary,
        contains('DeepSeek Coder'));
    expect(preview.sectionById('model_reasoning')?.evidenceSummary,
        contains('using Balanced'));
    expect(preview.includedSectionCount, 6);
    expect(preview.estimatedCharacterCount, greaterThan(0));
    expect(preview.safetyBoundary, contains('No prompt is sent'));
  });

  test('shows waiting state when no prompt has been staged', () {
    final preview = buildLocalPromptContextAssemblyPreview(
      intent: null,
      selectedProject: _project(),
      selectedConversation: _conversation(),
      memoryPreview: _memoryPreview(includedCount: 0),
      reasoningResolution: const LocalReasoningEffortResolution(
        requestedEffort: 'medium',
        effectiveEffort: 'medium',
        supportedEfforts: ['low', 'medium', 'high'],
        selectedModelName: null,
        message: null,
      ),
    );

    expect(preview.readyForModelRequest, isFalse);
    expect(
        preview.sectionById('user_prompt')?.statusLabel, 'Waiting for prompt');
    expect(preview.sectionById('user_prompt')?.included, isFalse);
    expect(preview.sectionById('memory_context')?.statusLabel,
        'No eligible memories');
    expect(preview.sectionById('model_reasoning')?.evidenceSummary,
        contains('Model selection pending'));
  });

  test('truncates long prompt evidence without changing character estimate',
      () {
    final longPrompt = 'a' * 220;
    final preview = buildLocalPromptContextAssemblyPreview(
      intent: HomeTaskIntent(
        mode: HomeTaskMode.project,
        prompt: longPrompt,
        projectId: 'project_billing',
        projectName: 'Billing Service',
        projectPath: '/workspace/billing',
        reasoningEffort: 'medium',
      ),
      selectedProject: _project(),
      selectedConversation: null,
      memoryPreview: _memoryPreview(includedCount: 0),
      reasoningResolution: const LocalReasoningEffortResolution(
        requestedEffort: 'medium',
        effectiveEffort: 'medium',
        supportedEfforts: ['medium'],
        selectedModelName: 'Claude Sonnet',
        message: null,
      ),
    );

    final userPrompt = preview.sectionById('user_prompt')!;
    expect(userPrompt.estimatedCharacterCount, 220);
    expect(userPrompt.evidenceSummary.length, lessThan(190));
    expect(userPrompt.evidenceSummary, endsWith('...'));
  });
}

ProjectSummary _project() {
  return const ProjectSummary(
    id: 'project_billing',
    name: 'Billing Service',
    path: '/workspace/billing',
    status: 'available',
    pendingCount: 2,
  );
}

ConversationSummary _conversation() {
  return const ConversationSummary(
    id: 'conv_refactor',
    title: 'Refactor order API',
    projectName: 'Billing Service',
    updatedAt: '2026-06-04T09:00:00+08:00',
  );
}

LocalMemoryInjectionPreview _memoryPreview({int includedCount = 1}) {
  final included = List<LocalMemoryInjectionCandidate>.generate(
    includedCount,
    (index) => LocalMemoryInjectionCandidate(
      memoryId: 'memory_$index',
      content: 'Use repository pattern for order writes.',
      scope: 'USER_PROJECT',
      kind: 'EPISODIC_SUMMARY',
      sourceType: 'EXPLICIT',
      sensitivity: 'NORMAL',
      reason: 'Included: same project explicit memory',
      included: true,
    ),
  );
  return LocalMemoryInjectionPreview(
    projectId: 'project_billing',
    conversationId: 'conv_refactor',
    includedMemories: included,
    candidates: included,
    excludedCount: 1,
    estimatedCharacterCount: included.fold<int>(
      0,
      (total, candidate) => total + candidate.content.length,
    ),
    safetyBoundary:
        'Attribution preview only; no prompt is sent and no hidden reasoning is stored.',
  );
}
