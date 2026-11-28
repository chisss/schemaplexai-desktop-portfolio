import 'package:flutter/material.dart';

import 'employee_api.dart';
import 'employee_components.dart';
import 'employee_ontology_editor.dart';
import 'employee_ontology_source.dart';

class EmployeeOntologyPage extends StatefulWidget {
  const EmployeeOntologyPage({
    super.key,
    required this.api,
    required this.canManage,
    this.canPublish,
    this.canViewSources = true,
    this.canScanSources = true,
  });

  final EmployeeApi api;
  final bool canManage;
  final bool? canPublish;
  final bool canViewSources, canScanSources;

  @override
  State<EmployeeOntologyPage> createState() => _EmployeeOntologyPageState();
}

class _EmployeeOntologyPageState extends State<EmployeeOntologyPage> {
  late Future<List<Json>> _scopes = _loadScopes();
  String? _scopeId;

  Future<List<Json>> _loadScopes() async =>
      items(await widget.api.get('/semantic/scopes'));

  Future<dynamic> _load(int page, String keyword) => widget.api.get(
        '/semantic/models',
        {
          'page': '$page',
          'size': '20',
          if (keyword.isNotEmpty) 'keyword': keyword,
          if (_scopeId != null) 'scopeId': _scopeId!,
        },
      );

  Future<void> _open(Json model) => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => _OntologyVersions(
            api: widget.api,
            model: model,
            canManage: widget.canManage,
            canPublish: widget.canPublish ?? widget.canManage,
            canViewSources: widget.canViewSources,
            canScanSources: widget.canScanSources,
          ),
        ),
      );

  Future<void> _create(List<Json> scopes, VoidCallback reload) async {
    final model = await showDialog<Json>(
      context: context,
      builder: (_) => _CreateOntologyModel(
        api: widget.api,
        scopes: scopes,
        scopeId: _scopeId,
      ),
    );
    if (!mounted || model == null) return;
    reload();
    await _open(model);
  }

  Future<void> _createScope() async {
    final scope = await showDialog<Json>(
      context: context,
      builder: (_) => _CreateOntologyScope(api: widget.api),
    );
    if (!mounted || scope == null) return;
    setState(() {
      _scopeId = '${scope['id']}';
      _scopes = _loadScopes();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('企业数据')),
        body: FutureBuilder(
          future: _scopes,
          builder: (context, snapshot) {
            final scopes = snapshot.data ?? const <Json>[];
            return EmployeeList(
              key: ValueKey(_scopeId),
              title: '本体配置',
              load: _load,
              empty: '当前范围暂无语义模型。',
              actions: (reload) => [
                if (scopes.isNotEmpty)
                  SizedBox(
                    width: 240,
                    child: _scopeSelector(
                      scopes: scopes,
                      value: _scopeId,
                      unselected: '全部业务范围',
                      onChanged: (value) => setState(() => _scopeId = value),
                    ),
                  ),
                if (snapshot.hasError)
                  TextButton(
                    onPressed: () => setState(() {
                      _scopes = _loadScopes();
                    }),
                    child: const Text('重新读取业务范围'),
                  ),
                if (widget.canManage) ...[
                  OutlinedButton(
                    onPressed: _createScope,
                    child: const Text('新建业务范围'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _create(scopes, reload),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('新建模型'),
                  ),
                ],
              ],
              tile: (context, model, _) {
                final scope = scopes
                    .where((entry) => entry['id'] == model['scopeId'])
                    .firstOrNull;
                final version = model['activeVersionNo'];
                return ListTile(
                  title: Text('${model['name']}'),
                  subtitle: Text([
                    if (scope != null)
                      _scopeLabel(scope)
                    else
                      '${model['domain']}',
                    if (version != null) '已发布 v$version',
                  ].join(' · ')),
                  leading: const Icon(Icons.hub_outlined),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(model),
                );
              },
            );
          },
        ),
      );
}

String _scopeLabel(Json scope) =>
    '${scope['systemName']} / ${scope['domainName']}';

class _CreateOntologyScope extends StatefulWidget {
  const _CreateOntologyScope({required this.api});
  final EmployeeApi api;

  @override
  State<_CreateOntologyScope> createState() => _CreateOntologyScopeState();
}

class _CreateOntologyScopeState extends State<_CreateOntologyScope> {
  final _form = GlobalKey<FormState>();
  final _system = TextEditingController();
  final _domain = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _system.dispose();
    _domain.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final scope = await widget.api.post('/semantic/scopes', {
        'systemName': _system.text.trim(),
        'domainName': _domain.text.trim(),
      });
      if (mounted) Navigator.pop(context, scope);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = '$error';
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: AlertDialog(
          title: const Text('新建业务范围'),
          scrollable: true,
          content: SizedBox(
            width: 460,
            child: Form(
              key: _form,
              child: Column(children: [
                _field(_system, '系统名称', autofocus: true),
                _field(_domain, '业务域'),
                if (_error case final error?) EmployeeMessage(error),
              ]),
            ),
          ),
          actions: [
            TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
                onPressed: _busy ? null : _save, child: const Text('创建业务范围')),
          ],
        ),
      );

  Widget _field(TextEditingController field, String label,
          {bool autofocus = false}) =>
      TextFormField(
        controller: field,
        autofocus: autofocus,
        enabled: !_busy,
        maxLength: 100,
        decoration: InputDecoration(labelText: label),
        validator: (value) => value!.trim().isEmpty ? '输入$label' : null,
      );
}

Widget _scopeSelector({
  required List<Json> scopes,
  required String? value,
  required String unselected,
  required ValueChanged<String?>? onChanged,
}) =>
    DropdownButtonFormField<String>(
      initialValue: scopes.any((scope) => scope['id'] == value) ? value : '',
      isExpanded: true,
      decoration: const InputDecoration(labelText: '业务范围'),
      items: [
        DropdownMenuItem(value: '', child: Text(unselected)),
        for (final scope in scopes)
          DropdownMenuItem(
            value: '${scope['id']}',
            child: Text(_scopeLabel(scope), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged == null
          ? null
          : (value) => onChanged(value == '' ? null : value),
    );

class _CreateOntologyModel extends StatefulWidget {
  const _CreateOntologyModel(
      {required this.api, required this.scopes, this.scopeId});
  final EmployeeApi api;
  final List<Json> scopes;
  final String? scopeId;

  @override
  State<_CreateOntologyModel> createState() => _CreateOntologyModelState();
}

class _CreateOntologyModelState extends State<_CreateOntologyModel> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _domain = TextEditingController();
  final _description = TextEditingController();
  late String? _scopeId = widget.scopeId;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _domain.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final scope =
          widget.scopes.where((entry) => entry['id'] == _scopeId).firstOrNull;
      final model = await widget.api.post('/semantic/models', {
        'name': _name.text.trim(),
        'domain': scope?['domainName'] ?? _domain.text.trim(),
        if (scope != null) 'scopeId': scope['id'],
        if (_description.text.trim().isNotEmpty)
          'description': _description.text.trim(),
      });
      if (mounted) Navigator.pop(context, model);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = '$error';
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: AlertDialog(
          title: const Text('新建语义模型'),
          scrollable: true,
          content: SizedBox(
            width: 460,
            child: Form(
              key: _form,
              child: Column(
                children: [
                  TextFormField(
                    autofocus: true,
                    enabled: !_busy,
                    controller: _name,
                    maxLength: 120,
                    decoration: const InputDecoration(labelText: '模型名称'),
                    validator: (value) =>
                        value!.trim().isEmpty ? '输入模型名称' : null,
                  ),
                  if (widget.scopes.isNotEmpty) ...[
                    _scopeSelector(
                      scopes: widget.scopes,
                      value: _scopeId,
                      unselected: '手动输入业务域',
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _scopeId = value),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_scopeId == null)
                    TextFormField(
                      enabled: !_busy,
                      controller: _domain,
                      maxLength: 100,
                      decoration: const InputDecoration(labelText: '业务域'),
                      validator: (value) =>
                          value!.trim().isEmpty ? '输入业务域' : null,
                    ),
                  TextFormField(
                    enabled: !_busy,
                    controller: _description,
                    maxLines: 3,
                    maxLength: 1000,
                    decoration: const InputDecoration(labelText: '说明（可选）'),
                  ),
                  if (_error case final error?) EmployeeMessage(error),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: _busy ? null : _create,
              child: Text(_busy ? '正在创建…' : '创建模型'),
            ),
          ],
        ),
      );
}

class _OntologyVersions extends StatefulWidget {
  const _OntologyVersions({
    required this.api,
    required this.model,
    required this.canManage,
    required this.canPublish,
    required this.canViewSources,
    required this.canScanSources,
  });
  final EmployeeApi api;
  final Json model;
  final bool canManage;
  final bool canPublish, canViewSources, canScanSources;

  @override
  State<_OntologyVersions> createState() => _OntologyVersionsState();
}

class _OntologyVersionsState extends State<_OntologyVersions> {
  late Future<List<Json>> _versions = _load();
  String get _path => '/semantic/models/${keyOf(widget.model)}/versions';

  Future<List<Json>> _load() async => items(await widget.api.get(_path));

  void _reload() {
    if (!mounted) return;
    setState(() {
      _versions = _load();
    });
  }

  Future<void> _create() async {
    final version = await showDialog<Json>(
      context: context,
      builder: (_) => OntologyCreateDraft(
        api: widget.api,
        path: _path,
        canViewSources: widget.canViewSources,
        canScanSources: widget.canScanSources,
      ),
    );
    if (!mounted || version == null) return;
    _reload();
    await _open(version);
  }

  Future<void> _open(Json version) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => EmployeeOntologyEditor(
          api: widget.api,
          modelName: '${widget.model['name']}',
          version: version,
          canManage: widget.canManage,
          canPublish: widget.canPublish,
          canViewSources: widget.canViewSources,
        ),
      ),
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('本体配置')),
        body: FutureBuilder(
          future: _versions,
          builder: (context, snapshot) => EmployeePage(
            title: '${widget.model['name']}',
            actions: [
              if (widget.canManage)
                FilledButton.icon(
                  onPressed: _create,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('新建草稿'),
                ),
            ],
            children: [
              if (widget.model['description'] case final String description)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(description),
                ),
              if (snapshot.hasError)
                EmployeeMessage('${snapshot.error}', retry: _reload)
              else if (!snapshot.hasData)
                const Center(child: CircularProgressIndicator())
              else if (snapshot.data!.isEmpty)
                const EmployeeMessage('暂无版本。新建草稿时可以绑定数据源快照。')
              else
                for (final version in snapshot.data!)
                  ListTile(
                    title: Text('版本 v${version['versionNo']}'),
                    subtitle: Text(
                      '${ontologyVersionStatus(version['status'])}'
                      ' · ${version['sourceSnapshotId'] == null ? '无数据源' : '已绑定 Schema 快照'}',
                    ),
                    leading: const Icon(Icons.account_tree_outlined),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(version),
                  ),
            ],
          ),
        ),
      );
}

String ontologyVersionStatus(Object? status) =>
    switch (status?.toString().toLowerCase()) {
      'draft' => '草稿',
      'invalid' => '检查未通过',
      'published' => '已发布',
      'validating' => '检查中',
      'archived' => '已归档',
      _ => '版本',
    };
