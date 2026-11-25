import 'dart:convert';

import 'package:flutter/material.dart';

import 'employee_api.dart';
import 'employee_components.dart';

class EmployeeWorkflowPage extends StatefulWidget {
  const EmployeeWorkflowPage(
      {super.key, required this.api, required this.bootstrap});
  final EmployeeApi api;
  final Json bootstrap;
  @override
  State<EmployeeWorkflowPage> createState() => _EmployeeWorkflowPageState();
}

class _EmployeeWorkflowPageState extends State<EmployeeWorkflowPage> {
  String _status = '';
  Json? _selected, _run;
  bool _history = false;
  int _version = 0;
  String? _runRequest;
  bool _running = false;

  String get _path => '/desktop/workflows/${keyOf(_selected!)}';

  Future<void> _open(Json row) async {
    try {
      final data =
          object(await widget.api.get('/desktop/workflows/${keyOf(row)}'));
      if (mounted) {
        setState(() {
          _selected = {...row, ...data};
          _runRequest = null;
        });
      }
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  Future<void> _edit([Json? source]) async {
    final edited = await showDialog<Json>(
        context: context, builder: (_) => _WorkflowEditor(source: source));
    if (edited == null || !mounted) return;
    try {
      if (source == null) {
        final created = await widget.api.post('/workflows/templates', edited);
        await _open({...created, 'canManage': true});
      } else {
        await widget.api.put('/workflows/templates/${keyOf(source)}', edited);
        await _open(source);
      }
      if (mounted) setState(() => _version++);
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  Future<void> _start() async {
    if (_running) return;
    final current = _selected!;
    final body = await showDialog<Json>(
        context: context, builder: (_) => _RunInputs(workflow: current));
    if (body == null || !mounted) return;
    setState(() => _running = true);
    try {
      _runRequest ??= requestId();
      final receipt = await widget.api
          .post('$_path/runs', {...body, 'clientRequestId': _runRequest});
      _runRequest = null;
      if (mounted) setState(() => _run = receipt);
    } catch (error) {
      if (mounted) reportError(context, error);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _toggle() async {
    final enabled = _selected?['status'] == 'published';
    if (!await confirmAction(context, enabled ? '停用工作流' : '启用工作流',
        enabled ? '停用后不可发起新的运行。' : '启用后，已获授权的员工可以运行当前定义。')) {
      return;
    }
    if (!mounted) return;
    try {
      await widget.api
          .put('/workflows/templates/${keyOf(_selected!)}/toggle-status');
      await _open({
        ..._selected!,
        'canRun': !enabled && widget.bootstrap['canRunWorkflow'] == true
      });
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  Widget _runPage(Json run) => EmployeeList(
        title: '${run['name'] ?? '运行详情'}',
        search: false,
        refreshInterval: const Duration(seconds: 3),
        actions: (_) => [
          TextButton(
              onPressed: () => setState(() => _run = null),
              child: const Text('返回详情'))
        ],
        load: (_, __) async {
          final responses = await Future.wait([
            widget.api.get('/desktop/workflows/runs/${keyOf(run)}'),
            widget.api.get('/desktop/workflows/runs/${keyOf(run)}/nodes'),
          ]);
          return [
            {'overall': true, ...object(responses.first)},
            ...items(responses[1])
          ];
        },
        tile: (_, node, __) => node['overall'] == true
            ? ListTile(
                title: Text('运行状态 · ${node['status']}'),
                subtitle: SelectableText('${node['id']}'),
              )
            : ExpansionTile(
                title: Text('${node['nodeLabel'] ?? node['nodeId']}'),
                subtitle: Text('${node['status'] ?? ''}'),
                children: [
                  for (final field in [
                    'inputData',
                    'outputData',
                    'errorMessage'
                  ])
                    if (node[field] != null)
                      Padding(
                          padding: const EdgeInsets.all(12),
                          child: SelectableText('${node[field]}')),
                ],
              ),
      );

  @override
  Widget build(BuildContext context) {
    if (_run case final run?) return _runPage(run);
    if (_selected case final row?) {
      if (_history) {
        return EmployeeList(
          title: '运行记录 · ${row['name']}',
          search: false,
          refreshInterval: const Duration(seconds: 5),
          actions: (_) => [
            TextButton(
                onPressed: () => setState(() => _history = false),
                child: const Text('返回工作流'))
          ],
          load: (page, _) async =>
              items(await widget.api.get('$_path/runs', {'page': '$page'})),
          tile: (_, run, __) => ListTile(
            title: Text('${run['name']}'),
            subtitle: Text('${run['status']} · ${run['createdAt']}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => setState(() => _run = run),
          ),
        );
      }
      final definition = object(row['definition']);
      return EmployeePage(title: '${row['name']}', actions: [
        TextButton(
            onPressed: () => setState(() => _selected = null),
            child: const Text('返回工作流')),
        TextButton(
            onPressed: () => setState(() => _history = true),
            child: const Text('运行记录')),
        if (row['canManage'] == true) ...[
          TextButton(onPressed: () => _edit(row), child: const Text('编辑')),
          OutlinedButton(
              onPressed: _toggle,
              child: Text(row['status'] == 'published' ? '停用' : '启用')),
        ],
        FilledButton(
            onPressed: row['canRun'] == true && !_running ? _start : null,
            child: const Text('运行')),
      ], children: [
        if (row['description'] != null) Text('${row['description']}'),
        const SizedBox(height: 8),
        Text('${row['status']} · 更新于 ${row['updatedAt'] ?? '—'}'),
        if (row['triggerType'] != null) Text('触发方式 ${row['triggerType']}'),
        const SizedBox(height: 12),
        _WorkflowGraph(
            nodes: items(definition['nodes']),
            edges: items(definition['edges'])),
      ]);
    }
    final canManage = widget.bootstrap['canManageWorkflow'] == true;
    return EmployeeList(
      key: ValueKey('$_status:$_version'),
      title: '企业工作流',
      actions: (_) => [
        DropdownButton<String>(
          value: _status,
          items: const [
            DropdownMenuItem(value: '', child: Text('全部状态')),
            DropdownMenuItem(value: 'draft', child: Text('草稿')),
            DropdownMenuItem(value: 'published', child: Text('已发布')),
            DropdownMenuItem(value: 'archived', child: Text('已归档')),
          ],
          onChanged: (value) => setState(() => _status = value ?? ''),
        ),
        FilledButton.icon(
            onPressed: canManage ? () => _edit() : null,
            icon: Icon(canManage ? Icons.add : Icons.lock_outline),
            label: const Text('新建工作流')),
      ],
      load: (page, query) async => items(await widget.api.get(
          '/desktop/workflows', {
        'page': '$page',
        'keyword': query,
        if (_status.isNotEmpty) 'status': _status
      })),
      tile: (_, row, __) => Card(
          child: ListTile(
        leading: const Icon(Icons.account_tree_outlined),
        title: Text('${row['name']}'),
        subtitle: Text(
            '${row['description'] ?? ''}\n${row['status']} · ${row['updatedAt'] ?? ''}'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _open(row),
      )),
    );
  }
}

class _RunInputs extends StatefulWidget {
  const _RunInputs({required this.workflow});
  final Json workflow;
  @override
  State<_RunInputs> createState() => _RunInputsState();
}

class _RunInputsState extends State<_RunInputs> {
  late String _name = '${widget.workflow['name']}';
  String _variables = '{}';
  String? _error;
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('运行工作流'),
        content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
                child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                    initialValue: _name,
                    maxLength: 160,
                    onChanged: (value) => _name = value,
                    decoration: const InputDecoration(labelText: '运行名称')),
                const SizedBox(height: 10),
                TextFormField(
                    initialValue: _variables,
                    maxLines: 6,
                    onChanged: (value) => _variables = value,
                    decoration: InputDecoration(
                        labelText: '工作流输入（JSON 对象）', errorText: _error)),
              ],
            ))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
              onPressed: () {
                try {
                  final values = jsonDecode(_variables);
                  if (values is! Map || _name.trim().isEmpty) {
                    throw const FormatException();
                  }
                  Navigator.pop(
                      context, {'name': _name.trim(), 'variables': values});
                } on FormatException {
                  setState(() => _error = '请输入名称及有效的 JSON 对象');
                }
              },
              child: const Text('确认运行')),
        ],
      );
}

const _nodeTypes = {
  'start': '开始',
  'trigger_manual': '手动触发',
  'trigger_cron': '定时触发',
  'trigger_event': '事件触发',
  'agent': '专家',
  'notification': '通知',
  'database': '数据库',
  'script': '脚本',
  'deviation_analysis': '偏差分析',
  'quality_report': '质量报告',
  'human_review': '人工评审',
  'condition': '条件',
  'loop': '循环',
  'parallel': '并行',
  'end': '结束',
};

class _WorkflowEditor extends StatefulWidget {
  const _WorkflowEditor({this.source});
  final Json? source;
  @override
  State<_WorkflowEditor> createState() => _WorkflowEditorState();
}

class _WorkflowEditorState extends State<_WorkflowEditor> {
  late final Json _definition = object(widget.source?['definition']);
  late final List<Json> _nodes = items(_definition['nodes']);
  late final List<Json> _edges = items(_definition['edges']);
  late String _name = '${widget.source?['name'] ?? ''}';
  late String _description = '${widget.source?['description'] ?? ''}';
  late String _category = '${widget.source?['category'] ?? 'custom'}';
  Json? _selected;
  String? _error;

  void _add(String type) {
    final id = 'node-${requestId().substring(0, 10)}';
    final node = <String, dynamic>{
      'id': id,
      'type': type,
      'position': {
        'x': 24 + (_nodes.length % 3) * 185,
        'y': 30 + (_nodes.length ~/ 3) * 95
      },
      'data': {'label': _nodeTypes[type], 'config': <String, dynamic>{}},
    };
    setState(() {
      _nodes.add(node);
      _selected = node;
    });
  }

  Future<void> _properties(Json node) async {
    final data = object(node['data']);
    final value = await textDialog(context, '节点属性',
        label: '节点数据（JSON）',
        initial: const JsonEncoder.withIndent('  ').convert(data),
        lines: 10);
    if (value == null || !mounted) return;
    try {
      final parsed = jsonDecode(value);
      if (parsed is! Map) throw const FormatException();
      setState(() => node['data'] = parsed);
    } on FormatException {
      reportError(context, '节点数据必须是有效的 JSON 对象');
    }
  }

  Future<void> _link(Json node) async {
    final target = await showDialog<Json>(
        context: context,
        builder: (context) => SimpleDialog(
              title: const Text('连接到节点'),
              children: [
                for (final target in _nodes.where((item) => item != node))
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, target),
                      child: Text(
                          '${object(target['data'])['label'] ?? target['id']}'))
              ],
            ));
    if (target == null || !mounted) return;
    final sourceId = node['id'];
    final targetId = target['id'];
    if (_edges.any(
        (edge) => edge['source'] == sourceId && edge['target'] == targetId)) {
      return;
    }
    setState(() => _edges.add({
          'id': 'edge-$sourceId-$targetId',
          'source': sourceId,
          'target': targetId
        }));
  }

  void _save() {
    if (_name.trim().isEmpty || _category.trim().isEmpty || _nodes.isEmpty) {
      setState(() => _error = '请输入名称、分类，并添加节点。');
      return;
    }
    Navigator.pop(context, {
      'name': _name.trim(),
      'description': _description,
      'category': _category.trim(),
      'definition': {..._definition, 'nodes': _nodes, 'edges': _edges}
    });
  }

  @override
  Widget build(BuildContext context) {
    final node = _selected;
    return Dialog(
        child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1050, maxHeight: 740),
      child: EmployeePage(
          title: widget.source == null ? '新建工作流' : '编辑工作流',
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('取消')),
            FilledButton(onPressed: _save, child: const Text('保存定义')),
          ],
          children: [
            TextFormField(
                initialValue: _name,
                onChanged: (value) => _name = value,
                decoration: const InputDecoration(labelText: '名称')),
            const SizedBox(height: 8),
            TextFormField(
                initialValue: _description,
                onChanged: (value) => _description = value,
                decoration: const InputDecoration(labelText: '说明')),
            const SizedBox(height: 8),
            TextFormField(
                initialValue: _category,
                onChanged: (value) => _category = value,
                decoration: const InputDecoration(labelText: '分类')),
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final entry in _nodeTypes.entries)
                ActionChip(
                    label: Text(entry.value), onPressed: () => _add(entry.key)),
            ]),
            const SizedBox(height: 12),
            _WorkflowGraph(
                nodes: _nodes,
                edges: _edges,
                selected: node,
                onSelect: (value) => setState(() => _selected = value),
                onMove: (row, delta) {
                  final old = _position(row);
                  setState(() => row['position'] = {
                        'x': (old.dx + delta.dx).clamp(0, 6000),
                        'y': (old.dy + delta.dy).clamp(0, 6000),
                      });
                }),
            if (node != null) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                TextButton(
                    onPressed: () => _properties(node),
                    child: const Text('节点属性')),
                TextButton(
                    onPressed: () => _link(node), child: const Text('添加连线')),
                TextButton(
                    onPressed: () => setState(() {
                          _nodes.remove(node);
                          _edges.removeWhere((edge) =>
                              edge['source'] == node['id'] ||
                              edge['target'] == node['id']);
                          _selected = null;
                        }),
                    child: const Text('移除节点')),
              ]),
              for (final edge
                  in _edges.where((edge) => edge['source'] == node['id']))
                ListTile(
                    dense: true,
                    title: Text('连线至 ${_targetName(edge)}'),
                    trailing: IconButton(
                        tooltip: '移除连线',
                        icon: const Icon(Icons.link_off),
                        onPressed: () => setState(() => _edges.remove(edge)))),
            ],
            if (_error case final error?) EmployeeMessage(error),
          ]),
    ));
  }

  String _targetName(Json edge) {
    for (final node in _nodes) {
      if (node['id'] == edge['target']) {
        return '${object(node['data'])['label'] ?? node['id']}';
      }
    }
    return '${edge['target']}';
  }
}

Offset _position(Json row) {
  final pos = object(row['position']);
  return Offset(
      (pos['x'] as num? ?? 0).toDouble(), (pos['y'] as num? ?? 0).toDouble());
}

class _WorkflowGraph extends StatelessWidget {
  const _WorkflowGraph(
      {required this.nodes,
      required this.edges,
      this.selected,
      this.onSelect,
      this.onMove});
  final List<Json> nodes, edges;
  final Json? selected;
  final ValueChanged<Json>? onSelect;
  final void Function(Json, Offset)? onMove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final positions = {for (final row in nodes) '${row['id']}': _position(row)};
    final bounds = positions.values.fold(
        const Offset(460, 290),
        (size, position) => Offset(
            position.dx + 180 > size.dx ? position.dx + 180 : size.dx,
            position.dy + 70 > size.dy ? position.dy + 70 : size.dy));
    return SizedBox(
        height: 300,
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InteractiveViewer(
            constrained: false,
            minScale: 0.35,
            maxScale: 2.0,
            child: SizedBox(
                width: bounds.dx,
                height: bounds.dy,
                child: Stack(children: [
                  Positioned.fill(
                      child: CustomPaint(
                          painter: _Edges(positions, edges, colors.primary))),
                  for (final node in nodes)
                    Positioned(
                      left: _position(node).dx,
                      top: _position(node).dy,
                      child: GestureDetector(
                        onPanUpdate: onMove == null
                            ? null
                            : (event) => onMove!(node, event.delta),
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                              backgroundColor: identical(node, selected)
                                  ? colors.primaryContainer
                                  : colors.surface),
                          onPressed:
                              onSelect == null ? null : () => onSelect!(node),
                          child: SizedBox(
                              width: 110,
                              child: Text(
                                  '${object(node['data'])['label'] ?? _nodeTypes[node['type']] ?? node['type']}',
                                  overflow: TextOverflow.ellipsis)),
                        ),
                      ),
                    ),
                ])),
          ),
        ));
  }
}

class _Edges extends CustomPainter {
  _Edges(this.positions, this.edges, this.color);
  final Map<String, Offset> positions;
  final List<Json> edges;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.7;
    for (final edge in edges) {
      final start = positions[edge['source']];
      final end = positions[edge['target']];
      if (start != null && end != null) {
        canvas.drawLine(
            start + const Offset(150, 22), end + const Offset(0, 22), paint);
        canvas.drawCircle(end + const Offset(0, 22), 4, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Edges oldDelegate) => true;
}
