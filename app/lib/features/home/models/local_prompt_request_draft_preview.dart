import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/home_task_intent.dart';
import 'package:schemaplexai_desktop/features/home/models/local_prompt_context_preview.dart';
import 'package:schemaplexai_desktop/features/settings/local_model_route_planner.dart';

class LocalPromptRequestDraftPreview {
  const LocalPromptRequestDraftPreview({
    required this.requestKind,
    required this.statusLabel,
    required this.ready,
    required this.targetModelName,
    required this.fields,
    required this.safetyBoundary,
  });

  final String requestKind;
  final String statusLabel;
  final bool ready;
  final String? targetModelName;
  final List<LocalPromptRequestDraftField> fields;
  final String safetyBoundary;

  LocalPromptRequestDraftField? fieldByKey(String key) {
    for (final field in fields) {
      if (field.key == key) {
        return field;
      }
    }
    return null;
  }
}

class LocalPromptRequestDraftField {
  const LocalPromptRequestDraftField({
    required this.key,
    required this.label,
    required this.value,
    required this.source,
  });

  final String key;
  final String label;
  final String value;
  final String source;
}

LocalPromptRequestDraftPreview buildLocalPromptRequestDraftPreview({
  required HomeTaskIntent? intent,
  required ProjectSummary? selectedProject,
  required ConversationSummary? selectedConversation,
  required LocalPromptContextAssemblyPreview contextPreview,
  required LocalReasoningEffortResolution reasoningResolution,
}) {
  const safetyBoundary = 'Request draft is local only.';
  final prompt = intent?.prompt.trim() ?? '';
  final requestKind = _requestKind(intent?.mode);
  final modelName = reasoningResolution.selectedModelName;
  final ready = prompt.isNotEmpty &&
      selectedProject != null &&
      contextPreview.readyForModelRequest &&
      modelName != null;
  final commonFields = <LocalPromptRequestDraftField>[
    LocalPromptRequestDraftField(
      key: 'projectId',
      label: 'projectId',
      value: selectedProject?.id ?? 'No project selected',
      source: 'Local project catalog',
    ),
    LocalPromptRequestDraftField(
      key: 'conversationId',
      label: 'conversationId',
      value: selectedConversation?.id ?? 'New local conversation',
      source: 'Local conversation summary',
    ),
    LocalPromptRequestDraftField(
      key: 'attachmentIds',
      label: 'attachmentIds',
      value: '[]',
      source: 'P2 attachments disabled',
    ),
    LocalPromptRequestDraftField(
      key: 'reasoningStrength',
      label: 'reasoningStrength',
      value: reasoningResolution.effectiveEffort,
      source: 'Local model capability resolution',
    ),
    const LocalPromptRequestDraftField(
      key: 'outputFormat',
      label: 'outputFormat',
      value: 'markdown',
      source: 'Desktop default',
    ),
  ];

  final fields = requestKind == 'role_workflow'
      ? _roleWorkflowFields(
          prompt: prompt,
          modelName: modelName,
          contextPreview: contextPreview,
          commonFields: commonFields,
        )
      : _directModelFields(
          prompt: prompt,
          modelName: modelName,
          commonFields: commonFields,
        );

  return LocalPromptRequestDraftPreview(
    requestKind: requestKind,
    statusLabel: ready ? 'Draft ready' : 'Waiting for prompt',
    ready: ready,
    targetModelName: modelName,
    fields: List.unmodifiable(fields),
    safetyBoundary: safetyBoundary,
  );
}

List<LocalPromptRequestDraftField> _directModelFields({
  required String prompt,
  required String? modelName,
  required List<LocalPromptRequestDraftField> commonFields,
}) {
  return [
    LocalPromptRequestDraftField(
      key: 'modelId',
      label: 'modelId',
      value: modelName ?? 'Route pending',
      source: 'Local route planner',
    ),
    LocalPromptRequestDraftField(
      key: 'userMessage',
      label: 'userMessage',
      value: prompt.isEmpty ? 'Not staged' : prompt,
      source: 'Prompt Composer',
    ),
    ...commonFields,
  ];
}

List<LocalPromptRequestDraftField> _roleWorkflowFields({
  required String prompt,
  required String? modelName,
  required LocalPromptContextAssemblyPreview contextPreview,
  required List<LocalPromptRequestDraftField> commonFields,
}) {
  return [
    LocalPromptRequestDraftField(
      key: 'prompt',
      label: 'prompt',
      value: prompt.isEmpty ? 'Not staged' : prompt,
      source: 'Prompt Composer',
    ),
    LocalPromptRequestDraftField(
      key: 'contextSectionIds',
      label: 'contextSectionIds',
      value: _includedSectionIds(contextPreview),
      source: 'Prompt Context Preview',
    ),
    LocalPromptRequestDraftField(
      key: 'model',
      label: 'model',
      value: modelName ?? 'Route pending',
      source: 'Local route planner',
    ),
    const LocalPromptRequestDraftField(
      key: 'stream',
      label: 'stream',
      value: 'false',
      source: 'P2 no provider request',
    ),
    ...commonFields,
    const LocalPromptRequestDraftField(
      key: 'skillCode',
      label: 'skillCode',
      value: 'Not selected',
      source: 'Future Skill approval request',
    ),
    const LocalPromptRequestDraftField(
      key: 'executionMode',
      label: 'executionMode',
      value: 'preview',
      source: 'Desktop local sentinel',
    ),
    const LocalPromptRequestDraftField(
      key: 'temporaryChat',
      label: 'temporaryChat',
      value: 'true',
      source: 'P2 local memory safety',
    ),
    const LocalPromptRequestDraftField(
      key: 'memoryWriteEnabled',
      label: 'memoryWriteEnabled',
      value: 'false',
      source: 'No implicit memory writes',
    ),
  ];
}

String _requestKind(HomeTaskMode? mode) {
  return switch (mode) {
    HomeTaskMode.spec ||
    HomeTaskMode.database ||
    HomeTaskMode.test =>
      'role_workflow',
    _ => 'model_direct',
  };
}

String _includedSectionIds(LocalPromptContextAssemblyPreview preview) {
  final ids = preview.sections
      .where((section) => section.included)
      .map((section) => section.id)
      .toList(growable: false);
  return ids.isEmpty ? '[]' : '[${ids.join(', ')}]';
}
