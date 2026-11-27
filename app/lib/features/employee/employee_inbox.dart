import 'package:flutter/material.dart';

import 'employee_api.dart';
import 'employee_components.dart';

class EmployeeInboxPage extends StatefulWidget {
  const EmployeeInboxPage(
      {super.key, required this.api, required this.onActivity});
  final EmployeeApi api;
  final VoidCallback onActivity;

  @override
  State<EmployeeInboxPage> createState() => _EmployeeInboxPageState();
}

class _EmployeeInboxPageState extends State<EmployeeInboxPage> {
  final _requests = <String, String>{};
  Json? _detail;
  bool _sending = false;
  int _version = 0;
  String _status = '', _businessType = '';

  Future<void> _open(String path, {bool notice = false}) async {
    try {
      final record = object(await widget.api.get(path));
      if (!mounted) return;
      setState(() => _detail = {...record, 'path': path, 'notice': notice});
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  Future<void> _act(String action) async {
    if (_sending || _detail == null) return;
    final row = _detail!;
    final path = '${row['path']}';
    final notice = row['notice'] == true;
    String? comment;
    if (!notice) {
      final title = switch (action) {
        'approve' => '批准事项',
        'reject' => '拒绝事项',
        'acknowledge' => '确认接手事项',
        'resolve' => '标记事项已解决',
        'ignore' => '忽略事项',
        _ => '处理事项',
      };
      comment = await textDialog(context, title,
          label: '处理说明',
          allowEmpty: action == 'approve' || action == 'acknowledge');
      if (comment == null || !mounted) return;
    }
    setState(() => _sending = true);
    try {
      if (notice) {
        await widget.api.post('$path/$action');
      } else {
        final key = '$path:$action:${row['revision']}:$comment';
        await widget.api.post('$path/decisions', {
          'action': action,
          'comment': comment,
          'expectedRevision': row['revision'],
          'clientRequestId': _requests.putIfAbsent(key, requestId),
        });
        _requests.remove(key);
      }
      if (mounted) {
        setState(() {
          _detail = null;
          _version++;
        });
        widget.onActivity();
      }
    } catch (error) {
      if (mounted) {
        reportError(context, error);
        await _open(path, notice: notice);
      }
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

  Widget _details(Json row) {
    final notice = row['notice'] == true;
    final target = object(row['target']);
    final allowed = row['allowedActions'];
    final source = object(row['source']);
    return EmployeePage(title: '${row['title'] ?? '详情'}', actions: [
      TextButton(
          onPressed: _sending ? null : () => setState(() => _detail = null),
          child: const Text('返回列表')),
      if (notice && row['status'] == 'unread')
        FilledButton(
            onPressed: _sending ? null : () => _act('read'),
            child: const Text('标为已读')),
      if (notice && row['status'] != 'archived')
        OutlinedButton(
            onPressed: _sending ? null : () => _act('archive'),
            child: const Text('归档')),
      if (allowed is List)
        for (final action in allowed.cast<String>())
          if (action == 'approve')
            FilledButton(
                onPressed: _sending ? null : () => _act(action),
                child: const Text('批准'))
          else
            OutlinedButton(
                onPressed: _sending ? null : () => _act(action),
                child: Text(switch (action) {
                  'reject' => '拒绝',
                  'acknowledge' => '确认接手',
                  'resolve' => '标记解决',
                  'ignore' => '忽略',
                  _ => action,
                })),
    ], children: [
      SelectableText('${row['content'] ?? row['summary'] ?? ''}'),
      const SizedBox(height: 12),
      Text('${row['state'] ?? row['status']} · ${row['createdAt'] ?? ''}'),
      if (row['applicant'] != null) Text('发起人 ${row['applicantName'] ?? '未知用户'}'),
      if (row['assignee'] != null) Text('审批人 ${row['assigneeName'] ?? '未知用户'}'),
      if (row['expiresAt'] != null) Text('截止 ${row['expiresAt']}'),
      if (source['id'] != null) SelectableText('来源 ${source['id']}'),
      if (row['evidence'] != null) SelectableText('${row['evidence']}'),
      if (target['kind'] == 'review_session' ||
          target['kind'] == 'workflow_review')
        TextButton(
            onPressed: () => _open(
                '/desktop/approvals/workflow_review/${Uri.encodeComponent('${target['id']}')}'),
            child: const Text('打开评审')),
      if (target['kind'] == 'workflow_instance')
        TextButton(
            onPressed: () => _open(
                '/desktop/workflows/runs/${Uri.encodeComponent('${target['id']}')}'),
            child: const Text('查看工作流运行')),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (_detail case final detail?) return _details(detail);
    return EmployeeTabs(
        title: '审批和通知',
        labels: const ['待我审批', '已处理', '通知'],
        builder: (index) {
          if (index == 2) {
            return EmployeeList(
              key: ValueKey('notice:$_version:$_status:$_businessType'),
              title: '通知',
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
                    onChanged: (value) =>
                        setState(() => _status = value ?? '')),
                OutlinedButton(
                    onPressed: () async {
                      final value = await textDialog(context, '筛选业务类型',
                          initial: _businessType,
                          label: '业务类型',
                          allowEmpty: true);
                      if (mounted && value != null) {
                        setState(() => _businessType = value);
                      }
                    },
                    child:
                        Text(_businessType.isEmpty ? '业务类型' : _businessType)),
                TextButton(
                    onPressed: () => _readAll(reload),
                    child: const Text('全部已读')),
              ],
              load: (page, keyword) async =>
                  items(await widget.api.get('/in-app-messages/inbox', {
                'page': '$page',
                'keyword': keyword,
                if (_status.isNotEmpty) 'status': _status,
                if (_businessType.isNotEmpty) 'businessType': _businessType,
              })),
              tile: (_, row, __) => ListTile(
                title: Text('${row['title']}'),
                subtitle: Text('${row['content'] ?? ''}',
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                leading: Icon(row['status'] == 'unread'
                    ? Icons.markunread_outlined
                    : Icons.drafts_outlined),
                onTap: () => _open(
                    '/in-app-messages/${Uri.encodeComponent('${row['recipientId']}')}',
                    notice: true),
              ),
            );
          }
          return EmployeeList(
            key: ValueKey('$index:$_version'),
            title: index == 0 ? '待我审批' : '已处理',
            search: false,
            refreshInterval: const Duration(seconds: 15),
            load: (page, _) async => items(await widget.api.get(
                '/desktop/approvals',
                {'page': '$page', 'pending': '${index == 0}'})),
            tile: (_, row, __) => ListTile(
              leading: const Icon(Icons.fact_check_outlined),
              title: Text('${row['title']}'),
              subtitle: Text(
                  '${row['type']} · ${row['state']} · ${row['createdAt']}'),
              onTap: () => _open(
                  '/desktop/approvals/${Uri.encodeComponent('${row['type']}')}/${keyOf(row)}'),
            ),
          );
        });
  }
}
