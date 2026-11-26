import 'package:flutter/material.dart';

import 'employee_api.dart';

enum OntologyTermKind {
  concept('classes', '概念', Icons.hub_outlined),
  property('properties', '属性', Icons.list_alt_outlined),
  relationship('relationships', '关系', Icons.account_tree_outlined);

  const OntologyTermKind(this.key, this.label, this.icon);
  final String key, label;
  final IconData icon;
}

const ontologyDataTypes = {
  'string': '文本',
  'integer': '整数',
  'decimal': '小数',
  'boolean': '布尔值',
  'date': '日期',
  'dateTime': '日期时间',
};

const _relationshipTypes = {
  'RELATION': '普通关系',
  'SUBCLASS': '继承（子类 → 父类）',
};

class OntologyTermDialog extends StatefulWidget {
  const OntologyTermDialog({
    super.key,
    required this.kind,
    required this.entry,
    required this.classes,
    required this.objects,
  });

  final OntologyTermKind kind;
  final Json? entry;
  final List<Json> classes, objects;

  @override
  State<OntologyTermDialog> createState() => _OntologyTermDialogState();
}

class _OntologyTermDialogState extends State<OntologyTermDialog> {
  final _form = GlobalKey<FormState>();
  late final _name =
      TextEditingController(text: widget.entry?['name'] as String?);
  late final _label =
      TextEditingController(text: widget.entry?['label'] as String?);
  late final _description =
      TextEditingController(text: widget.entry?['description'] as String?);
  late String? _sourceObject = widget.entry?['sourceObject'] as String?;
  late String? _sourceField = widget.entry?['sourceField'] as String?;
  late String? _classId = widget.entry?['classId'] as String?;
  late String? _fromClass = widget.entry?['fromClassId'] as String?;
  late String? _toClass = widget.entry?['toClassId'] as String?;
  late String _dataType = widget.entry?['dataType'] as String? ?? 'string';
  late String _relationKind = widget.entry?['kind'] as String? ?? 'RELATION';
  late bool _required = widget.entry?['required'] == true;

  @override
  void dispose() {
    _name.dispose();
    _label.dispose();
    _description.dispose();
    super.dispose();
  }

  Map<String, String> get _classOptions => {
        for (final entry in widget.classes)
          '${entry['id']}': '${entry['label']}（${entry['name']}）',
      };

  Map<String, String> get _fieldOptions {
    final owner =
        widget.classes.where((entry) => entry['id'] == _classId).firstOrNull;
    final source = widget.objects
        .where((entry) => entry['key'] == owner?['sourceObject'])
        .firstOrNull;
    return {
      for (final field in items(source?['fields']))
        '${field['name']}': '${field['name']} · ${field['dataType']}',
    };
  }

  void _apply() {
    if (!_form.currentState!.validate()) return;
    final name = _name.text.trim(), label = _label.text.trim();
    final description = _description.text.trim();
    final json = <String, dynamic>{
      'id': widget.entry?['id'] ?? 'n${requestId().substring(0, 20)}',
      'name': name,
      'label': label,
      ...switch (widget.kind) {
        OntologyTermKind.concept => {
            if (description.isNotEmpty) 'description': description,
            if (_sourceObject != null) 'sourceObject': _sourceObject,
          },
        OntologyTermKind.property => {
            'classId': _classId,
            'dataType': _dataType,
            'required': _required,
            if (_sourceField != null) 'sourceField': _sourceField,
          },
        OntologyTermKind.relationship => {
            'fromClassId': _fromClass,
            'toClassId': _toClass,
            'kind': _relationKind,
          },
      },
    };
    Navigator.pop(context, json);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title:
            Text('${widget.entry == null ? '新增' : '编辑'}${widget.kind.label}'),
        content: SizedBox(
          width: 500,
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _label,
                  autofocus: true,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: '业务名称'),
                  validator: (value) => value!.trim().isEmpty ? '输入业务名称' : null,
                ),
                TextFormField(
                  controller: _name,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: '技术名称',
                    hintText: '例如 SupportTicket',
                  ),
                  validator: (value) => value!.trim().isEmpty ? '输入技术名称' : null,
                ),
                ...switch (widget.kind) {
                  OntologyTermKind.concept => _conceptFields(),
                  OntologyTermKind.property => _propertyFields(),
                  OntologyTermKind.relationship => _relationshipFields(),
                },
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(onPressed: _apply, child: const Text('确认编辑')),
        ],
      );

  List<Widget> _conceptFields() => [
        TextFormField(
          controller: _description,
          maxLines: 3,
          maxLength: 1000,
          decoration: const InputDecoration(labelText: '业务说明（可选）'),
        ),
        if (widget.objects.isNotEmpty || _sourceObject != null)
          _select(
            label: '映射到数据对象',
            value: _sourceObject,
            options: {
              for (final entry in widget.objects)
                '${entry['key']}': '${entry['key']}',
            },
            onChanged: (value) => setState(() => _sourceObject = value),
            optional: true,
          ),
      ];

  List<Widget> _propertyFields() => [
        _select(
          label: '所属概念',
          value: _classId,
          options: _classOptions,
          onChanged: (value) => setState(() {
            _classId = value;
            _sourceField = null;
          }),
        ),
        _select(
          label: '数据类型',
          value: _dataType,
          options: ontologyDataTypes,
          onChanged: (value) => setState(() => _dataType = value!),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('必填属性'),
          subtitle: const Text('生成 SHACL 最小数量约束'),
          value: _required,
          onChanged: (value) => setState(() => _required = value),
        ),
        if (_fieldOptions.isNotEmpty || _sourceField != null)
          _select(
            key: ValueKey(_classId),
            label: '映射到所属对象的字段',
            value: _sourceField,
            options: _fieldOptions,
            onChanged: (value) => setState(() => _sourceField = value),
            optional: true,
          ),
      ];

  List<Widget> _relationshipFields() => [
        _select(
          label: '关系类型',
          value: _relationKind,
          options: _relationshipTypes,
          onChanged: (value) => setState(() => _relationKind = value!),
        ),
        _select(
          label: _relationKind == 'SUBCLASS' ? '子类' : '起点概念',
          value: _fromClass,
          options: _classOptions,
          onChanged: (value) => setState(() => _fromClass = value),
        ),
        _select(
          label: _relationKind == 'SUBCLASS' ? '父类' : '终点概念',
          value: _toClass,
          options: _classOptions,
          onChanged: (value) => setState(() => _toClass = value),
          validator: (value) =>
              _relationKind == 'SUBCLASS' && value == _fromClass
                  ? '请选择与子类不同的父类'
                  : null,
        ),
      ];

  Widget _select({
    Key? key,
    required String label,
    required String? value,
    required Map<String, String> options,
    required ValueChanged<String?> onChanged,
    bool optional = false,
    FormFieldValidator<String>? validator,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          key: key,
          initialValue: value ?? (optional ? '' : null),
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [
            if (optional) const DropdownMenuItem(value: '', child: Text('不绑定')),
            if (value != null && !options.containsKey(value))
              DropdownMenuItem(
                value: value,
                child: Text('$value（当前快照未加载或已变更）',
                    overflow: TextOverflow.ellipsis),
              ),
            for (final option in options.entries)
              DropdownMenuItem(
                value: option.key,
                child: Text(option.value, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (selection) =>
              onChanged(selection == '' ? null : selection),
          validator: (selection) => !optional && selection == null
              ? '请选择$label'
              : validator?.call(selection),
        ),
      );
}
