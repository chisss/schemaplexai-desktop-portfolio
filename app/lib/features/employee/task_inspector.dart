import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../enterprise/artifact_client.dart';
import '../enterprise/artifact_view.dart';
import '../enterprise/enterprise_controller.dart';
import 'employee_api.dart';
import 'employee_components.dart';
import 'employee_execution_activity.dart';
import 'employee_repository.dart';
import 'employee_widgets.dart';

Future<void> showEmployeeTaskInspector(
  BuildContext context, {
  required EmployeeApi api,
  required EnterpriseController controller,
  required String agentId,
  required String executionId,
  required bool active,
  required String state,
  String? output,
  int initialTab = 0,
  ArtifactReference? initialArtifact,
  VoidCallback? onTools,
  VoidCallback? onStateChanged,
}) {
  final width = MediaQuery.sizeOf(context).width;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭任务检查器',
    barrierColor: const Color(0x66000000),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (context, _, __) => Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        child: SizedBox(
          width: width < 760 ? width : 540,
          height: MediaQuery.sizeOf(context).height,
          child: EmployeeTaskInspector(
            api: api,
            controller: controller,
            agentId: agentId,
            executionId: executionId,
            active: active,
            state: state,
            output: output,
            initialTab: initialTab,
            initialArtifact: initialArtifact,
            onTools: onTools,
            onStateChanged: onStateChanged,
          ),
        ),
      ),
    ),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(.08, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class EmployeeTaskInspector extends StatefulWidget {
  const EmployeeTaskInspector({
    super.key,
    required this.api,
    required this.controller,
    required this.agentId,
    required this.executionId,
    required this.active,
    required this.state,
    this.output,
    this.initialTab = 0,
    this.initialArtifact,
    this.onTools,
    this.onStateChanged,
  });

  final EmployeeApi api;
  final EnterpriseController controller;
  final String agentId;
  final String executionId;
  final bool active;
  final String state;
  final String? output;
  final int initialTab;
  final ArtifactReference? initialArtifact;
  final VoidCallback? onTools;
  final VoidCallback? onStateChanged;

  @override
  State<EmployeeTaskInspector> createState() => _EmployeeTaskInspectorState();
}

class _EmployeeTaskInspectorState extends State<EmployeeTaskInspector> {
  late final _repo = EmployeeRepository(widget.api);
  var _tab = 0;
  var _loading = true;
  var _busy = false;
  Object? _error;
  Json? _detail;
  List<Json> _children = const [];
  List<String> _files = const [];
  ArtifactReference? _artifact;
  late String _agentId = widget.agentId;
  late String _executionId = widget.executionId;
  late String _executionState = widget.state;
  late String? _executionOutput = widget.output;
  int _loadGeneration = 0;

  bool get _running => const {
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
      }.contains('${_detail?['status'] ?? _executionState}'.toLowerCase());

  Json get _approval => object(_detail?['pendingApproval']);
  List<ArtifactReference> get _artifacts {
    final base = widget.controller.serverBaseUrl;
    final output = _executionOutput;
    if (base == null || output == null || output.isEmpty) {
      return const [];
    }
    return ArtifactClient.extractLinks(base, output);
  }

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _artifact = widget.initialArtifact;
    unawaited(_load());
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    final agentId = _agentId;
    final executionId = _executionId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await _repo.execution(agentId, executionId);
      if (!mounted ||
          generation != _loadGeneration ||
          agentId != _agentId ||
          executionId != _executionId) {
        return;
      }
      setState(() {
        _detail = detail;
        _children = items(detail['childExecutions']);
        _executionState = '${detail['status'] ?? 'unknown'}';
        _executionOutput =
            detail['outputResult']?.toString() ?? _executionOutput;
        if (widget.initialTab == 0 &&
            widget.initialArtifact == null &&
            object(detail['pendingApproval']).isNotEmpty) {
          _tab = 1;
        }
      });
    } catch (error) {
      if (mounted &&
          generation == _loadGeneration &&
          agentId == _agentId &&
          executionId == _executionId) {
        setState(() => _error = error);
      }
    } finally {
      if (mounted &&
          generation == _loadGeneration &&
          agentId == _agentId &&
          executionId == _executionId) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _openChild(Json child) async {
    final agentId = child['agentId']?.toString();
    final executionId = child['executionId']?.toString();
    if (agentId == null || executionId == null) return;
    setState(() {
      _agentId = agentId;
      _executionId = executionId;
      _executionState = '${child['status'] ?? 'unknown'}';
      _executionOutput = child['outputResult']?.toString();
      _detail = null;
      _children = const [];
      _files = const [];
      _artifact = null;
      _error = null;
      _tab = 0;
    });
    await _load();
  }

  Future<void> _decide(bool approved) async {
    final approval = _approval;
    final approvalId = approval['approvalId']?.toString();
    if (approvalId == null || _busy) return;
    final generation = _loadGeneration;
    final agentId = _agentId;
    final executionId = _executionId;
    setState(() => _busy = true);
    try {
      await widget.api.session.submitExecutionInput(
        agentId,
        executionId,
        approvalId: approvalId,
        approved: approved,
      );
      if (!mounted ||
          generation != _loadGeneration ||
          agentId != _agentId ||
          executionId != _executionId) {
        return;
      }
      widget.onStateChanged?.call();
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    if (_busy) return;
    final confirmed = await confirmAction(
      context,
      '停止任务',
      '停止当前执行，已生成的内容和证据会保留。',
    );
    if (!confirmed || !mounted) return;
    final generation = _loadGeneration;
    final agentId = _agentId;
    final executionId = _executionId;
    setState(() => _busy = true);
    try {
      final agent = Uri.encodeComponent(agentId);
      final execution = Uri.encodeComponent(executionId);
      await widget.api.post('/agents/$agent/executions/$execution/stop');
      if (!mounted ||
          generation != _loadGeneration ||
          agentId != _agentId ||
          executionId != _executionId) {
        return;
      }
      widget.onStateChanged?.call();
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openTools() {
    Navigator.pop(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onTools?.call());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final approval = _approval;
    final allowed =
        (approval['allowedDecisions'] as List?)?.whereType<String>().toSet() ??
            const <String>{};
    final localRequests = widget.controller.pendingTools
        .where((call) =>
            call.executionId == _executionId ||
            call.parentExecutionId == _executionId)
        .toList();
    return FocusScope(
      autofocus: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 10, 8),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('任务检查器', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        EmployeeStatusBadge(_detail?['status'] ?? widget.state),
                        Text(
                          '执行 $_executionId',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                tooltip: '关闭任务检查器',
                icon: const Icon(Icons.close),
              ),
            ]),
          ),
          const Divider(height: 1),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(children: [
              _tabChip(
                0,
                '执行${_children.isNotEmpty ? ' · ${_children.length}' : ''}',
              ),
              const SizedBox(width: 8),
              _tabChip(1, '审批${approval.isEmpty ? '' : ' · 1'}'),
              const SizedBox(width: 8),
              _tabChip(
                2,
                '产物${_artifacts.isEmpty ? '' : ' · ${_artifacts.length}'}',
              ),
              const SizedBox(width: 8),
              _tabChip(3, '文件${_files.isEmpty ? '' : ' · ${_files.length}'}'),
            ]),
          ),
          const Divider(height: 1),
          Expanded(child: _body(theme)),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          if (_tab == 0 && _running ||
              _tab == 1 && approval.isNotEmpty ||
              localRequests.isNotEmpty)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (localRequests.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: _openTools,
                        icon: const Icon(Icons.security_outlined, size: 18),
                        label: Text('本机待确认 ${localRequests.length}'),
                      ),
                    if (_tab == 1 &&
                        approval.isNotEmpty &&
                        allowed.contains('deny'))
                      OutlinedButton(
                        onPressed: _busy ? null : () => _decide(false),
                        child: const Text('拒绝此调用'),
                      ),
                    if (_tab == 1 &&
                        approval.isNotEmpty &&
                        allowed.contains('approve'))
                      FilledButton(
                        onPressed: _busy ? null : () => _decide(true),
                        child: const Text('批准此调用'),
                      ),
                    if (_tab == 0 && _running)
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _stop,
                        icon: const Icon(Icons.stop_circle_outlined, size: 18),
                        label: const Text('停止任务'),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tabChip(int index, String label) => ChoiceChip(
        label: Text(label),
        selected: _tab == index,
        showCheckmark: false,
        onSelected: (_) => setState(() => _tab = index),
      );

  Widget _body(ThemeData theme) {
    if (_loading && _detail == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error case final error? when _detail == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: EmployeeMessage('$error', retry: _load),
        ),
      );
    }
    if (_tab == 0) {
      final activityAgentId = _agentId;
      final activityExecutionId = _executionId;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_error case final error?) EmployeeMessage('$error', retry: _load),
          EmployeeExecutionActivity(
            key: ValueKey('$_agentId:$_executionId'),
            api: widget.api,
            agentId: _agentId,
            executionId: _executionId,
            active: _running,
            state: '${_detail?['status'] ?? _executionState}',
            initiallyExpanded: true,
            onStateChanged: () {
              if (!mounted) return;
              widget.onStateChanged?.call();
              unawaited(_load());
            },
            onEditedFiles: (files) {
              if (mounted &&
                  _agentId == activityAgentId &&
                  _executionId == activityExecutionId &&
                  !_sameStrings(_files, files)) {
                setState(() => _files = files);
              }
            },
          ),
          if (_detail?['errorMessage'] != null) ...[
            const SizedBox(height: 12),
            EmployeeMessage('${_detail!['errorMessage']}'),
          ],
          if (_children.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('子任务', style: theme.textTheme.titleSmall),
            for (final child in _children)
              ListTile(
                leading: const Icon(Icons.account_tree_outlined),
                title: Text(
                  '${child['teamMemberRoleName'] ?? child['status'] ?? '子任务'}',
                ),
                subtitle: Text('${child['executionId'] ?? ''}'),
                trailing: EmployeeStatusBadge(
                  child['status'],
                  compact: true,
                ),
                onTap: () => unawaited(_openChild(child)),
              ),
          ],
        ],
      );
    }
    if (_tab == 1) {
      if (_detail?['pendingApproval'] == null) {
        return const EmployeeEmptyState(
          title: '没有待审批事项',
          description: '当前任务没有需要企业审批的工具调用。',
        );
      }
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            const Expanded(child: Text('企业策略审批')),
            EmployeeStatusBadge(
              'waiting_approval',
              label: '${_approval['riskLevel'] ?? '待确认'}风险',
            ),
          ]),
          const SizedBox(height: 10),
          Text(
            '工具：${_approval['toolCode'] ?? '未知'} · '
            '风险：${_approval['riskLevel'] ?? '待确认'}',
          ),
          const SizedBox(height: 10),
          SelectableText(
            const JsonEncoder.withIndent('  ')
                .convert(_approval['arguments'] ?? const <String, Object>{}),
            style: theme.textTheme.bodySmall?.copyWith(
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '决策只对当前执行、当前修订有效。审批后状态会重新从 Server 读取。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }
    if (_tab == 2) {
      if (_artifact case final artifact?) {
        return Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _artifact = null),
                icon: const Icon(Icons.arrow_back, size: 17),
                label: const Text('返回产物列表'),
              ),
            ),
            Expanded(
              child: ArtifactView(
                controller: widget.controller,
                reference: artifact,
                embedded: true,
              ),
            ),
          ],
        );
      }
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_artifacts.isEmpty)
            const EmployeeEmptyState(
              title: '暂无工作产物',
              description: '此任务尚未返回当前企业 Server 可访问的产物。',
            )
          else ...[
            ArtifactSection(
              controller: widget.controller,
              output: _executionOutput ?? '',
              sourceExecutionId: _executionId,
              onOpen: (reference) => setState(() => _artifact = reference),
            ),
            Text(
              '产物只在当前企业会话有效；PDF、视频等格式需保存后使用本机应用查看。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_files.isEmpty)
          const EmployeeEmptyState(
            title: '没有文件变更',
            description: '展开执行过程后，已完成编辑操作涉及的文件会显示在这里。',
          )
        else
          for (final path in _files)
            ListTile(
              leading: const Icon(Icons.difference_outlined),
              title: SelectableText(path),
            ),
      ],
    );
  }

  bool _sameStrings(List<String> left, List<String> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }
}
