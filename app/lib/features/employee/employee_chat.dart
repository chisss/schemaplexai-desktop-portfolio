import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  final _editedFiles = <String, List<String>>{};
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
      }.contains(item['state']?.toString().toLowerCase());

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
              _approvalBanner(),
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
                  PopupMenuButton<VoidCallback>(
                    tooltip: '添加资料',
                    enabled: !_uploading && !_sending,
                    icon: const Icon(Icons.add, size: 20),
                    onSelected: (action) => action(),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: _upload, child: const Text('文件')),
                      PopupMenuItem(
                          value: () => _upload(image: true),
                          child: const Text('图片')),
                      PopupMenuItem(
                          value: _chooseProject,
                          enabled: _canChooseProject,
                          child: const Text('项目')),
                    ],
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
                      label: _toolLabel(draft.skill == null
                          ? '/ 技能'
                          : '/${draft.skill!['code']}'),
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
                  PopupMenuButton<LocalApprovalMode>(
                    tooltip: '权限',
                    enabled: !_sending && !_turns.any(_running),
                    onSelected: (mode) async {
                      if (!draft.local || !_localReady) {
                        await _toggleLocal(true);
                      }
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
                        Text(draft.local ? _localApprovalMode.label : '权限'),
                        const Icon(Icons.arrow_drop_down, size: 16),
                      ]),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: '推理强度',
                    icon: const Icon(Icons.psychology_outlined, size: 19),
                    onSelected: (value) => setState(() => draft
                        .reasoningStrength = value == 'default' ? null : value),
                    itemBuilder: (_) => [
                      for (final option in const {
                        'default': '模型默认',
                        'low': '低',
                        'medium': '中',
                        'high': '高'
                      }.entries)
                        CheckedPopupMenuItem(
                            value: option.key,
                            checked: option.key ==
                                (draft.reasoningStrength ?? 'default'),
                            child: Text(option.value)),
                    ],
                  ),
                  IconButton(
                      tooltip: '生图',
                      onPressed: _sending ? null : _generateImage,
                      icon: const Icon(Icons.image_outlined, size: 19)),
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
    unawaited(_chooseCatalog(expert: false));
  }

  void _removeSkill() => setState(() => draft.skill = null);

  void _chooseExpert() {
    unawaited(_chooseCatalog(expert: true));
  }

  Future<void> _chooseCatalog({required bool expert}) async {
    try {
      final choices = items(await widget.api.get(
          '/desktop/catalog/${expert ? 'experts' : 'skills'}',
          {'size': '100'}));
      if (!mounted) return;
      final selected = await showDialog<Json>(
          context: context,
          builder: (context) => AlertDialog(
                title: Text(expert ? '专家' : '/ 技能'),
                content: SizedBox(
                  width: 640,
                  height: 360,
                  child: choices.isEmpty
                      ? const Center(child: Text('没有可选项目'))
                      : GridView.builder(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: expert &&
                                          MediaQuery.sizeOf(context).width > 650
                                      ? 2
                                      : 1,
                                  mainAxisExtent: expert ? 114 : 76,
                                  crossAxisSpacing: 8,
                                  mainAxisSpacing: 8),
                          itemCount: choices.length,
                          itemBuilder: (context, index) {
                            final item = choices[index];
                            return OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                  alignment: Alignment.centerLeft),
                              onPressed: item['canUse'] == true
                                  ? () => Navigator.pop(context, item)
                                  : null,
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        expert
                                            ? '${item['name']}'
                                            : '/${item['code']}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis),
                                    if (item['description']
                                            ?.toString()
                                            .isNotEmpty ==
                                        true)
                                      Text('${item['description']}',
                                          maxLines: expert ? 3 : 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall),
                                  ]),
                            );
                          },
                        ),
                ),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('关闭'))
                ],
              ));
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
      setState(() => _sending = true);
      final result = await widget.api
          .post('/chat/images/generations', {'prompt': request});
      if (!mounted) return;
      final urls = (result['imageUrls'] as List? ?? []).whereType<String>();
      await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('生成图片'),
                content: SizedBox(
                    width: 600,
                    child: SingleChildScrollView(
                        child: Column(children: [
                      for (final url in urls)
                        if (Uri.tryParse(url)?.data case final data?)
                          Image.memory(data.contentAsBytes())
                        else
                          Image.network(url,
                              errorBuilder: (_, error, stack) =>
                                  SelectableText(url)),
                      if (urls.isEmpty) const Text('模型没有返回图片'),
                    ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('关闭'))
                ],
              ));
    } catch (error) {
      if (mounted) reportError(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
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
                        onEditedFiles: completed
                            ? (files) {
                                if (mounted &&
                                    !listEquals(
                                        _editedFiles[id] ?? const [], files)) {
                                  setState(() => _editedFiles[id] = files);
                                }
                              }
                            : null,
                        onStateChanged: _load,
                      ),
                    if (turn['state'] == 'completed_with_fallback')
                      const EmployeeMessage('降级完成'),
                    if (output != null &&
                        output.isNotEmpty &&
                        !_hiddenReplies.contains(id)) ...[
                      const SizedBox(height: 12),
                      MarkdownBody(data: output, selectable: true),
                      ArtifactSection(
                          controller: widget.controller, output: output),
                      if (_editedFiles[id]?.isNotEmpty == true)
                        ExpansionTile(
                          leading: const Icon(Icons.difference_outlined),
                          title: Text('文件变更 · ${_editedFiles[id]!.length}'),
                          children: [
                            for (final path in _editedFiles[id]!)
                              ListTile(
                                  dense: true, title: SelectableText(path)),
                          ],
                        ),
                      if (completed)
                        Row(children: [
                          IconButton(
                              tooltip: '复制回复',
                              onPressed: () => Clipboard.setData(
                                  ClipboardData(text: output)),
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

  Future<void> _execution(BuildContext context, String id,
      {String? childAgentId}) async {
    final agentId = childAgentId ?? draft.conversation?['agentId']?.toString();
    if (agentId == null) return;
    try {
      final base =
          '/agents/${Uri.encodeComponent(agentId)}/executions/${Uri.encodeComponent(id)}';
      final detail = object(await widget.api.get(base));
      final children = items(detail['childExecutions']);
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
                        EmployeeExecutionActivity(
                            api: widget.api,
                            agentId: agentId,
                            executionId: id,
                            active: _running({'state': detail['status']}),
                            state: '${detail['status']}',
                            initiallyExpanded: true,
                            onStateChanged: _load),
                        for (final child in children)
                          ListTile(
                            leading: const Icon(Icons.smart_toy_outlined),
                            title: Text(
                                '${child['teamMemberRoleName'] ?? '子 Agent'}'),
                            subtitle: Text('${child['status']}'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _execution(
                                context, '${child['executionId']}',
                                childAgentId:
                                    child['agentId']?.toString() ?? agentId),
                          ),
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
