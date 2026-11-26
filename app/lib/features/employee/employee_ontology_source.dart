import 'package:flutter/material.dart';

import 'employee_api.dart';
import 'employee_components.dart';

Future<Json> loadOntologySnapshot(
    EmployeeApi api, String sourceId, String snapshotId) async {
  final path = '/database-sources/${Uri.encodeComponent(sourceId)}/schema/'
      'snapshots/${Uri.encodeComponent(snapshotId)}';
  return object(await api.get(path));
}

class OntologyCreateDraft extends StatefulWidget {
  const OntologyCreateDraft({
    super.key,
    required this.api,
    required this.path,
    required this.canViewSources,
    required this.canScanSources,
  });
  final EmployeeApi api;
  final String path;
  final bool canViewSources, canScanSources;

  @override
  State<OntologyCreateDraft> createState() => _OntologyCreateDraftState();
}

class _OntologyCreateDraftState extends State<OntologyCreateDraft> {
  final _catalog = TextEditingController();
  final _namespace = TextEditingController();
  Future<List<Json>>? _sources;
  List<Json> _snapshots = [];
  Json? _source, _snapshot, _detail;
  bool _connected = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _catalog.dispose();
    _namespace.dispose();
    super.dispose();
  }

  Future<List<Json>> _listSources() async {
    final sources = <Json>[];
    for (var page = 1; page <= 100; page++) {
      final result = object(await widget.api
          .get('/semantic/schema-sources', {'page': '$page', 'size': '100'}));
      final records = items(result);
      sources.addAll(records.map((row) => {
            'id': row['id'],
            'name': row['name'],
            'database': row['database'],
            'schema': row['schema'],
          }));
      if (records.isEmpty ||
          sources.length >= (result['total'] as num? ?? sources.length)) {
        break;
      }
    }
    return sources;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _schemaPath => '/database-sources/${keyOf(_source!)}/schema';

  Future<void> _selectSource(Json? value) => _run(() async {
        setState(() {
          _source = value;
          _snapshot = _detail = null;
          _snapshots = [];
          _catalog.text = '${value?['database'] ?? ''}';
          _namespace.text = '${value?['schema'] ?? ''}';
        });
        if (value == null) return;
        final snapshots = items(await widget.api.get('$_schemaPath/snapshots'));
        if (mounted) setState(() => _snapshots = snapshots);
      });

  Future<void> _inspect(Json snapshot) async {
    setState(() {
      _snapshot = snapshot;
      _detail = null;
    });
    final detail = await loadOntologySnapshot(
        widget.api, '${_source!['id']}', '${snapshot['id']}');
    if (mounted) setState(() => _detail = detail);
  }

  Future<void> _scan() => _run(() async {
        final catalog = _catalog.text.trim();
        final schema = _namespace.text.trim();
        final snapshot = await widget.api.post('$_schemaPath/scan', {
          if (catalog.isNotEmpty) 'catalog': catalog,
          if (schema.isNotEmpty) 'schema': schema,
        });
        if (!mounted) return;
        setState(() => _snapshots = [
              snapshot,
              ..._snapshots.where((item) => item['id'] != snapshot['id']),
            ]);
        if (_usable(snapshot)) {
          await _inspect(snapshot);
        } else {
          setState(() {
            _snapshot = _detail = null;
            _error = '${snapshot['errorMessage'] ?? '扫描没有生成可用快照，请检查连接和范围。'}';
          });
        }
      });

  bool _usable(Json snapshot) => const {'completed', 'partial'}
      .contains(snapshot['status']?.toString().toLowerCase());

  Future<void> _create() => _run(() async {
        final version = await widget.api.post(widget.path, {
          'structured': true,
          if (_connected) 'sourceSnapshotId': _snapshot!['id'],
        });
        if (mounted) Navigator.pop(context, version);
      });

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: AlertDialog(
          title: const Text('新建本体草稿'),
          scrollable: true,
          content: SizedBox(
            width: 620,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  ChoiceChip(
                    label: const Text('空白草稿'),
                    selected: !_connected,
                    onSelected: _busy
                        ? null
                        : (_) => setState(() {
                              _connected = false;
                              _error = null;
                            }),
                  ),
                  if (widget.canViewSources)
                    ChoiceChip(
                      label: const Text('从数据连接开始'),
                      selected: _connected,
                      onSelected: _busy
                          ? null
                          : (_) => setState(() {
                                _connected = true;
                                _error = null;
                                _sources ??= _listSources();
                              }),
                    ),
                ]),
                const SizedBox(height: 14),
                if (!_connected)
                  const Text('直接定义业务概念、属性和关系。')
                else
                  _sourceSetup(),
                if (_busy) const LinearProgressIndicator(),
                if (_error case final error?) EmployeeMessage(error),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed:
                  _busy || (_connected && _detail == null) ? null : _create,
              child: const Text('创建草稿'),
            ),
          ],
        ),
      );

  Widget _sourceSetup() => FutureBuilder(
        future: _sources,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return EmployeeMessage('${snapshot.error}', retry: () {
              setState(() {
                _sources = _listSources();
              });
            });
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final sources = snapshot.data!;
          if (sources.isEmpty) return const EmployeeMessage('暂无可用的数据连接。');
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<Json>(
                initialValue: _source,
                decoration: const InputDecoration(labelText: '数据连接'),
                isExpanded: true,
                items: [
                  for (final source in sources)
                    DropdownMenuItem(
                      value: source,
                      child: Text('${source['name']}',
                          overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _busy ? null : _selectSource,
              ),
              if (_source != null) ...[
                const SizedBox(height: 12),
                if (widget.canScanSources)
                  Wrap(spacing: 12, runSpacing: 10, children: [
                    SizedBox(
                      width: 180,
                      child: TextField(
                        controller: _catalog,
                        enabled: !_busy,
                        maxLength: 200,
                        decoration: const InputDecoration(
                            labelText: '库（可选）', counterText: ''),
                      ),
                    ),
                    SizedBox(
                      width: 180,
                      child: TextField(
                        controller: _namespace,
                        enabled: !_busy,
                        maxLength: 200,
                        decoration: const InputDecoration(
                            labelText: 'Schema（可选）', counterText: ''),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _scan,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('扫描结构'),
                    ),
                  ]),
                const SizedBox(height: 12),
                if (_snapshots.isEmpty)
                  EmployeeMessage(widget.canScanSources
                      ? '当前连接暂无快照。扫描后可预览表和字段。'
                      : '当前连接暂无快照，请联系有扫描权限的同事。')
                else
                  DropdownButtonFormField<Json>(
                    key: ValueKey(_snapshot?['id']),
                    initialValue: _snapshot,
                    decoration:
                        const InputDecoration(labelText: '固定 Schema 快照'),
                    isExpanded: true,
                    items: [
                      for (final entry in _snapshots)
                        DropdownMenuItem(
                          value: entry,
                          enabled: _usable(entry),
                          child: Text(
                            '${entry['scannedAt'] ?? entry['createdAt'] ?? entry['id']}'
                            ' · ${entry['objectCount'] ?? 0} 个对象'
                            '${entry['status']?.toString().toLowerCase() == 'partial' ? ' · 部分扫描' : ''}'
                            '${_usable(entry) ? '' : ' · 扫描不可用'}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (entry) {
                            if (entry != null) _run(() => _inspect(entry));
                          },
                  ),
                if (_detail case final detail?)
                  OntologySourceBrowser(snapshot: detail),
              ],
            ],
          );
        },
      );
}

class OntologySourceBrowser extends StatefulWidget {
  const OntologySourceBrowser({
    super.key,
    required this.snapshot,
    this.selected = const {},
    this.onSelect,
  });

  final Json snapshot;
  final Set<String> selected;
  final void Function(String key, bool selected)? onSelect;

  @override
  State<OntologySourceBrowser> createState() => _OntologySourceBrowserState();
}

class _OntologySourceBrowserState extends State<OntologySourceBrowser> {
  String _filter = '';
  int _page = 0;
  static const _pageSize = 12;

  @override
  Widget build(BuildContext context) {
    final schema = object(widget.snapshot['schema']);
    final objects = items(schema['objects'])
        .where((entry) => '${entry['key']}'.toLowerCase().contains(_filter))
        .toList();
    final namespace = [schema['catalog'], schema['schema']]
        .whereType<String>()
        .where((name) => name.isNotEmpty)
        .join(' / ');
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(namespace.isEmpty ? '快照中的数据对象' : namespace,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            decoration: const InputDecoration(
              labelText: '筛选数据对象',
              prefixIcon: Icon(Icons.search, size: 19),
            ),
            onChanged: (value) => setState(() {
              _filter = value.trim().toLowerCase();
              _page = 0;
            }),
          ),
          if (objects.isEmpty) const EmployeeMessage('未找到匹配的数据对象。'),
          for (final entry in objects.skip(_page * _pageSize).take(_pageSize))
            _objectTile(entry),
          if (objects.length > _pageSize)
            OverflowBar(children: [
              TextButton(
                onPressed: _page == 0 ? null : () => setState(() => _page--),
                child: const Text('上一页'),
              ),
              Text('第 ${_page + 1} 页'),
              TextButton(
                onPressed: (_page + 1) * _pageSize >= objects.length
                    ? null
                    : () => setState(() => _page++),
                child: const Text('下一页'),
              ),
            ]),
        ],
      ),
    );
  }

  Widget _objectTile(Json entry) {
    final key = '${entry['key']}';
    final fields = items(entry['fields']);
    final primary = _textList(entry['primaryKey']);
    return ExpansionTile(
      key: ValueKey(key),
      title: Text(key),
      subtitle: Text('${entry['type'] ?? '数据对象'} · ${fields.length} 个字段'),
      leading: widget.onSelect == null
          ? const Icon(Icons.table_chart_outlined)
          : Tooltip(
              message: '选择 $key 供 Agent 分析',
              child: Checkbox(
                value: widget.selected.contains(key),
                onChanged: (value) => widget.onSelect!(key, value == true),
              ),
            ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (primary.isNotEmpty) Text('主键：${primary.join('、')}'),
        for (final foreign in items(entry['foreignKeys']))
          Text('外键：${_textList(foreign['columns']).join('、')} → '
              '${[
            foreign['referencedSchema'],
            foreign['referencedObject'],
          ].whereType<String>().join('.')}'
              '（${_textList(foreign['referencedColumns']).join('、')}）'),
        for (final field in fields)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text('${field['name']}'),
            subtitle: Text(
              '${field['dataType'] ?? '未知类型'}'
              '${field['nullable'] == true ? ' · 可空' : field['nullable'] == false ? ' · 必填' : ''}',
            ),
          ),
      ],
    );
  }
}

List<String> _textList(Object? value) =>
    value is List ? value.whereType<String>().toList() : const [];
