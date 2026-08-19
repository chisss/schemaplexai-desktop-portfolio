import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/home_task_intent.dart';
import 'package:schemaplexai_desktop/features/home/models/local_memory_injection_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_prompt_context_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_prompt_request_draft_preview.dart';
import 'package:schemaplexai_desktop/features/settings/local_model_route_planner.dart';

void main() {
  test('builds a local direct model request draft from a staged project prompt',
      () {
    final contextPreview = _contextPreview(
      intent: const HomeTaskIntent(
        mode: HomeTaskMode.project,
        prompt: 'Refactor order API safely',
        projectId: 'project_billing',
        projectName: 'Billing Service',
        projectPath: '/workspace/billing',
        reasoningEffort: 'high',
      ),
    );

    final draft = buildLocalPromptRequestDraftPreview(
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
      contextPreview: contextPreview,
      reasoningResolution: _reasoningResolution(),
    );

    expect(draft.ready, isTrue);
    expect(draft.statusLabel, 'Draft ready');
    expect(draft.requestKind, 'model_direct');
    expect(draft.targetModelName, 'DeepSeek Coder');
    expect(draft.fieldByKey('modelId')?.value, 'DeepSeek Coder');
    expect(draft.fieldByKey('userMessage')?.value, 'Refactor order API safely');
    expect(draft.fieldByKey('conversationId')?.value, 'conv_refactor');
    expect(draft.fieldByKey('attachmentIds')?.value, '[]');
    expect(draft.fieldByKey('reasoningStrength')?.value, 'medium');
    expect(draft.fieldByKey('outputFormat')?.value, 'markdown');
    expect(draft.safetyBoundary, contains('local only'));
  });

  test('builds a local role workflow request draft from a staged spec prompt',
      () {
    const intent = HomeTaskIntent(
      mode: HomeTaskMode.spec,
      prompt: 'Draft a product spec for invoice approvals',
      projectId: 'project_billing',
      projectName: 'Billing Service',
      projectPath: '/workspace/billing',
      reasoningEffort: 'medium',
    );
    final contextPreview = _contextPreview(intent: intent);

    final draft = buildLocalPromptRequestDraftPreview(
      intent: intent,
      selectedProject: _project(),
      selectedConversation: _conversation(),
      contextPreview: contextPreview,
      reasoningResolution: _reasoningResolution(),
    );

    expect(draft.ready, isTrue);
    expect(draft.statusLabel, 'Draft ready');
    expect(draft.requestKind, 'role_workflow');
    expect(draft.fieldByKey('prompt')?.value,
        'Draft a product spec for invoice approvals');
    expect(
        draft.fieldByKey('contextSectionIds')?.value, contains('user_prompt'));
    expect(draft.fieldByKey('model')?.value, 'DeepSeek Coder');
    expect(draft.fieldByKey('stream')?.value, 'false');
    expect(draft.fieldByKey('executionMode')?.value, 'preview');
    expect(draft.fieldByKey('temporaryChat')?.value, 'true');
    expect(draft.fieldByKey('memoryWriteEnabled')?.value, 'false');
  });

  test('keeps the draft waiting when no prompt has been staged', () {
    final contextPreview = _contextPreview(intent: null);

    final draft = buildLocalPromptRequestDraftPreview(
      intent: null,
      selectedProject: _project(),
      selectedConversation: _conversation(),
      contextPreview: contextPreview,
      reasoningResolution: _reasoningResolution(),
    );

    expect(draft.ready, isFalse);
    expect(draft.statusLabel, 'Waiting for prompt');
    expect(draft.requestKind, 'model_direct');
    expect(draft.fieldByKey('userMessage')?.value, 'Not staged');
    expect(draft.safetyBoundary, 'Request draft is local only.');
  });
}

LocalPromptContextAssemblyPreview _contextPreview({
  required HomeTaskIntent? intent,
}) {
  return buildLocalPromptContextAssemblyPreview(
    intent: intent,
    selectedProject: _project(),
    selectedConversation: _conversation(),
    memoryPreview: _memoryPreview(),
    reasoningResolution: _reasoningResolution(),
  );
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

LocalReasoningEffortResolution _reasoningResolution() {
  return const LocalReasoningEffortResolution(
    requestedEffort: 'high',
    effectiveEffort: 'medium',
    supportedEfforts: ['low', 'medium'],
    selectedModelName: 'DeepSeek Coder',
    message: 'Deep is not supported by DeepSeek Coder; using Balanced.',
  );
}

LocalMemoryInjectionPreview _memoryPreview() {
  const included = [
    LocalMemoryInjectionCandidate(
      memoryId: 'memory_0',
      content: 'Use repository pattern for order writes.',
      scope: 'USER_PROJECT',
      kind: 'EPISODIC_SUMMARY',
      sourceType: 'EXPLICIT',
      sensitivity: 'NORMAL',
      reason: 'Included: same project explicit memory',
      included: true,
    ),
  ];
  return const LocalMemoryInjectionPreview(
    projectId: 'project_billing',
    conversationId: 'conv_refactor',
    includedMemories: included,
    candidates: included,
    excludedCount: 0,
    estimatedCharacterCount: 40,
    safetyBoundary: 'No prompt is sent in P2 preview mode.',
  );
}
