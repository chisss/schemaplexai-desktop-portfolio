import 'dart:async';

import 'package:flutter/material.dart';

import 'employee_api.dart';
import 'employee_components.dart';
import 'employee_models.dart';
import 'employee_repository.dart';
import 'employee_widgets.dart';

String _approvalIdentity(Json? row) =>
    row == null ? '' : '${row['type']}:${row['id']}';

class EmployeeInboxPage extends StatefulWidget {
  const EmployeeInboxPage(
      {super.key, required this.api, required this.onActivity});
  final EmployeeApi api;
  final VoidCallback onActivity;

  @override
  State<EmployeeInboxPage> createState() => _EmployeeInboxPageState();
}

class _EmployeeInboxPageState extends State<EmployeeInboxPage> {
  late final _repo = EmployeeRepository(widget.api);
  Json? _notice;
  bool _sending = false;
  int _version = 0;
  String _status = '', _businessType = '';

  Future<void> _openNotice(String path) async {
    try {
      final record = object(await widget.api.get(path));
      if (!mounted) return;
      setState(() => _notice = {...record, 'path': path});
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  Future<void> _actNotice(String action) async {
    final row = _notice;
    if (_sending || row == null) return;
    final path = '${row['path']}';
    setState(() => _sending = true);
    try {
      await widget.api.post('$path/$action');
      if (mounted) {
        setState(() {
          _notice = null;
          _version++;
        });
        widget.onActivity();
      }
    } catch (error) {
      if (mounted) reportError(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _readAll(VoidCallback reload) async {
    try {
      await widget.api.post('/in-app-messages/read-all',
          {'readBefore': DateTime.now().toUtc().toIso8601String()});
      if (mounted) {
        reload();
        widget.onActivity();
      }
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  Widget _noticeDetails(Json row) {
    return EmployeePage(title: '${row['title'] ?? '通知详情'}', actions: [
      TextButton(
        onPressed: _sending ? null : () => setState(() => _notice = null),
        child: const Text('返回收件箱'),
      ),
      if (row['status'] == 'unread')
        FilledButton(
          onPressed: _sending ? null : () => _actNotice('read'),
          child: const Text('标为已读'),
        ),
      if (row['status'] != 'archived')
        OutlinedButton(
          onPressed: _sending ? null : () => _actNotice('archive'),
          child: const Text('归档'),
        ),
    ], children: [
      EmployeeStatusBadge(row['status']),
      const SizedBox(height: 12),
      SelectableText('${row['content'] ?? row['summary'] ?? ''}'),
      const SizedBox(height: 12),
      EmployeeDateTimeText(
        row['createdAt'],
        prefix: employeeResourceTypeLabel(row['businessType']),
      ),
      if (row['applicantName'] != null) Text('发起人 ${row['applicantName']}'),
      if (row['assigneeName'] != null) Text('处理人 ${row['assigneeName']}'),
      if (row['expiresAt'] != null)
        EmployeeDateTimeText(row['expiresAt'], prefix: '截止'),
      if (row['evidence'] != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: SelectableText('${row['evidence']}'),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (_notice case final row?) return _noticeDetails(row);
    return EmployeeTabs(
      title: '审批和通知',
      labels: const ['待我审批', '已处理', '通知'],
      builder: (index) {
        if (index < 2) {
          return _ApprovalInboxPane(
            key: ValueKey('approval:$index:$_version'),
            api: widget.api,
            pending: index == 0,
            onActivity: widget.onActivity,
          );
        }
        return EmployeeList(
          key: ValueKey('notice:$_version:$_status:$_businessType'),
          title: '通知',
          empty: '没有新的企业通知',
          emptyDescription: '审批、流程和系统提醒会进入这里。',
          refreshInterval: const Duration(seconds: 15),
          actions: (reload) => [
            DropdownButton<String>(
              value: _status,
              items: const [
                DropdownMenuItem(value: '', child: Text('全部状态')),
                DropdownMenuItem(value: 'unread', child: Text('未读')),
                DropdownMenuItem(value: 'read', child: Text('已读')),
                DropdownMenuItem(value: 'archived', child: Text('已归档')),
              ],
              onChanged: (value) => setState(() => _status = value ?? ''),
            ),
            OutlinedButton(
              onPressed: () async {
                final value = await textDialog(
                  context,
                  '筛选业务类型',
                  initial: _businessType,
                  label: '业务类型',
                  allowEmpty: true,
                );
                if (mounted && value != null) {
                  setState(() => _businessType = value);
                }
              },
              child: Text(_businessType.isEmpty ? '业务类型' : _businessType),
            ),
            TextButton(
              onPressed: () => _readAll(reload),
              child: const Text('全部已读'),
            ),
          ],
          load: (page, keyword) => _repo.notifications(
            page: page,
            keyword: keyword,
            status: _status,
            businessType: _businessType,
          ),
          tile: (_, row, __) => ListTile(
            title: Text('${row['title']}'),
            subtitle: Text(
              '${row['content'] ?? ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            leading: Icon(
              row['status'] == 'unread'
                  ? Icons.markunread_outlined
                  : Icons.drafts_outlined,
            ),
            trailing: EmployeeStatusBadge(row['status'], compact: true),
            onTap: () => _openNotice(
              '/in-app-messages/${Uri.encodeComponent('${row['recipientId']}')}',
            ),
          ),
        );
      },
    );
  }
}

class _ApprovalInboxPane extends StatefulWidget {
  const _ApprovalInboxPane({
    super.key,
    required this.api,
    required this.pending,
    required this.onActivity,
  });

  final EmployeeApi api;
  final bool pending;
  final VoidCallback onActivity;

  @override
  State<_ApprovalInboxPane> createState() => _ApprovalInboxPaneState();
}

class _ApprovalInboxPaneState extends State<_ApprovalInboxPane> {
  late final _repo = EmployeeRepository(widget.api);
  final _comment = TextEditingController();
  final _requests = <String, String>{};
  var _rows = <Json>[];
  var _page = 1;
  var _pages = 1;
  var _total = 0;
  var _loading = false;
  var _detailLoading = false;
  var _busy = false;
  Json? _selected;
  Json? _detail;
  Object? _error;
  bool _stale = false;
  int _detailGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load(reset: true));
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false, int? target}) async {
    if (_loading) return;
    final page = reset ? 1 : (target ?? _page);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final slice = await _repo.approvals(pending: widget.pending, page: page);
      if (!mounted) return;
      setState(() {
        _rows = slice.records;
        _page = slice.page;
        _pages = slice.pages;
        _total = slice.total;
      });
      final selected = _selected;
      if (selected != null) {
        final fresh = _rows
            .where((row) =>
                keyOf(row) == keyOf(selected) &&
                row['type'] == selected['type'])
            .firstOrNull;
        if (fresh == null) {
          setState(() {
            _selected = null;
            _detail = null;
          });
        } else {
          unawaited(_select(fresh));
        }
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _select(Json row) async {
    final generation = ++_detailGeneration;
    final identity = _approvalIdentity(row);
    setState(() {
      _selected = row;
      _detail = null;
      _detailLoading = true;
      _error = null;
      _stale = false;
      _comment.clear();
    });
    try {
      final detail = await _repo.approval('${row['type']}', '${row['id']}');
      if (!mounted ||
          generation != _detailGeneration ||
          _approvalIdentity(_selected) != identity) {
        return;
      }
      setState(() => _detail = {...row, ...detail});
    } catch (error) {
      if (mounted &&
          generation == _detailGeneration &&
          _approvalIdentity(_selected) == identity) {
        setState(() => _error = error);
      }
    } finally {
      if (mounted &&
          generation == _detailGeneration &&
          _approvalIdentity(_selected) == identity) {
        setState(() => _detailLoading = false);
      }
    }
  }

  Future<void> _decide(String action) async {
    final row = _detail;
    if (row == null ||
        _busy ||
        _stale ||
        _detailLoading ||
        _approvalIdentity(_selected) != _approvalIdentity(row)) {
      return;
    }
    final identity = _approvalIdentity(row);
    final path =
        '/desktop/approvals/${Uri.encodeComponent('${row['type']}')}/${keyOf(row)}';
    final key = '$path:$action:${row['revision']}:${_comment.text.trim()}';
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _repo.decideApproval(
        type: '${row['type']}',
        id: '${row['id']}',
        action: action,
        expectedRevision: row['revision'],
        clientRequestId: _requests.putIfAbsent(key, requestId),
        comment: _comment.text.trim(),
      );
      _requests.remove(key);
      final oldIndex = _rows.indexWhere((item) => keyOf(item) == keyOf(row));
      if (!mounted) return;
      setState(() {
        _rows.removeWhere((item) => keyOf(item) == keyOf(row));
        if (_approvalIdentity(_selected) == identity) {
          _selected = null;
          _detail = null;
          _comment.clear();
        }
      });
      widget.onActivity();
      if (_selected == null) {
        final next =
            _rows.isEmpty ? null : _rows[oldIndex.clamp(0, _rows.length - 1)];
        if (next != null) {
          await _select(next);
        } else if (_page < _pages) {
          await _load(target: _page + 1);
        }
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
      // 冲突后重新读取当前项，旧修订不再允许重复提交。
      await _select(row);
      if (mounted) setState(() => _stale = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final split = constraints.maxWidth >= 780;
          final list = _listPane(split: split);
          final detail = _detailPane(compact: !split);
          if (!split && _selected != null) return detail;
          return Row(children: [
            SizedBox(width: split ? 350 : constraints.maxWidth, child: list),
            if (split) ...[
              const VerticalDivider(width: 1),
              Expanded(child: detail),
            ],
          ]);
        },
      );

  Widget _listPane({required bool split}) => Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 10, 8),
              child: Row(children: [
                Expanded(
                  child: Text(
                    widget.pending ? '待我审批' : '已处理',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (_loading)
                  const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                IconButton(
                  onPressed: _load,
                  tooltip: '刷新',
                  icon: const Icon(Icons.refresh, size: 19),
                ),
              ]),
            ),
            if (_error case final error? when _selected == null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: EmployeeMessage('$error', retry: _load),
              ),
            Expanded(
              child: _rows.isEmpty && !_loading
                  ? EmployeeEmptyState(
                      title: widget.pending ? '没有待审批事项' : '还没有处理记录',
                      description: widget.pending
                          ? '新的企业审批到达后会出现在这里。本机工具确认仍保留在设备操作记录中。'
                          : '处理过的事项会保留在这里，便于追溯。',
                      kind: EmployeeEmptyKind.notCreated,
                    )
                  : ListView.separated(
                      itemCount: _rows.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final row = _rows[index];
                        final selected = _selected?['id'] == row['id'];
                        return ListTile(
                          selected: selected,
                          title: Text('${row['title']}'),
                          subtitle: Text(
                            '${employeeResourceTypeLabel(row['type'])} · '
                            '${employeeDateTimeText(context, row['createdAt'])}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          leading: const Icon(Icons.fact_check_outlined),
                          trailing: EmployeeStatusBadge(
                            row['state'],
                            compact: true,
                            context: EmployeeStatusContext.approval,
                          ),
                          onTap: _busy ? null : () => unawaited(_select(row)),
                        );
                      },
                    ),
            ),
            if (_total > _rows.length || _page > 1)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      onPressed: _loading || _page <= 1
                          ? null
                          : () => _load(target: _page - 1),
                      tooltip: '上一页',
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text('$_page / $_pages'),
                    IconButton(
                      onPressed: _loading || _page >= _pages
                          ? null
                          : () => _load(target: _page + 1),
                      tooltip: '下一页',
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );

  Widget _detailPane({required bool compact}) {
    final row = _detail;
    if (_selected == null) {
      return const EmployeeEmptyState(
        title: '选择一项审批',
        description: '在左侧连续选择事项，右侧固定展示风险、证据与决策区。',
      );
    }
    if (_detailLoading && row == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (row == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: EmployeeMessage(
            '${_error ?? '审批详情读取失败'}',
            retry: () => unawaited(_select(_selected!)),
          ),
        ),
      );
    }
    final target = object(row['target']);
    final source = object(row['source']);
    final allowed =
        (row['allowedActions'] as List?)?.whereType<String>().toList() ??
            const <String>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
          child: Row(children: [
            if (compact)
              IconButton(
                onPressed: () => setState(() {
                  _selected = null;
                  _detail = null;
                }),
                tooltip: '返回审批列表',
                icon: const Icon(Icons.arrow_back),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      '${row['title'] ?? '审批详情'}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Wrap(spacing: 8, runSpacing: 5, children: [
                    EmployeeStatusBadge(
                      row['state'],
                      context: EmployeeStatusContext.approval,
                    ),
                    Text(
                      employeeResourceTypeLabel(row['type']),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ]),
                ],
              ),
            ),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (_stale)
                const EmployeeMessage(
                  '审批修订已变化，已重新读取详情。请确认最新内容后再提交。',
                ),
              if (_error case final error?)
                EmployeeMessage('$error', retry: () => unawaited(_select(row))),
              SelectableText(
                '${row['content'] ?? row['summary'] ?? '此审批未提供说明。'}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              _metadata('发起人', '${row['applicantName'] ?? '未知用户'}'),
              _metadata('审批人', '${row['assigneeName'] ?? '未知用户'}'),
              _metadata(
                  '创建时间', employeeDateTimeText(context, row['createdAt'])),
              if (row['expiresAt'] != null)
                _metadata(
                    '截止时间', employeeDateTimeText(context, row['expiresAt'])),
              if (source['id'] != null)
                _metadata('来源',
                    '${employeeResourceTypeLabel(source['kind'])} ${source['id']}'),
              if (target['kind'] != null)
                _metadata(
                  '对象',
                  '${employeeResourceTypeLabel(target['kind'])} ${target['id'] ?? ''}',
                ),
              if (row['evidence'] != null) ...[
                const SizedBox(height: 18),
                Text('证据与说明', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText('${row['evidence']}'),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Text('处理说明', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              TextField(
                controller: _comment,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: '可选。说明批准依据、拒绝原因或后续要求。',
                ),
              ),
            ],
          ),
        ),
        if (allowed.isNotEmpty)
          SafeArea(
            top: false,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    for (final action in allowed)
                      if (action == 'approve' || action == 'acknowledge')
                        FilledButton(
                          onPressed: _busy || _stale || _detailLoading
                              ? null
                              : () => _decide(action),
                          child: Text(switch (action) {
                            'approve' => '批准',
                            'acknowledge' => '确认接手',
                            _ => action,
                          }),
                        )
                      else
                        OutlinedButton(
                          onPressed: _busy || _stale || _detailLoading
                              ? null
                              : () => _decide(action),
                          child: Text(switch (action) {
                            'reject' => '拒绝',
                            'resolve' => '标记已解决',
                            'ignore' => '忽略',
                            _ => action,
                          }),
                        ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _metadata(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 82,
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
            Expanded(child: SelectableText(value)),
          ],
        ),
      );
}
