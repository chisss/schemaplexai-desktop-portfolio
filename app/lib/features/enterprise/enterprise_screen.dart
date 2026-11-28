import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:schemaplexai_desktop/features/enterprise/enterprise_controller.dart';
import 'package:schemaplexai_desktop/features/enterprise/server_api.dart';
import 'widgets/enterprise_login.dart';
import 'widgets/workspace_shell.dart';
import 'widgets/task_views.dart';
import 'widgets/task_composer.dart';
import 'widgets/device_views.dart';
import '../employee/employee_workspace.dart';
import 'local_approval_mode.dart';

class EnterpriseScreen extends StatefulWidget {
  const EnterpriseScreen(
      {super.key, this.controller, this.newWorkspace = false});
  final bool newWorkspace;
  final EnterpriseController? controller;
  @override
  State<EnterpriseScreen> createState() => _EnterpriseScreenState();
}

class _EnterpriseScreenState extends State<EnterpriseScreen> {
  late final EnterpriseController _controller;
  final _server = TextEditingController(
      text: Platform.environment['SCHEMAPLEX_SERVER_URL']?.trim() ??
          'http://localhost:8080/api');
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _prompt = TextEditingController();
  final _promptFocus = FocusNode();
  final _directory = TextEditingController();
  final _artifactName = TextEditingController();
  bool _connecting = false;
  bool _wasConnected = false;
  bool _showDetail = false;
  WorkspaceSection _section = WorkspaceSection.start;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ??
        EnterpriseController(employeeWorkspace: widget.newWorkspace);
    _wasConnected = _controller.connected;
    _controller.addListener(_changed);
  }

  void _changed() {
    if (!mounted) return;
    if (_wasConnected && !_controller.connected) {
      _prompt.clear();
      _directory.clear();
      _artifactName.clear();
      _section = WorkspaceSection.start;
      _showDetail = false;
    }
    _wasConnected = _controller.connected;
    setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_changed);
    if (widget.controller == null) _controller.dispose();
    for (final field in [
      _server,
      _username,
      _password,
      _prompt,
      _directory,
      _artifactName
    ]) {
      field.dispose();
    }
    _promptFocus.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_connecting) return;
    setState(() => _connecting = true);
    await _controller.connect(_server.text, _username.text, _password.text);
    _password.clear();
    if (mounted) setState(() => _connecting = false);
  }

  void _newTask() {
    _controller.newConversation();
    _prompt.clear();
    setState(() {
      _section = WorkspaceSection.start;
      _showDetail = false;
    });
    _promptFocus.requestFocus();
  }

  void _selectTask(EnterpriseTask task) {
    _controller.selectTask(task);
    setState(() {
      _section = WorkspaceSection.tasks;
      _showDetail = true;
    });
  }

  void _navigate(WorkspaceSection section) {
    if (section == WorkspaceSection.start) _controller.newConversation();
    setState(() => _section = section);
  }

  Future<void> _sendPrompt() async {
    if (!_controller.canSend || _prompt.text.trim().isEmpty) return;
    final text = _prompt.text;
    await _controller.sendPrompt(text);
    if (!mounted || !_controller.connected || _controller.error != null) return;
    if (_prompt.text == text) _prompt.clear();
    setState(() {
      _section = WorkspaceSection.tasks;
      _showDetail = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_controller.connected) {
      return EnterpriseLogin(
          server: _server,
          username: _username,
          password: _password,
          connecting: _connecting,
          error: _controller.error,
          onConnect: _connect);
    }
    if (widget.newWorkspace) {
      return EmployeeWorkspace(
          controller: _controller,
          onAuthorize: _showConnection,
          onConfirmTool: _confirmTool);
    }
    final task = _controller.selectedTask;
    final details =
        _section == WorkspaceSection.tasks && _showDetail && task != null;
    final content = switch (_section) {
      WorkspaceSection.start => StartWorkView(
          controller: _controller,
          onSuggestion: (text) {
            _prompt.text = text;
            _promptFocus.requestFocus();
          }),
      WorkspaceSection.tasks => details
          ? TaskDetailView(
              controller: _controller,
              task: task,
              onBack: () => setState(() => _showDetail = false),
              onSave: _saveOutput,
              approval:
                  task.pendingApproval == null ? null : _serverApproval(task))
          : TaskBrowser(controller: _controller, onSelect: _selectTask),
      WorkspaceSection.operations =>
        LocalOperationsView(controller: _controller, onConfirm: _confirmTool),
      WorkspaceSection.artifacts => ArtifactsView(
          controller: _controller, onTask: _selectTask, onSave: _saveOutput),
      WorkspaceSection.device =>
        DeviceView(controller: _controller, onAuthorize: _showConnection),
    };
    return WorkspaceShell(
        controller: _controller,
        section: _section,
        onSection: _navigate,
        onNewTask: _newTask,
        child: Column(children: [
          Expanded(child: content),
          if (_section == WorkspaceSection.start || details)
            TaskComposer(
                controller: _controller,
                prompt: _prompt,
                focusNode: _promptFocus,
                onSend: _sendPrompt,
                onDirectory: _showConnection),
        ]));
  }

  Widget _serverApproval(EnterpriseTask task) {
    final approval = task.pendingApproval!;
    final allowed =
        (approval['allowedDecisions'] as List?)?.cast<String>() ?? [];
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('企业策略审批', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                Text(
                    '工具：${approval['toolCode']} · 风险：${approval['riskLevel'] ?? '待确认'}'),
                const SizedBox(height: 12),
                SelectableText(const JsonEncoder.withIndent('  ')
                    .convert(approval['arguments'])),
                const SizedBox(height: 16),
                Wrap(spacing: 12, children: [
                  if (allowed.contains('deny'))
                    OutlinedButton(
                        onPressed: task.submittingApproval
                            ? null
                            : () =>
                                _controller.decideServerApproval(task, 'deny'),
                        child: const Text('拒绝此调用')),
                  if (allowed.contains('approve'))
                    FilledButton(
                        onPressed: task.submittingApproval
                            ? null
                            : () => _controller.decideServerApproval(
                                task, 'approve'),
                        child: const Text('批准此调用')),
                ]),
              ],
            )));
  }

  Future<void> _confirmTool(LocalToolCall call) async {
    String preview;
    bool previewValid = true;
    try {
      preview = await _controller.preview(call);
    } catch (failure) {
      preview = '无法生成操作预览：$failure';
      previewValid = false;
    }
    if (!mounted) return;
    final deadline =
        call.expiresAt.toLocal().toIso8601String().substring(11, 19);
    final approved = await showDialog<bool>(
        context: context,
        builder: (context) => ListenableBuilder(
              listenable: _controller,
              builder: (context, _) {
                final pending = _controller.isToolPending(call);
                return AlertDialog(
                  title: Text('确认本机操作 · ${call.toolCode}'),
                  content: SizedBox(
                      width: 640,
                      child: SingleChildScrollView(
                          child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(pending
                              ? '请在 $deadline 前确认。结果将发送到企业 Server。'
                              : '本次本机操作已结束，请查看最新请求。'),
                          const SizedBox(height: 16),
                          SelectableText(preview,
                              style: const TextStyle(
                                  fontFamily: 'monospace', fontSize: 13)),
                        ],
                      ))),
                  actions: [
                    if (pending) ...[
                      TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('拒绝')),
                      FilledButton(
                          onPressed: previewValid
                              ? () => Navigator.pop(context, true)
                              : null,
                          child: const Text('批准本次操作')),
                    ] else
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('关闭')),
                  ],
                );
              },
            ));
    if (approved != null) await _controller.decide(call, approved: approved);
  }

  Future<void> _showConnection() async {
    _directory.text = _controller.workspacePath ?? '';
    final path = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
              title: const Text('连接与工作目录'),
              content: SizedBox(
                  width: 520,
                  child: SingleChildScrollView(
                      child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText('Server：${_controller.serverAddress}'),
                      const SizedBox(height: 8),
                      Text('账号：${_controller.session?.displayName ?? ''}'),
                      const SizedBox(height: 20),
                      Text(localApprovalSummary(
                        LocalApprovalMode.ask,
                        directory: _controller.workspacePath,
                      )),
                      const SizedBox(height: 16),
                      TextField(
                          controller: _directory,
                          decoration:
                              const InputDecoration(labelText: '本机工作目录的绝对路径')),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final selected = await getDirectoryPath(
                            initialDirectory: _controller.workspacePath,
                            confirmButtonText: '选择此目录',
                          );
                          if (dialogContext.mounted && selected != null) {
                            _directory.text = selected;
                          }
                        },
                        icon: const Icon(Icons.folder_open_outlined),
                        label: const Text('浏览目录…'),
                      ),
                    ],
                  ))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, _directory.text),
                    child: const Text('授权此目录')),
              ],
            ));
    if (path != null) await _controller.authorizeWorkspace(path);
  }

  Future<void> _saveOutput(String content) async {
    _artifactName.text =
        'agent-output-${DateTime.now().millisecondsSinceEpoch}.md';
    final filename = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('保存 Agent 产出'),
              content: SizedBox(
                  width: 480,
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            '保存到：${_controller.workspacePath ?? '请先在设置中授权工作目录'}'),
                        const SizedBox(height: 16),
                        TextField(
                            controller: _artifactName,
                            decoration: const InputDecoration(
                                labelText: '目录内的文件名（不覆盖已有文件）')),
                      ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消')),
                FilledButton(
                    onPressed: _controller.workspacePath == null
                        ? null
                        : () => Navigator.pop(context, _artifactName.text),
                    child: const Text('保存文件')),
              ],
            ));
    if (filename == null) return;
    try {
      final path = await _controller.saveOutput(filename, content);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('已保存：$path')));
      }
    } catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('保存失败：$failure')));
      }
    }
  }
}
