import 'package:flutter/material.dart';

import 'employee_api.dart';
import 'employee_components.dart';

class EmployeeOntologyBindingPage extends StatefulWidget {
  const EmployeeOntologyBindingPage({
    super.key,
    required this.api,
    required this.expert,
  });

  final EmployeeApi api;
  final Json expert;

  @override
  State<EmployeeOntologyBindingPage> createState() =>
      _EmployeeOntologyBindingPageState();
}

class _EmployeeOntologyBindingPageState
    extends State<EmployeeOntologyBindingPage> {
  static const _maxBindings = 4;
  final _models = <String, Json>{};
  final _scopes = <String, Json>{};
  final _binding = <String, String?>{};
  final _versionNames = <String, String>{};
  Object? _revision;
  bool _busy = false, _dirty = false, _allowExit = false;
  String? _error, _feedback;

  String get _path => '/agents/${keyOf(widget.expert)}/ontology-bindings';
  bool get _canAdd =>
      _binding.length < _maxBindings &&
      _models.entries.any((entry) =>
          !_binding.containsKey(entry.key) &&
          entry.value['activeVersionId'] != null);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = _feedback = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run(() async {
        final result = await Future.wait([
          widget.api.get(_path),
          _loadModels(),
          widget.api.get('/semantic/scopes'),
        ]);
        if (!mounted) return;
        setState(() {
          _models
            ..clear()
            ..addAll({
              for (final row in items(result[1])) '${row['id']}': row,
            });
          _scopes
            ..clear()
            ..addAll({
              for (final row in items(result[2])) '${row['id']}': row,
            });
          _read(object(result[0]));
        });
      });

  Future<List<Json>> _loadModels() async {
    final models = <Json>[];
    for (var page = 1; page <= 100; page++) {
      final result = object(await widget.api.get('/semantic/models', {
        'page': '$page',
        'size': '100',
        'status': 'active',
      }));
      final rows = items(result);
      models.addAll(rows);
      if (rows.isEmpty ||
          models.length >= (result['total'] as num? ?? models.length)) {
        break;
      }
    }
    return models;
  }

  void _read(Json state) {
    _revision = state['revision'];
    _binding
      ..clear()
      ..addAll({
        for (final binding in items(state['bindings']))
          '${binding['modelId']}': binding['versionId']?.toString(),
      });
    _dirty = false;
  }

  Future<void> _save() => _run(() async {
        final result = await widget.api.put(_path, {
          'expectedRevision': _revision,
          'bindings': [
            for (final binding in _binding.entries)
              {
                'modelId': binding.key,
                if (binding.value != null) 'versionId': binding.value,
              },
          ],
        });
        if (!mounted) return;
        setState(() {
          _read(result);
          _feedback = '本体绑定已保存。';
        });
      });

  Future<void> _reload() async {
    if (_dirty && !await confirmAction(context, '重新载入本体绑定', '未保存的编辑会丢失。')) {
      return;
    }
    if (mounted) await _load();
  }

  Future<void> _edit([String? modelId]) async {
    final eligible = {
      for (final entry in _models.entries)
        if ((entry.value['activeVersionId'] != null &&
                !_binding.containsKey(entry.key)) ||
            entry.key == modelId)
          entry.key: entry.value,
    };
    if (eligible.isEmpty) return;
    final result = await showDialog<(String, String?, String?)>(
      context: context,
      builder: (_) => _BindingChoice(
        api: widget.api,
        models: eligible,
        scopes: _scopes,
        modelId: modelId,
        versionId: modelId == null ? null : _binding[modelId],
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _binding[result.$1] = result.$2;
      if (result.$2 != null && result.$3 != null) {
        _versionNames[result.$2!] = result.$3!;
      }
      _dirty = true;
      _feedback = null;
    });
  }

  Future<void> _remove(String modelId) async {
    if (!await confirmAction(context, '移除业务本体', '保存后，后续任务将使用新的绑定范围。') ||
        !mounted) {
      return;
    }
    setState(() {
      _binding.remove(modelId);
      _dirty = true;
      _feedback = null;
    });
  }

  Future<void> _leave() async {
    if (_busy) return;
    if (_dirty && !await confirmAction(context, '离开业务本体绑定', '未保存的修改会丢失。')) {
      return;
    }
    if (!mounted) return;
    setState(() => _allowExit = true);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: _allowExit || (!_dirty && !_busy),
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _leave();
      },
      child: Scaffold(
        appBar: AppBar(title: Text('${widget.expert['name']}')),
        body: EmployeePage(
          title: '业务本体',
          actions: [
            OutlinedButton(
              onPressed: _busy || _revision == null || !_canAdd ? null : _edit,
              child: const Text('添加业务本体'),
            ),
            FilledButton(
              onPressed: _busy || !_dirty ? null : _save,
              child: const Text('保存绑定'),
            ),
            IconButton(
              onPressed: _busy ? null : _reload,
              tooltip: '重新载入绑定',
              icon: const Icon(Icons.refresh),
            ),
          ],
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_error case final error?) EmployeeMessage(error),
            if (_feedback case final message?) EmployeeMessage(message),
            if (_revision != null) ...[
              const Text('专家可在后续任务中使用授权版本的业务定义。'),
              if (_binding.isEmpty)
                EmployeeMessage(
                    _canAdd ? '当前专家尚未绑定业务本体。' : '暂无可绑定的本体。请先发布可用的本体版本。'),
              if (_binding.length >= _maxBindings)
                const EmployeeMessage('已达到 4 个本体的绑定上限。'),
              for (final entry in _binding.entries)
                _row(entry.key, entry.value),
            ],
          ],
        ),
      ));

  Widget _row(String modelId, String? versionId) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('${_models[modelId]?['name'] ?? '当前不可用的本体'}'),
        subtitle: Text(versionId == null
            ? '跟随当前发布版'
            : '固定发布版本 ${_versionNames[versionId] ?? versionId}'),
        leading: const Icon(Icons.account_tree_outlined),
        trailing: Wrap(children: [
          if (_models.containsKey(modelId))
            IconButton(
              tooltip: '调整版本',
              onPressed: _busy ? null : () => _edit(modelId),
              icon: const Icon(Icons.edit_outlined),
            ),
          IconButton(
            tooltip: '移除绑定',
            onPressed: _busy ? null : () => _remove(modelId),
            icon: const Icon(Icons.remove_circle_outline),
          ),
        ]),
      );
}

class _BindingChoice extends StatefulWidget {
  const _BindingChoice({
    required this.api,
    required this.models,
    required this.scopes,
    this.modelId,
    this.versionId,
  });
  final EmployeeApi api;
  final Map<String, Json> models;
  final Map<String, Json> scopes;
  final String? modelId, versionId;

  @override
  State<_BindingChoice> createState() => _BindingChoiceState();
}

class _BindingChoiceState extends State<_BindingChoice> {
  late String _modelId = widget.modelId ?? widget.models.keys.first;
  late String? _versionId = widget.versionId;
  late Future<List<Json>> _versions = _load();

  Future<List<Json>> _load() async => items(await widget.api
          .get('/semantic/models/${Uri.encodeComponent(_modelId)}/versions'))
      .where((row) =>
          row['status']?.toString().toLowerCase() == 'published' &&
          object(row['readiness'])['contextReady'] == true)
      .toList();

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _versions,
        builder: (_, snapshot) {
          final versions = snapshot.data ?? const <Json>[];
          final versionAvailable =
              versions.any((row) => row['id'] == _versionId);
          final currentAvailable = versions.any((row) =>
              row['id'] == widget.models[_modelId]?['activeVersionId']);
          return AlertDialog(
            title: const Text('配置业务本体'),
            scrollable: true,
            content: SizedBox(
              width: 510,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _modelId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '本体'),
                    items: [
                      for (final entry in widget.models.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(_qualifiedName(entry.value),
                              overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: widget.modelId != null
                        ? null
                        : (selection) {
                            if (selection == null) return;
                            setState(() {
                              _modelId = selection;
                              _versionId = null;
                              _versions = _load();
                            });
                          },
                  ),
                  const SizedBox(height: 12),
                  if (snapshot.hasError)
                    EmployeeMessage('${snapshot.error}', retry: () {
                      setState(() {
                        _versions = _load();
                      });
                    })
                  else if (snapshot.connectionState == ConnectionState.waiting)
                    const LinearProgressIndicator()
                  else if (versions.isEmpty)
                    const EmployeeMessage('本体没有可绑定的发布版本。')
                  else
                    DropdownButtonFormField<String>(
                      key: ValueKey(_modelId),
                      initialValue: _versionId ?? '',
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: '版本方式'),
                      items: [
                        DropdownMenuItem(
                          value: '',
                          enabled: currentAvailable,
                          child: Text(
                              currentAvailable ? '跟随当前发布版' : '当前发布版不可作为业务上下文'),
                        ),
                        if (_versionId != null && !versionAvailable)
                          DropdownMenuItem(
                            value: _versionId,
                            enabled: false,
                            child: const Text('此前固定的版本已不可用'),
                          ),
                        for (final version in versions)
                          DropdownMenuItem(
                            value: '${version['id']}',
                            child: Text('固定 v${version['versionNo']}'),
                          ),
                      ],
                      onChanged: (selected) => setState(
                          () => _versionId = selected == '' ? null : selected),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: snapshot.connectionState != ConnectionState.done ||
                        versions.isEmpty ||
                        (_versionId == null
                            ? !currentAvailable
                            : !versionAvailable)
                    ? null
                    : () {
                        final number = versions
                            .where((row) => row['id'] == _versionId)
                            .firstOrNull?['versionNo'];
                        Navigator.pop(context, (
                          _modelId,
                          _versionId,
                          number == null ? null : 'v$number'
                        ));
                      },
                child: const Text('确认绑定'),
              ),
            ],
          );
        },
      );

  String _qualifiedName(Json model) {
    final scope = widget.scopes[model['scopeId']];
    return [
      if (scope != null) '${scope['systemName']}',
      '${scope?['domainName'] ?? model['domain']}',
      '${model['name']}',
    ].join(' / ');
  }
}
