import 'package:flutter/material.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/home_task_intent.dart';

class PromptComposer extends StatefulWidget {
  const PromptComposer({
    super.key,
    required this.selectedProjectId,
    required this.selectedProjectName,
    required this.selectedProjectPath,
    this.seedWorkflow,
    this.reasoningEffort = 'medium',
    this.availableReasoningEfforts = const ['low', 'medium', 'high'],
    this.reasoningEffortNote,
    this.onReasoningEffortChanged,
    this.onSubmit,
  });

  final String? selectedProjectId;
  final String? selectedProjectName;
  final String? selectedProjectPath;
  final RoleWorkflowProfile? seedWorkflow;
  final String reasoningEffort;
  final List<String> availableReasoningEfforts;
  final String? reasoningEffortNote;
  final ValueChanged<String>? onReasoningEffortChanged;
  final ValueChanged<HomeTaskIntent>? onSubmit;

  @override
  State<PromptComposer> createState() => _PromptComposerState();
}

class _PromptComposerState extends State<PromptComposer> {
  final TextEditingController _controller = TextEditingController();
  HomeTaskMode _selectedMode = HomeTaskMode.project;
  late String _localReasoningEffort;
  String? _lastSeedWorkflowId;

  bool get _hasProjectContext =>
      widget.selectedProjectId != null &&
      widget.selectedProjectName?.trim().isNotEmpty == true &&
      widget.selectedProjectPath != null;

  bool get _canSubmit =>
      _controller.text.trim().isNotEmpty && _hasProjectContext;

  @override
  void initState() {
    super.initState();
    _localReasoningEffort = widget.reasoningEffort;
    _applyWorkflowSeed(widget.seedWorkflow, notify: false);
    _controller.addListener(_handlePromptChanged);
  }

  @override
  void didUpdateWidget(PromptComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final workflow = widget.seedWorkflow;
    if (workflow?.id != _lastSeedWorkflowId) {
      _applyWorkflowSeed(workflow);
    }
    if (oldWidget.reasoningEffort != widget.reasoningEffort) {
      _localReasoningEffort = widget.reasoningEffort;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_handlePromptChanged);
    _controller.dispose();
    super.dispose();
  }

  void _handlePromptChanged() {
    setState(() {});
  }

  void _applyWorkflowSeed(RoleWorkflowProfile? workflow, {bool notify = true}) {
    if (workflow == null) {
      return;
    }
    void apply() {
      _lastSeedWorkflowId = workflow.id;
      _selectedMode = _modeFromWorkflow(workflow.taskMode);
      _controller.text = workflow.suggestedPrompt;
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: _controller.text.length),
      );
    }

    if (notify) {
      setState(apply);
    } else {
      apply();
    }
  }

  HomeTaskMode _modeFromWorkflow(String taskMode) {
    return switch (taskMode) {
      'spec' => HomeTaskMode.spec,
      'database' => HomeTaskMode.database,
      'test' => HomeTaskMode.test,
      _ => HomeTaskMode.project,
    };
  }

  void _submit() {
    final projectId = widget.selectedProjectId;
    final projectName = widget.selectedProjectName;
    final projectPath = widget.selectedProjectPath;
    if (!_canSubmit) {
      return;
    }
    if (projectId == null || projectName == null || projectPath == null) {
      return;
    }
    widget.onSubmit?.call(
      HomeTaskIntent(
        mode: _selectedMode,
        prompt: _controller.text.trim(),
        projectId: projectId,
        projectName: projectName,
        projectPath: projectPath,
        reasoningEffort: _selectedReasoningEffort,
      ),
    );
    _controller.clear();
  }

  List<String> get _availableReasoningEfforts {
    final efforts = widget.availableReasoningEfforts
        .map((effort) => effort.trim().toLowerCase())
        .where(_reasoningEffortLabels.containsKey)
        .toSet()
        .toList()
      ..sort(
        (left, right) => _reasoningEffortOrder
            .indexOf(left)
            .compareTo(_reasoningEffortOrder.indexOf(right)),
      );
    return efforts.isEmpty ? _reasoningEffortOrder : efforts;
  }

  String get _selectedReasoningEffort {
    final selected = widget.onReasoningEffortChanged == null
        ? _localReasoningEffort
        : widget.reasoningEffort;
    final normalized = selected.trim().toLowerCase();
    final available = _availableReasoningEfforts;
    return available.contains(normalized)
        ? normalized
        : _fallbackReasoningEffort(available);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Start with a task',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF142033),
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Choose the workflow lens before the agent touches local files.',
                        style: TextStyle(
                          color: Color(0xFF5D6B7D),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                _ModeSignal(mode: _selectedMode),
              ],
            ),
            const SizedBox(height: 14),
            _ProjectContextBadge(
              name: widget.selectedProjectName,
              path: widget.selectedProjectPath,
              enabled: _hasProjectContext,
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<HomeTaskMode>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                ),
                segments: const [
                  ButtonSegment<HomeTaskMode>(
                    value: HomeTaskMode.project,
                    icon: Icon(Icons.folder_open_outlined),
                    label: Text('Project'),
                  ),
                  ButtonSegment<HomeTaskMode>(
                    value: HomeTaskMode.spec,
                    icon: Icon(Icons.description_outlined),
                    label: Text('Spec'),
                  ),
                  ButtonSegment<HomeTaskMode>(
                    value: HomeTaskMode.database,
                    icon: Icon(Icons.storage_outlined),
                    label: Text('Database'),
                  ),
                  ButtonSegment<HomeTaskMode>(
                    value: HomeTaskMode.test,
                    icon: Icon(Icons.science_outlined),
                    label: Text('Test'),
                  ),
                ],
                selected: {_selectedMode},
                onSelectionChanged: (selection) {
                  setState(() {
                    _selectedMode = selection.single;
                  });
                },
              ),
            ),
            const SizedBox(height: 12),
            _ReasoningEffortControl(
              value: _selectedReasoningEffort,
              availableEfforts: _availableReasoningEfforts,
              note: widget.reasoningEffortNote,
              onChanged: (value) {
                setState(() {
                  _localReasoningEffort = value;
                });
                widget.onReasoningEffortChanged?.call(value);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('prompt-composer-input'),
              controller: _controller,
              minLines: 4,
              maxLines: 6,
              textInputAction: TextInputAction.newline,
              decoration: const InputDecoration(
                hintText:
                    'Describe the work, constraints, files, or acceptance checks...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _hasProjectContext
                        ? 'Local context only · approval required for risky edits'
                        : 'Select a project before starting local work',
                    style: TextStyle(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  key: const Key('prompt-composer-submit'),
                  onPressed: _canSubmit ? _submit : null,
                  icon: const Icon(Icons.send_outlined),
                  label: const Text('Start'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

const _reasoningEffortOrder = ['low', 'medium', 'high'];
const _reasoningEffortLabels = {
  'low': 'Quick',
  'medium': 'Balanced',
  'high': 'Deep',
};

const _reasoningEffortIcons = {
  'low': Icons.flash_on_outlined,
  'medium': Icons.tune_outlined,
  'high': Icons.psychology_alt_outlined,
};

class _ReasoningEffortControl extends StatelessWidget {
  const _ReasoningEffortControl({
    required this.value,
    required this.availableEfforts,
    required this.note,
    required this.onChanged,
  });

  final String value;
  final List<String> availableEfforts;
  final String? note;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final visibleValue = availableEfforts.contains(value)
        ? value
        : _fallbackReasoningEffort(availableEfforts);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Reasoning effort',
                style: TextStyle(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                ),
                segments: [
                  for (final effort in availableEfforts)
                    ButtonSegment<String>(
                      value: effort,
                      icon: Icon(_reasoningEffortIcons[effort]),
                      label: Text(_reasoningEffortLabels[effort] ?? effort),
                    ),
                ],
                selected: {visibleValue},
                onSelectionChanged: (selection) {
                  onChanged(selection.single);
                },
              ),
            ),
          ],
        ),
        if (note != null && note!.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            note!,
            style: const TextStyle(
              color: Color(0xFFB36B00),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    );
  }
}

String _fallbackReasoningEffort(List<String> availableEfforts) {
  if (availableEfforts.contains('medium')) {
    return 'medium';
  }
  return availableEfforts.isEmpty ? 'medium' : availableEfforts.first;
}

class _ModeSignal extends StatelessWidget {
  const _ModeSignal({required this.mode});

  final HomeTaskMode mode;

  @override
  Widget build(BuildContext context) {
    final color = switch (mode) {
      HomeTaskMode.project => Theme.of(context).colorScheme.primary,
      HomeTaskMode.spec => const Color(0xFF0F8F7F),
      HomeTaskMode.database => const Color(0xFFB36B00),
      HomeTaskMode.test => const Color(0xFFBA2F3F),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        mode.label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _ProjectContextBadge extends StatelessWidget {
  const _ProjectContextBadge({
    required this.name,
    required this.path,
    required this.enabled,
  });

  final String? name;
  final String? path;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final label = enabled ? name! : 'No project selected';
    final contentColor =
        enabled ? colorScheme.onSurfaceVariant : colorScheme.outline;
    return Container(
      key: Key(enabled
          ? 'prompt-composer-project-context'
          : 'prompt-composer-no-project'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF3F8),
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            enabled ? Icons.folder_open_outlined : Icons.folder_off_outlined,
            color: contentColor,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: contentColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (enabled && path != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    path!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
