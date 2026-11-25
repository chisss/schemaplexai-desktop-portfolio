import 'package:flutter/material.dart';
import '../enterprise_controller.dart';
import 'workspace_components.dart';

enum WorkspaceSection {
  start('开始工作', Icons.space_dashboard_outlined),
  tasks('我的任务', Icons.task_alt_outlined),
  operations('本地操作', Icons.terminal_outlined),
  artifacts('工作产物', Icons.inventory_2_outlined),
  device('个人与设备', Icons.tune_outlined);

  const WorkspaceSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

class WorkspaceShell extends StatelessWidget {
  const WorkspaceShell(
      {super.key,
      required this.controller,
      required this.section,
      required this.onSection,
      required this.onNewTask,
      required this.child});
  final EnterpriseController controller;
  final WorkspaceSection section;
  final ValueChanged<WorkspaceSection> onSection;
  final VoidCallback onNewTask;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final narrow = constraints.maxWidth < 900;
        return Scaffold(
          drawer:
              narrow ? Drawer(child: _navigation(context, drawer: true)) : null,
          body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!narrow) SizedBox(width: 224, child: _navigation(context)),
            if (!narrow) const VerticalDivider(width: 1),
            Expanded(
                child: Column(children: [
              _header(context, narrow),
              const Divider(height: 1),
              if (controller.error != null)
                WorkspaceNotice(
                    message: controller.error!, onRetry: controller.reloadHistory),
              if (controller.localError != null)
                WorkspaceNotice(message: controller.localError!),
              Expanded(child: child),
            ])),
            if (constraints.maxWidth >= 1280 &&
                section != WorkspaceSection.device) ...[
              const VerticalDivider(width: 1),
              SizedBox(width: 272, child: _inspector(context)),
            ],
          ]),
        );
      });

  Widget _header(BuildContext context, bool narrow) => Container(
        color: Theme.of(context).colorScheme.surface,
        padding:
            EdgeInsets.symmetric(horizontal: narrow ? 8 : 24, vertical: 12),
        child: Row(children: [
          if (narrow)
            Builder(
                builder: (context) => IconButton(
                      key: const Key('workspaceMenu'),
                      tooltip: '打开导航',
                      icon: const Icon(Icons.menu),
                      onPressed: () => Scaffold.of(context).openDrawer(),
                    )),
          Expanded(
              child: Text(section.label,
                  style: Theme.of(context).textTheme.titleLarge)),
          IconButton(
              tooltip: '同步任务状态',
              onPressed: controller.observing ? null : controller.refresh,
              icon: const Icon(Icons.sync_outlined)),
          if (section == WorkspaceSection.start ||
              section == WorkspaceSection.tasks)
            SizedBox(
                width: narrow ? 176 : 216,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('agent-${controller.selectedAgent?.id}'),
                  initialValue: controller.selectedAgent?.id,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: '使用 Agent', isDense: true),
                  items: controller.agents
                      .map((agent) => DropdownMenuItem(
                          value: agent.id,
                          child: Text(agent.name,
                              overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: controller.sending
                      ? null
                      : (id) {
                          if (id != null) {
                            controller.chooseAgent(controller.agents
                                .firstWhere((a) => a.id == id));
                          }
                        },
                )),
        ]),
      );

  Widget _navigation(BuildContext context, {bool drawer = false}) {
    final scheme = Theme.of(context).colorScheme;
    void navigate(WorkspaceSection value) {
      if (drawer) Navigator.pop(context);
      onSection(value);
    }

    return Material(
        color: scheme.surfaceContainerLow,
        child: SafeArea(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 16, 24),
                  child: Row(children: [
                    Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(10)),
                        child: Icon(Icons.hub_outlined,
                            color: scheme.onPrimary, size: 22)),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text('SchemaPlex',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium),
                          Text('企业工作台',
                              style: Theme.of(context).textTheme.bodySmall),
                        ])),
                  ])),
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: FilledButton.icon(
                      key: const Key('newTask'),
                      onPressed: () {
                        if (drawer) Navigator.pop(context);
                        onNewTask();
                      },
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('新建任务'))),
              const SizedBox(height: 24),
              Expanded(
                  child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      children: [
                    for (final item in WorkspaceSection.values
                        .where((s) => s != WorkspaceSection.device))
                      Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: ListTile(
                            key: Key('nav-${item.name}'),
                            selected: item == section,
                            leading: Icon(item.icon, size: 20),
                            title: Text(item.label),
                            trailing: item == WorkspaceSection.operations &&
                                    controller.pendingTools.isNotEmpty
                                ? Badge(
                                    label: Text(
                                        '${controller.pendingTools.length}'))
                                : null,
                            onTap: () => navigate(item),
                          )),
                  ])),
              const Divider(height: 1),
              ListTile(
                  key: const Key('nav-device'),
                  selected: section == WorkspaceSection.device,
                  leading: const Icon(Icons.tune_outlined, size: 20),
                  title: const Text('个人与设备'),
                  onTap: () => navigate(WorkspaceSection.device)),
              Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(controller.session?.displayName ?? '',
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 4),
                        Row(children: [
                          Icon(Icons.circle, size: 7, color: scheme.primary),
                          const SizedBox(width: 6),
                          Text('企业已连接',
                              style: Theme.of(context).textTheme.bodySmall)
                        ]),
                      ])),
            ])));
  }

  Widget _inspector(BuildContext context) {
    final task = controller.selectedTask;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('工作上下文', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 24),
      Text('当前任务', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      Text(task?.prompt ?? '从一个目标开始',
          maxLines: 4, overflow: TextOverflow.ellipsis),
      if (task != null) ...[
        const SizedBox(height: 12),
        TaskStatusBadge(status: task.status),
        const SizedBox(height: 12),
        TextButton(
            onPressed: () => onSection(WorkspaceSection.tasks),
            child: const Text('查看任务详情')),
      ],
      const Divider(height: 40),
      Text('本机工作目录', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      Text(controller.workspacePath ?? '未授权 · 可直接进行云端任务',
          style: Theme.of(context).textTheme.bodyMedium),
      const SizedBox(height: 8),
      OutlinedButton.icon(
          onPressed: () => onSection(WorkspaceSection.device),
          icon: const Icon(Icons.folder_open_outlined, size: 18),
          label: const Text('管理目录授权')),
      const Divider(height: 40),
      Text('待处理操作', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      Text('${controller.pendingTools.length} 项等待本次确认'),
      TextButton(
          onPressed: () => onSection(WorkspaceSection.operations),
          child: const Text('查看本地操作')),
    ]);
  }
}
