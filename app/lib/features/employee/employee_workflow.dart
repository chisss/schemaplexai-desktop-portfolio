import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'employee_api.dart';
import 'employee_components.dart';
import 'employee_models.dart';
import 'employee_repository.dart';
import 'employee_widgets.dart';

class EmployeeWorkflowPage extends StatefulWidget {
  const EmployeeWorkflowPage(
      {super.key, required this.api, required this.bootstrap});
  final EmployeeApi api;
  final Json bootstrap;
  @override
  State<EmployeeWorkflowPage> createState() => _EmployeeWorkflowPageState();
}

class _EmployeeWorkflowPageState extends State<EmployeeWorkflowPage> {
  late final _repo = EmployeeRepository(widget.api);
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
                title: Row(children: [
                  EmployeeStatusBadge(
                    node['status'],
                    compact: true,
                    context: EmployeeStatusContext.workflowInstance,
                  ),
                  const SizedBox(width: 8),
                  const Text('运行状态'),
                ]),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    EmployeeDateTimeText(node['createdAt'], prefix: '创建'),
                    if (node['startedAt'] != null)
                      EmployeeDateTimeText(node['startedAt'], prefix: '开始'),
                    if (node['completedAt'] != null)
                      EmployeeDateTimeText(node['completedAt'], prefix: '完成'),
                  ],
                ),
              )
            : ExpansionTile(
                title: Text('${node['nodeLabel'] ?? node['nodeId']}'),
                subtitle: EmployeeStatusBadge(
                  node['status'],
                  compact: true,
                  context: EmployeeStatusContext.workflowNode,
                ),
                children: [
                  for (final field in [
                    'inputData',
                    'outputData',
                    'errorMessage'
                  ])
                    if (node[field] != null)
                      Padding(
                          padding: const EdgeInsets.all(12),
                          child: _JsonEvidence(
                            title: switch (field) {
                              'inputData' => '节点输入',
                              'outputData' => '节点输出',
                              _ => '错误',
                            },
                            value: node[field],
                          )),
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
          load: (page, _) => widget.api.get('$_path/runs', {'page': '$page'}),
          tile: (_, run, __) => ListTile(
            title: Text('${run['name']}'),
            subtitle: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                EmployeeStatusBadge(
                  run['status'],
                  compact: true,
                  context: EmployeeStatusContext.workflowInstance,
                ),
                EmployeeDateTimeText(run['createdAt']),
              ],
            ),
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
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            EmployeeStatusBadge(row['status']),
            EmployeeDateTimeText(row['updatedAt'], prefix: '更新于'),
            if (row['triggerType'] != null)
              Text('触发方式 ${_triggerLabel(row['triggerType'])}'),
          ],
        ),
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
      load: (page, query) => _repo.workflows(
        page: page,
        query: query,
        status: _status,
      ),
      tile: (_, row, __) => Card(
          child: ListTile(
        leading: const Icon(Icons.account_tree_outlined),
        title: Text('${row['name']}'),
        subtitle: Text('${row['description'] ?? ''}'),
        isThreeLine: row['description']?.toString().isNotEmpty == true,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          EmployeeStatusBadge(row['status'], compact: true),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right),
        ]),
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
  final _form = GlobalKey<FormState>();
  late final List<WorkflowRunInput> _inputs =
      workflowRunInputDefinitions(widget.workflow);
  late final Map<String, TextEditingController> _controllers = {
    for (final input in _inputs)
      input.key: TextEditingController(text: input.initialValue),
  };
  late final Map<String, bool?> _booleanValues = {
    for (final input in _inputs)
      if (_isBooleanType(input.type))
        input.key: switch (input.initialValue.trim().toLowerCase()) {
          'true' => true,
          'false' => false,
          _ => null,
        },
  };
  final _advanced = TextEditingController(text: '{}');
  String? _advancedError;
  String? _inputTypeError;

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _advanced.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() {
      _advancedError = null;
      _inputTypeError = null;
    });
    if (!(_form.currentState?.validate() ?? false) || _name.trim().isEmpty) {
      return;
    }
    Map<String, dynamic> variables;
    try {
      final decoded = jsonDecode(
          _advanced.text.trim().isEmpty ? '{}' : _advanced.text.trim());
      if (decoded is! Map) throw const FormatException();
      variables = Map<String, dynamic>.from(decoded);
    } on FormatException {
      setState(() => _advancedError = '高级输入必须是有效的 JSON 对象。');
      return;
    }
    try {
      for (final input in _inputs) {
        if (_isBooleanType(input.type)) {
          final value = _booleanValues[input.key];
          if (value != null) variables[input.key] = value;
          continue;
        }
        final raw = _controllers[input.key]!.text.trim();
        if (raw.isEmpty) continue;
        variables[input.key] = parseWorkflowInputValue(input.type, raw);
      }
    } on FormatException catch (error) {
      setState(() => _inputTypeError = error.message.toString());
      return;
    }
    Navigator.pop(
      context,
      {'name': _name.trim(), 'variables': variables},
    );
  }

  @override
  Widget build(BuildContext context) {
    final required =
        _inputs.where((input) => input.required).toList(growable: false);
    final optional =
        _inputs.where((input) => !input.required).toList(growable: false);
    return AlertDialog(
      title: const Text('运行工作流'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  initialValue: _name,
                  maxLength: 160,
                  onChanged: (value) => _name = value,
                  validator: (value) =>
                      value == null || value.trim().isEmpty ? '请输入运行名称' : null,
                  decoration: const InputDecoration(labelText: '运行名称'),
                ),
                const SizedBox(height: 6),
                if (_inputs.isEmpty)
                  const EmployeeMessage(
                    '此工作流未声明输入契约。可直接运行，或展开高级输入补充变量。',
                  )
                else ...[
                  Text(
                    '任务输入',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  for (final input in [...required, ...optional])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _isBooleanType(input.type)
                          ? DropdownButtonFormField<bool>(
                              initialValue: _booleanValues[input.key],
                              decoration: InputDecoration(
                                labelText:
                                    '${input.label}${input.required ? ' *' : '（可选）'}',
                                helperText: input.description,
                              ),
                              items: const [
                                DropdownMenuItem(value: true, child: Text('是')),
                                DropdownMenuItem(
                                    value: false, child: Text('否')),
                              ],
                              onChanged: (value) => setState(
                                  () => _booleanValues[input.key] = value),
                              validator: (value) =>
                                  input.required && value == null
                                      ? '请选择${input.label}'
                                      : null,
                            )
                          : TextFormField(
                              controller: _controllers[input.key],
                              minLines:
                                  input.multiline || _isJsonType(input.type)
                                      ? 3
                                      : 1,
                              maxLines:
                                  input.multiline || _isJsonType(input.type)
                                      ? 6
                                      : 1,
                              style: _isJsonType(input.type)
                                  ? const TextStyle(fontFamily: 'monospace')
                                  : null,
                              validator: (value) {
                                final text = value?.trim() ?? '';
                                if (input.required && text.isEmpty) {
                                  return '请填写${input.label}';
                                }
                                if (text.isEmpty) return null;
                                try {
                                  parseWorkflowInputValue(input.type, text);
                                  return null;
                                } on FormatException catch (error) {
                                  return error.message.toString();
                                }
                              },
                              decoration: InputDecoration(
                                labelText:
                                    '${input.label}${input.required ? ' *' : '（可选）'}',
                                helperText: input.description,
                              ),
                            ),
                    ),
                ],
                if (_inputTypeError case final error?) EmployeeMessage(error),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('高级输入'),
                  subtitle: const Text('技术模式 · JSON 对象'),
                  children: [
                    TextField(
                      controller: _advanced,
                      minLines: 4,
                      maxLines: 8,
                      style: const TextStyle(fontFamily: 'monospace'),
                      decoration: InputDecoration(
                        labelText: '附加变量（JSON）',
                        errorText: _advancedError,
                      ),
                      onChanged: (_) {
                        if (_advancedError != null) {
                          setState(() => _advancedError = null);
                        }
                      },
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    '确认后将立即创建一个真实运行；关闭弹窗不会创建执行。',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('开始运行'),
        ),
      ],
    );
  }
}

class WorkflowRunInput {
  const WorkflowRunInput({
    required this.key,
    required this.label,
    required this.type,
    required this.required,
    this.description,
    this.initialValue = '',
    this.multiline = false,
  });

  final String key;
  final String label;
  final String type;
  final bool required;
  final String? description;
  final String initialValue;
  final bool multiline;
}

bool _isBooleanType(String type) =>
    const {'boolean', 'bool'}.contains(type.toLowerCase());

bool _isJsonType(String type) =>
    const {'object', 'array'}.contains(type.toLowerCase());

Object parseWorkflowInputValue(String type, String raw) {
  final normalized = type.toLowerCase();
  if (normalized == 'boolean' || normalized == 'bool') {
    return switch (raw.trim().toLowerCase()) {
      'true' => true,
      'false' => false,
      _ => throw const FormatException('布尔值只能选择“是”或“否”。'),
    };
  }
  if (normalized == 'integer') {
    return int.tryParse(raw.trim()) ??
        (throw const FormatException('请输入严格整数。'));
  }
  if (normalized == 'number') {
    return num.tryParse(raw.trim()) ??
        (throw const FormatException('请输入有效数字。'));
  }
  if (normalized == 'object' || normalized == 'array') {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw FormatException(
        normalized == 'object' ? '请输入有效 JSON 对象。' : '请输入有效 JSON 数组。',
      );
    }
    if (normalized == 'object' && decoded is! Map) {
      throw const FormatException('请输入 JSON 对象。');
    }
    if (normalized == 'array' && decoded is! List) {
      throw const FormatException('请输入 JSON 数组。');
    }
    return decoded!;
  }
  return raw;
}

String _workflowInitialText(Object? value) =>
    value is Map || value is List ? jsonEncode(value) : '${value ?? ''}';

List<WorkflowRunInput> workflowRunInputDefinitions(Json workflow) {
  final definition = object(workflow['definition']);
  final raw = definition['inputs'] ??
      definition['variables'] ??
      workflow['inputs'] ??
      workflow['variables'];
  final inputs = <WorkflowRunInput>[];
  final required = <String>{};
  Map? properties;
  if (raw is Map) {
    final map = object(raw);
    if (map['properties'] is Map) {
      properties = map['properties'] as Map;
      if (map['required'] is List) {
        required.addAll((map['required'] as List).map((value) => '$value'));
      }
    } else {
      properties = raw;
    }
  } else if (raw is List) {
    for (final value in raw) {
      if (value is String) {
        inputs.add(WorkflowRunInput(
          key: value,
          label: value,
          type: 'string',
          required: false,
        ));
      } else if (value is Map) {
        final item = object(value);
        final key = '${item['key'] ?? item['name'] ?? ''}';
        if (key.isEmpty) continue;
        inputs.add(WorkflowRunInput(
          key: key,
          label: '${item['label'] ?? item['title'] ?? key}',
          type: '${item['type'] ?? 'string'}',
          required: item['required'] == true,
          description: item['description']?.toString(),
          initialValue:
              _workflowInitialText(item['default'] ?? item['initialValue']),
          multiline: item['multiline'] == true ||
              item['type'] == 'text' ||
              item['type'] == 'string' && item['format'] == 'textarea',
        ));
      }
    }
  }
  if (properties != null) {
    for (final entry in properties.entries) {
      final spec =
          entry.value is Map ? object(entry.value) : <String, dynamic>{};
      final type = '${spec['type'] ?? 'string'}';
      inputs.add(WorkflowRunInput(
        key: '${entry.key}',
        label: '${spec['title'] ?? spec['label'] ?? entry.key}',
        type: type,
        required: required.contains('${entry.key}'),
        description: spec['description']?.toString(),
        initialValue: _workflowInitialText(spec['default']),
        multiline:
            spec['format'] == 'textarea' || type == 'object' || type == 'array',
      ));
    }
  }
  final seen = <String>{};
  return inputs.where((input) => seen.add(input.key)).toList(growable: false);
}

String _triggerLabel(Object? value) => switch ('$value') {
      'trigger_manual' || 'manual' => '手动',
      'trigger_cron' || 'cron' => '定时',
      'trigger_event' || 'event' => '事件',
      _ => '$value'.replaceAll('_', ' '),
    };

class _JsonEvidence extends StatelessWidget {
  const _JsonEvidence({required this.title, required this.value});

  final String title;
  final Object? value;

  @override
  Widget build(BuildContext context) {
    Object? decoded = value;
    final raw = value;
    if (raw is String) {
      try {
        decoded = jsonDecode(raw);
      } on FormatException {
        decoded = raw;
      }
    }
    final map = decoded is Map ? object(decoded) : null;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        title: Text(title),
        subtitle: Text(
          map == null
              ? '${decoded ?? '—'}'.replaceAll('\n', ' ').trim()
              : '${map.length} 个字段',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        children: [
          if (map != null)
            for (final entry in map.entries)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 118,
                      child: Text(
                        entry.key.toString(),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ),
                    Expanded(child: SelectableText('${entry.value ?? '—'}')),
                  ],
                ),
              ),
          ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 14),
            title: const Text('技术详情'),
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableText(
                  const JsonEncoder.withIndent('  ').convert(decoded),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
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
  bool _dirty = false;
  final _undoStack = <Json>[];

  Json _snapshot() => {
        'name': _name,
        'description': _description,
        'category': _category,
        'definition': object(jsonDecode(jsonEncode({
          ..._definition,
          'nodes': _nodes,
          'edges': _edges,
        }))),
      };

  void _mutate(VoidCallback change) {
    _undoStack.add(_snapshot());
    if (_undoStack.length > 30) _undoStack.removeAt(0);
    setState(() {
      change();
      _dirty = true;
      _error = null;
      _validateEditor();
    });
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    final previous = _undoStack.removeLast();
    final definition = object(previous['definition']);
    setState(() {
      _name = '${previous['name'] ?? ''}';
      _description = '${previous['description'] ?? ''}';
      _category = '${previous['category'] ?? 'custom'}';
      _nodes
        ..clear()
        ..addAll(items(definition['nodes']));
      _edges
        ..clear()
        ..addAll(items(definition['edges']));
      _selected = null;
      _dirty = true;
      _validateEditor();
    });
  }

  List<String> _editorIssues() {
    final issues = <String>[];
    if (_name.trim().isEmpty) issues.add('请输入工作流名称。');
    if (_category.trim().isEmpty) issues.add('请输入分类。');
    if (_nodes.isEmpty) issues.add('至少添加一个节点。');
    final starts = _nodes
        .where((node) =>
            node['type'] == 'start' || '${node['type']}'.startsWith('trigger_'))
        .length;
    final ends = _nodes.where((node) => node['type'] == 'end').length;
    if (starts == 0) issues.add('工作流缺少开始或触发节点。');
    if (starts > 1) issues.add('工作流只能有一个开始或触发节点。');
    if (ends == 0) issues.add('工作流缺少结束节点。');
    if (ends > 1) issues.add('工作流只能有一个结束节点。');
    for (final node in _nodes) {
      if (node['type'] == 'agent' &&
          !(object(node['data'])['config'] is Map &&
              object(object(node['data'])['config'])['agentId'] != null)) {
        issues
            .add('专家节点「${object(node['data'])['label'] ?? node['id']}」未绑定专家。');
      }
      final id = node['id'];
      if (node['type'] != 'end' &&
          !_edges.any((edge) => edge['source'] == id)) {
        issues.add('节点「${object(node['data'])['label'] ?? id}」缺少后续连线。');
      }
      if (node['type'] != 'start' &&
          !'${node['type']}'.startsWith('trigger_') &&
          !_edges.any((edge) => edge['target'] == id)) {
        issues.add('节点「${object(node['data'])['label'] ?? id}」缺少前置连线。');
      }
    }
    return issues;
  }

  void _validateEditor() {
    final issues = _editorIssues();
    _error = issues.isEmpty ? null : issues.join('\n');
  }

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
    _mutate(() {
      _nodes.add(node);
      _selected = node;
    });
  }

  Future<void> _properties(Json node) async {
    final data = object(node['data']);
    final value = await showDialog<Json>(
      context: context,
      builder: (_) => _NodePropertiesDialog(
        nodeType: '${node['type']}',
        data: data,
      ),
    );
    if (value == null || !mounted) return;
    _mutate(() => node['data'] = value);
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
    _mutate(() => _edges.add({
          'id': 'edge-$sourceId-$targetId',
          'source': sourceId,
          'target': targetId
        }));
  }

  void _save() {
    final issues = _editorIssues();
    if (issues.isNotEmpty) {
      setState(() => _error = issues.join('\n'));
      return;
    }
    Navigator.pop(context, {
      'name': _name.trim(),
      'description': _description,
      'category': _category.trim(),
      'definition': {..._definition, 'nodes': _nodes, 'edges': _edges}
    });
  }

  Future<void> _close() async {
    if (_dirty &&
        !await confirmAction(
          context,
          '放弃未保存的修改',
          '工作流定义还有未保存的修改，关闭后这些修改会丢失。',
        )) {
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final node = _selected;
    final issues = _editorIssues();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_close());
      },
      child: Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1050, maxHeight: 740),
          child: EmployeePage(
              title: widget.source == null ? '新建工作流' : '编辑工作流',
              actions: [
                TextButton(
                  onPressed: _undoStack.isEmpty ? null : _undo,
                  child: const Text('撤销'),
                ),
                TextButton(onPressed: _close, child: const Text('取消')),
                FilledButton(onPressed: _save, child: const Text('保存定义')),
              ],
              children: [
                TextFormField(
                    initialValue: _name,
                    onChanged: (value) => _mutate(() => _name = value),
                    decoration: const InputDecoration(labelText: '名称')),
                const SizedBox(height: 8),
                TextFormField(
                    initialValue: _description,
                    onChanged: (value) => _mutate(() => _description = value),
                    decoration: const InputDecoration(labelText: '说明')),
                const SizedBox(height: 8),
                TextFormField(
                    initialValue: _category,
                    onChanged: (value) => _mutate(() => _category = value),
                    decoration: const InputDecoration(labelText: '分类')),
                const SizedBox(height: 12),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final entry in _nodeTypes.entries)
                    ActionChip(
                        label: Text(entry.value),
                        onPressed: () => _add(entry.key)),
                ]),
                const SizedBox(height: 12),
                _WorkflowGraph(
                    nodes: _nodes,
                    edges: _edges,
                    selected: node,
                    onSelect: (value) => setState(() => _selected = value),
                    onMove: (row, delta) {
                      final old = _position(row);
                      setState(() {
                        row['position'] = {
                          'x': (old.dx + delta.dx).clamp(0, 6000),
                          'y': (old.dy + delta.dy).clamp(0, 6000),
                        };
                        _dirty = true;
                      });
                    }),
                if (node != null) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    TextButton(
                        onPressed: () => _properties(node),
                        child: const Text('节点属性')),
                    TextButton(
                        onPressed: () => _link(node),
                        child: const Text('添加连线')),
                    TextButton(
                        onPressed: () => _mutate(() {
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
                            onPressed: () =>
                                _mutate(() => _edges.remove(edge)))),
                ],
                if (issues.isNotEmpty)
                  EmployeeMessage('保存前需要处理：\n${issues.join('\n')}')
                else
                  const EmployeeMessage('本地校验通过。保存时 Server 仍会做最终权限与定义校验。'),
                if (_error case final error? when issues.isEmpty)
                  EmployeeMessage(error),
              ]),
        ),
      ),
    );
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

const _nodeConfigFields = <String, Map<String, String>>{
  'agent': {
    'agentId': '专家 ID',
    'taskInstruction': '任务说明',
    'timeoutMinutes': '超时分钟',
  },
  'notification': {
    'channelType': '通知渠道',
    'messageTemplate': '消息模板',
  },
  'database': {'dataSourceId': '数据源 ID', 'sql': 'SQL'},
  'script': {'script': '脚本'},
  'human_review': {
    'reviewTitle': '评审标题',
    'reviewerRoles': '评审角色（逗号分隔）',
  },
  'condition': {'expression': '条件表达式'},
  'trigger_cron': {'cronExpression': 'Cron 表达式'},
  'trigger_event': {'eventType': '事件类型'},
  'document': {
    'documentTitle': '文档标题',
    'documentKey': '文档键',
    'artifactOutputPath': '产物输出路径',
  },
};

Json mergeWorkflowNodeConfig({
  required Json advancedConfig,
  required Map<String, String> initialFields,
  required Map<String, String> currentFields,
}) {
  final config = Map<String, dynamic>.from(advancedConfig);
  for (final entry in currentFields.entries) {
    final current = entry.value.trim();
    final initial = (initialFields[entry.key] ?? '').trim();
    if (current == initial) continue;
    if (current.isEmpty) {
      config.remove(entry.key);
    } else if (entry.key == 'reviewerRoles') {
      config[entry.key] = current
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList();
    } else if (entry.key == 'timeoutMinutes') {
      final value = int.tryParse(current);
      if (value == null) throw const FormatException('超时分钟必须是严格整数。');
      config[entry.key] = value;
    } else {
      config[entry.key] = entry.value;
    }
  }
  return config;
}

class _NodePropertiesDialog extends StatefulWidget {
  const _NodePropertiesDialog({required this.nodeType, required this.data});

  final String nodeType;
  final Json data;

  @override
  State<_NodePropertiesDialog> createState() => _NodePropertiesDialogState();
}

class _NodePropertiesDialogState extends State<_NodePropertiesDialog> {
  final _form = GlobalKey<FormState>();
  late final _label =
      TextEditingController(text: '${widget.data['label'] ?? ''}');
  late final Json _config = object(widget.data['config']);
  late final Map<String, TextEditingController> _fields = {
    for (final entry
        in (_nodeConfigFields[widget.nodeType] ?? const <String, String>{})
            .entries)
      entry.key: TextEditingController(
        text: _config[entry.key] is List
            ? (_config[entry.key] as List).join(', ')
            : '${_config[entry.key] ?? ''}',
      ),
  };
  late final Map<String, String> _initialFieldValues = {
    for (final entry in _fields.entries) entry.key: entry.value.text,
  };
  late final _advanced = TextEditingController(
    text: const JsonEncoder.withIndent('  ').convert(_config),
  );
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    for (final controller in _fields.values) {
      controller.dispose();
    }
    _advanced.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_form.currentState?.validate() ?? false)) return;
    try {
      final decoded = jsonDecode(
          _advanced.text.trim().isEmpty ? '{}' : _advanced.text.trim());
      if (decoded is! Map) throw const FormatException();
      final config = mergeWorkflowNodeConfig(
        advancedConfig: Map<String, dynamic>.from(decoded),
        initialFields: _initialFieldValues,
        currentFields: {
          for (final entry in _fields.entries) entry.key: entry.value.text,
        },
      );
      Navigator.pop(context, {
        ...widget.data,
        'label': _label.text.trim(),
        'config': config,
      });
    } on FormatException catch (error) {
      setState(() => _error = error.message.toString());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('${_nodeTypes[widget.nodeType] ?? widget.nodeType}节点属性'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _label,
                    validator: (value) => value == null || value.trim().isEmpty
                        ? '请输入节点名称'
                        : null,
                    decoration: const InputDecoration(labelText: '节点名称'),
                  ),
                  const SizedBox(height: 10),
                  for (final entry in _fields.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TextFormField(
                        controller: entry.value,
                        minLines: entry.key == 'taskInstruction' ||
                                entry.key == 'messageTemplate' ||
                                entry.key == 'sql' ||
                                entry.key == 'script'
                            ? 3
                            : 1,
                        maxLines: entry.key == 'taskInstruction' ||
                                entry.key == 'messageTemplate' ||
                                entry.key == 'sql' ||
                                entry.key == 'script'
                            ? 6
                            : 1,
                        decoration: InputDecoration(
                          labelText:
                              _nodeConfigFields[widget.nodeType]![entry.key]!,
                        ),
                        validator: entry.key == 'timeoutMinutes'
                            ? (value) {
                                final text = value?.trim() ?? '';
                                if (text.isEmpty) return null;
                                return int.tryParse(text) == null
                                    ? '请输入严格整数'
                                    : null;
                              }
                            : null,
                      ),
                    ),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('高级配置'),
                    subtitle: const Text('JSON 仅用于未表单化的字段'),
                    children: [
                      TextField(
                        controller: _advanced,
                        minLines: 6,
                        maxLines: 10,
                        style: const TextStyle(fontFamily: 'monospace'),
                        decoration: InputDecoration(
                          labelText: '节点配置（JSON）',
                          errorText: _error,
                        ),
                        onChanged: (_) {
                          if (_error != null) setState(() => _error = null);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(onPressed: _save, child: const Text('应用')),
        ],
      );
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
