import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../../app/desktop_preferences.dart';
import '../enterprise/artifact_view.dart';
import '../enterprise/enterprise_controller.dart';
import '../enterprise/local_approval_mode.dart';
import '../enterprise/server_api.dart';
import 'employee_api.dart';
import 'employee_components.dart';
import 'employee_execution_activity.dart';

const _benchmarkChatTiming =
    kDebugMode && bool.fromEnvironment('SCHEMAPLEX_DEBUG_CHAT_TIMING');
const _terminalTurnStates = {
  'completed',
  'completed_with_fallback',
  'failed',
  'stopped',
  'blocked',
};

void _recordChatTiming(String phase, String executionId, Stopwatch elapsed,
    {String? status}) {
  debugPrint('SCHEMAPLEX_CHAT_TIMING ${jsonEncode({
        'phase': phase,
        'executionId': executionId,
        'elapsedMs': elapsed.elapsedMilliseconds,
        if (status != null) 'status': status,
      })}');
}

class EmployeeChat extends StatefulWidget {
  const EmployeeChat(
      {super.key,
      required this.api,
      required this.controller,
      required this.bootstrap,
      required this.draft,
      this.directory,
      required this.onProjectChanged,
      required this.onActivity,
      required this.onTools,
      required this.onAuthorize});
  final EmployeeApi api;
  final EnterpriseController controller;
  final Json bootstrap;
  final ChatDraft draft;
  final Future<String?>? directory;
  final VoidCallback onProjectChanged;
  final VoidCallback onActivity;
  final VoidCallback onTools;
  final VoidCallback onAuthorize;

  @override
  State<EmployeeChat> createState() => _EmployeeChatState();
}

class ChatDraft {
  ChatDraft(
      {this.type = 'general',
      this.conversation,
      this.project,
      this.workbench,
      this.expert,
      this.skill});
  String type;
  Json? conversation;
  Json? project;
  Json? workbench;
  Json? expert;
  Json? skill;
  final attachments = <Json>[];
  String text = '';
  bool local = false;
  LocalWorkspaceGrant? localApproval;
  final createRequest = requestId();
  String? pendingRequest;
  String? pendingText;

  String? get projectId =>
      (conversation?['projectId'] ?? project?['id'])?.toString();
}

class _EmployeeChatState extends State<EmployeeChat> {
  late final TextEditingController _input =
      TextEditingController(text: widget.draft.text);
  final _focus = FocusNode();
  final _scroll = ScrollController();
  List<Json> _turns = [];
  bool _sending = false, _uploading = false, _syncing = false;
  bool _older = false;
  bool _submittingApproval = false;
  int _page = 1;
  Object? _error;
  String? _projectDirectory;
  bool _readingDirectory = false;
  bool _directoryReadFailed = false;
  Timer? _poll;
  (String, Stopwatch)? _benchmarkSubmission;

  ChatDraft get draft => widget.draft;

  @override
  void initState() {
    super.initState();
    _observeDirectory();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) {
      if (_turns.any(_running) || _sending) unawaited(_load());
    });
  }

  @override
  void didUpdateWidget(covariant EmployeeChat oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.directory != oldWidget.directory) _observeDirectory();
  }

  void _observeDirectory() {
    final directory = widget.directory;
    _projectDirectory = null;
    _directoryReadFailed = false;
    _readingDirectory = directory != null;
    if (directory != null) unawaited(_readDirectory(directory));
  }

  Future<void> _readDirectory(Future<String?> directory) async {
    try {
      final path = await directory;
      if (!mounted || widget.directory != directory) return;
      setState(() {
        _projectDirectory = path;
        _readingDirectory = false;
      });
    } catch (_) {
      if (!mounted || widget.directory != directory) return;
      setState(() {
        _readingDirectory = false;
        _directoryReadFailed = true;
      });
    }
  }

  bool get _localReady =>
      !_readingDirectory &&
      !_directoryReadFailed &&
      widget.controller.localWorkspaceReady &&
      (_projectDirectory == null ||
          _projectDirectory == widget.controller.workspacePath);

  bool get _canSend =>
      draft.conversation != null ||
      draft.type == 'expert' ||
      widget.bootstrap['defaultAgent'] != null;

  LocalApprovalMode get _localApprovalMode {
    final grant = draft.localApproval;
    return widget.controller.isCurrentLocalGrant(grant)
        ? grant!.mode
        : LocalApprovalMode.ask;
  }

  Future<void> _chooseLocalApproval(LocalApprovalMode mode) async {
    if (!_localReady || !draft.local || mode == _localApprovalMode) return;
    if (mode == LocalApprovalMode.ask) {
      setState(() => draft.localApproval = null);
      return;
    }
    final grant = widget.controller.localWorkspaceGrant(mode);
    if (grant == null) return;
    final shell = switch (mode) {
      LocalApprovalMode.full when widget.controller.supportsAutomaticShell =>
        '\n隔离运行的命令可以联网。',
      LocalApprovalMode.full
          when defaultTargetPlatform == TargetPlatform.macOS =>
        '\n当前设备的命令隔离不可用，本机命令无法执行。',
      LocalApprovalMode.full => '\n本机命令仍需逐次确认。',
      _ => '',
    };
    final confirmed = await confirmAction(context, mode.label,
        '为当前会话授权以下目录\n\n${grant.path}\n\n${mode.description}。$shell\n企业风险审批仍然生效。');
    if (!mounted ||
        !confirmed ||
        !widget.controller.isCurrentLocalGrant(grant)) {
      return;
    }
    setState(() => draft.localApproval = grant);
  }

  Future<void> _toggleLocal(bool enabled) async {
    final directory = _projectDirectory;
    if (enabled &&
        directory != null &&
        directory != widget.controller.workspacePath) {
      final approved =
          await confirmAction(context, '授权项目目录', '允许当前会话使用以下目录？\n\n$directory');
      if (!mounted || !approved) return;
      await widget.controller.authorizeWorkspace(directory);
      if (!mounted) return;
      if (widget.controller.workspacePath != directory) {
        setState(() {
          _error = widget.controller.localError ?? '项目目录授权失败，请重试。';
        });
        return;
      }
    } else if (enabled && widget.controller.workspacePath == null) {
      widget.onAuthorize();
    }
    setState(() => draft.local = enabled);
  }

  @override
  void dispose() {
    _poll?.cancel();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool _running(Json item) => const {
        'queued',
        'running',
        'pending',
        'submitting',
        'interrupted',
        'waiting',
        'paused',
        'waiting_approval',
        'pending_approval',
        'waiting_for_approval',
      }.contains(item['state']);

  Future<void> _load({bool older = false}) async {
    final conversation = draft.conversation;
    if (conversation == null || _syncing) return;
    _syncing = true;
    try {
      final pg = older ? _page + 1 : 1;
      final response = object(await widget.api.get(
        '/desktop/conversations/${keyOf(conversation)}/messages',
        {'page': '$pg', 'size': '20'},
      ));
      if (!mounted) return;
      final records = items(response);
      setState(() {
        _turns = older ? [..._turns, ...records] : records;
        _older = (response['total'] as num? ?? 0) > pg * 20;
        _page = pg;
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      _syncing = false;
    }
  }

  Future<void> _send() async {
    if (!_canSend ||
        _sending ||
        _uploading ||
        _composing ||
        _input.text.trim().isEmpty ||
        (draft.local && !_localReady) ||
        _turns.any(_running)) {
      return;
    }
    final controller = widget.controller;
    final api = widget.api;
    final activeDraft = draft;
    final localGrant = draft.local
        ? controller.reserveLocalWorkspace(_localApprovalMode)
        : null;
    if (draft.local && localGrant == null) {
      setState(() => _error = '本机目录已有任务，请等待结束后再发送。');
      return;
    }
    final benchmark = _benchmarkChatTiming ? (Stopwatch()..start()) : null;
    final prompt = _input.text.trim();
    final request = draft.pendingText == prompt && draft.pendingRequest != null
        ? draft.pendingRequest!
        : requestId();
    draft.pendingText = prompt;
    draft.pendingRequest = request;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      activeDraft.conversation ??= await api.post('/desktop/conversations', {
        'type': activeDraft.type,
        'clientRequestId': activeDraft.createRequest,
        if (activeDraft.type == 'expert') 'agentId': activeDraft.expert?['id'],
        if (activeDraft.project != null)
          'projectId': activeDraft.project!['id'],
        if (activeDraft.workbench != null)
          'workbenchId': activeDraft.workbench!['id'],
      });
      final conversation = activeDraft.conversation!;
      if (localGrant != null && !controller.isCurrentLocalGrant(localGrant)) {
        throw const ServerApiException('请确认并授权当前任务的本机目录。');
      }
      final receipt = await api
          .post('/desktop/conversations/${keyOf(conversation)}/messages', {
        'clientRequestId': request,
        'text': prompt,
        'attachmentIds': activeDraft.attachments
            .map((attachment) => attachment['id'])
            .toList(),
        if (activeDraft.skill != null) 'skillCode': activeDraft.skill!['code'],
        'contextVersion': conversation['revision'],
        if (localGrant != null)
          'deviceWorkspaceRef': {
            'desktopDeviceId': localGrant.deviceId,
            'desktopWorkspaceId': 'local',
          },
      });
      final executionId = receipt['executionId'] as String?;
      if (benchmark != null && executionId != null) {
        _recordChatTiming('execution_receipt', executionId, benchmark);
        if (mounted && draft == activeDraft) {
          _benchmarkSubmission = (executionId, benchmark);
        }
      }
      activeDraft.pendingRequest = null;
      activeDraft.pendingText = null;
      if (activeDraft.text.trim() == prompt) activeDraft.text = '';
      activeDraft.attachments.clear();
      final agentId = conversation['agentId'] as String?;
      if (executionId != null && agentId != null) {
        controller.trackWorkspaceExecution(
          AgentSummary(
              id: agentId,
              name: activeDraft.expert?['name']?.toString() ?? '企业助手'),
          prompt,
          ExecutionReceipt(
              executionId: executionId,
              conversationId: '${conversation['id']}',
              status: '${receipt['status']}'),
          localGrant: localGrant,
        );
      }
      if (!mounted || draft != activeDraft) return;
      if (_input.text.trim() == prompt) _input.clear();
      await _load();
      if (mounted) widget.onActivity();
    } catch (error) {
      if (localGrant != null &&
          error is ServerApiException &&
          error.code == 403) {
        unawaited(controller.refresh());
      }
      if (mounted) setState(() => _error = error);
    } finally {
      if (localGrant != null) controller.releaseLocalReservation(localGrant);
      if (mounted) setState(() => _sending = false);
    }
  }

  void _insertNewline() {
    final value = _input.value;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    final start = selection.start;
    final end = selection.end;
    final text = value.text.replaceRange(start, end, '\n');
    _input.value = value.copyWith(
      text: text,
      selection: TextSelection.collapsed(offset: start + 1),
      composing: TextRange.empty,
    );
    setState(() => draft.text = text);
  }

  Future<void> _upload() async {
    final selected = await openFile();
    if (selected == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      final length = await selected.length();
      if (length > 20 * 1024 * 1024) {
        throw const ServerApiException('附件最大为 20 MiB。');
      }
      final item = await widget.api.session.uploadWorkspaceAttachment(
          selected.name, await selected.readAsBytes());
      if (mounted) setState(() => draft.attachments.add(item));
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _choose(
      String path, String title, ValueChanged<Json> select) async {
    try {
      final choices = items(await widget.api.get(path, {'size': '100'}));
      if (!mounted) return;
      final selected = await showDialog<Json>(
        context: context,
        builder: (context) => SimpleDialog(title: Text(title), children: [
          if (choices.isEmpty) const EmployeeMessage('没有可选项目'),
          for (final item in choices)
            SimpleDialogOption(
                onPressed: () => Navigator.pop(context, item),
                child: Text('${item['name']}')),
        ]),
      );
      if (selected != null && mounted) setState(() => select(selected));
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final template = object(draft.workbench?['template']);
    final prompts = (template['starterPrompts'] as List?)
            ?.map((value) => '$value')
            .toList() ??
        ['整理工作计划', '起草一份文档', '汇总项目进展'];
    final preferences = DesktopPreferences.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      final margin = constraints.maxWidth < 600 ? 12.0 : 24.0;
      final short = constraints.maxHeight < 440;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(children: [
              if (_error != null || _directoryReadFailed || draft.local)
                ConstrainedBox(
                  constraints:
                      BoxConstraints(maxHeight: constraints.maxHeight * .23),
                  child: SingleChildScrollView(
                    child: Column(children: [
                      if (_error != null)
                        EmployeeMessage('$_error', retry: _load),
                      if (_directoryReadFailed)
                        EmployeeMessage('无法读取本机项目目录',
                            retry: widget.onProjectChanged),
                      if (draft.local && !_localReady && !_readingDirectory)
                        _localStatus(),
                    ]),
                  ),
                ),
              Expanded(
                child: _turns.isEmpty
                    ? Center(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.all(margin),
                          child: _welcome(template, _canSend),
                        ),
                      )
                    : ListView(
                        controller: _scroll,
                        reverse: true,
                        padding: EdgeInsets.fromLTRB(margin, 24, margin, 10),
                        children: [
                          for (final turn in _turns) _message(context, turn),
                          if (_older)
                            Center(
                              child: TextButton(
                                onPressed: () => _load(older: true),
                                child: const Text('加载更早消息'),
                              ),
                            ),
                        ],
                      ),
              ),
            ]),
          ),
          SafeArea(
            top: false,
            minimum: EdgeInsets.fromLTRB(margin, 0, margin, short ? 8 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_turns.isEmpty &&
                    preferences.showSuggestions &&
                    prompts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final prompt in prompts)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ActionChip(
                                avatar: const Icon(Icons.north_west_rounded,
                                    size: 15),
                                label: Text(prompt),
                                onPressed: () => _usePrompt(prompt),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                _composer(context,
                    short: short,
                    compact: constraints.maxWidth < 600,
                    sendWithEnter: preferences.sendWithEnter),
              ],
            ),
          ),
        ],
      );
    });
  }

  void _usePrompt(String prompt) {
    _input.value = TextEditingValue(
      text: prompt,
      selection: TextSelection.collapsed(offset: prompt.length),
    );
    setState(() => draft.text = prompt);
    _focus.requestFocus();
  }

  Widget _localStatus() {
    if (_projectDirectory != null &&
        _projectDirectory != widget.controller.workspacePath) {
      return EmployeeMessage(
        widget.controller.localError ?? '需要授权此项目目录，才能执行本机任务。',
        retry: () => _toggleLocal(true),
      );
    }
    if (widget.controller.workspacePath != null) {
      return EmployeeMessage(widget.controller.localError ?? '正在恢复本机工具连接…');
    }
    return const SizedBox.shrink();
  }

  Widget _welcome(Json template, bool canSend) {
    final theme = Theme.of(context);
    final project = draft.project?['name']?.toString();
    return Column(
      children: [
        Text(
          template['welcome']?.toString() ?? '有什么工作需要一起完成？',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium,
        ),
        if (project != null) ...[
          const SizedBox(height: 7),
          Text(project,
              textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
        ],
        if (!canSend) const EmployeeMessage('企业默认助手当前不可用。你可以从专家目录选择已授权的专家。'),
      ],
    );
  }

  String get _workspaceLabel {
    final workspace = _projectDirectory ?? widget.controller.workspacePath;
    if (workspace == null) return '本机目录';
    final parts =
        Uri.directory(workspace).pathSegments.where((part) => part.isNotEmpty);
    return parts.isEmpty ? workspace : parts.last;
  }

  bool get _composing =>
      _input.value.composing.isValid && !_input.value.composing.isCollapsed;

  KeyEventResult _handleEnter(KeyEvent event, bool sendWithEnter) {
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (_composing) return KeyEventResult.skipRemainingHandlers;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed) return KeyEventResult.ignored;
    if (keyboard.isShiftPressed ||
        (!sendWithEnter &&
            !keyboard.isControlPressed &&
            !keyboard.isMetaPressed)) {
      _insertNewline();
    } else {
      unawaited(_send());
    }
    return KeyEventResult.handled;
  }

  Widget _composer(BuildContext context,
      {required bool short,
      required bool compact,
      required bool sendWithEnter}) {
    final theme = Theme.of(context);
    return Card(
        key: const Key('employeeComposer'),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, short ? 2 : 8, 12, short ? 4 : 8),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Focus(
              canRequestFocus: false,
              onKeyEvent: (_, event) => _handleEnter(event, sendWithEnter),
              child: TextField(
                key: const Key('employeePrompt'),
                controller: _input,
                focusNode: _focus,
                style: theme.textTheme.bodyLarge,
                minLines: short ? 1 : 2,
                maxLines: short ? 2 : 5,
                onChanged: (text) => setState(() => draft.text = text),
                decoration: const InputDecoration(
                  hintText: '描述你的工作目标…',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.fromLTRB(5, 10, 5, 8),
                ),
              ),
            ),
            if (draft.attachments.isNotEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final item in draft.attachments)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InputChip(
                        label: _toolLabel('${item['name']}'),
                        onDeleted: _sending
                            ? null
                            : () =>
                                setState(() => draft.attachments.remove(item)),
                      ),
                    ),
                ]),
              ),
            Row(children: [
              Expanded(
                  child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  IconButton(
                    tooltip: '添加资料',
                    onPressed: _uploading || _sending ? null : _upload,
                    icon: const Icon(Icons.add, size: 20),
                  ),
                  if (compact)
                    PopupMenuButton<VoidCallback>(
                      tooltip: '任务工具',
                      icon: const Icon(Icons.tune_outlined, size: 19),
                      onSelected: (action) => action(),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                            value: _chooseProject,
                            enabled: _canChooseProject,
                            child: Text(
                                draft.project?['name']?.toString() ?? '关联项目')),
                        PopupMenuItem(
                            value: _chooseSkill,
                            enabled: !_sending,
                            child: Text(
                                draft.skill?['name']?.toString() ?? '选择技能')),
                        if (draft.skill != null)
                          PopupMenuItem(
                              value: _removeSkill,
                              enabled: !_sending,
                              child: const Text('移除技能')),
                        PopupMenuItem(
                            value: _chooseExpert,
                            enabled: _canChooseExpert,
                            child: Text(
                                draft.expert?['name']?.toString() ?? '选择专家')),
                      ],
                    )
                  else ...[
                    TextButton.icon(
                      onPressed: _canChooseProject ? _chooseProject : null,
                      icon: const Icon(Icons.folder_outlined, size: 18),
                      label: _toolLabel(
                          draft.project?['name']?.toString() ?? '项目'),
                    ),
                    TextButton.icon(
                      onPressed: _sending ? null : _chooseSkill,
                      icon: const Icon(Icons.layers_outlined, size: 18),
                      label:
                          _toolLabel(draft.skill?['name']?.toString() ?? '技能'),
                    ),
                    if (draft.skill != null)
                      IconButton(
                        tooltip: '移除技能',
                        onPressed: _sending ? null : _removeSkill,
                        icon: const Icon(Icons.close, size: 16),
                      ),
                    TextButton.icon(
                      onPressed: _canChooseExpert ? _chooseExpert : null,
                      icon: const Icon(Icons.person_outline, size: 18),
                      label:
                          _toolLabel(draft.expert?['name']?.toString() ?? '专家'),
                    ),
                  ],
                  FilterChip(
                    avatar: const Icon(Icons.folder_open_outlined, size: 16),
                    label: _toolLabel(_workspaceLabel),
                    tooltip: _projectDirectory ??
                        widget.controller.workspacePath ??
                        '授权本机工作目录',
                    selected: draft.local,
                    onSelected:
                        _sending || _readingDirectory || _directoryReadFailed
                            ? null
                            : _toggleLocal,
                  ),
                  if (draft.local && _localReady)
                    PopupMenuButton<LocalApprovalMode>(
                      tooltip: '本机权限模式',
                      enabled: !_sending && !_turns.any(_running),
                      onSelected: _chooseLocalApproval,
                      itemBuilder: (_) => [
                        for (final mode in LocalApprovalMode.values)
                          CheckedPopupMenuItem(
                            value: mode,
                            checked: mode == _localApprovalMode,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(mode.label),
                                Text(mode.description,
                                    style: theme.textTheme.bodySmall),
                              ],
                            ),
                          ),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 8),
                        child: Row(children: [
                          const Icon(Icons.shield_outlined, size: 16),
                          const SizedBox(width: 4),
                          Text(_localApprovalMode.label),
                          const Icon(Icons.arrow_drop_down, size: 16),
                        ]),
                      ),
                    ),
                ]),
              )),
              const SizedBox(width: 8),
              FilledButton.icon(
                key: const Key('employeeSend'),
                onPressed: _canSend &&
                        !_sending &&
                        !_uploading &&
                        _input.text.trim().isNotEmpty &&
                        !_turns.any(_running) &&
                        (!draft.local || _localReady)
                    ? _send
                    : null,
                icon: const Icon(Icons.arrow_upward, size: 18),
                label: Text(_sending ? '提交中…' : '发送'),
              ),
            ]),
          ]),
        ));
  }

  Widget _toolLabel(String text) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 150),
        child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
      );

  bool get _canChooseProject => !_sending && draft.conversation == null;
  bool get _canChooseExpert => _canChooseProject && draft.type != 'workbench';

  void _chooseProject() {
    _choose('/employee-projects', '关联项目', (item) {
      if (draft.projectId != '${item['id']}') {
        draft.local = false;
        draft.localApproval = null;
      }
      draft.project = item;
      widget.onProjectChanged();
    });
  }

  void _chooseSkill() {
    _choose('/desktop/catalog/skills', '选择技能', (item) {
      if (item['canUse'] == true) draft.skill = item;
    });
  }

  void _removeSkill() => setState(() => draft.skill = null);

  void _chooseExpert() {
    _choose('/desktop/catalog/experts', '选择专家', (item) {
      if (item['canUse'] == true) {
        draft.expert = item;
        draft.type = 'expert';
      }
    });
  }

  Widget _message(BuildContext context, Json turn) {
    final scheme = Theme.of(context).colorScheme;
    final output = turn['output']?.toString();
    final execution = turn['executionId']?.toString();
    final agentId = draft.conversation?['agentId']?.toString();
    final awaitingApproval = widget.controller.tasks.any((task) =>
        task.receipt.executionId == execution && task.pendingApproval != null);
    final message = Align(
        key: ValueKey(turn['id'] ?? execution),
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                        alignment: Alignment.centerRight,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: Card(
                            color: scheme.surfaceContainerLow,
                            child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 12),
                                child: SelectableText('${turn['prompt']}')),
                          ),
                        )),
                    if (execution != null && agentId != null)
                      EmployeeExecutionActivity(
                        executionId: execution,
                        agentId: agentId,
                        api: widget.api,
                        active: _running(turn),
                        state: awaitingApproval
                            ? 'waiting_approval'
                            : '${turn['state']}',
                        onStateChanged: _load,
                      ),
                    if (turn['state'] == 'completed_with_fallback')
                      const EmployeeMessage('降级完成'),
                    if (output != null && output.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      MarkdownBody(data: output, selectable: true),
                      ArtifactSection(
                          controller: widget.controller, output: output),
                    ],
                    if (turn['errorMessage'] != null)
                      EmployeeMessage('${turn['errorMessage']}'),
                    if (_running(turn) && (execution == null || agentId == null))
                      const EmployeeMessage('正在处理'),
                    if (execution != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _submittingApproval
                              ? null
                              : () => _execution(context, execution),
                          icon:
                              const Icon(Icons.receipt_long_outlined, size: 18),
                          label: const Text('执行详情'),
                        ),
                      ),
                  ]),
            )));
    final submission = _benchmarkSubmission;
    final state = turn['state'];
    if (!_benchmarkChatTiming ||
        submission == null ||
        submission.$1 != execution ||
        state is! String ||
        !_terminalTurnStates.contains(state)) {
      return message;
    }
    return _TerminalPaintMarker(
      onPaint: () {
        if (_benchmarkSubmission != submission) return;
        _benchmarkSubmission = null;
        _recordChatTiming('terminal_paint_frame', submission.$1, submission.$2,
            status: state);
      },
      child: message,
    );
  }

  Future<void> _execution(BuildContext context, String id) async {
    final agentId = draft.conversation?['agentId']?.toString();
    if (agentId == null) return;
    try {
      final base =
          '/agents/${Uri.encodeComponent(agentId)}/executions/${Uri.encodeComponent(id)}';
      final detail = object(await widget.api.get(base));
      final logs = items(await widget.api.get('$base/logs', {'size': '30'}));
      final approval = object(detail['pendingApproval']);
      final approvalId = approval['approvalId'] as String?;
      final allowed =
          (approval['allowedDecisions'] as List?)?.whereType<String>() ?? [];
      if (!context.mounted) return;
      final action = await showDialog<String>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('执行详情'),
                content: SizedBox(
                    width: 560,
                    child: SingleChildScrollView(
                        child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('状态 ${detail['status']}'),
                        if (approvalId != null) ...[
                          const SizedBox(height: 16),
                          Text('企业策略审批',
                              style: Theme.of(context).textTheme.titleMedium),
                          Text(
                              '工具：${approval['toolCode']} · 风险：${approval['riskLevel'] ?? '待确认'}'),
                          SelectableText(const JsonEncoder.withIndent('  ')
                              .convert(approval['arguments'])),
                          const SizedBox(height: 16),
                        ],
                        for (final log in logs)
                          SelectableText(
                              '${log['message'] ?? log['logContent'] ?? ''}'),
                      ],
                    ))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, 'tools'),
                      child: const Text('本机操作')),
                  if (_running({'state': detail['status']}))
                    TextButton(
                        onPressed: () => Navigator.pop(context, 'stop'),
                        child: const Text('停止任务')),
                  if (approvalId != null && allowed.contains('deny'))
                    OutlinedButton(
                        onPressed: () => Navigator.pop(context, 'deny'),
                        child: const Text('拒绝此调用')),
                  if (approvalId != null && allowed.contains('approve'))
                    FilledButton(
                        onPressed: () => Navigator.pop(context, 'approve'),
                        child: const Text('批准此调用')),
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('关闭')),
                ],
              ));
      if (action == 'tools') widget.onTools();
      if (approvalId != null &&
          allowed.contains(action) &&
          (action == 'approve' || action == 'deny') &&
          context.mounted &&
          !_submittingApproval) {
        setState(() => _submittingApproval = true);
        try {
          await widget.api.session.submitExecutionInput(agentId, id,
              approvalId: approvalId, approved: action == 'approve');
          await _load();
          unawaited(widget.controller.refresh());
        } finally {
          if (mounted) setState(() => _submittingApproval = false);
        }
      }
      if (action == 'stop' &&
          context.mounted &&
          await confirmAction(context, '停止任务', '停止当前执行，已生成的内容会保留。')) {
        await widget.api.post('$base/stop');
        await _load();
      }
    } catch (error) {
      if (context.mounted) reportError(context, error);
    }
  }
}

class _TerminalPaintMarker extends SingleChildRenderObjectWidget {
  const _TerminalPaintMarker({required this.onPaint, required super.child});

  final VoidCallback onPaint;

  @override
  _RenderTerminalPaintMarker createRenderObject(BuildContext context) =>
      _RenderTerminalPaintMarker(onPaint);

  @override
  void updateRenderObject(
      BuildContext context, _RenderTerminalPaintMarker renderObject) {
    renderObject.onPaint = onPaint;
  }
}

class _RenderTerminalPaintMarker extends RenderProxyBox {
  _RenderTerminalPaintMarker(this.onPaint);

  VoidCallback onPaint;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    onPaint();
  }
}
