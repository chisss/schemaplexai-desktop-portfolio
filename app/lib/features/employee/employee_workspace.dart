import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/desktop_preferences.dart';
import '../enterprise/enterprise_controller.dart';
import '../enterprise/server_api.dart';
import '../enterprise/widgets/device_views.dart';
import 'employee_api.dart';
import 'employee_chat.dart';
import 'employee_components.dart';
import 'employee_git_review.dart';
import 'employee_ontology.dart';
import 'employee_project_path.dart';
import 'employee_settings.dart';
import 'employee_workbench.dart';
import 'employee_services.dart';

class _ProjectFolder extends StatefulWidget {
  const _ProjectFolder({super.key, required this.directory, this.label});
  final Directory directory;
  final String? label;

  @override
  State<_ProjectFolder> createState() => _ProjectFolderState();
}

class _ProjectFolderState extends State<_ProjectFolder> {
  Future<List<FileSystemEntity>>? _entries;

  Future<List<FileSystemEntity>> _read() async {
    final entries = await widget.directory
        .list(followLinks: false)
        .where((entity) =>
            entity.uri.pathSegments.where((part) => part.isNotEmpty).last !=
            '.git')
        .take(501)
        .toList();
    return entries
      ..sort((a, b) =>
          (a is Directory ? 0 : 1).compareTo(b is Directory ? 0 : 1) == 0
              ? a.path.toLowerCase().compareTo(b.path.toLowerCase())
              : a is Directory
                  ? -1
                  : 1);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.label == null) _entries ??= _read();
    final content = FutureBuilder<List<FileSystemEntity>>(
      future: _entries,
      builder: (context, snapshot) {
        if (snapshot.hasError) return const ListTile(title: Text('无法读取此目录'));
        if (!snapshot.hasData) return const LinearProgressIndicator();
        final entries = snapshot.data!;
        return Column(children: [
          for (final entry in entries.take(500))
            if (entry is Directory)
              _ProjectFolder(
                  key: ValueKey(entry.path),
                  directory: entry,
                  label: entry.uri.pathSegments
                      .where((part) => part.isNotEmpty)
                      .last)
            else
              ListTile(
                  dense: true,
                  leading: Icon(
                      entry is Link ? Icons.link : Icons.description_outlined),
                  title: Text(entry.uri.pathSegments.last,
                      overflow: TextOverflow.ellipsis)),
          if (entries.isEmpty) const ListTile(dense: true, title: Text('空目录')),
          if (entries.length > 500)
            const ListTile(dense: true, title: Text('仅显示前 500 项')),
        ]);
      },
    );
    if (widget.label == null) return content;
    return ExpansionTile(
      leading: const Icon(Icons.folder_outlined),
      title: Text(widget.label!),
      tilePadding: const EdgeInsets.only(left: 12),
      childrenPadding: const EdgeInsets.only(left: 12),
      onExpansionChanged: (open) {
        if (open && _entries == null) setState(() => _entries = _read());
      },
      children: [if (_entries != null) content],
    );
  }
}

enum _Section {
  chat('新工作任务', Icons.add_comment_outlined),
  workbenches('企业工作台', Icons.dashboard_outlined),
  schedules('定时任务', Icons.schedule_outlined),
  workflows('企业工作流', Icons.account_tree_outlined),
  catalog('插件·技能·专家', Icons.extension_outlined),
  data('企业数据', Icons.analytics_outlined),
  inbox('审批和通知', Icons.notifications_none_outlined),
  projects('项目', Icons.folder_outlined),
  recent('最近', Icons.history),
  settings('设置', Icons.settings_outlined),
  tools('本机操作', Icons.computer_outlined);

  const _Section(this.title, this.icon);
  final String title;
  final IconData icon;
}

class EmployeeWorkspace extends StatefulWidget {
  const EmployeeWorkspace({
    super.key,
    required this.controller,
    required this.onAuthorize,
    required this.onConfirmTool,
  });

  final EnterpriseController controller;
  final VoidCallback onAuthorize;
  final ValueChanged<LocalToolCall> onConfirmTool;

  @override
  State<EmployeeWorkspace> createState() => _EmployeeWorkspaceState();
}

class _EmployeeWorkspaceState extends State<EmployeeWorkspace> {
  static const _menu = MethodChannel('schemaplex/workspace-menu');
  late final EmployeeApi _api = EmployeeApi(widget.controller.workspaceApi!);
  late final _projectPaths = EmployeeProjectPaths(_api.session);
  final _localDirectories = <String, Future<String?>>{};
  final _shell = GlobalKey<ScaffoldState>();
  late Future<Json> _bootstrap;
  _Section _section = _Section.chat;
  _Section _beforeSettings = _Section.chat;
  bool _showArchives = false;
  ChatDraft _draft = ChatDraft();
  final _drafts = <String, ChatDraft>{};
  final _projectRequests = <(Object?, Object?), String>{};
  List<Json> _projects = [], _recent = [];
  Object? _sidebarError;
  Json? _project;
  Json? _dataConversation;
  Key _dataPageKey = UniqueKey();
  bool _showProjects = true, _showRecent = true, _collapsed = false;
  double _sidebarWidth = 258;
  int _notificationCount = 0, _refreshNumber = 0;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      _menu.setMethodCallHandler((call) async {
        if (!mounted) return;
        if (call.method == 'openSettings') _openSettings();
        if (call.method == 'menuReady') await _notifyMenu(true);
      });
      unawaited(_notifyMenu(true));
    }
    _bootstrap = _loadBootstrap();
    unawaited(_refresh());
    _refreshTimer =
        Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      _menu.setMethodCallHandler(null);
      unawaited(_notifyMenu(false));
    }
    super.dispose();
  }

  Future<void> _notifyMenu(bool available) async {
    try {
      await _menu.invokeMethod<void>('workspaceAvailable', available);
    } on MissingPluginException {
      // 测试宿主或原生菜单初始化前，通过 Flutter 快捷键仍可进入设置。
    }
  }

  Future<Json> _loadBootstrap() async =>
      object(await _api.get('/desktop/bootstrap'));

  Future<void> _refresh() async {
    final request = ++_refreshNumber;
    try {
      final results = await Future.wait([
        _api.get('/employee-projects', {'size': '8'}),
        _api.get('/desktop/conversations', {'size': '24'}),
        _api.get('/in-app-messages/unread-count'),
      ]);
      if (!mounted || request != _refreshNumber) return;
      setState(() {
        _projects = items(results[0]);
        _recent = items(results[1]);
        if (_section == _Section.data && _dataConversation == null) {
          final latest =
              _recent.where((item) => item['type'] == 'data').firstOrNull;
          if (latest != null) {
            _dataConversation = latest;
            _dataPageKey = UniqueKey();
          }
        }
        final count = results[2];
        _notificationCount = count is num ? count.toInt() : 0;
        _sidebarError = null;
      });
    } catch (error) {
      if (mounted && request == _refreshNumber) {
        setState(() => _sidebarError = error);
      }
    }
  }

  void _navigate(_Section section, {bool archived = false}) {
    _shell.currentState?.closeDrawer();
    setState(() {
      _section = section;
      _showArchives = archived;
      _project = null;
      if (section == _Section.data && _dataConversation == null) {
        _dataConversation =
            _recent.where((item) => item['type'] == 'data').firstOrNull;
      }
      if (section == _Section.chat) _draft = ChatDraft();
    });
  }

  void _openSettings() {
    if (_section == _Section.settings) return;
    _shell.currentState?.closeDrawer();
    setState(() {
      _beforeSettings = _section;
      _section = _Section.settings;
    });
  }

  void _closeSettings() => setState(() => _section = _beforeSettings);

  void _chat(ChatDraft draft) {
    _shell.currentState?.closeDrawer();
    setState(() {
      _section = _Section.chat;
      _draft = draft;
    });
  }

  Future<String?> _projectDirectory(String id) {
    return _localDirectories.putIfAbsent(id, () {
      late final Future<String?> reading;
      reading = _projectPaths.read(id).onError<Object>((error, stack) {
        if (_localDirectories[id] == reading) _localDirectories.remove(id);
        Error.throwWithStackTrace(error, stack);
      });
      return reading;
    });
  }

  Future<void> _reviewCode(String? projectId, {required bool diff}) async {
    try {
      final stored = projectId == null
          ? widget.controller.workspacePath
          : await _projectDirectory(projectId);
      if (!mounted) return;
      final directory =
          stored ?? await getDirectoryPath(confirmButtonText: '使用此目录');
      if (!mounted || directory == null) return;
      if (stored == null && projectId != null) {
        await _projectPaths.write(projectId, directory);
        _localDirectories[projectId] = Future.value(directory);
        if (!mounted) return;
        setState(() {});
      }
      await showEmployeeGitReview(context,
          directory: directory, openDiff: diff);
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  Future<void> _browseFiles(String? projectId) async {
    try {
      final stored = projectId == null
          ? widget.controller.workspacePath
          : await _projectDirectory(projectId);
      final picked =
          stored ?? await getDirectoryPath(confirmButtonText: '使用此目录');
      if (!mounted || picked == null) return;
      final directory = await resolveEmployeeProjectDirectory(picked);
      if (stored == null && projectId != null) {
        await _projectPaths.write(projectId, directory);
        _localDirectories[projectId] = Future.value(directory);
      }
      if (!mounted) return;
      setState(() {});
      await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('项目文件'),
                content: SizedBox(
                    width: 620,
                    height: 460,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SelectableText(directory),
                        const Divider(),
                        Expanded(
                            child: ListView(children: [
                          _ProjectFolder(directory: Directory(directory))
                        ])),
                      ],
                    )),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('关闭'))
                ],
              ));
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  Future<void> _openConversation(Json conversation) async {
    if (conversation['type'] == 'data') {
      _shell.currentState?.closeDrawer();
      setState(() {
        _section = _Section.data;
        if (_dataConversation?['id'] != conversation['id']) {
          _dataPageKey = UniqueKey();
        }
        _dataConversation = conversation;
      });
      return;
    }
    try {
      final responses = await Future.wait([
        _api.get('/desktop/conversations/${keyOf(conversation)}'),
        if (conversation['workbenchId'] != null)
          _api.get(
              '/desktop/workbenches/${Uri.encodeComponent('${conversation['workbenchId']}')}'),
      ]);
      if (!mounted) return;
      final record = object(responses.first);
      final id = '${record['id']}';
      final draft = _drafts.putIfAbsent(
          id,
          () => ChatDraft(
                type: '${record['type']}',
                conversation: record,
              ));
      draft.conversation = record;
      draft.workbench = responses.length > 1 ? object(responses[1]) : null;
      _chat(draft);
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  void _showProject(Json project) {
    _shell.currentState?.closeDrawer();
    setState(() {
      _section = _Section.projects;
      _project = project;
    });
  }

  Future<void> _editProject({Json? project, bool importing = false}) async {
    try {
      final directory =
          project == null ? null : await _projectDirectory('${project['id']}');
      if (!mounted) return;
      final form = await showEmployeeProjectForm(context,
          project: project, directory: directory, importing: importing);
      if (form == null || !mounted) return;
      final requestKey = (form.metadata['name'], form.metadata['description']);
      final updated = project == null
          ? await _api.post('/employee-projects', {
              ...form.metadata,
              'clientRequestId':
                  _projectRequests.putIfAbsent(requestKey, requestId),
            })
          : await _api.patch('/employee-projects/${keyOf(project)}', {
              ...form.metadata,
              'expectedRevision': project['revision'],
            });
      if (project == null) _projectRequests.remove(requestKey);
      final id = '${updated['id']}';
      final previous = _localDirectories[id];
      final saved =
          _projectPaths.write(id, form.directory).then((_) => form.directory);
      _localDirectories[id] = saved;
      if (mounted) _showProject(updated);
      unawaited(_refresh());
      try {
        await saved;
      } catch (_) {
        if (_localDirectories[id] == saved) {
          if (previous == null) {
            _localDirectories.remove(id);
          } else {
            _localDirectories[id] = previous;
          }
        }
        if (!mounted) return;
        setState(() {});
        reportError(context, '项目已保存。本机目录未保存，请在项目详情中重新选择。');
      }
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  Future<void> _conversationAction(Json item, String action) async {
    Json? change;
    if (action == 'rename') {
      final title =
          await textDialog(context, '重命名会话', initial: '${item['title']}');
      if (title != null) change = {'title': title};
    } else if (action == 'archive') {
      if (!await confirmAction(context, '归档会话', '归档后可在最近的归档列表中恢复。')) return;
      change = {'archived': true};
    } else if (action == 'restore') {
      change = {'archived': false};
    } else if (action == 'pin') {
      change = {'pinned': item['pinned'] != true};
    } else {
      try {
        final projects =
            items(await _api.get('/employee-projects', {'size': '100'}));
        if (!mounted) return;
        final id = await showDialog<String>(
            context: context,
            builder: (context) => SimpleDialog(
                  title: const Text('移入项目'),
                  children: [
                    for (final project in projects)
                      SimpleDialogOption(
                          onPressed: () =>
                              Navigator.pop(context, '${project['id']}'),
                          child: Text('${project['name']}')),
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(context, ''),
                        child: const Text('移出项目')),
                  ],
                ));
        if (id != null) change = {'projectId': id};
      } catch (error) {
        if (mounted) reportError(context, error);
      }
    }
    if (change == null || !mounted) return;
    try {
      final record = await _api.patch('/desktop/conversations/${keyOf(item)}', {
        ...change,
        'expectedRevision': item['revision'],
      });
      final updatedDraft = _drafts['${record['id']}'];
      if (updatedDraft != null) {
        updatedDraft.conversation = record;
        if (change.containsKey('projectId')) {
          updatedDraft.project = null;
          updatedDraft.local = false;
        }
      }
      if (_draft.conversation?['id'] == record['id'] && mounted) {
        setState(() {
          _draft.conversation = record;
          if (change!.containsKey('projectId')) {
            _draft.project = null;
            _draft.local = false;
          }
        });
      }
      await _refresh();
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  Widget _conversationMenu(Json item, [VoidCallback? reload]) =>
      PopupMenuButton<String>(
        tooltip: '会话操作',
        icon: const Icon(Icons.more_horiz, size: 18),
        onSelected: (action) async {
          await _conversationAction(item, action);
          reload?.call();
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'rename', child: Text('重命名')),
          PopupMenuItem(
              value: 'pin',
              child: Text(item['pinned'] == true ? '取消置顶' : '置顶')),
          const PopupMenuItem(value: 'project', child: Text('移入项目')),
          if (item['archived'] == true)
            const PopupMenuItem(value: 'restore', child: Text('恢复'))
          else
            const PopupMenuItem(value: 'archive', child: Text('归档')),
        ],
      );

  IconData _conversationIcon(Json item) => switch (item['type']) {
        'workbench' => Icons.dashboard_outlined,
        'expert' => Icons.person_outline,
        'data' => Icons.analytics_outlined,
        _ => Icons.chat_bubble_outline,
      };

  Widget _conversationRow(Json item, [VoidCallback? reload]) => ListTile(
        dense: true,
        selected: _section == _Section.chat &&
            _draft.conversation?['id'] == item['id'],
        leading: Icon(
            item['pinned'] == true
                ? Icons.push_pin_outlined
                : _conversationIcon(item),
            size: 17),
        title: Tooltip(
            message: '${item['title']}',
            child: Text('${item['title']}', overflow: TextOverflow.ellipsis)),
        trailing: _conversationMenu(item, reload),
        onTap: () => _openConversation(item),
      );

  Widget _nav(_Section section) => ListTile(
        dense: true,
        minTileHeight: 38,
        selected: _section == section,
        leading: Icon(section.icon, size: 18),
        title: Text(section.title, maxLines: 1),
        trailing: section == _Section.inbox && _notificationCount > 0
            ? Badge(label: Text('$_notificationCount'))
            : null,
        onTap: () => _navigate(section),
      );

  Widget _sidebarGroup(
    String label, {
    required bool expanded,
    required VoidCallback toggle,
    required Widget action,
  }) {
    return Row(children: [
      Expanded(
        child: TextButton.icon(
          onPressed: toggle,
          style: TextButton.styleFrom(
            alignment: Alignment.centerLeft,
            foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          icon: Icon(expanded ? Icons.expand_more : Icons.chevron_right,
              size: 16),
          label: Text(label),
        ),
      ),
      action,
    ]);
  }

  Widget _sidebar() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final user = widget.controller.session?.displayName.trim();
    final displayName = user == null || user.isEmpty ? '当前用户' : user;
    final selectedWorkbench =
        _section == _Section.chat ? _draft.workbench : null;
    return Material(
      color: colors.surfaceContainerLow,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 15, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(5, 2, 0, 15),
                child: Row(children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(11)),
                    child: Icon(Icons.hub_outlined,
                        size: 20, color: colors.onPrimary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('SchemaPlex',
                        style: theme.textTheme.titleMedium,
                        overflow: TextOverflow.ellipsis),
                  ),
                  IconButton(
                    tooltip: '搜索会话',
                    icon: const Icon(Icons.search, size: 19),
                    onPressed: () => _navigate(_Section.recent),
                  ),
                ]),
              ),
              FilledButton.icon(
                onPressed: () => _navigate(_Section.chat),
                style: FilledButton.styleFrom(alignment: Alignment.centerLeft),
                icon: const Icon(Icons.edit_square, size: 17),
                label: const Text('新工作任务'),
              ),
              if (selectedWorkbench != null) ...[
                const SizedBox(height: 6),
                ListTile(
                  dense: true,
                  selected: true,
                  leading:
                      const Icon(Icons.dashboard_customize_outlined, size: 17),
                  title: Text('${selectedWorkbench['name']}',
                      overflow: TextOverflow.ellipsis),
                  trailing: IconButton(
                    tooltip: '退出专属工作台',
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () => _navigate(_Section.chat),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    ..._Section.values.skip(1).take(6).map(_nav),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6, horizontal: 5),
                      child: Divider(height: 1),
                    ),
                    _sidebarGroup(
                      '项目',
                      expanded: _showProjects,
                      toggle: () =>
                          setState(() => _showProjects = !_showProjects),
                      action: PopupMenuButton<String>(
                        tooltip: '添加项目',
                        icon: const Icon(Icons.add, size: 18),
                        onSelected: (value) =>
                            _editProject(importing: value == 'import'),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'new', child: Text('新建项目')),
                          PopupMenuItem(value: 'import', child: Text('导入本地项目')),
                        ],
                      ),
                    ),
                    if (_showProjects) ...[
                      for (final project in _projects.take(4))
                        ListTile(
                          dense: true,
                          minTileHeight: 34,
                          leading: const Icon(Icons.folder_outlined, size: 17),
                          selected: _section == _Section.projects &&
                              _project?['id'] == project['id'],
                          title: Text('${project['name']}',
                              overflow: TextOverflow.ellipsis),
                          onTap: () => _showProject(project),
                        ),
                      ListTile(
                        dense: true,
                        minTileHeight: 34,
                        leading:
                            const Icon(Icons.folder_copy_outlined, size: 17),
                        title: const Text('全部项目'),
                        onTap: () => _navigate(_Section.projects),
                      ),
                    ],
                    const SizedBox(height: 5),
                    _sidebarGroup(
                      '最近',
                      expanded: _showRecent,
                      toggle: () => setState(() => _showRecent = !_showRecent),
                      action: IconButton(
                        tooltip: '查看最近',
                        icon: const Icon(Icons.history, size: 18),
                        onPressed: () => _navigate(_Section.recent),
                      ),
                    ),
                    if (_showRecent) ..._recent.map(_conversationRow),
                    if (_sidebarError != null)
                      EmployeeMessage('侧栏同步失败', retry: _refresh),
                  ],
                ),
              ),
              const Divider(),
              ListTile(
                dense: true,
                minTileHeight: 45,
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  child: Text(displayName.characters.first.toUpperCase(),
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: colors.onPrimaryContainer)),
                ),
                title: Text(displayName, overflow: TextOverflow.ellipsis),
                subtitle: const Text('企业工作空间'),
                trailing: IconButton(
                  tooltip: '设置',
                  icon: const Icon(Icons.settings_outlined, size: 19),
                  onPressed: _openSettings,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recentPage() => EmployeeTabs(
        key: ValueKey(_showArchives),
        title: '最近',
        initialIndex: _showArchives ? 1 : 0,
        labels: const ['会话', '已归档'],
        builder: (index) => EmployeeList(
          key: ValueKey(index),
          title: index == 0 ? '会话' : '已归档',
          load: (page, keyword) async => items(await _api.get(
              '/desktop/conversations', {
            'page': '$page',
            'keyword': keyword,
            'archived': '${index == 1}'
          })),
          tile: (context, item, reload) => _conversationRow(item, reload),
        ),
      );

  Widget _projectsPage() {
    final project = _project;
    if (project != null) {
      return EmployeeProjectDetail(
        key: ValueKey('${project['id']}:${project['revision']}'),
        api: _api,
        project: project,
        directory: _projectDirectory('${project['id']}'),
        onEdit: () => _editProject(project: project),
        onBack: () => _navigate(_Section.projects),
        onNew: () => _chat(ChatDraft(project: project)),
        onReview: (diff) => _reviewCode('${project['id']}', diff: diff),
        onConversation: _openConversation,
        onUpdate: _showProject,
        onActivity: _refresh,
      );
    }
    return EmployeeList(
      title: '项目',
      search: false,
      empty: '新建项目，或关联现有本机目录以开始工作。',
      actions: (_) => [
        OutlinedButton.icon(
            onPressed: () => _editProject(importing: true),
            icon: const Icon(Icons.drive_folder_upload_outlined, size: 18),
            label: const Text('导入本地项目')),
        FilledButton.icon(
            onPressed: _editProject,
            icon: const Icon(Icons.add),
            label: const Text('新建项目'))
      ],
      load: (page, _) async =>
          items(await _api.get('/employee-projects', {'page': '$page'})),
      tile: (_, row, __) => ListTile(
        leading: const Icon(Icons.folder_outlined),
        title: Text('${row['name']}'),
        subtitle: Text('${row['description'] ?? ''}'),
        onTap: () => _showProject(row),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }

  void _showLocalOperations() {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: SizedBox(
          width: 520,
          height: 540,
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) => LocalOperationsView(
              controller: widget.controller,
              onConfirm: widget.onConfirmTool,
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(Json bootstrap) => switch (_section) {
        _Section.chat => EmployeeChat(
            key: ObjectKey(_draft),
            api: _api,
            controller: widget.controller,
            bootstrap: bootstrap,
            draft: _draft,
            directory: _draft.projectId == null
                ? null
                : _projectDirectory(_draft.projectId!),
            onProjectChanged: () => setState(() {}),
            onActivity: () {
              if (_draft.conversation case final record?) {
                _drafts['${record['id']}'] = _draft;
              }
              unawaited(_refresh());
            },
            onTools: _showLocalOperations,
            onConfirmTool: widget.onConfirmTool,
            onContinueInNew: (output) {
              final next = ChatDraft(
                  type: _draft.type,
                  project: _draft.project,
                  expert: _draft.expert,
                  workbench: _draft.workbench);
              next.text = '请基于以下结论继续：\n\n$output';
              _chat(next);
            },
            onAuthorize: widget.onAuthorize,
          ),
        _Section.workbenches => EmployeeWorkbenchPage(
            api: _api,
            onOpen: (workbench) {
              _chat(ChatDraft(type: 'workbench', workbench: workbench));
            }),
        _Section.catalog => EmployeeCatalogPage(
            api: _api,
            bootstrap: bootstrap,
            onExpert: (expert) =>
                _chat(ChatDraft(type: 'expert', expert: expert)),
            onSkill: (skill) {
              if (_draft.conversation != null) {
                _draft.skill = skill;
                _chat(_draft);
              } else {
                _chat(ChatDraft(skill: skill));
              }
            },
          ),
        _Section.schedules => EmployeeSchedulePage(api: _api),
        _Section.workflows =>
          EmployeeWorkflowPage(api: _api, bootstrap: bootstrap),
        _Section.data => EmployeeDataPage(
            key: _dataPageKey,
            api: _api,
            conversation: _dataConversation,
            onConversationCreated: (conversation) {
              _dataConversation = conversation;
            },
            onActivity: _refresh,
            onOpenOntology: bootstrap['canViewOntology'] == false
                ? null
                : () => Navigator.of(context).push<void>(MaterialPageRoute(
                      builder: (_) => EmployeeOntologyPage(
                        api: _api,
                        canManage: bootstrap['canManageOntology'] != false,
                        canPublish: bootstrap['canPublishOntology'] as bool?,
                        canViewSources:
                            bootstrap['canViewOntologySources'] != false,
                        canScanSources:
                            bootstrap['canScanOntologySources'] != false,
                      ),
                    ))),
        _Section.inbox => EmployeeInboxPage(api: _api, onActivity: _refresh),
        _Section.projects => _projectsPage(),
        _Section.recent => _recentPage(),
        _Section.settings => EmployeeSettingsPage(
            controller: widget.controller,
            onAuthorize: widget.onAuthorize,
            onImportProject: () => _editProject(importing: true),
            onOpenArchives: () => _navigate(_Section.recent, archived: true),
            onReviewGit: () => _reviewCode(
                _project?['id']?.toString() ??
                    (_beforeSettings == _Section.chat
                        ? _draft.projectId
                        : null),
                diff: false),
            onLocalOperations: _showLocalOperations,
            onOpenCatalog: () => _navigate(_Section.catalog)),
        _Section.tools => LocalOperationsView(
            controller: widget.controller, onConfirm: widget.onConfirmTool),
      };

  Widget _toolbar(bool narrow) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isChat = _section == _Section.chat;
    final canReview = DesktopPreferences.of(context).showGitActions &&
        (isChat || _project != null);
    final projectId = isChat ? _draft.projectId : _project?['id']?.toString();
    final taskTitle = isChat
        ? (_draft.conversation?['title'] ??
            _draft.workbench?['name'] ??
            _draft.project?['name'])
        : (_project?['name']);
    return Material(
      color: colors.surface,
      child: LayoutBuilder(builder: (context, constraints) {
        final compact = constraints.maxWidth < 620;
        return SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                IconButton(
                  tooltip: '切换侧栏',
                  icon: const Icon(Icons.view_sidebar_outlined, size: 19),
                  onPressed: () => narrow
                      ? _shell.currentState?.openDrawer()
                      : setState(() => _collapsed = !_collapsed),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Row(children: [
                    if (taskTitle != null && !compact) ...[
                      Text(_section.title, style: theme.textTheme.bodySmall),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: Icon(Icons.chevron_right, size: 16),
                      ),
                    ],
                    Flexible(
                      child: Text(
                        '${taskTitle ?? (isChat ? '工作任务' : _section.title)}',
                        style: theme.textTheme.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ]),
                ),
                if (widget.controller.pendingTools.isNotEmpty)
                  _toolbarAction(
                    compact: compact,
                    label: '本机待确认 ${widget.controller.pendingTools.length}',
                    icon: Icons.pending_actions_outlined,
                    action: _showLocalOperations,
                  ),
                if (canReview) ...[
                  const SizedBox(width: 4),
                  _toolbarAction(
                    compact: compact,
                    label: 'Git',
                    icon: Icons.account_tree_outlined,
                    action: () => _reviewCode(projectId, diff: false),
                  ),
                  _toolbarAction(
                    compact: compact,
                    label: 'Diff',
                    icon: Icons.difference_outlined,
                    action: () => _reviewCode(projectId, diff: true),
                  ),
                ],
                if (isChat || projectId != null)
                  _toolbarAction(
                    compact: compact,
                    label: '文件',
                    icon: Icons.folder_copy_outlined,
                    action: () => _browseFiles(projectId),
                  ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _toolbarAction({
    required bool compact,
    required String label,
    required IconData icon,
    required VoidCallback action,
  }) {
    return compact
        ? IconButton(
            tooltip: label, icon: Icon(icon, size: 19), onPressed: action)
        : TextButton.icon(
            onPressed: action, icon: Icon(icon, size: 17), label: Text(label));
  }

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final narrow = constraints.maxWidth < 860;
        final inSettings = _section == _Section.settings;
        final showSidebar = !narrow && !_collapsed && !inSettings;
        return Shortcuts(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.keyN, meta: true): _NewChat(),
            SingleActivator(LogicalKeyboardKey.keyN, control: true): _NewChat(),
            SingleActivator(LogicalKeyboardKey.comma, meta: true):
                _OpenSettings(),
            SingleActivator(LogicalKeyboardKey.comma, control: true):
                _OpenSettings(),
          },
          child: Actions(
              actions: {
                _NewChat: CallbackAction<_NewChat>(
                    onInvoke: (_) => _navigate(_Section.chat)),
                _OpenSettings: CallbackAction<_OpenSettings>(
                    onInvoke: (_) => _openSettings()),
              },
              child: Focus(
                  autofocus: true,
                  child: Scaffold(
                    key: _shell,
                    drawer: narrow && !inSettings
                        ? Drawer(width: 264, child: _sidebar())
                        : null,
                    body: Row(children: [
                      if (showSidebar)
                        SizedBox(width: _sidebarWidth, child: _sidebar()),
                      if (showSidebar)
                        MouseRegion(
                            cursor: SystemMouseCursors.resizeLeftRight,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onHorizontalDragUpdate: (event) => setState(() {
                                _sidebarWidth = (_sidebarWidth + event.delta.dx)
                                    .clamp(240, 320);
                              }),
                              child: const SizedBox(
                                  width: 5, child: VerticalDivider(width: 5)),
                            )),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                            if (inSettings)
                              Material(
                                color: Theme.of(context).colorScheme.surface,
                                child: SizedBox(
                                  height: 46,
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Padding(
                                      padding: const EdgeInsets.only(left: 12),
                                      child: TextButton.icon(
                                        onPressed: _closeSettings,
                                        icon: const Icon(Icons.arrow_back,
                                            size: 17),
                                        label: const Text('返回工作空间'),
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            else
                              _toolbar(narrow),
                            const Divider(height: 1),
                            Expanded(
                                child: FutureBuilder<Json>(
                              future: _bootstrap,
                              builder: (context, snapshot) {
                                if (snapshot.hasError) {
                                  return EmployeeMessage('${snapshot.error}',
                                      retry: () => setState(
                                          () => _bootstrap = _loadBootstrap()));
                                }
                                if (!snapshot.hasData) {
                                  return const Center(
                                      child: CircularProgressIndicator());
                                }
                                return _content(snapshot.data!);
                              },
                            )),
                          ])),
                    ]),
                  ))),
        );
      });
}

class _NewChat extends Intent {
  const _NewChat();
}

class _OpenSettings extends Intent {
  const _OpenSettings();
}

class EmployeeProjectDetail extends StatefulWidget {
  const EmployeeProjectDetail({
    super.key,
    required this.api,
    required this.project,
    required this.directory,
    required this.onEdit,
    required this.onBack,
    required this.onNew,
    required this.onReview,
    required this.onConversation,
    required this.onUpdate,
    required this.onActivity,
  });
  final EmployeeApi api;
  final Json project;
  final Future<String?> directory;
  final VoidCallback onEdit, onBack, onNew, onActivity;
  final ValueChanged<bool> onReview;
  final ValueChanged<Json> onConversation, onUpdate;

  @override
  State<EmployeeProjectDetail> createState() => _EmployeeProjectDetailState();
}

class _EmployeeProjectDetailState extends State<EmployeeProjectDetail> {
  late Future<List<dynamic>> _details = _load();
  String get _path => '/employee-projects/${keyOf(widget.project)}';

  Future<List<dynamic>> _load() => Future.wait([
        widget.api.get('$_path/resources'),
        widget.api.get('/desktop/conversations',
            {'projectId': '${widget.project['id']}', 'size': '100'}),
      ]);

  void _reload() {
    if (mounted) setState(() => _details = _load());
  }

  Future<void> _attachment([Json? row]) async {
    try {
      if (row != null) {
        if (!await confirmAction(
            context, '移除资料关联', '项目会移除该文件引用，原文件及历史会话仍可查阅。')) {
          return;
        }
        await widget.api.delete(
            '$_path/resources/${Uri.encodeComponent('${row['attachmentId']}')}');
      } else {
        final file = await openFile();
        if (file == null) return;
        if (await file.length() > 20 * 1024 * 1024) {
          throw const ServerApiException('附件最大为 20 MiB。');
        }
        final attachment = await widget.api.session
            .uploadWorkspaceAttachment(file.name, await file.readAsBytes());
        await widget.api
            .post('$_path/resources', {'attachmentId': attachment['id']});
      }
      _reload();
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  Future<void> _update(String field, bool value) async {
    if (field == 'archived' &&
        value &&
        !await confirmAction(
          context,
          '归档项目',
          '项目会从左栏移除，关联会话和资料将保留。',
        )) {
      return;
    }
    try {
      final updated = await widget.api.patch(_path, {
        field: value,
        'expectedRevision': widget.project['revision'],
      });
      if (!mounted) return;
      if (field == 'archived' && value) {
        widget.onBack();
      } else {
        widget.onUpdate(updated);
      }
      widget.onActivity();
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _details,
        builder: (context, snapshot) => EmployeePage(
          title: '${widget.project['name']}',
          actions: [
            TextButton(onPressed: widget.onBack, child: const Text('返回项目')),
            TextButton(onPressed: widget.onEdit, child: const Text('编辑')),
            PopupMenuButton<String>(
              tooltip: '项目操作',
              onSelected: (field) =>
                  _update(field, widget.project[field] != true),
              itemBuilder: (_) => [
                PopupMenuItem(
                    value: 'pinned',
                    child:
                        Text(widget.project['pinned'] == true ? '取消置顶' : '置顶')),
                const PopupMenuItem(value: 'archived', child: Text('归档')),
              ],
            ),
            FilledButton(onPressed: widget.onNew, child: const Text('新工作任务')),
          ],
          children: [
            if ('${widget.project['description'] ?? ''}'.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text('${widget.project['description']}'),
              ),
            FutureBuilder<String?>(
              future: widget.directory,
              builder: (context, directory) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    const Icon(Icons.folder_open_outlined, size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('本机项目目录',
                              style: Theme.of(context).textTheme.titleSmall),
                          const SizedBox(height: 2),
                          Text(
                            directory.data ??
                                (directory.hasError
                                    ? '目录读取失败'
                                    : directory.connectionState ==
                                            ConnectionState.done
                                        ? '尚未关联目录'
                                        : '正在读取目录…'),
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (directory.data != null)
                      IconButton(
                        tooltip: '审阅项目改动',
                        onPressed: () => widget.onReview(true),
                        icon: const Icon(Icons.difference_outlined),
                      ),
                    IconButton(
                      tooltip: '更改本机目录',
                      onPressed: widget.onEdit,
                      icon: const Icon(Icons.edit_outlined),
                    ),
                  ]),
                ),
              ),
            ),
            if (snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator(),
            if (snapshot.hasError)
              EmployeeMessage('${snapshot.error}', retry: _reload),
            if (snapshot.hasData) ...[
              const SizedBox(height: 16),
              Text('会话', style: Theme.of(context).textTheme.titleMedium),
              if (items(snapshot.data![1]).isEmpty)
                const EmployeeMessage('暂无项目会话'),
              for (final item in items(snapshot.data![1]))
                ListTile(
                  title: Text('${item['title']}'),
                  leading: const Icon(Icons.chat_bubble_outline),
                  onTap: () => widget.onConversation(item),
                ),
              const Divider(),
              ListTile(
                  title: const Text('资料'),
                  trailing: TextButton.icon(
                    onPressed: _attachment,
                    icon: const Icon(Icons.attach_file),
                    label: const Text('添加资料'),
                  )),
              if (items(snapshot.data![0]).isEmpty)
                const EmployeeMessage('暂无项目资料'),
              for (final row in items(snapshot.data![0]))
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text('${row['name']}'),
                  trailing: IconButton(
                      icon: const Icon(Icons.link_off),
                      tooltip: '移除关联',
                      onPressed: () => _attachment(row)),
                ),
            ],
          ],
        ),
      );
}
