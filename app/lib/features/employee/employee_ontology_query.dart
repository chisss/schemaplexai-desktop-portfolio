import 'package:flutter/material.dart';

import 'employee_api.dart';
import 'employee_components.dart';
import 'employee_ontology_terms.dart';

const _aggregations = {
  'sum': '求和',
  'count': '计数',
  'avg': '平均值',
  'min': '最小值',
  'max': '最大值',
};

const _grains = {'day': '日', 'week': '周', 'month': '月'};

bool ontologyQuerySupportsTime(String? databaseType) => const {
      'postgresql',
      'postgres'
    }.contains(databaseType?.trim().toLowerCase());

bool _mysqlQueryProfile(String? databaseType) =>
    const {'mysql', 'mariadb'}.contains(databaseType?.trim().toLowerCase());

final _mysqlTypePrefix = RegExp(r'^[a-z]+');

String? _mysqlQueryType(Object? physicalType) {
  if (physicalType is! String) return null;
  return switch (_mysqlTypePrefix.stringMatch(physicalType.toLowerCase())) {
    'char' ||
    'varchar' ||
    'tinytext' ||
    'text' ||
    'mediumtext' ||
    'longtext' ||
    'enum' =>
      'string',
    'tinyint' ||
    'smallint' ||
    'mediumint' ||
    'int' ||
    'integer' ||
    'bigint' =>
      'integer',
    'decimal' || 'numeric' || 'dec' || 'fixed' => 'decimal',
    _ => null,
  };
}

enum _Role {
  measure('measures', '指标', 10),
  dimension('dimensions', '维度', 10),
  filter('filters', '预定义筛选', 10),
  time('time', '时间', 1);

  const _Role(this.key, this.label, this.limit);
  final String key, label;
  final int limit;

  List<Json> entries(Json profile) => this == time && profile[key] is Map
      ? [object(profile[key])]
      : items(profile[key]);

  bool accepts(Json property, [String? aggregation]) {
    final type = property['dataType'];
    return switch (this) {
      measure when aggregation != null && aggregation != 'count' =>
        type == 'integer' || type == 'decimal',
      filter => type == 'string',
      time => type == 'date' || type == 'dateTime',
      _ => true,
    };
  }
}

List<String> _strings(Object? value) =>
    value is List ? value.whereType<String>().toList() : [];

bool _hasMapping(Object? value) => value is String && value.trim().isNotEmpty;

List<Json> _mappedProperties(Json configuration, Object? classId) =>
    items(configuration['properties'])
        .where((property) =>
            property['classId'] == classId &&
            _hasMapping(property['sourceField']))
        .toList();

List<Json> _queryProperties(
    Json configuration, Json subject, List<Json>? mysqlObjects) {
  final properties = _mappedProperties(configuration, subject['id']);
  if (mysqlObjects == null) return properties;
  final source = mysqlObjects
      .where((object) => object['key'] == subject['sourceObject'])
      .firstOrNull;
  final fieldTypes = {
    for (final field in items(source?['fields']))
      field['name']: _mysqlQueryType(field['dataType']),
  };
  return properties
      .where((property) =>
          fieldTypes[property['sourceField']] != null &&
          fieldTypes[property['sourceField']] == property['dataType'])
      .toList();
}

String? ontologyQueryMappingIssue(Json configuration, Json profile) {
  final classId = profile['classId'];
  final hasClass = items(configuration['classes']).any(
      (entry) => entry['id'] == classId && _hasMapping(entry['sourceObject']));
  if (!hasClass) return '查询主体需要关联到数据对象。';

  final properties = {
    for (final property in _mappedProperties(configuration, classId))
      property['id']: property,
  };
  for (final role in _Role.values) {
    for (final entry in role.entries(profile)) {
      final property = properties[entry['propertyId']];
      if (property == null ||
          !role.accepts(property, entry['aggregation'] as String?)) {
        return '${role.label}引用的属性需要属于查询主体，并有相符的类型和字段映射。';
      }
    }
  }
  return null;
}

class OntologyQuerySection extends StatelessWidget {
  const OntologyQuerySection({
    super.key,
    required this.configuration,
    required this.profile,
    required this.hasSource,
    required this.sourceLoading,
    required this.canViewSources,
    required this.published,
    required this.queryReady,
    required this.databaseType,
    required this.sourceObjects,
    required this.onEdit,
    required this.onClear,
  });

  final Json configuration;
  final Json? profile;
  final bool hasSource, sourceLoading, canViewSources;
  final bool published, queryReady;
  final String? databaseType;
  final List<Json> sourceObjects;
  final VoidCallback? onEdit, onClear;

  @override
  Widget build(BuildContext context) {
    final current = profile;
    final mysql = _mysqlQueryProfile(databaseType);
    final sourceSupported = ontologyQuerySupportsTime(databaseType) || mysql;
    final classes = items(configuration['classes']);
    final hasMappedProperties = classes.any((entry) =>
        _hasMapping(entry['sourceObject']) &&
        _queryProperties(configuration, entry, mysql ? sourceObjects : null)
            .isNotEmpty);
    final properties = {
      for (final property in items(configuration['properties']))
        property['id']: property,
    };
    final subject = classes
        .where((entry) => entry['id'] == current?['classId'])
        .firstOrNull;
    final issue = current == null
        ? null
        : ontologyQueryMappingIssue(configuration, current);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OverflowBar(alignment: MainAxisAlignment.spaceBetween, children: [
          Text('查询口径', style: Theme.of(context).textTheme.titleMedium),
          if (onEdit != null || onClear != null)
            Wrap(spacing: 8, children: [
              if (current != null)
                TextButton(onPressed: onClear, child: const Text('清除口径')),
              OutlinedButton(
                onPressed: hasSource && sourceSupported && hasMappedProperties
                    ? onEdit
                    : null,
                child: Text(current == null ? '配置口径' : '编辑口径'),
              ),
            ]),
        ]),
        const Divider(),
        const Text('将版本发布为可查询后，员工仍需获得相应数据集的独立授权。'),
        if (published && !queryReady)
          const EmployeeMessage('当前版本已发布为上下文。要启用查询，请创建新草稿并按「可查询版本」发布。'),
        if (!hasSource)
          const EmployeeMessage('固定数据源 Schema 快照后可以配置查询口径。')
        else if (!canViewSources)
          const EmployeeMessage('配置查询口径需要查看数据源 Schema 的权限。')
        else if (sourceLoading)
          const LinearProgressIndicator()
        else if (databaseType == null)
          const EmployeeMessage('未能读取 Schema 快照的数据库类型。请在数据来源中检查快照。')
        else if (!sourceSupported)
          const EmployeeMessage('查询口径支持 PostgreSQL、MySQL 和 MariaDB 快照。')
        else if (!hasMappedProperties)
          const EmployeeMessage('先为一个概念映射数据对象，并为其属性映射类型相符的查询字段。')
        else if (current == null)
          EmployeeMessage(
              mysql ? '按同一个业务对象定义指标、维度和预定义筛选。' : '按同一个业务对象定义指标、维度、预定义筛选和时间粒度。'),
        if (current != null && !published)
          const EmployeeMessage('保存口径后，在操作栏选择「可查询版本」并运行发布检查。'),
        if (issue != null) EmployeeMessage(issue),
        if (current != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('查询主体 · ${subject?['label'] ?? current['classId']}'),
            subtitle: Text([
              subject?['sourceObject'],
              if (current['timeZone'] case final String timeZone) timeZone,
            ].whereType<String>().join(' · ')),
          ),
          for (final role in _Role.values)
            for (final entry in role.entries(current))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title:
                    Text('${role.label} · ${_entryLabel(entry, properties)}'),
                subtitle: _roleDescription(role, entry),
              ),
        ],
      ],
    );
  }
}

String _entryLabel(Json entry, Map<dynamic, Json> properties) =>
    '${properties[entry['propertyId']]?['label'] ?? entry['propertyId']}';

Text? _roleDescription(_Role role, Json entry) => switch (role) {
      _Role.measure =>
        Text(_aggregations[entry['aggregation']] ?? '${entry['aggregation']}'),
      _Role.dimension => null,
      _Role.filter => Text(
          items(entry['values']).map((item) => '${item['label']}').join('、')),
      _Role.time => Text(_strings(entry['grains'])
          .map((grain) => _grains[grain] ?? grain)
          .join('、')),
    };

class OntologyQueryDialog extends StatefulWidget {
  const OntologyQueryDialog({
    super.key,
    required this.configuration,
    required this.profile,
    required this.supportsTime,
    this.mysqlObjects,
  });

  final Json configuration;
  final Json? profile;
  final bool supportsTime;
  final List<Json>? mysqlObjects;

  @override
  State<OntologyQueryDialog> createState() => _OntologyQueryDialogState();
}

class _OntologyQueryDialogState extends State<OntologyQueryDialog> {
  final _form = GlobalKey<FormState>();
  final _subjectField = GlobalKey<FormFieldState<String>>();
  late String? _classId = widget.profile?['classId'] as String?;
  late final _timeZone = TextEditingController(
      text: widget.profile?['timeZone'] as String? ?? 'UTC');
  late final _entries = {
    for (final role in _Role.values)
      role: role == _Role.time && !widget.supportsTime
          ? <Json>[]
          : role.entries(widget.profile ?? {}),
  };
  String? _error;

  Map<String, String> get _classOptions => {
        for (final entry in items(widget.configuration['classes']))
          if (_hasMapping(entry['sourceObject']) &&
              _queryProperties(widget.configuration, entry, widget.mysqlObjects)
                  .isNotEmpty)
            '${entry['id']}': '${entry['label']} · ${entry['sourceObject']}',
      };

  List<Json> get _properties {
    final subject = items(widget.configuration['classes'])
        .where((entry) => entry['id'] == _classId)
        .firstOrNull;
    return subject == null
        ? []
        : _queryProperties(widget.configuration, subject, widget.mysqlObjects);
  }

  @override
  void dispose() {
    _timeZone.dispose();
    super.dispose();
  }

  Future<void> _selectSubject(String? classId) async {
    if (classId == _classId) return;
    final hasEntries = _entries.values.any((entries) => entries.isNotEmpty);
    if (hasEntries) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('更换查询主体？'),
          content: const Text('更换主体将清空当前口径中的指标、维度、筛选和时间设置。'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('更换主体')),
          ],
        ),
      );
      if (!mounted) return;
      if (confirmed != true) {
        _subjectField.currentState?.didChange(_classId);
        return;
      }
    }
    setState(() {
      _classId = classId;
      for (final entries in _entries.values) {
        entries.clear();
      }
      _error = null;
    });
  }

  Future<void> _editEntry(_Role role, [int? index]) async {
    final entries = _entries[role]!;
    final entry = await showDialog<Json>(
      context: context,
      builder: (_) => _QueryRoleDialog(
        role: role,
        properties: _properties.where(role.accepts).toList(),
        entry: index == null ? null : entries[index],
        siblings: [
          for (final (position, other) in entries.indexed)
            if (index != position) other,
        ],
      ),
    );
    if (!mounted || entry == null) return;
    setState(() {
      if (index == null) {
        entries.add(entry);
      } else {
        entries[index] = entry;
      }
      _error = null;
    });
  }

  void _apply() {
    if (!_form.currentState!.validate()) return;
    if (_entries[_Role.measure]!.isEmpty) {
      setState(() => _error = '至少添加一个指标。');
      return;
    }
    final time = _entries[_Role.time]!.firstOrNull;
    final profile = {
      'classId': _classId,
      if (time != null) 'timeZone': _timeZone.text.trim(),
      for (final role in [_Role.measure, _Role.dimension, _Role.filter])
        role.key: _entries[role]!,
      if (time != null) 'time': time,
    };
    final issue = ontologyQueryMappingIssue(widget.configuration, profile);
    if (issue != null) {
      setState(() => _error = issue);
      return;
    }
    Navigator.pop(context, profile);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('配置查询口径'),
        content: SizedBox(
          width: 620,
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _querySelect(
                  '查询主体',
                  _classId,
                  _classOptions,
                  _selectSubject,
                  key: _subjectField,
                ),
                for (final role in _Role.values)
                  if (role != _Role.time || widget.supportsTime)
                    _roleSection(role),
                if (_entries[_Role.time]!.isNotEmpty)
                  TextFormField(
                    controller: _timeZone,
                    decoration: const InputDecoration(
                      labelText: 'IANA 时区',
                      hintText: 'Asia/Shanghai',
                    ),
                    validator: (text) =>
                        text!.trim().isEmpty ? '输入时间分组使用的时区' : null,
                  ),
                if (_error case final message?) EmployeeMessage(message),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(onPressed: _apply, child: const Text('应用口径')),
        ],
      );

  Widget _roleSection(_Role role) {
    final entries = _entries[role]!;
    final properties = {
      for (final property in _properties) property['id']: property
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        OverflowBar(alignment: MainAxisAlignment.spaceBetween, children: [
          Text(role.label, style: Theme.of(context).textTheme.titleSmall),
          TextButton.icon(
            onPressed:
                entries.length < role.limit && _properties.any(role.accepts)
                    ? () => _editEntry(role)
                    : null,
            icon: const Icon(Icons.add, size: 18),
            label: Text('添加${role.label}'),
          ),
        ]),
        for (final (index, entry) in entries.indexed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(_entryLabel(entry, properties)),
            subtitle: _roleDescription(role, entry),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: '编辑${role.label}',
                  onPressed: () => _editEntry(role, index),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: '移除${role.label}',
                  onPressed: () => setState(() {
                    entries.removeAt(index);
                    _error = null;
                  }),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _QueryRoleDialog extends StatefulWidget {
  const _QueryRoleDialog({
    required this.role,
    required this.properties,
    required this.entry,
    required this.siblings,
  });

  final _Role role;
  final List<Json> properties, siblings;
  final Json? entry;

  @override
  State<_QueryRoleDialog> createState() => _QueryRoleDialogState();
}

class _QueryRoleDialogState extends State<_QueryRoleDialog> {
  final _form = GlobalKey<FormState>();
  late String? _propertyId = widget.entry?['propertyId'] as String?;
  late String? _aggregation = widget.entry?['aggregation'] as String?;
  late final _selectedGrains = _strings(widget.entry?['grains']).toSet();
  late final _values = items(widget.entry?['values']);
  String? _error;

  Json? get _property => widget.properties
      .where((property) => property['id'] == _propertyId)
      .firstOrNull;

  void _apply() {
    if (!_form.currentState!.validate()) return;
    final role = widget.role;
    final duplicate = widget.siblings.any((other) =>
        other['propertyId'] == _propertyId &&
        (role != _Role.measure || other['aggregation'] == _aggregation));
    final message = switch (role) {
      _ when duplicate => '该口径项已存在。',
      _Role.time when _selectedGrains.isEmpty => '至少选择一个时间粒度。',
      _Role.filter when _values.isEmpty => '至少添加一个允许筛选的值。',
      _ => null,
    };
    if (message != null) {
      setState(() => _error = message);
      return;
    }
    Navigator.pop(context, {
      'propertyId': _propertyId,
      if (role == _Role.measure) 'aggregation': _aggregation,
      if (role == _Role.filter) 'values': _values,
      if (role == _Role.time)
        'grains': _grains.keys.where(_selectedGrains.contains).toList(),
    });
  }

  Future<void> _editValue([int? index]) async {
    final otherValues = [
      for (final (position, value) in _values.indexed)
        if (position != index) value,
    ];
    final entry = await showDialog<Json>(
      context: context,
      builder: (_) => _FilterValueDialog(
        value: index == null ? null : _values[index],
        existingLabels: [
          ...otherValues,
          for (final filter in widget.siblings) ...items(filter['values']),
        ].map((item) => item['label'].toString().toLowerCase()).toSet(),
        existingValues:
            otherValues.map((item) => item['value'].toString()).toSet(),
      ),
    );
    if (!mounted || entry == null) return;
    setState(() {
      if (index == null) {
        _values.add(entry);
      } else {
        _values[index] = entry;
      }
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.role;
    final property = _property;
    final aggregationOptions = {
      for (final option in _aggregations.entries)
        if (property != null && role.accepts(property, option.key))
          option.key: option.value,
    };
    return AlertDialog(
      scrollable: true,
      title: Text('${widget.entry == null ? '添加' : '编辑'}${role.label}'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _querySelect('映射属性', _propertyId, {
                for (final property in widget.properties)
                  '${property['id']}':
                      '${property['label']} · ${property['sourceField']}'
                          ' · ${ontologyDataTypes[property['dataType']] ?? property['dataType']}',
              }, (value) {
                setState(() {
                  _propertyId = value;
                  if (_property case final property?) {
                    if (!role.accepts(property, _aggregation)) {
                      _aggregation = null;
                    }
                  }
                  _error = null;
                });
              }),
              if (role == _Role.measure)
                _querySelect('聚合方式', _aggregation, aggregationOptions,
                    (value) => setState(() => _aggregation = value),
                    key: ValueKey((_propertyId, _aggregation))),
              if (role == _Role.time) ...[
                const SizedBox(height: 12),
                const Text('允许的时间粒度'),
                Wrap(spacing: 8, children: [
                  for (final grain in _grains.entries)
                    FilterChip(
                      selected: _selectedGrains.contains(grain.key),
                      label: Text(grain.value),
                      onSelected: (selected) => setState(() {
                        selected
                            ? _selectedGrains.add(grain.key)
                            : _selectedGrains.remove(grain.key);
                        _error = null;
                      }),
                    ),
                ]),
              ],
              if (role == _Role.filter) ...[
                TextButton.icon(
                  onPressed: _values.length < 50 ? _editValue : null,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('添加筛选值'),
                ),
                for (final (index, value) in _values.indexed)
                  ListTile(
                    dense: true,
                    title: Text('${value['label']}'),
                    subtitle: Text('${value['value']}'),
                    onTap: () => _editValue(index),
                    trailing: IconButton(
                      tooltip: '移除筛选值',
                      onPressed: () => setState(() => _values.removeAt(index)),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                  ),
              ],
              if (_error case final message?) EmployeeMessage(message),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('取消')),
        FilledButton(onPressed: _apply, child: const Text('确认口径项')),
      ],
    );
  }
}

class _FilterValueDialog extends StatefulWidget {
  const _FilterValueDialog({
    required this.value,
    required this.existingLabels,
    required this.existingValues,
  });

  final Json? value;
  final Set<String> existingLabels, existingValues;

  @override
  State<_FilterValueDialog> createState() => _FilterValueDialogState();
}

class _FilterValueDialogState extends State<_FilterValueDialog> {
  final _form = GlobalKey<FormState>();
  late final _label =
      TextEditingController(text: widget.value?['label'] as String?);
  late final _value =
      TextEditingController(text: widget.value?['value'] as String?);

  @override
  void dispose() {
    _label.dispose();
    _value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('筛选值'),
        content: SizedBox(
          width: 390,
          child: Form(
            key: _form,
            child: Column(
              children: [
                TextFormField(
                  controller: _label,
                  decoration: const InputDecoration(labelText: '显示名称'),
                  maxLength: 100,
                  validator: (value) {
                    final label = value!.trim().toLowerCase();
                    if (label.isEmpty) return '请输入显示名称';
                    return widget.existingLabels.contains(label)
                        ? '该显示名称已被使用'
                        : null;
                  },
                ),
                TextFormField(
                  controller: _value,
                  decoration: const InputDecoration(labelText: '精确匹配值'),
                  maxLength: 200,
                  validator: (value) {
                    if (value!.trim().isEmpty) return '请输入精确匹配值';
                    return widget.existingValues.contains(value)
                        ? '该字段已配置这个值'
                        : null;
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
            onPressed: () {
              if (!_form.currentState!.validate()) return;
              Navigator.pop(
                  context, {'label': _label.text.trim(), 'value': _value.text});
            },
            child: const Text('确认筛选值'),
          ),
        ],
      );
}

Widget _querySelect(
  String label,
  String? value,
  Map<String, String> options,
  ValueChanged<String?> onChanged, {
  Key? key,
}) =>
    DropdownButtonFormField<String>(
      key: key,
      initialValue: options.containsKey(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final option in options.entries)
          DropdownMenuItem(
            value: option.key,
            child: Text(option.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: options.isEmpty ? null : onChanged,
      validator: (_) => options.containsKey(value) ? null : '请选择$label',
    );
