import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../artifact_view.dart';
import '../enterprise_controller.dart';
import 'workspace_components.dart';

class StartWorkView extends StatelessWidget {
  const StartWorkView(
      {super.key, required this.controller, required this.onSuggestion});
  final EnterpriseController controller;
  final ValueChanged<String> onSuggestion;
  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(32), children: [
        const SizedBox(height: 32),
        Text('今天，一起完成什么？', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 16),
        Text(
            controller.selectedAgent?.description.isNotEmpty == true
                ? controller.selectedAgent!.description
                : '选择企业 Agent，描述目标，从想法走向交付。',
            style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 32),
        if (controller.agents.isEmpty)
          const WorkspaceEmpty(
              icon: Icons.smart_toy_outlined,
              title: '当前没有可用 Agent',
              message: '请联系企业管理员配置并授权 Agent。')
        else ...[
          Text('从这些工作开始', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 16),
          LayoutBuilder(
              builder: (context, constraints) =>
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    for (final suggestion in const [
                      (
                        Icons.code_outlined,
                        '开发与测试',
                        '协助开发与测试',
                        '梳理代码问题，制定修改与验证步骤'
                      ),
                      (
                        Icons.assignment_outlined,
                        '需求与计划',
                        '整理需求与计划',
                        '明确目标、拆解任务和交付内容'
                      ),
                      (
                        Icons.insights_outlined,
                        '分析与洞察',
                        '分析业务数据',
                        '结合企业信息，提炼结论与建议'
                      ),
                      (
                        Icons.description_outlined,
                        '文档与内容',
                        '起草文档与内容',
                        '整理素材，形成可继续加工的初稿'
                      ),
                    ])
                      SizedBox(
                          width: constraints.maxWidth < 550
                              ? constraints.maxWidth
                              : (constraints.maxWidth - 12) / 2,
                          child: Card(
                              child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => onSuggestion(suggestion.$3),
                                  child: Padding(
                                      padding: const EdgeInsets.all(20),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Icon(suggestion.$1,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .primary,
                                                size: 22),
                                            const SizedBox(height: 16),
                                            Text(suggestion.$2,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium),
                                            const SizedBox(height: 6),
                                            Text(suggestion.$4,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall),
                                          ]))))),
                  ])),
          const SizedBox(height: 24),
          Text('工作建议仅填入输入框，实际能力由所选 Agent 的企业授权决定。',
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ]);
}

class TaskBrowser extends StatefulWidget {
  const TaskBrowser(
      {super.key, required this.controller, required this.onSelect});
  final EnterpriseController controller;
  final ValueChanged<EnterpriseTask> onSelect;
  @override
  State<TaskBrowser> createState() => _TaskBrowserState();
}

class _TaskBrowserState extends State<TaskBrowser> {
  String _query = '';
  String _filter = '全部';
  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final tasks = controller.tasks.where((task) {
      final matches =
          '${task.prompt} ${task.agent.name} ${task.receipt.executionId}'
              .toLowerCase()
              .contains(_query.toLowerCase());
      return matches &&
          switch (_filter) {
            '进行中' => task.running,
            '已结束' => task.executionStatus.terminal,
            '需处理' =>
              task.executionStatus.waiting || task.pendingApproval != null,
            _ => true,
          };
    }).toList();
    return ListView(padding: const EdgeInsets.all(24), children: [
      Text('继续你的工作', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      Text('搜索已加载任务；每个 Agent 最近 100 条，切换 Agent 可加载对应历史。',
          style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 20),
      TextField(
          key: const Key('taskSearch'),
          onChanged: (value) => setState(() => _query = value),
          decoration: const InputDecoration(
              hintText: '搜索任务、Agent 或执行编号', prefixIcon: Icon(Icons.search))),
      const SizedBox(height: 12),
      Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final filter in ['全部', '进行中', '需处理', '已结束'])
              ChoiceChip(
                  label: Text(filter),
                  selected: filter == _filter,
                  onSelected: (_) => setState(() => _filter = filter)),
            TextButton.icon(
                key: const Key('reloadHistory'),
                onPressed:
                    controller.loadingHistory ? null : controller.reloadHistory,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(controller.loadingHistory ? '加载中…' : '重载历史')),
          ]),
      const SizedBox(height: 20),
      if (tasks.isEmpty)
        WorkspaceEmpty(
            icon: Icons.task_alt_outlined,
            title: controller.tasks.isEmpty ? '还没有任务' : '没有匹配的任务',
            message: controller.tasks.isEmpty
                ? '开始一项新工作，执行状态与交付内容会显示在这里。'
                : '试试其他关键词或状态，搜索范围为已加载记录。'),
      for (final task in tasks)
        Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
                child: ListTile(
              key: ValueKey('task-${task.receipt.executionId}'),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              title: Text(task.prompt,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(task.agent.name),
                        TaskStatusBadge(status: task.status),
                      ])),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () => widget.onSelect(task),
            ))),
    ]);
  }
}

class TaskDetailView extends StatelessWidget {
  const TaskDetailView(
      {super.key,
      required this.controller,
      required this.task,
      required this.onBack,
      required this.onSave,
      required this.approval});
  final EnterpriseController controller;
  final EnterpriseTask task;
  final VoidCallback onBack;
  final ValueChanged<String> onSave;
  final Widget? approval;

  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(24), children: [
        Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text('全部任务')),
              TaskStatusBadge(status: task.status),
              if (task.running)
                TextButton.icon(
                    onPressed: () => controller.stopTask(task),
                    icon: const Icon(Icons.stop_circle_outlined, size: 18),
                    label: const Text('停止')),
            ]),
        const SizedBox(height: 16),
        WorkspacePanel(
            title: '我的任务',
            icon: Icons.person_outline,
            child: SelectableText(task.prompt)),
        const SizedBox(height: 20),
        if (task.governanceDecision != null) ...[
          WorkspacePanel(
            title: task.governanceDecision!.blocked ? '安全阻断' : '安全复核',
            icon: task.governanceDecision!.blocked
                ? Icons.gpp_bad_outlined
                : Icons.verified_user_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(task.governanceDecision!.message ?? '该操作未通过安全治理检查'),
                const SizedBox(height: 8),
                Wrap(spacing: 12, runSpacing: 8, children: [
                  if (task.governanceDecision!.incidentId != null)
                    SelectableText('事件：${task.governanceDecision!.incidentId}'),
                  SelectableText(
                      '执行状态：${task.governanceDecision!.dispatchStatus ?? 'UNKNOWN'}'),
                  if (task.governanceDecision!.allowedActions.isNotEmpty)
                    Text(
                        '可用动作：${task.governanceDecision!.allowedActions.join(' / ')}'),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
        if (approval != null) ...[approval!, const SizedBox(height: 20)],
        WorkspacePanel(
            title: 'Agent 产出',
            icon: Icons.auto_awesome_outlined,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (task.output.isNotEmpty)
                    SelectableText(task.output,
                        style: const TextStyle(height: 1.7))
                  else
                    Text(task.running
                        ? 'Agent 正在处理任务，执行进展会自动同步。'
                        : '本次任务尚无文本产出。'),
                  if (task.output.isNotEmpty) ...[
                    ArtifactSection(
                        controller: controller, output: task.output),
                    const SizedBox(height: 12),
                    Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
                      TextButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(
                                ClipboardData(text: task.output));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('产出已复制')));
                            }
                          },
                          icon: const Icon(Icons.copy_outlined, size: 17),
                          label: const Text('复制产出')),
                      TextButton.icon(
                          onPressed: () => onSave(task.output),
                          icon: const Icon(Icons.save_alt, size: 17),
                          label: const Text('另存为文件')),
                    ]),
                  ],
                ])),
        const SizedBox(height: 20),
        Card(
            child: ExpansionTile(
          title: Text('执行记录 (${task.logs.length})'),
          subtitle: const Text('来自企业 Server 的可见日志'),
          children: task.logs.isEmpty
              ? [
                  Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(task.loaded ? '当前没有可见日志。' : '正在读取执行记录…'))
                ]
              : task.logs
                  .map((log) => Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                      child: Align(
                          alignment: Alignment.centerLeft,
                          child: SelectableText(
                              '${log['message'] ?? log['content'] ?? log['logContent'] ?? log}'))))
                  .toList(),
        )),
        const SizedBox(height: 16),
        SelectableText('执行编号：${task.receipt.executionId}',
            style: Theme.of(context).textTheme.bodySmall),
      ]);
}
