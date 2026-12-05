import 'dart:async';

import 'package:flutter/material.dart';

import 'employee_api.dart';

class EmployeeExecutionActivity extends StatefulWidget {
  const EmployeeExecutionActivity({
    super.key,
    required this.api,
    required this.agentId,
    required this.executionId,
    required this.active,
    required this.state,
    required this.onStateChanged,
    this.heading,
    this.initiallyExpanded = false,
    this.onEditedFiles,
  });

  final EmployeeApi api;
  final String agentId;
  final String executionId;
  final bool active;
  final String state;
  final VoidCallback onStateChanged;
  final String? heading;
  final bool initiallyExpanded;
  final ValueChanged<List<String>>? onEditedFiles;

  @override
  State<EmployeeExecutionActivity> createState() =>
      _EmployeeExecutionActivityState();
}

class _EmployeeExecutionActivityState extends State<EmployeeExecutionActivity> {
  final _steps = <String, _ActivityStep>{};
  final _expandedSteps = <String>{};
  StreamSubscription<Json>? _subscription;
  Timer? _reconnect;
  bool _expanded = false;
  bool _loading = false;
  bool _refreshPending = false;
  bool _snapshotFailed = false;
  int _snapshotRequest = 0;
  int _streamGeneration = 0;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
    if (widget.active) {
      _connect();
    }
    // 历史会话只保留折叠摘要，展开执行过程后才读取活动，避免逐条执行请求风暴。
    if (widget.active || _expanded) {
      unawaited(_readSnapshot());
    }
  }

  @override
  void didUpdateWidget(covariant EmployeeExecutionActivity oldWidget) {
    super.didUpdateWidget(oldWidget);
    final executionChanged = oldWidget.agentId != widget.agentId ||
        oldWidget.executionId != widget.executionId;
    if (executionChanged) {
      _disconnect();
      _snapshotRequest++;
      _steps.clear();
      _expandedSteps.clear();
      _snapshotFailed = false;
      _loading = false;
      _refreshPending = false;
      if (widget.active) _connect();
      if (widget.active || _expanded) unawaited(_readSnapshot());
      return;
    }
    if (oldWidget.active == widget.active) return;
    if (widget.active) {
      _connect();
    } else {
      _disconnect();
    }
    if (widget.active || _expanded) unawaited(_readSnapshot());
  }

  @override
  void dispose() {
    _disconnect();
    super.dispose();
  }

  void _disconnect() {
    _streamGeneration++;
    _reconnect?.cancel();
    _reconnect = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  void _connect() {
    if (!mounted || !widget.active || _subscription != null) return;
    final generation = ++_streamGeneration;
    final agentId = widget.agentId;
    final executionId = widget.executionId;
    _subscription = widget.api.session
        .workspaceEventData(agentId, executionId)
        .timeout(const Duration(seconds: 75))
        .listen((event) {
      if (generation == _streamGeneration &&
          agentId == widget.agentId &&
          executionId == widget.executionId) {
        _receive(event);
      }
    },
            onError: (Object _) =>
                _retryStream(generation, agentId, executionId),
            onDone: () => _retryStream(generation, agentId, executionId),
            cancelOnError: true);
  }

  void _retryStream(int generation, String agentId, String executionId) {
    if (generation != _streamGeneration ||
        agentId != widget.agentId ||
        executionId != widget.executionId) {
      return;
    }
    _subscription = null;
    if (!mounted || !widget.active) return;
    _reconnect ??= Timer(const Duration(seconds: 3), () {
      _reconnect = null;
      _connect();
      unawaited(_readSnapshot());
    });
  }

  void _receive(Json event) {
    if (event['executionId'] != widget.executionId) return;
    switch (event['eventType']) {
      case 'ACTIVITY_STEP':
        final step = _ActivityStep.decode(object(event['payload']));
        if (step != null) setState(() => _merge(step));
      case 'CONNECTED':
        unawaited(_readSnapshot());
      case 'COMPLETED':
      case 'FAILED':
      case 'CANCELLED':
      case 'BLOCKED':
      case 'BLOCKED_BY_SECURITY':
      case 'BLOCKED_BY_BUDGET':
      case 'PAUSED':
      case 'SECURITY_WARN':
      case 'TOOL_POLICY_DENIED':
      case 'REQUIRE_INPUT':
      case 'APPROVAL_REQUIRED':
      case 'FAILED_FINAL':
      case 'FALLBACK_USED':
      case 'RESUMED':
        widget.onStateChanged();
      default:
        // 未识别事件不推断成功；断流或未知语义都回读服务端权威快照。
        unawaited(_readSnapshot());
    }
  }

  Future<void> _readSnapshot() async {
    if (!widget.active && !_expanded) return;
    if (_loading) {
      _refreshPending = true;
      return;
    }
    final request = ++_snapshotRequest;
    final agentId = widget.agentId;
    final executionId = widget.executionId;
    setState(() => _loading = true);
    try {
      final agent = Uri.encodeComponent(agentId);
      final execution = Uri.encodeComponent(executionId);
      final result =
          await widget.api.get('/agents/$agent/executions/$execution/activity');
      if (!mounted ||
          request != _snapshotRequest ||
          agentId != widget.agentId ||
          executionId != widget.executionId) {
        return;
      }
      setState(() {
        for (final value in items(result)) {
          final step = _ActivityStep.decode(value);
          if (step != null) _merge(step);
        }
        _snapshotFailed = false;
      });
      if (items(result).isEmpty && !widget.active && _expanded) {
        // 日志仅作为显式展开后的兜底证据，并限制页数，绝不读取无界历史。
        for (var page = 1; mounted && page <= 3; page++) {
          if (request != _snapshotRequest ||
              agentId != widget.agentId ||
              executionId != widget.executionId ||
              !_expanded) {
            return;
          }
          final logs = object(await widget.api.get(
              '/agents/$agent/executions/$execution/logs',
              {'page': '$page', 'size': '100'}));
          if (!mounted ||
              request != _snapshotRequest ||
              agentId != widget.agentId ||
              executionId != widget.executionId) {
            return;
          }
          setState(() {
            for (final log in items(logs)) {
              final time = DateTime.tryParse('${log['createdAt']}');
              if (time == null) continue;
              _merge(_ActivityStep(
                  '${log['logId']}',
                  'LOG',
                  'COMPLETED',
                  '${log['toolName'] ?? log['logType']}',
                  null,
                  null,
                  (log['roundNum'] as num?)?.toInt() ?? 0,
                  time,
                  time,
                  (log['summary'] ?? log['contentPreview'])?.toString(), {}));
            }
          });
          if ((logs['total'] as num? ?? 0) <= page * 100 ||
              items(logs).isEmpty) {
            break;
          }
        }
      }
      widget.onEditedFiles?.call(_steps.values
          .where((step) => step.kind == 'EDIT' && step.status == 'COMPLETED')
          .map((step) => step.fields['path'])
          .whereType<String>()
          .toSet()
          .toList());
    } catch (_) {
      if (mounted &&
          request == _snapshotRequest &&
          agentId == widget.agentId &&
          executionId == widget.executionId) {
        setState(() => _snapshotFailed = true);
      }
    } finally {
      if (mounted &&
          request == _snapshotRequest &&
          agentId == widget.agentId &&
          executionId == widget.executionId) {
        setState(() => _loading = false);
        if (_refreshPending) {
          _refreshPending = false;
          unawaited(_readSnapshot());
        }
      }
    }
  }

  void _merge(_ActivityStep step) {
    final previous = _steps[step.id];
    if (previous != null &&
        ((!previous.running && step.running) ||
            step.updatedAt.isBefore(previous.updatedAt))) {
      return;
    }
    _steps[step.id] = step;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final steps = _steps.values.toList()
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    final latest = (widget.active
            ? steps.where((step) => step.running).lastOrNull
            : null) ??
        steps.lastOrNull;
    final visible = _expanded
        ? steps
        : !widget.active
            ? const <_ActivityStep>[]
            : steps.where(
                (step) => step == latest || _expandedSteps.contains(step.id));
    final heading = widget.heading ??
        switch (widget.state.toLowerCase()) {
          'waiting_approval' ||
          'pending_approval' ||
          'waiting_for_approval' =>
            '等待企业策略审批',
          'paused' || 'interrupted' || 'waiting' => '等待继续',
          _ when widget.active => '正在处理',
          _ => '执行过程',
        };
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _row(
            context,
            icon: Icons.timeline_rounded,
            label: heading,
            trailing: steps.isEmpty ? null : '${steps.length} 步',
            expanded: _expanded,
            onTap: () {
              setState(() {
                _expanded = !_expanded;
                if (!_expanded) _expandedSteps.clear();
              });
              if (_expanded && (_steps.isEmpty || _snapshotFailed)) {
                unawaited(_readSnapshot());
              }
            },
          ),
          if (visible.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: BorderDirectional(
                    start: BorderSide(color: colors.outlineVariant),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final step in visible) _stepRow(context, step),
                    ],
                  ),
                ),
              ),
            ),
          if (_expanded && _snapshotFailed)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _loading ? null : _readSnapshot,
                child: const Text('重试读取执行过程'),
              ),
            )
          else if (_expanded && steps.isEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 34, top: 4),
              child: Text(
                _loading ? '正在读取…' : '暂无执行步骤',
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }

  Widget _stepRow(BuildContext context, _ActivityStep step) {
    final colors = Theme.of(context).colorScheme;
    final expanded = _expandedSteps.contains(step.id);
    final status = switch (step.status) {
      'FAILED' => '失败',
      'COMPLETED' => '完成',
      'RUNNING' when widget.active => '进行中',
      _ => '未结束',
    };
    final detail = <String>[
      if (step.source case final source?) '成员  $source',
      if (step.round > 0) '第 ${step.round} 轮',
      if (step.detail case final detail?) detail,
      for (final entry in step.fields.entries)
        '${_fieldLabel(entry.key)}  ${entry.value}${entry.key == 'durationMs' ? ' 毫秒' : ''}',
    ];
    return Column(
      key: ValueKey(step.id),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _row(
          context,
          icon: step.icon,
          label: step.summary == null
              ? step.title
              : '${step.title} · ${step.summary}',
          trailing: status,
          trailingColor: step.status == 'FAILED'
              ? colors.error
              : step.running && widget.active
                  ? colors.primary
                  : null,
          expanded: expanded,
          onTap: () => setState(() {
            if (!_expandedSteps.remove(step.id)) _expandedSteps.add(step.id);
          }),
        ),
        if (expanded)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(33, 2, 12, 8),
            child: SelectableText(
              detail.isEmpty ? status : detail.join('\n'),
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: colors.onSurfaceVariant, height: 1.5),
            ),
          ),
      ],
    );
  }

  Widget _row(
    BuildContext context, {
    required IconData icon,
    required String label,
    String? trailing,
    Color? trailingColor,
    required bool expanded,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      expanded: expanded,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 34),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              child: Row(
                children: [
                  Icon(icon, size: 16, color: muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall),
                  ),
                  if (trailing != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(trailing,
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: trailingColor ?? muted)),
                    ),
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    size: 16,
                    color: muted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _fieldLabel(String key) => switch (key) {
        'toolName' => '工具',
        'toolCallId' => '调用 ID',
        'path' => '路径',
        'source' => '来源路径',
        'target' || 'destination' => '目标路径',
        'cwd' || 'workdir' || 'workingDirectory' => '工作目录',
        'program' => '程序',
        'durationMs' => '耗时',
        'exitCode' => '退出码',
        _ => key,
      };
}

class _ActivityStep {
  const _ActivityStep(
      this.id,
      this.kind,
      this.status,
      this.title,
      this.summary,
      this.source,
      this.round,
      this.startedAt,
      this.updatedAt,
      this.detail,
      this.fields);

  final String id, kind, status, title;
  final String? summary, source, detail;
  final int round;
  final DateTime startedAt, updatedAt;
  final Json fields;

  bool get running => status == 'RUNNING';

  IconData get icon => switch (kind) {
        'ANALYSIS' => Icons.psychology_outlined,
        'TEAM' => Icons.groups_outlined,
        'READ' => Icons.description_outlined,
        'SEARCH' => Icons.search_rounded,
        'EDIT' => Icons.edit_outlined,
        'COMMAND' => Icons.terminal_rounded,
        'MCP' => Icons.extension_outlined,
        _ => Icons.functions_rounded,
      };

  static _ActivityStep? decode(Json json) {
    final id = json['id'];
    final title = json['title'];
    final started = DateTime.tryParse('${json['startedAt']}');
    final updated = DateTime.tryParse('${json['updatedAt']}');
    if (id is! String ||
        title is! String ||
        started == null ||
        updated == null) {
      return null;
    }
    return _ActivityStep(
      id,
      '${json['kind']}',
      '${json['status']}',
      title,
      json['summary']?.toString(),
      json['source']?.toString(),
      (json['round'] as num?)?.toInt() ?? 0,
      started,
      updated,
      json['detail']?.toString(),
      object(json['fields']),
    );
  }
}
