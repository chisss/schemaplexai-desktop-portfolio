import 'package:flutter/material.dart';

import 'employee_api.dart';
import 'employee_components.dart';
import 'employee_ontology_binding.dart';
import 'employee_widgets.dart';

class EmployeeWorkbenchPage extends StatefulWidget {
  const EmployeeWorkbenchPage(
      {super.key, required this.api, required this.onOpen});
  final EmployeeApi api;
  final ValueChanged<Json> onOpen;

  @override
  State<EmployeeWorkbenchPage> createState() => _EmployeeWorkbenchPageState();
}

class _EmployeeWorkbenchPageState extends State<EmployeeWorkbenchPage> {
  final _requests = <String, String>{};
  final _busy = <String>{};
  late Future<List<Json>> _templates = _load();
  String _category = '', _keyword = '';
  Future<List<Json>> _load() async =>
      items(await widget.api.get('/desktop/workbench-templates'));

  Future<void> _use(Json template, bool reuse) async {
    final id = keyOf(template);
    if (!_busy.add(id)) return;
    setState(() {});
    final key = '$id:$reuse';
    try {
      final response = await widget.api.post('/desktop/workbenches', {
        'templateId': template['id'],
        'templateVersion': template['version'],
        'reuseExisting': reuse,
        'clientRequestId': _requests.putIfAbsent(key, requestId),
      });
      _requests.remove(key);
      if (mounted) widget.onOpen(response);
    } catch (error) {
      if (mounted) reportError(context, error);
    } finally {
      _busy.remove(id);
      if (mounted) setState(() {});
    }
  }

  Widget _card(Json item) {
    final icon = switch (item['icon']) {
      'code' => Icons.code,
      'project' => Icons.category_outlined,
      'chart' => Icons.show_chart,
      'campaign' => Icons.campaign_outlined,
      'receipt' => Icons.receipt_long_outlined,
      _ => Icons.people_outline,
    };
    final available = item['available'] == true && !_busy.contains(keyOf(item));
    final colors = Theme.of(context).colorScheme;
    return Card(
        child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        DecoratedBox(
            decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(10)),
            child: SizedBox.square(
                dimension: 44,
                child: Icon(icon, color: colors.onPrimaryContainer))),
        const SizedBox(height: 12),
        Text('${item['name']}', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text('${item['welcome']}',
            maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 8),
        Text('${item['category']} · v${item['version']}',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        Wrap(spacing: 4, children: [
          FilledButton(
              onPressed: available ? () => _use(item, true) : null,
              child: const Text('使用工作台')),
          PopupMenuButton<bool>(
              enabled: available,
              tooltip: '工作台选项',
              onSelected: (_) => _use(item, false),
              itemBuilder: (_) => const [
                    PopupMenuItem(value: true, child: Text('另建一个')),
                  ]),
        ]),
        if (item['available'] != true)
          Text('${item['unavailableReason'] ?? '企业尚未配置可用能力'}'),
      ]),
    ));
  }

  Future<void> _edit(Json row, String action, VoidCallback reload) async {
    Json? values;
    if (action == 'name') {
      final name =
          await textDialog(context, '重命名工作台', initial: '${row['name']}');
      if (name != null) values = {'name': name};
    } else if (action == 'archive') {
      if (await confirmAction(context, '归档工作台', '工作台将移出个人列表，关联会话将保留。')) {
        values = {'archived': true};
      }
    } else {
      values = {'pinned': row['pinned'] != true};
    }
    if (values == null || !mounted) return;
    try {
      await widget.api.patch('/desktop/workbenches/${keyOf(row)}', {
        ...values,
        'expectedRevision': row['revision'],
      });
      reload();
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => EmployeeTabs(
        title: '企业工作台',
        labels: const ['工作台目录', '我的工作台'],
        builder: (index) => index == 1
            ? EmployeeList(
                title: '我的工作台',
                search: false,
                empty: '使用模板后，专属工作台会出现在这里。',
                load: (page, _) =>
                    widget.api.get('/desktop/workbenches', {'page': '$page'}),
                tile: (_, row, reload) => ListTile(
                  title: Text('${row['name']}'),
                  subtitle: Text('模板版本 ${row['templateVersion']}'),
                  leading: Icon(row['pinned'] == true
                      ? Icons.push_pin_outlined
                      : Icons.dashboard_outlined),
                  onTap: () => widget.onOpen(row),
                  trailing: PopupMenuButton<String>(
                      onSelected: (action) => _edit(row, action, reload),
                      itemBuilder: (_) => [
                            const PopupMenuItem(
                                value: 'name', child: Text('重命名')),
                            PopupMenuItem(
                                value: 'pin',
                                child: Text(
                                    row['pinned'] == true ? '取消置顶' : '置顶')),
                            const PopupMenuItem(
                                value: 'archive', child: Text('归档')),
                          ]),
                ),
              )
            : FutureBuilder(
                future: _templates,
                builder: (context, snapshot) {
                  final rows = snapshot.data ?? [];
                  final categories =
                      rows.map((row) => '${row['category']}').toSet();
                  final visible = rows
                      .where((row) =>
                          (_category.isEmpty || row['category'] == _category) &&
                          '${row['name']} ${row['welcome']}'
                              .contains(_keyword.trim()))
                      .toList();
                  return EmployeePage(title: '选择一个工作台，开始专属工作', children: [
                    TextField(
                        onChanged: (value) => setState(() => _keyword = value),
                        decoration: const InputDecoration(
                            hintText: '搜索工作台', prefixIcon: Icon(Icons.search))),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final category in ['', ...categories])
                        ChoiceChip(
                            label: Text(category.isEmpty ? '全部分类' : category),
                            selected: _category == category,
                            onSelected: (_) =>
                                setState(() => _category = category)),
                    ]),
                    const SizedBox(height: 16),
                    if (snapshot.connectionState == ConnectionState.waiting)
                      const LinearProgressIndicator(),
                    if (snapshot.hasError)
                      EmployeeMessage('${snapshot.error}',
                          retry: () => setState(() => _templates = _load())),
                    if (snapshot.hasData && visible.isEmpty)
                      EmployeeEmptyState(
                        title: _keyword.trim().isEmpty ? '暂无可选工作台' : '没有匹配工作台',
                        description: _keyword.trim().isEmpty
                            ? '企业尚未配置可用模板。请联系管理员确认工作台能力。'
                            : '清除搜索或切换分类后查看全部模板。',
                        kind: _keyword.trim().isEmpty
                            ? EmployeeEmptyKind.notConfigured
                            : EmployeeEmptyKind.noMatches,
                        actionLabel: _keyword.trim().isEmpty ? null : '清除筛选',
                        onAction: _keyword.trim().isEmpty
                            ? null
                            : () => setState(() {
                                  _keyword = '';
                                  _category = '';
                                }),
                      ),
                    LayoutBuilder(builder: (context, constraints) {
                      final count = ((constraints.maxWidth + 12) / 262)
                          .floor()
                          .clamp(1, 4);
                      final width =
                          (constraints.maxWidth - (count - 1) * 12) / count;
                      return Wrap(spacing: 12, runSpacing: 12, children: [
                        for (final item in visible)
                          SizedBox(width: width, child: _card(item)),
                      ]);
                    }),
                  ]);
                },
              ),
      );
}

class EmployeeCatalogPage extends StatefulWidget {
  const EmployeeCatalogPage({
    super.key,
    required this.api,
    required this.bootstrap,
    required this.onExpert,
    required this.onSkill,
  });
  final EmployeeApi api;
  final Json bootstrap;
  final ValueChanged<Json> onExpert, onSkill;

  @override
  State<EmployeeCatalogPage> createState() => _EmployeeCatalogPageState();
}

class _EmployeeCatalogPageState extends State<EmployeeCatalogPage> {
  String _filter = '';

  Future<void> _create(bool skill, VoidCallback reload) async {
    final form = await showDialog<Json>(
        context: context, builder: (_) => _CapabilityForm(skill: skill));
    if (form == null || !mounted) return;
    try {
      final response =
          await widget.api.post(skill ? '/skills' : '/agents', form);
      final item = object(await widget.api.get(
          '/desktop/catalog/${skill ? 'skills' : 'experts'}/${keyOf(response)}'));
      if (!mounted) return;
      reload();
      _detail(item, skill, offerOntology: !skill);
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  Future<void> _detail(Json summary, bool skill,
      {bool offerOntology = false}) async {
    try {
      final item = object(await widget.api.get(
          '/desktop/catalog/${skill ? 'skills' : 'experts'}/${keyOf(summary)}'));
      if (!mounted) return;
      final systemAgent = item['isSystemAgent'] as bool? ??
          (item['tags'] is List && (item['tags'] as List).contains('system'));
      final canBind = !skill &&
          item['type'] == 'solo' &&
          widget.bootstrap['canCreateExpert'] == true &&
          widget.bootstrap['canViewOntology'] == true &&
          !systemAgent;
      final action = await showDialog<String>(
          context: context,
          builder: (context) => AlertDialog(
                title: Text('${item['name']}'),
                content: SizedBox(
                  width: 420,
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${item['description'] ?? ''}'),
                        const SizedBox(height: 8),
                        Text(item['status'] == 'active' ? '已启用' : '未启用'),
                        if (item['tags'] case final List tags)
                          Text(tags.join(' · ')),
                        if (offerOntology && canBind) ...[
                          const SizedBox(height: 12),
                          const Text('您可以为后续任务选择专家可使用的业务本体。'),
                        ],
                      ]),
                ),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('关闭')),
                  if (canBind)
                    OutlinedButton(
                      onPressed: () => Navigator.pop(context, 'ontology'),
                      child: const Text('管理业务本体'),
                    ),
                  FilledButton(
                      onPressed: item['canUse'] == true
                          ? () => Navigator.pop(context, 'use')
                          : null,
                      child: Text(skill ? '添加到对话' : '开始对话')),
                ],
              ));
      if (action == 'use' && mounted) {
        (skill ? widget.onSkill : widget.onExpert)(item);
      }
      if (action == 'ontology' && mounted) {
        await Navigator.of(context).push<void>(MaterialPageRoute(
          builder: (_) => EmployeeOntologyBindingPage(
            api: widget.api,
            expert: item,
          ),
        ));
      }
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => EmployeeTabs(
        title: '插件·技能·专家',
        labels: const ['插件', '技能', '专家'],
        builder: (index) {
          if (index == 0) {
            return EmployeePage(title: '插件', actions: const [
              Tooltip(
                  message: '待开发',
                  child: FilledButton(onPressed: null, child: Text('新建插件'))),
            ], children: const [
              EmployeeEmptyState(
                title: '插件目录尚未开放',
                description: '当前版本不提供插件安装或运行。你仍可使用已授权的技能与专家完成任务。',
                kind: EmployeeEmptyKind.unavailable,
              )
            ]);
          }
          final skill = index == 1;
          final name = skill ? '技能' : '专家';
          final canCreate =
              widget.bootstrap[skill ? 'canCreateSkill' : 'canCreateExpert'] ==
                  true;
          final filters = skill
              ? {'': '全部', 'builtin': '系统内置', 'custom': '自定义', 'mcp': 'MCP'}
              : {'': '全部', 'solo': '独立专家', 'team': '专家团队'};
          final filter = filters.containsKey(_filter) ? _filter : '';
          return EmployeeList(
            key: ValueKey('$index:$filter'),
            title: name,
            actions: (reload) => [
              DropdownButton<String>(
                value: filter,
                items: filters.entries
                    .map((entry) => DropdownMenuItem(
                        value: entry.key, child: Text(entry.value)))
                    .toList(),
                onChanged: (value) => setState(() => _filter = value ?? ''),
              ),
              Tooltip(
                  message: canCreate ? '新建$name' : '请联系管理员授予管理权限',
                  child: FilledButton.icon(
                    onPressed: canCreate ? () => _create(skill, reload) : null,
                    icon: Icon(canCreate ? Icons.add : Icons.lock_outline),
                    label: Text('新建$name'),
                  )),
            ],
            load: (page, keyword) => widget.api.get(
              '/desktop/catalog/${skill ? 'skills' : 'experts'}',
              {
                'page': '$page',
                'keyword': keyword,
                if (filter.isNotEmpty) (skill ? 'category' : 'type'): filter,
              },
            ),
            tile: (_, item, __) => Card(
                child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: Icon(skill
                  ? Icons.auto_awesome_outlined
                  : item['type'] == 'team'
                      ? Icons.groups_outlined
                      : Icons.person_outline),
              title: Text('${item['name']}'),
              subtitle: Text('${item['description'] ?? ''}',
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: TextButton(
                  onPressed: item['canUse'] == true
                      ? () => (skill ? widget.onSkill : widget.onExpert)(item)
                      : null,
                  child: Text(skill ? '使用' : '开始对话')),
              onTap: () => _detail(item, skill),
            )),
          );
        },
      );
}

class _CapabilityForm extends StatefulWidget {
  const _CapabilityForm({required this.skill});
  final bool skill;
  @override
  State<_CapabilityForm> createState() => _CapabilityFormState();
}

class _CapabilityFormState extends State<_CapabilityForm> {
  final _form = GlobalKey<FormState>();
  String _name = '',
      _code = '',
      _description = '',
      _prompt = '',
      _type = 'solo';

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.skill ? '新建技能' : '新建专家'),
        content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
                child: Form(
                    key: _form,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextFormField(
                            autofocus: true,
                            maxLength: 100,
                            onChanged: (value) => _name = value,
                            validator: (value) =>
                                (value ?? '').trim().isEmpty ? '请输入名称' : null,
                            decoration: const InputDecoration(labelText: '名称')),
                        if (widget.skill)
                          TextFormField(
                              maxLength: 100,
                              onChanged: (value) => _code = value,
                              validator: (value) => RegExp(r'^[a-zA-Z0-9_.-]+$')
                                      .hasMatch(value ?? '')
                                  ? null
                                  : '使用字母、数字、点、短横线或下划线',
                              decoration:
                                  const InputDecoration(labelText: '技能标识')),
                        if (!widget.skill)
                          DropdownButtonFormField<String>(
                              initialValue: _type,
                              decoration:
                                  const InputDecoration(labelText: '专家类型'),
                              items: const [
                                DropdownMenuItem(
                                    value: 'solo', child: Text('独立专家')),
                                DropdownMenuItem(
                                    value: 'team', child: Text('专家团队')),
                              ],
                              onChanged: (value) => _type = value ?? 'solo'),
                        const SizedBox(height: 12),
                        TextFormField(
                            maxLines: 2,
                            onChanged: (value) => _description = value,
                            decoration: const InputDecoration(labelText: '说明')),
                        if (widget.skill) ...[
                          const SizedBox(height: 12),
                          TextFormField(
                              maxLines: 4,
                              onChanged: (value) => _prompt = value,
                              decoration:
                                  const InputDecoration(labelText: '技能指令')),
                        ],
                      ],
                    )))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
              onPressed: () {
                if (!_form.currentState!.validate()) return;
                Navigator.pop(
                    context,
                    widget.skill
                        ? {
                            'name': _code,
                            'displayName': _name.trim(),
                            'description': _description,
                            'skillPrompt': _prompt,
                            'category': 'custom',
                            'initialStatus': 'inactive',
                          }
                        : {
                            'name': _name.trim(),
                            'agentType': _type,
                            'description': _description,
                            'triggerType': 'manual'
                          });
              },
              child: const Text('保存为未启用')),
        ],
      );
}
