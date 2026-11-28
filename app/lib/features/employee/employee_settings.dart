import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/desktop_preferences.dart';
import '../enterprise/enterprise_controller.dart';
import '../enterprise/local_approval_mode.dart';
import 'employee_components.dart';

enum _Category {
  general('个人', '常规', Icons.tune_outlined),
  appearance('个人', '外观', Icons.contrast_outlined),
  projects('个人', '项目与导入', Icons.drive_folder_upload_outlined),
  archives('个人', '已归档的聊天', Icons.inventory_2_outlined),
  shortcuts('个人', '键盘快捷键', Icons.keyboard_alt_outlined),
  account('工作空间', '账户与连接', Icons.badge_outlined),
  device('工作空间', '本机权限', Icons.verified_user_outlined),
  catalog('集成', '技能与专家', Icons.extension_outlined),
  git('编码', 'Git', Icons.account_tree_outlined);

  const _Category(this.group, this.label, this.icon);
  final String group, label;
  final IconData icon;
}

class EmployeeSettingsPage extends StatefulWidget {
  const EmployeeSettingsPage({
    super.key,
    required this.controller,
    required this.onAuthorize,
    required this.onImportProject,
    required this.onOpenArchives,
    required this.onReviewGit,
    required this.onLocalOperations,
    required this.onOpenCatalog,
  });

  final EnterpriseController controller;
  final VoidCallback onAuthorize, onImportProject, onOpenArchives, onReviewGit;
  final VoidCallback onLocalOperations, onOpenCatalog;

  @override
  State<EmployeeSettingsPage> createState() => _EmployeeSettingsPageState();
}

class _EmployeeSettingsPageState extends State<EmployeeSettingsPage> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  var _selected = _Category.general;
  var _showDetail = false;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _save(Future<void> update) async {
    try {
      await update;
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  void _select(_Category category) {
    setState(() {
      _selected = category;
      _showDetail = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final preferences = DesktopPreferences.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final sections = _sections(preferences);
        final query = _search.text.trim().toLowerCase();
        final results = {
          for (final entry in sections.entries)
            entry.key: entry.key.label.toLowerCase().contains(query)
                ? entry.value
                : entry.value
                    .map((block) => block.matching(query))
                    .where((block) => block.rows.isNotEmpty)
                    .toList(),
        }..removeWhere((_, blocks) => blocks.isEmpty);
        final categories = results.keys.toList();
        final active =
            results.containsKey(_selected) ? _selected : categories.firstOrNull;
        return CallbackShortcuts(
          bindings: {
            for (final shortcut in [
              const SingleActivator(LogicalKeyboardKey.keyF, meta: true),
              const SingleActivator(LogicalKeyboardKey.keyF, control: true),
            ])
              shortcut: () {
                setState(() => _showDetail = false);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  _searchFocus.requestFocus();
                  _search.selection = TextSelection(
                    baseOffset: 0,
                    extentOffset: _search.text.length,
                  );
                });
              },
          },
          child: Focus(
              autofocus: true,
              child: LayoutBuilder(builder: (context, constraints) {
                final split = constraints.maxWidth >= 740;
                final nav = _navigation(categories, active);
                if (!split && !_showDetail) return nav;
                final detail = active == null
                    ? const Center(child: Text('没有匹配的设置'))
                    : _detail(active, results[active]!, compact: !split);
                if (!split) return detail;
                return Row(children: [
                  SizedBox(
                      width: constraints.maxWidth >= 1100 ? 252 : 218,
                      child: nav),
                  const VerticalDivider(width: 1),
                  Expanded(child: detail),
                ]);
              })),
        );
      },
    );
  }

  Widget _navigation(List<_Category> categories, _Category? active) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
            child: Semantics(
                header: true,
                child: Text('设置', style: theme.textTheme.titleLarge)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(
              controller: _search,
              focusNode: _searchFocus,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (active != null) _select(active);
              },
              decoration: InputDecoration(
                hintText: '搜索设置',
                prefixIcon: const Icon(Icons.search, size: 19),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: '清除搜索',
                        onPressed: () {
                          _search.clear();
                          setState(() {});
                          _searchFocus.requestFocus();
                        },
                        icon: const Icon(Icons.close, size: 16),
                      ),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 20),
              children: [
                for (var i = 0; i < categories.length; i++) ...[
                  if (i == 0 || categories[i].group != categories[i - 1].group)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
                      child: Text(categories[i].group,
                          style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant)),
                    ),
                  ListTile(
                    key: ValueKey('settings-nav-${categories[i].name}'),
                    dense: true,
                    minTileHeight: 38,
                    minLeadingWidth: 20,
                    horizontalTitleGap: 10,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    selected: active == categories[i],
                    leading: Icon(categories[i].icon, size: 18),
                    title: Text(categories[i].label),
                    onTap: () => _select(categories[i]),
                  ),
                ],
                if (categories.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text('试试其他关键词', style: theme.textTheme.bodySmall),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _detail(_Category category, List<_Block> blocks,
      {required bool compact}) {
    final theme = Theme.of(context);
    return ListView(
      key: ValueKey(category),
      padding:
          EdgeInsets.symmetric(horizontal: compact ? 16 : 32, vertical: 22),
      children: [
        Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 770),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (compact)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _showDetail = false),
                      icon: const Icon(Icons.arrow_back, size: 16),
                      label: const Text('返回设置'),
                    ),
                  ),
                const SizedBox(height: 6),
                Semantics(
                    header: true,
                    child: Text(category.label,
                        style: theme.textTheme.headlineMedium)),
                for (final block in blocks) ...[
                  const SizedBox(height: 26),
                  Semantics(
                      header: true,
                      child:
                          Text(block.title, style: theme.textTheme.titleSmall)),
                  const SizedBox(height: 9),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 17),
                      child: Column(children: [
                        for (var i = 0; i < block.rows.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          block.rows[i],
                        ],
                      ]),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Map<_Category, List<_Block>> _sections(DesktopPreferences prefs) {
    final controller = widget.controller;
    final mac = Theme.of(context).platform == TargetPlatform.macOS;
    final modifier = mac ? '⌘' : 'Ctrl';
    final enter = prefs.sendWithEnter ? 'Enter' : '$modifier + Enter';
    final actionStyle = Theme.of(context).textTheme.labelLarge;
    final workspace = controller.workspacePath;
    Widget button(String label, VoidCallback? action, {Key? key}) =>
        OutlinedButton(key: key, onPressed: action, child: Text(label));
    Widget toggle(
            String label, bool value, Future<void> Function(bool) change) =>
        Semantics(
            label: label,
            child: Switch.adaptive(
              value: value,
              onChanged: (next) => _save(change(next)),
            ));
    return {
      _Category.general: [
        _Block('聊天', [
          _Setting('回车发送', '关闭后，按 $modifier + Enter 发送，按 Enter 换行。',
              toggle('回车发送', prefs.sendWithEnter, prefs.setSendWithEnter)),
          _Setting('新会话建议', '在空白会话的输入框上方显示推荐任务。',
              toggle('新会话建议', prefs.showSuggestions, prefs.setShowSuggestions)),
        ]),
        _Block('权限', [
          _Setting(
              '本机操作',
              '管理 Agent 可使用的本机目录，查看操作请求与执行记录。',
              button('管理权限', () {
                _search.clear();
                _select(_Category.device);
              })),
        ]),
      ],
      _Category.appearance: [
        _Block('界面', [
          _Setting(
              '主题',
              '适用于整个桌面工作区。',
              DropdownButton<ThemeMode>(
                value: prefs.themeMode,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(
                      value: ThemeMode.system, child: Text('跟随系统')),
                  DropdownMenuItem(value: ThemeMode.light, child: Text('浅色')),
                  DropdownMenuItem(value: ThemeMode.dark, child: Text('深色')),
                ],
                onChanged: (value) {
                  if (value != null) _save(prefs.setThemeMode(value));
                },
              )),
          _Setting(
            '字体大小',
            '在系统文字大小的基础上调整界面和会话文字。',
            DropdownButton<double>(
              value: prefs.textScale,
              underline: const SizedBox.shrink(),
              items: [
                for (final value in DesktopPreferences.textScales)
                  DropdownMenuItem(
                      value: value, child: Text('${(value * 100).round()}%')),
              ],
              onChanged: (value) {
                if (value != null) _save(prefs.setTextScale(value));
              },
            ),
          ),
        ]),
      ],
      _Category.projects: [
        _Block('本机目录', [
          _Setting('导入本地项目', '选择已有目录，使用目录名创建项目并关联到此设备。',
              button('选择目录', widget.onImportProject)),
        ]),
      ],
      _Category.archives: [
        _Block('聊天记录', [
          _Setting('归档管理', '查看已归档的会话，或将它们恢复到最近列表。',
              button('查看已归档', widget.onOpenArchives)),
        ]),
      ],
      _Category.shortcuts: [
        _Block('工作区', [
          _Setting('新工作任务', null, Text('$modifier + N', style: actionStyle)),
          _Setting('搜索设置', null, Text('$modifier + F', style: actionStyle)),
        ]),
        _Block('输入框', [
          _Setting('发送消息', null, Text(enter, style: actionStyle)),
          _Setting('插入换行', null, Text('Shift + Enter', style: actionStyle)),
        ]),
      ],
      _Category.account: [
        _Block('企业身份', [
          _Setting('当前用户', controller.session?.displayName ?? '未登录'),
          _Setting('企业服务器', controller.serverAddress ?? '尚未连接'),
          _Setting(
              '登录会话',
              '退出后，可以使用其他企业账号连接。',
              button(
                  '退出登录', controller.connected ? controller.disconnect : null,
                  key: const Key('disconnect'))),
        ]),
      ],
      _Category.device: [
        _Block('目录授权', [
          _Setting(
              '本机工作目录',
              workspace ?? '尚未授权本机工作目录',
              button(
                  workspace == null ? '授权工作目录' : '更换目录',
                  controller.canReleaseWorkspace && controller.deviceId != null
                      ? widget.onAuthorize
                      : null)),
          if (workspace != null)
            _Setting(
                '撤销目录授权',
                '后续本机任务需要重新选择并授权目录。',
                button(
                    '撤销授权',
                    controller.canReleaseWorkspace
                        ? controller.revokeWorkspace
                        : null,
                    key: const Key('revokeWorkspace'))),
          if (!controller.canReleaseWorkspace)
            const _Setting('目录正在使用', '运行任务或待处理的本机操作结束后可更改目录。'),
          _Setting(
            '批准模式',
            [
              localApprovalSummary(
                LocalApprovalMode.ask,
                directory: workspace,
                commandIsolationAvailable: controller.supportsAutomaticShell,
              ),
              localApprovalSummary(
                LocalApprovalMode.risk,
                directory: workspace,
                commandIsolationAvailable: controller.supportsAutomaticShell,
              ),
              localApprovalSummary(
                LocalApprovalMode.full,
                directory: workspace,
                commandIsolationAvailable: controller.supportsAutomaticShell,
              ),
            ].join('\n\n'),
          ),
        ]),
        _Block('设备连接', [
          _Setting(
              '本机工具',
              controller.localError ??
                  (controller.deviceId == null
                      ? '等待企业服务器登记此设备。'
                      : '已连接，可接收授权任务的工具请求。')),
          _Setting('操作记录', '查看待确认的请求和本次会话的执行结果。',
              button('查看操作', widget.onLocalOperations)),
        ]),
      ],
      _Category.catalog: [
        _Block('企业能力目录', [
          _Setting('技能与专家', '浏览企业分配的能力，选择技能或启动专家会话。',
              button('打开目录', widget.onOpenCatalog)),
        ]),
      ],
      _Category.git: [
        _Block('代码审阅', [
          _Setting(
              '显示 Git 和 Diff 按钮',
              '在任务和项目工具栏中显示代码审阅入口。',
              toggle('显示 Git 和 Diff 按钮', prefs.showGitActions,
                  prefs.setShowGitActions)),
          _Setting('本机仓库', '查看工作目录的分支、文件状态与未提交的改动。',
              button('打开 Git', widget.onReviewGit)),
        ]),
      ],
    };
  }
}

class _Block {
  const _Block(this.title, this.rows);
  final String title;
  final List<_Setting> rows;

  _Block matching(String query) => title.toLowerCase().contains(query)
      ? this
      : _Block(
          title,
          rows
              .where((row) => '${row.title} ${row.description ?? ''}'
                  .toLowerCase()
                  .contains(query))
              .toList());
}

class _Setting extends StatelessWidget {
  const _Setting(this.title, this.description, [this.control]);
  final String title;
  final String? description;
  final Widget? control;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleSmall),
        if (description != null) ...[
          const SizedBox(height: 4),
          SelectableText(description!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              )),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 15),
      child: LayoutBuilder(builder: (context, constraints) {
        final below = constraints.maxWidth < 370 &&
            control != null &&
            control is! Semantics;
        if (below) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                text,
                const SizedBox(height: 8),
                control!,
              ]);
        }
        return Row(children: [
          Expanded(child: text),
          if (control != null) ...[const SizedBox(width: 12), control!],
        ]);
      }),
    );
  }
}
