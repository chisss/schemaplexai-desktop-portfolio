import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'employee_api.dart';
import 'employee_components.dart';
import 'employee_ontology.dart';
import 'employee_ontology_query.dart';
import 'employee_ontology_source.dart';
import 'employee_ontology_terms.dart';

enum _Section {
  source('数据来源'),
  concept('概念', OntologyTermKind.concept),
  property('属性', OntologyTermKind.property),
  relationship('关系', OntologyTermKind.relationship),
  query('查询口径'),
  assistant('Agent 建议'),
  validation('检查与产物');

  const _Section(this.label, [this.term]);
  final String label;
  final OntologyTermKind? term;
}

enum _Purpose {
  context('CONTEXT', 'Agent 上下文'),
  query('QUERY', '可查询版本');

  const _Purpose(this.value, this.label);
  final String value, label;
}

class EmployeeOntologyEditor extends StatefulWidget {
  const EmployeeOntologyEditor({
    super.key,
    required this.api,
    required this.modelName,
    required this.version,
    required this.canManage,
    required this.canPublish,
    required this.canViewSources,
  });
  final EmployeeApi api;
  final String modelName;
  final Json version;
  final bool canManage;
  final bool canPublish, canViewSources;

  @override
  State<EmployeeOntologyEditor> createState() => _EmployeeOntologyEditorState();
}

class _EmployeeOntologyEditorState extends State<EmployeeOntologyEditor> {
  late Json _version = widget.version;
  Json? _document,
      _configuration,
      _snapshot,
      _suggestion,
      _validation,
      _artifacts;
  _Section _section = _Section.concept;
  _Purpose _purpose = _Purpose.context;
  _Purpose? _checkedPurpose;
  final _goal = TextEditingController();
  final _selectedObjects = <String>{};
  String? _operation, _error, _feedback, _sourceError;
  bool _dirty = false, _sourceLoading = false, _allowExit = false;

  String get _versionPath => '/semantic/versions/${keyOf(_version)}';
  String get _configurationPath => '$_versionPath/configuration';
  Object? get _revision => _document?['revision'];
  String? get _sourceId => _document?['sourceId'] as String?;
  String? get _snapshotId => _document?['sourceSnapshotId'] as String?;
  bool get _busy => _operation != null;
  bool get _editable =>
      widget.canManage &&
      _document?['editable'] == true &&
      _configuration != null;
  bool get _validatable =>
      (widget.canManage || widget.canPublish) &&
      _document?['editable'] == true &&
      _configuration != null;
  List<Json> get _objects => items(object(_snapshot?['schema'])['objects']);
  Json? get _queryProfile => _configuration?['queryProfile'] is Map
      ? object(_configuration!['queryProfile'])
      : null;
  String? get _databaseType => (_snapshot?['databaseType'] ??
      object(_snapshot?['schema'])['databaseType']) as String?;
  bool get _canCheckQuery =>
      _validatable && _snapshotId != null && _queryProfile != null;
  bool get _canPublish =>
      !_busy &&
      !_dirty &&
      _validation?['valid'] == true &&
      _validation?['revision'] == _revision &&
      _checkedPurpose == _purpose;

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  @override
  void dispose() {
    _goal.dispose();
    super.dispose();
  }

  Future<void> _run(String operation, Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _operation = operation;
      _error = null;
      _feedback = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _operation = null);
    }
  }

  Future<void> _reload() async {
    if (_dirty && !await _confirm('重新载入草稿？', '未保存的编辑会丢失。', '重新载入')) {
      return;
    }
    if (!mounted) return;
    await _run('读取草稿', () async {
      final responses = await Future.wait([
        widget.api.get(_configurationPath),
        widget.api.get(_versionPath),
      ]);
      final document = object(responses[0]);
      if (!mounted) return;
      setState(() {
        _version = object(responses[1]);
        _document = document;
        _configuration = _readConfiguration(document);
        _snapshot = _suggestion = _validation = _artifacts = null;
        if (!_canCheckQuery) _purpose = _Purpose.context;
        _selectedObjects.clear();
        _dirty = false;
      });
      unawaited(_loadSource());
    });
  }

  Json? _readConfiguration(Json document) {
    if (document['configuration'] is! Map) return null;
    final configuration = object(document['configuration']);
    return {
      for (final kind in OntologyTermKind.values)
        kind.key: items(configuration[kind.key]),
      if (configuration['queryProfile'] is Map)
        'queryProfile': object(configuration['queryProfile']),
    };
  }

  Future<void> _loadSource() async {
    final source = _sourceId, snapshot = _snapshotId;
    if (!widget.canViewSources || source == null || snapshot == null) return;
    setState(() {
      _sourceLoading = true;
      _sourceError = null;
    });
    try {
      final detail = await loadOntologySnapshot(widget.api, source, snapshot);
      if (mounted && _snapshotId == snapshot) {
        setState(() => _snapshot = detail);
      }
    } catch (error) {
      if (mounted && _snapshotId == snapshot) {
        setState(() => _sourceError = '$error');
      }
    } finally {
      if (mounted && _snapshotId == snapshot) {
        setState(() => _sourceLoading = false);
      }
    }
  }

  Future<void> _save() => _run('保存草稿', () async {
        final document = await widget.api.put(_configurationPath, {
          'expectedRevision': _revision,
          'configuration': _configuration,
        });
        if (!mounted) return;
        setState(() {
          _document = document;
          _configuration = _readConfiguration(document);
          _suggestion = _validation = _artifacts = null;
          if (!_canCheckQuery) _purpose = _Purpose.context;
          _dirty = false;
          _feedback = '草稿已保存。';
        });
      });

  Future<void> _check() => _run('运行发布检查', () async {
        final purpose = _purpose;
        setState(() => _validation = null);
        final result = await widget.api.post('$_versionPath/validate', {
          'expectedRevision': _revision,
          'purpose': purpose.value,
        });
        if (mounted) {
          setState(() {
            _validation = result;
            _checkedPurpose = purpose;
            _section = _Section.validation;
          });
        }
      });

  Future<void> _publish() async {
    final purpose = _purpose;
    if (!await _confirm(
          '发布并激活版本 v${_version['versionNo']}？',
          '发布用途为${purpose.label}。服务端会重新校验配置、执行受限推理，并更新租户内当前生效的本体版本。',
          '确认发布',
        ) ||
        !mounted) {
      return;
    }
    await _run('发布版本', () async {
      final result = await widget.api.post('$_versionPath/publish', {
        'expectedRevision': _revision,
        'purpose': purpose.value,
      });
      if (!mounted) return;
      final version = object(result['version']);
      final activated = result['activated'] == true;
      setState(() {
        _version = version;
        _document = {
          ...?_document,
          'revision': version['revision'],
          'editable': !activated,
          if (result['readiness'] != null) 'readiness': result['readiness'],
        };
        _validation = null;
        if (!_canCheckQuery) _purpose = _Purpose.context;
        _section = _Section.validation;
        _feedback = activated ? '版本已发布并激活。' : null;
        _error = activated ? null : '发布检查未通过。请重新检查版本并处理发现的问题。';
      });
    });
  }

  Future<void> _previewArtifacts() => _run('读取配置产物', () async {
        final result =
            object(await widget.api.get('$_configurationPath/artifacts'));
        if (mounted) {
          setState(() {
            _artifacts = result;
            _section = _Section.validation;
          });
        }
      });

  Future<void> _export(String filename, String contents) =>
      _run('导出 $filename', () async {
        final destination = await getSaveLocation(suggestedName: filename);
        if (destination == null) return;
        await XFile.fromData(
          utf8.encode(contents),
          mimeType: 'text/turtle',
          name: filename,
        ).saveTo(destination.path);
        if (mounted) setState(() => _feedback = '$filename 已导出。');
      });

  Future<void> _generateSuggestion() => _run('生成配置候选', () async {
        final result =
            await widget.api.post('$_configurationPath/suggestions', {
          'expectedRevision': _revision,
          'goal': _goal.text.trim(),
          'selectedObjects': _selectedObjects.toList(),
        });
        if (mounted) setState(() => _suggestion = result);
      });

  Future<void> _applySuggestion() async {
    final replacement = _readConfiguration(_suggestion!);
    if (replacement == null) return;
    replacement.remove('queryProfile');
    if (_queryProfile case final profile?) {
      if (_showQueryMappingIssue(replacement, profile)) return;
      replacement['queryProfile'] = profile;
    }
    if (!await _confirm(
      '将候选填入编辑器？',
      '候选会替换编辑器中的概念、属性和关系。检查后可手动修改，再保存草稿。',
      '填入编辑器',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _configuration = replacement;
      _markDirty();
      _suggestion = null;
      _section = _Section.concept;
      _feedback = '已填入候选配置，请复核并保存。';
    });
  }

  Future<bool> _confirm(String title, String message, String action) async =>
      (await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(action)),
          ],
        ),
      )) ??
      false;

  void _markDirty() {
    _dirty = true;
    _validation = _artifacts = _suggestion = null;
    _error = _feedback = null;
  }

  List<Json> _entries(OntologyTermKind kind) =>
      items(_configuration?[kind.key]);

  Future<void> _editQueryProfile() async {
    final supportsTime = ontologyQuerySupportsTime(_databaseType);
    final profile = await showDialog<Json>(
      context: context,
      builder: (_) => OntologyQueryDialog(
        configuration: _configuration!,
        profile: _queryProfile,
        supportsTime: supportsTime,
        mysqlObjects: supportsTime ? null : _objects,
      ),
    );
    if (!mounted || profile == null) return;
    setState(() {
      _configuration!['queryProfile'] = profile;
      _markDirty();
    });
  }

  Future<void> _clearQueryProfile() async {
    if (!await _confirm('清除查询口径？', '保存草稿后生效。', '清除口径') || !mounted) {
      return;
    }
    setState(() {
      _configuration!.remove('queryProfile');
      _purpose = _Purpose.context;
      _markDirty();
    });
  }

  bool _showQueryMappingIssue(Json configuration, Json profile) {
    final issue = ontologyQueryMappingIssue(configuration, profile);
    if (issue == null) return false;
    setState(() => _error = '$issue 请先调整查询口径，再修改术语。');
    return true;
  }

  void _updateTerms(OntologyTermKind kind, List<Json> entries) {
    final candidate = {..._configuration!, kind.key: entries};
    if (_queryProfile case final profile?
        when kind != OntologyTermKind.relationship) {
      if (_showQueryMappingIssue(candidate, profile)) return;
    }
    setState(() {
      _configuration = candidate;
      _markDirty();
    });
  }

  Future<void> _editTerm(OntologyTermKind kind, [Json? current]) async {
    final update = await showDialog<Json>(
      context: context,
      builder: (_) => OntologyTermDialog(
        kind: kind,
        entry: current,
        classes: _entries(OntologyTermKind.concept),
        objects: _objects,
      ),
    );
    if (!mounted || update == null) return;
    final entries = _entries(kind);
    _updateTerms(
      kind,
      current == null
          ? [...entries, update]
          : [
              for (final entry in entries)
                entry['id'] == current['id'] ? update : entry,
            ],
    );
  }

  Future<void> _removeTerm(OntologyTermKind kind, Json term) async {
    final id = term['id'];
    if (kind == OntologyTermKind.concept &&
        (_entries(OntologyTermKind.property)
                .any((property) => property['classId'] == id) ||
            _entries(OntologyTermKind.relationship).any(
              (relationship) =>
                  relationship['fromClassId'] == id ||
                  relationship['toClassId'] == id,
            ))) {
      setState(() => _error = '概念「${term['label']}」仍被属性或关系引用。请先解除引用。');
      return;
    }
    if (!await _confirm(
        '移除${kind.label}「${term['label']}」？', '保存草稿后生效。', '移除')) {
      return;
    }
    if (!mounted) return;
    _updateTerms(
        kind, _entries(kind).where((entry) => entry['id'] != id).toList());
  }

  Future<void> _leave() async {
    if (_busy) return;
    if (_dirty && !await _confirm('离开编辑器？', '未保存的本体配置会丢失。', '离开')) return;
    if (!mounted) return;
    setState(() => _allowExit = true);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _allowExit || (!_dirty && !_busy),
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_leave());
        },
        child: Scaffold(
          appBar: AppBar(title: Text(widget.modelName)),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_operation case final action?)
                LinearProgressIndicator(semanticsLabel: '$action中'),
              Expanded(
                child: EmployeePage(
                  title: '配置版本 v${_version['versionNo']}',
                  actions: [
                    if (_canCheckQuery)
                      Tooltip(
                        message: '发布用途',
                        child: DropdownButton<_Purpose>(
                          value: _purpose,
                          items: [
                            for (final purpose in _Purpose.values)
                              DropdownMenuItem(
                                value: purpose,
                                child: Text(purpose.label),
                              ),
                          ],
                          onChanged: _busy ? null : _selectPurpose,
                        ),
                      ),
                    if (_editable)
                      FilledButton.icon(
                        onPressed: _busy || !_dirty ? null : _save,
                        icon: const Icon(Icons.save_outlined, size: 18),
                        label: const Text('保存草稿'),
                      ),
                    if (_validatable)
                      OutlinedButton(
                        onPressed: _busy || _dirty ? null : _check,
                        child: const Text('运行检查'),
                      ),
                    if (_configuration != null)
                      OutlinedButton(
                        onPressed: _busy || _dirty ? null : _previewArtifacts,
                        child: const Text('查看配置产物'),
                      ),
                    if (_validatable && widget.canPublish)
                      FilledButton.tonal(
                        onPressed: _canPublish ? _publish : null,
                        child: const Text('发布版本'),
                      ),
                    IconButton(
                      tooltip: '重新载入草稿',
                      onPressed: _busy ? null : _reload,
                      icon: const Icon(Icons.refresh, size: 19),
                    ),
                  ],
                  children: [
                    if (_error case final message?) EmployeeMessage(message),
                    if (_feedback case final message?) EmployeeMessage(message),
                    if (_document != null) ...[
                      _versionInfo(),
                      if (_configuration == null)
                        const EmployeeMessage('此版本来自原本体图流程。请在 Web 本体工作台查看。')
                      else ...[
                        const SizedBox(height: 16),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final section in _Section.values)
                            ChoiceChip(
                              label: Text(section.label),
                              selected: _section == section,
                              onSelected: (_) =>
                                  setState(() => _section = section),
                            ),
                        ]),
                        const SizedBox(height: 16),
                        _sectionContent(),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _versionInfo() {
    final readiness = object(_document?['readiness']);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        Chip(label: Text(ontologyVersionStatus(_version['status']))),
        Chip(label: Text('修订 $_revision')),
        Chip(label: Text(_snapshotId == null ? '无数据源' : '已固定 Schema 快照')),
        if (_dirty) const Chip(label: Text('未保存的编辑')),
        if (!_editable && _configuration != null) const Chip(label: Text('只读')),
        if (readiness['contextReady'] == true)
          const Chip(label: Text('Agent 上下文可用')),
        if (readiness['validationReady'] == true)
          const Chip(label: Text('Agent 校验可用')),
        if (readiness['queryReady'] case final bool ready)
          Chip(label: Text(ready ? '数据查询可用' : '数据查询待配置')),
      ],
    );
  }

  Widget _sectionContent() {
    if (_section.term case final kind?) return _termSection(kind);
    return switch (_section) {
      _Section.source => _sourceSection(),
      _Section.query => _querySection(),
      _Section.assistant => _assistantSection(),
      _Section.validation => _validationSection(),
      _ => const SizedBox.shrink(),
    };
  }

  void _selectPurpose(_Purpose? purpose) {
    if (purpose == null || purpose == _purpose) return;
    setState(() {
      _purpose = purpose;
      _validation = null;
      _error = _feedback = null;
    });
  }

  Widget _querySection() => OntologyQuerySection(
        configuration: _configuration!,
        profile: _queryProfile,
        hasSource: _snapshotId != null,
        sourceLoading: _sourceLoading,
        canViewSources: widget.canViewSources,
        published: _version['status']?.toString().toLowerCase() == 'published',
        queryReady: object(_document?['readiness'])['queryReady'] == true,
        databaseType: _databaseType,
        sourceObjects: _objects,
        onEdit: _editable && !_busy ? _editQueryProfile : null,
        onClear: _editable && !_busy ? _clearQueryProfile : null,
      );

  Widget _sourceSection() {
    if (_snapshotId == null) {
      return const EmployeeMessage('当前版本为无源建模，可直接定义概念、属性和关系。');
    }
    if (!widget.canViewSources) {
      return const EmployeeMessage('查看此版本的来源结构需要数据源查看权限。');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_sourceLoading) const LinearProgressIndicator(),
        if (_sourceError case final error?)
          EmployeeMessage(error, retry: _loadSource),
        if (_snapshot case final detail?) ...[
          if (_editable) Text('勾选供 Agent 分析的表（${_selectedObjects.length}/12）'),
          OntologySourceBrowser(
            key: ValueKey(_snapshotId),
            snapshot: detail,
            selected: _selectedObjects,
            onSelect: _editable && !_busy
                ? (key, selected) => setState(() {
                      if (!selected) {
                        _selectedObjects.remove(key);
                      } else if (_selectedObjects.length < 12) {
                        _selectedObjects.add(key);
                      }
                    })
                : null,
          ),
        ],
      ],
    );
  }

  Widget _termSection(OntologyTermKind kind) {
    final entries = _entries(kind);
    final classes = _entries(OntologyTermKind.concept);
    final classLabels = {
      for (final item in classes) item['id']: item['label'],
    };
    final canAdd = kind == OntologyTermKind.concept || classes.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OverflowBar(alignment: MainAxisAlignment.spaceBetween, children: [
          Text('${entries.length} 个${kind.label}',
              style: Theme.of(context).textTheme.titleMedium),
          if (_editable)
            OutlinedButton.icon(
              onPressed: _busy || !canAdd ? null : () => _editTerm(kind),
              icon: const Icon(Icons.add, size: 18),
              label: Text('新增${kind.label}'),
            ),
        ]),
        const Divider(),
        if (entries.isEmpty)
          EmployeeMessage(
              canAdd ? '暂无${kind.label}。' : '先创建一个概念，再添加${kind.label}。'),
        for (final entry in entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(kind.icon, size: 21),
            title: Text('${entry['label']}（${entry['name']}）'),
            subtitle: Text(switch (kind) {
              OntologyTermKind.concept => [
                  entry['sourceObject'],
                  entry['description'],
                ].whereType<String>().join(' · '),
              OntologyTermKind.property => [
                  classLabels[entry['classId']],
                  ontologyDataTypes[entry['dataType']] ?? entry['dataType'],
                  entry['required'] == true ? '必填' : '可选',
                  entry['sourceField'],
                ].whereType<String>().join(' · '),
              OntologyTermKind.relationship =>
                '${classLabels[entry['fromClassId']]} → ${classLabels[entry['toClassId']]}'
                    ' · ${entry['kind'] == 'SUBCLASS' ? '继承' : '普通关系'}',
            }),
            trailing: _editable
                ? PopupMenuButton<String>(
                    tooltip: '${entry['label']}的配置操作',
                    enabled: !_busy,
                    onSelected: (action) => action == 'edit'
                        ? _editTerm(kind, entry)
                        : _removeTerm(kind, entry),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('编辑')),
                      PopupMenuItem(value: 'remove', child: Text('移除')),
                    ],
                  )
                : null,
          ),
      ],
    );
  }

  Widget _assistantSection() {
    if (!_editable) return const EmployeeMessage('当前版本为只读。');
    final linked = _snapshotId != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('本体配置助理', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        const Text('根据业务目标和已保存的草稿生成候选，审阅后可填入编辑器。'),
        const SizedBox(height: 12),
        TextField(
          controller: _goal,
          maxLength: 2000,
          minLines: 2,
          maxLines: 6,
          enabled: !_busy,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: '业务目标',
            hintText: '例如定义售后工单、客户和处理团队之间的关系',
          ),
        ),
        if (linked)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            children: [
              Text('已选 ${_selectedObjects.length} 个数据对象'),
              TextButton(
                onPressed: () => setState(() => _section = _Section.source),
                child: const Text('选择分析对象'),
              ),
            ],
          ),
        if (_dirty) const EmployeeMessage('保存当前草稿后可生成下一份候选。'),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: _busy ||
                    _dirty ||
                    _goal.text.trim().isEmpty ||
                    (linked && _selectedObjects.isEmpty)
                ? null
                : _generateSuggestion,
            icon: const Icon(Icons.auto_awesome_outlined, size: 19),
            label: const Text('生成配置候选'),
          ),
        ),
        if (_suggestion case final suggestion?) _reviewSuggestion(suggestion),
      ],
    );
  }

  Widget _reviewSuggestion(Json suggestion) {
    final proposed = _readConfiguration(suggestion);
    if (proposed == null) return const EmployeeMessage('未收到可审阅的配置候选。');
    final candidateClasses = {
      for (final entry in items(proposed['classes']))
        entry['id']: entry['label'],
    };
    final changes = <Widget>[
      for (final kind in OntologyTermKind.values)
        ..._suggestionChanges(
            kind, items(proposed[kind.key]), candidateClasses),
    ];
    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('审阅候选', style: Theme.of(context).textTheme.titleMedium),
            if (suggestion['summary'] case final String summary)
              Padding(
                  padding: const EdgeInsets.only(top: 8), child: Text(summary)),
            if (suggestion['assumptions'] case final List assumptions)
              if (assumptions.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text('需要确认'),
                for (final assumption in assumptions) Text('• $assumption'),
              ],
            const Divider(height: 24),
            if (changes.isEmpty) const Text('候选与当前已保存的配置相同。') else ...changes,
            const SizedBox(height: 8),
            OverflowBar(children: [
              TextButton(
                onPressed:
                    _busy ? null : () => setState(() => _suggestion = null),
                child: const Text('放弃候选'),
              ),
              FilledButton(
                onPressed: _busy || changes.isEmpty ? null : _applySuggestion,
                child: const Text('审阅并采用'),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  List<Widget> _suggestionChanges(OntologyTermKind kind, List<Json> proposed,
      Map<dynamic, dynamic> labels) {
    final current = {for (final entry in _entries(kind)) entry['id']: entry};
    final result = <Widget>[];
    for (final entry in proposed) {
      final before = current.remove(entry['id']);
      if (before != null && _sameEntry(before, entry)) continue;
      final detail = switch (kind) {
        OntologyTermKind.concept => [
            entry['description'],
            entry['sourceObject']
          ].whereType<String>().join(' · '),
        OntologyTermKind.property =>
          '${labels[entry['classId']]} · ${ontologyDataTypes[entry['dataType']] ?? entry['dataType']}'
              '${entry['required'] == true ? ' · 必填' : ''}'
              '${entry['sourceField'] == null ? '' : ' · ${entry['sourceField']}'}',
        OntologyTermKind.relationship =>
          '${labels[entry['fromClassId']]} → ${labels[entry['toClassId']]}'
              '${entry['kind'] == 'SUBCLASS' ? ' · 继承' : ''}',
      };
      result.add(ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(before == null ? Icons.add : Icons.edit_outlined),
        title: Text('${before == null ? '新增' : '调整'}${kind.label} '
            '${entry['label']}（${entry['name']}）'),
        subtitle: detail.isEmpty ? null : Text(detail),
      ));
    }
    for (final entry in current.values) {
      result.add(ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.remove_circle_outline),
        title: Text('移除${kind.label} ${entry['label']}（${entry['name']}）'),
      ));
    }
    return result;
  }

  bool _sameEntry(Json previous, Json next) {
    final keys = {...previous.keys, ...next.keys};
    return keys.every((key) => previous[key] == next[key]);
  }

  Widget _validationSection() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
              '发布检查 · ${object(_document?['readiness'])['queryReady'] == true ? _Purpose.query.label : _purpose.label}',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          if (_validation case final validation?) ...[
            EmployeeMessage(
                validation['valid'] == true ? '检查通过，可以发布。' : '检查未通过。'),
            for (final issue in items(validation['issues']))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(issue['severity'] == 'error'
                    ? Icons.error_outline
                    : Icons.info_outline),
                title: Text('${issue['message'] ?? issue['code']}'),
                subtitle: Text(
                  [issue['path'], issue['semanticIri'] ?? issue['nodeId']]
                      .whereType<String>()
                      .join(' · '),
                ),
              ),
          ] else if (_validatable)
            Text(_dirty ? '保存草稿后运行检查。' : '可从操作栏检查当前保存的修订。'),
          if (_artifacts case final artifacts?) ...[
            const SizedBox(height: 18),
            Text('配置产物', style: Theme.of(context).textTheme.titleMedium),
            _artifact('本体 Turtle', 'ontology.ttl', artifacts['ontologyTurtle']),
            _artifact(
                'SHACL Shapes Turtle', 'shapes.ttl', artifacts['shapesTurtle']),
          ],
        ],
      );

  Widget _artifact(String label, String filename, Object? value) {
    final contents = value?.toString() ?? '';
    return ExpansionTile(
      title: Text(label),
      subtitle: Text(filename),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _export(filename, contents),
            icon: const Icon(Icons.download_outlined, size: 18),
            label: Text('下载 $filename'),
          ),
        ),
        Container(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          margin: const EdgeInsets.symmetric(vertical: 8),
          constraints: const BoxConstraints(maxHeight: 360),
          padding: const EdgeInsets.all(12),
          child: SingleChildScrollView(
            child: SelectableText(contents,
                style: const TextStyle(fontFamily: 'monospace')),
          ),
        ),
      ],
    );
  }
}
