import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/desktop_preferences.dart';
import '../enterprise/artifact_view.dart';
import '../enterprise/enterprise_controller.dart';
import '../enterprise/local_approval_mode.dart';
import '../enterprise/server_api.dart';
import 'employee_api.dart';
import 'employee_components.dart';
import 'employee_execution_activity.dart';
import 'employee_widgets.dart';
import 'task_inspector.dart';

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
      this.onConfirmTool,
      this.onContinueInNew,
      required this.onAuthorize});
  final EmployeeApi api;
  final EnterpriseController controller;
  final Json bootstrap;
  final ChatDraft draft;
  final Future<String?>? directory;
  final VoidCallback onProjectChanged;
  final VoidCallback onActivity;
  final VoidCallback onTools;
  final ValueChanged<LocalToolCall>? onConfirmTool;
  final ValueChanged<String>? onContinueInNew;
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
  String? reasoningStrength;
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
  Json? _approval;
  String? _approvalExecutionId;
  final _hiddenReplies = <String>{};
  final _favorites = <String>{};
  int _page = 1;
  Object? _error;
  String? _projectDirectory;
  bool _readingDirectory = false;
  bool _directoryReadFailed = false;
  bool _favoritesOnly = false;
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
    final confirmed = await confirmAction(
        context,
        mode.label,
        localApprovalSummary(
          mode,
          directory: grant.path,
          commandIsolationAvailable: widget.controller.supportsAutomaticShell,
        ));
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
      }.contains(item['state']?.toString().toLowerCase());

  String _turnId(Json turn) =>
      turn['id']?.toString() ?? turn['executionId']?.toString() ?? '';

  Future<void> _restoreHidden() async {
    final preferences = await SharedPreferences.getInstance();
    for (final id in _hiddenReplies.toList()) {
      await preferences.remove('reply.hidden.$id');
    }
    if (mounted) setState(() => _hiddenReplies.clear());
  }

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
      final preferences = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        final byId = {for (final row in _turns) row['id']: row};
        for (final row in records) {
          byId[row['id']] = row;
        }
        _turns = byId.values.toList()
          ..sort((a, b) => (b['sequence'] as num? ?? 0)
              .compareTo(a['sequence'] as num? ?? 0));
        for (final entry in records) {
          final id = entry['id'];
          if (preferences.getBool('reply.hidden.$id') == true) {
            _hiddenReplies.add('$id');
          }
          if (preferences.getBool('reply.favorite.$id') == true) {
            _favorites.add('$id');
          }
        }
        _older = (response['total'] as num? ?? 0) > (older ? pg : _page) * 20;
        if (older) _page = pg;
        _error = null;
      });
      if (!older) await _readApproval(records, conversation);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      _syncing = false;
    }
  }

  Future<void> _readApproval(List<Json> entries, Json conversation) async {
    final turn = entries.where(_running).firstOrNull;
    final id = turn?['executionId']?.toString();
    final agent = conversation['agentId']?.toString();
    Json? pending;
    if (agent != null &&
        id != null &&
        const {
          'paused',
          'waiting_approval',
          'pending_approval',
          'waiting_for_approval',
        }.contains(turn?['state']?.toString().toLowerCase())) {
      final detail =
          object(await widget.api.get('/agents/$agent/executions/$id'));
      final value = object(detail['pendingApproval']);
      if (value['approvalId'] is String) pending = value;
    }
    if (mounted) {
      setState(() {
        _approval = pending;
        _approvalExecutionId = pending == null ? null : id;
      });
    }
  }

  Future<void> _decideApproval(bool approved) async {
    final approval = _approval;
    final execution = _approvalExecutionId;
    final agent = draft.conversation?['agentId']?.toString();
    if (approval == null ||
        execution == null ||
        agent == null ||
        _submittingApproval) {
      return;
    }
    setState(() => _submittingApproval = true);
    try {
      await widget.api.session.submitExecutionInput(agent, execution,
          approvalId: approval['approvalId'] as String, approved: approved);
      if (!mounted) return;
      setState(() => _approval = null);
      await _load();
      unawaited(widget.controller.refresh());
    } catch (error) {
      if (mounted) reportError(context, error);
    } finally {
      if (mounted) setState(() => _submittingApproval = false);
    }
  }

  Widget _approvalBanner() {
    final open = _turns
        .where(_running)
        .map((item) => item['executionId'])
        .whereType<String>()
        .toSet();
    final local = widget.controller.pendingTools
        .where((call) =>
            open.contains(call.executionId) ||
            open.contains(call.parentExecutionId))
        .firstOrNull;
    final server =
        _approvalExecutionId != null && open.contains(_approvalExecutionId)
            ? _approval
            : null;
    if (local == null && server == null) return const SizedBox.shrink();
    final allowed = (server?['allowedDecisions'] as List?) ?? const [];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      child: Material(
        color: Theme.of(context).colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Icon(Icons.shield_outlined),
                if (server != null) ...[
                  Text("企业审批 · ${server['toolCode']}"),
                  TextButton(
                      onPressed: () =>
                          _execution(context, _approvalExecutionId!),
                      child: const Text('查看参数')),
                  if (allowed.contains('deny'))
                    OutlinedButton(
                        onPressed: _submittingApproval
                            ? null
                            : () => _decideApproval(false),
                        child: const Text('拒绝')),
                  if (allowed.contains('approve'))
                    FilledButton(
                        onPressed: _submittingApproval
                            ? null
                            : () => _decideApproval(true),
                        child: const Text('批准')),
                ],
                if (local != null) ...[
                  Text('本机待确认 · ${local.toolCode}'),
                  FilledButton(
                      onPressed: () {
                        final confirm = widget.onConfirmTool;
                        if (confirm == null) {
                          widget.onTools();
                        } else {
                          confirm(local);
                        }
                      },
                      child: const Text('审核操作')),
                ],
              ]),
        ),
      ),
    );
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
        if (activeDraft.reasoningStrength != null)
          'reasoningStrength': activeDraft.reasoningStrength,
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

  Future<void> _upload({bool image = false}) async {
    final selected = await openFile(acceptedTypeGroups: [
      if (image)
        const XTypeGroup(
            label: '图片', extensions: ['png', 'jpg', 'jpeg', 'webp', 'gif']),
    ]);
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
      if (!mounted) return;
      final selected = await showEmployeeResourcePicker(
        context: context,
        title: title,
        hint: '搜索$title',
        load: (page, query) => widget.api.get(path, {
          'page': '$page',
          'size': '20',
          if (query.isNotEmpty && path != '/employee-projects')
            'keyword': query,
        }),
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
              _approvalBanner(),
              Expanded(
                child: _turns.isEmpty
                    ? Center(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.all(margin),
                          child: _welcome(template, _canSend),
                        ),
                      )
                    : Builder(builder: (context) {
                        final visible = _favoritesOnly
                            ? _turns
                                .where((turn) =>
                                    _favorites.contains(_turnId(turn)))
                                .toList()
                            : _turns;
                        return ListView(
                          controller: _scroll,
                          reverse: true,
                          padding: EdgeInsets.fromLTRB(margin, 24, margin, 10),
                          children: [
                            for (final turn in visible) _message(context, turn),
                            if (_older)
                              Center(
                                child: TextButton(
                                  onPressed: () => _load(older: true),
                                  child: const Text('加载更早消息'),
                                ),
                              ),
                            if (_favoritesOnly && visible.isEmpty)
                              const EmployeeEmptyState(
                                title: '还没有收藏回复',
                                description: '在回复的更多菜单中选择收藏后，可在这里集中查看。',
                              ),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  ChoiceChip(
                                    label: const Text('全部回复'),
                                    selected: !_favoritesOnly,
                                    showCheckmark: false,
                                    onSelected: (_) =>
                                        setState(() => _favoritesOnly = false),
                                  ),
                                  ChoiceChip(
                                    label: Text('收藏 ${_favorites.length}'),
                                    selected: _favoritesOnly,
                                    showCheckmark: false,
                                    onSelected: (_) =>
                                        setState(() => _favoritesOnly = true),
                                  ),
                                  if (_hiddenReplies.isNotEmpty)
                                    TextButton.icon(
                                      onPressed: _restoreHidden,
                                      icon: const Icon(
                                          Icons.visibility_outlined,
                                          size: 16),
                                      label: Text(
                                          '恢复已隐藏 ${_hiddenReplies.length}'),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }),
              ),
            ]),
          ),
          SafeArea(
            top: false,
            minimum: EdgeInsets.fromLTRB(margin, 0, margin, short ? 8 : 16),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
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
                        short: short, sendWithEnter: preferences.sendWithEnter),
                  ],
                ),
              ),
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
    if (RegExp(r'^/[\w-]*$').hasMatch(_input.text.trim())) {
      _chooseSkill();
      return KeyEventResult.handled;
    }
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
      {required bool short, required bool sendWithEnter}) {
    final theme = Theme.of(context);
    return Card(
        key: const Key('employeeComposer'),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: theme.colorScheme.outline),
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
            if (draft.attachments.isNotEmpty ||
                draft.skill != null ||
                draft.expert != null ||
                draft.reasoningStrength != null)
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
                  if (draft.skill != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InputChip(
                        avatar: const Icon(Icons.layers_outlined, size: 15),
                        label: _toolLabel('/${draft.skill!['code']}'),
                        onDeleted: _sending ? null : _removeSkill,
                      ),
                    ),
                  if (draft.expert != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InputChip(
                        avatar: const Icon(Icons.person_outline, size: 15),
                        label: _toolLabel('${draft.expert!['name']}'),
                        onDeleted: _sending
                            ? null
                            : () => setState(() {
                                  draft.expert = null;
                                  if (draft.type == 'expert') {
                                    draft.type = 'general';
                                  }
                                }),
                      ),
                    ),
                  if (draft.reasoningStrength != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InputChip(
                        avatar: const Icon(Icons.psychology_outlined, size: 15),
                        label: Text(
                          '推理 ${_reasoningLabel(draft.reasoningStrength!)}',
                        ),
                        onDeleted: _sending
                            ? null
                            : () =>
                                setState(() => draft.reasoningStrength = null),
                      ),
                    ),
                ]),
              ),
            Row(children: [
              Expanded(
                  child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  PopupMenuButton<VoidCallback>(
                    tooltip: '添加资料',
                    enabled: !_uploading && !_sending,
                    icon: const Icon(Icons.add, size: 20),
                    onSelected: (action) => action(),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: _upload, child: const Text('文件')),
                      PopupMenuItem(
                          value: () => _upload(image: true),
                          child: const Text('图片附件')),
                    ],
                  ),
                  TextButton.icon(
                    onPressed: _canChooseProject ? _chooseProject : null,
                    icon: const Icon(Icons.folder_outlined, size: 18),
                    label:
                        _toolLabel(draft.project?['name']?.toString() ?? '项目'),
                  ),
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
                  if (draft.local)
                    PopupMenuButton<LocalApprovalMode>(
                      tooltip: '本机权限',
                      enabled: !_sending && !_turns.any(_running),
                      onSelected: (mode) async {
                        if (!_localReady) await _toggleLocal(true);
                        if (mounted) await _chooseLocalApproval(mode);
                      },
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
                  PopupMenuButton<VoidCallback>(
                    tooltip: '任务工具',
                    icon: const Icon(Icons.tune_outlined, size: 19),
                    onSelected: (action) => action(),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: _chooseSkill,
                        enabled: !_sending,
                        child: Text(draft.skill == null
                            ? '选择技能'
                            : '更换技能 /${draft.skill!['code']}'),
                      ),
                      PopupMenuItem(
                        value: _chooseExpert,
                        enabled: _canChooseExpert,
                        child:
                            Text(draft.expert?['name']?.toString() ?? '选择专家'),
                      ),
                      const PopupMenuDivider(),
                      for (final option in const {
                        'default': '推理强度 · 模型默认',
                        'low': '推理强度 · 低',
                        'medium': '推理强度 · 中',
                        'high': '推理强度 · 高',
                      }.entries)
                        PopupMenuItem(
                          value: () => setState(() => draft.reasoningStrength =
                              option.key == 'default' ? null : option.key),
                          child: Text(option.value),
                        ),
                      const PopupMenuDivider(),
                      PopupMenuItem(
                        value: _generateImage,
                        enabled: !_sending,
                        child: const Text('图片任务'),
                      ),
                    ],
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

  String _reasoningLabel(String value) => switch (value) {
        'low' => '低',
        'medium' => '中',
        'high' => '高',
        _ => value,
      };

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
    unawaited(_chooseCatalog(expert: false));
  }

  void _removeSkill() => setState(() => draft.skill = null);

  void _chooseExpert() {
    unawaited(_chooseCatalog(expert: true));
  }

  Future<void> _chooseCatalog({required bool expert}) async {
    try {
      if (!mounted) return;
      final selected = await showEmployeeResourcePicker(
        context: context,
        title: expert ? '选择专家' : '选择技能',
        hint: expert ? '搜索专家' : '搜索技能代码或名称',
        requireCapability: true,
        load: (page, query) => widget.api.get(
          '/desktop/catalog/${expert ? 'experts' : 'skills'}',
          {
            'page': '$page',
            'size': '20',
            if (query.isNotEmpty) 'keyword': query,
          },
        ),
      );
      if (!mounted || selected == null) return;
      setState(() {
        if (expert) {
          draft.expert = selected;
          draft.type = 'expert';
        } else {
          draft.skill = selected;
        }
      });
      if (!expert && RegExp(r'^/[\w-]*$').hasMatch(_input.text.trim())) {
        _usePrompt('');
      }
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  Future<void> _generateImage() async {
    final prompt = TextEditingController(text: _input.text.trim());
    try {
      final request = await showDialog<String>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('生成图片'),
                content: SizedBox(
                    width: 520,
                    child: TextField(
                        controller: prompt,
                        minLines: 3,
                        maxLines: 6,
                        decoration: const InputDecoration(labelText: '图片描述'))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('取消')),
                  FilledButton(
                      onPressed: () {
                        if (prompt.text.trim().isNotEmpty) {
                          Navigator.pop(context, prompt.text.trim());
                        }
                      },
                      child: const Text('生成')),
                ],
              ));
      if (request == null || !mounted) return;
      // 图片请求与普通任务走同一会话、执行、审批和产物链。
      _usePrompt('请生成图片并保存为企业工作产物：${request.trim()}');
      await _send();
    } catch (error) {
      if (mounted) reportError(context, error);
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) => prompt.dispose());
    }
  }

  Widget _message(BuildContext context, Json turn) {
    final scheme = Theme.of(context).colorScheme;
    final output = turn['output']?.toString();
    final execution = turn['executionId']?.toString();
    final agentId = draft.conversation?['agentId']?.toString();
    final id = turn['id']?.toString() ?? execution ?? '';
    final elapsed = (turn['elapsedMs'] as num?)?.toInt();
    final seconds = elapsed == null ? null : elapsed ~/ 1000;
    final completed = const {'completed', 'completed_with_fallback'}
        .contains(turn['state']?.toString().toLowerCase());
    final securityDecision = turn['securityDecision']?.toString();
    final securityIncident = turn['securityIncidentId']?.toString();
    final securityMessage = turn['securityMessage']?.toString();
    final securityPauseReason = turn['securityPauseReason']?.toString();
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
                        state: '${turn['state']}',
                        heading: completed && seconds != null
                            ? '用时 ${seconds ~/ 60}分${seconds % 60}秒'
                            : null,
                        onStateChanged: _load,
                      ),
                    if (securityDecision != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Card(
                          color: securityDecision == 'block'
                              ? scheme.errorContainer
                              : scheme.secondaryContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  securityDecision == 'block'
                                      ? '安全策略已阻断本次交付'
                                      : securityPauseReason == 'SECURITY_REVIEW'
                                          ? '安全复核中'
                                          : '等待安全处理',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                                if (securityMessage != null) ...[
                                  const SizedBox(height: 4),
                                  Text(securityMessage),
                                ],
                                if (securityIncident != null) ...[
                                  const SizedBox(height: 4),
                                  SelectableText('事件：$securityIncident'),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (turn['state'] == 'completed_with_fallback')
                      const EmployeeMessage('降级完成'),
                    if (output != null &&
                        output.isNotEmpty &&
                        completed &&
                        !_hiddenReplies.contains(id)) ...[
                      const SizedBox(height: 12),
                      MarkdownBody(data: output, selectable: true),
                      ArtifactSection(
                        controller: widget.controller,
                        output: output,
                        sourceExecutionId: execution,
                        onOpen: execution != null && agentId != null
                            ? (reference) => unawaited(
                                  showEmployeeTaskInspector(
                                    context,
                                    api: widget.api,
                                    controller: widget.controller,
                                    agentId: agentId,
                                    executionId: execution,
                                    active: _running(turn),
                                    state: '${turn['state'] ?? 'unknown'}',
                                    output: output,
                                    initialTab: 2,
                                    initialArtifact: reference,
                                    onTools: widget.onTools,
                                    onStateChanged: _load,
                                  ),
                                )
                            : null,
                      ),
                      if (completed)
                        Row(children: [
                          IconButton(
                              tooltip: '复制回复',
                              onPressed: () =>
                                  unawaited(copyEmployeeText(context, output)),
                              icon: const Icon(Icons.copy_outlined, size: 17)),
                          PopupMenuButton<String>(
                              tooltip: '更多回复操作',
                              onSelected: (action) =>
                                  _replyAction(action, id, output),
                              itemBuilder: (_) => [
                                    const PopupMenuItem(
                                        value: 'follow', child: Text('追问')),
                                    PopupMenuItem(
                                        value: 'new',
                                        enabled: widget.onContinueInNew != null,
                                        child: const Text('在新对话中继续')),
                                    const PopupMenuItem(
                                        value: 'delete', child: Text('删除')),
                                    PopupMenuItem(
                                        value: 'favorite',
                                        child: Text(_favorites.contains(id)
                                            ? '取消收藏'
                                            : '收藏')),
                                  ]),
                        ]),
                    ],
                    if (turn['errorMessage'] != null)
                      EmployeeMessage('${turn['errorMessage']}'),
                    if (_running(turn) &&
                        (execution == null || agentId == null))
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

  Future<void> _replyAction(String action, String id, String output) async {
    if (action == 'follow') {
      _focus.requestFocus();
      return;
    }
    if (action == 'new') {
      widget.onContinueInNew?.call(output);
      return;
    }
    if (action == 'delete' &&
        !await confirmAction(context, '删除回复', '从本机聊天视图移除此条回复？')) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (action == 'delete') {
      await prefs.setBool('reply.hidden.$id', true);
      if (mounted) setState(() => _hiddenReplies.add(id));
    } else if (action == 'favorite') {
      final next = !_favorites.contains(id);
      await prefs.setBool('reply.favorite.$id', next);
      if (mounted) {
        setState(() => next ? _favorites.add(id) : _favorites.remove(id));
      }
    }
  }

  Future<void> _execution(BuildContext context, String id) async {
    final agentId = draft.conversation?['agentId']?.toString();
    if (agentId == null) return;
    final turn = _turns
        .where((item) => item['executionId']?.toString() == id)
        .firstOrNull;
    if (!context.mounted) return;
    await showEmployeeTaskInspector(
      context,
      api: widget.api,
      controller: widget.controller,
      agentId: agentId,
      executionId: id,
      active: turn == null ? false : _running(turn),
      state: '${turn?['state'] ?? 'unknown'}',
      output: turn?['output']?.toString(),
      onTools: widget.onTools,
      onStateChanged: _load,
    );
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
