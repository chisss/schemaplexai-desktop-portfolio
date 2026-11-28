import 'package:flutter/material.dart';
import '../artifact_view.dart';
import '../enterprise_controller.dart';
import '../server_api.dart';
import 'workspace_components.dart';

class LocalOperationsView extends StatelessWidget {
  const LocalOperationsView(
      {super.key, required this.controller, required this.onConfirm});
  final EnterpriseController controller;
  final ValueChanged<LocalToolCall> onConfirm;
  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(24), children: [
        Text('本机操作与结果', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
            '这里列出当前设备的待确认请求和本次会话执行结果。'
            '实际自动范围由会话中的批准模式决定，企业风险审批仍然生效。',
            style: Theme.of(context).textTheme.bodyMedium),
        if (controller.employeeWorkspace && controller.localError != null) ...[
          const SizedBox(height: 12),
          WorkspaceNotice(message: controller.localError!),
        ],
        const SizedBox(height: 24),
        if (controller.pendingTools.isEmpty)
          const WorkspaceEmpty(
              icon: Icons.verified_user_outlined,
              title: '没有待确认操作',
              message: 'Agent 请求使用本机文件或程序时，会在这里等待你的确认。'),
        for (final call in controller.pendingTools)
          Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: WorkspacePanel(
                  title: call.toolCode,
                  icon: Icons.terminal_outlined,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('工作目录：${controller.workspacePath ?? '尚未授权'}'),
                        Text('任务：${call.executionId}',
                            style: Theme.of(context).textTheme.bodySmall),
                        const SizedBox(height: 12),
                        ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 144),
                            child: SingleChildScrollView(
                              child: SelectableText(call.arguments.toString(),
                                  style: const TextStyle(
                                      fontFamily: 'monospace', fontSize: 12)),
                            )),
                        const SizedBox(height: 16),
                        Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                                onPressed: controller.isExecuting(call.callId)
                                    ? null
                                    : () => onConfirm(call),
                                icon: const Icon(Icons.preview_outlined,
                                    size: 18),
                                label: Text(controller.isExecuting(call.callId)
                                    ? '正在执行或回传…'
                                    : '查看并确认'))),
                      ]))),
        const SizedBox(height: 16),
        Text('本次会话操作记录', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text('仅保留当前登录会话最近 100 项；企业执行记录以 Server 为准。',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 16),
        if (controller.localOperations.isEmpty) const Text('尚无已处理的本机操作。'),
        for (final operation in controller.localOperations)
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                  child: ExpansionTile(
                leading: Icon(operation.result.success
                    ? Icons.check_circle_outline
                    : Icons.info_outline),
                title: Text(
                    '${operation.call.toolCode} · ${!operation.approved ? '已拒绝' : operation.result.success ? '操作成功' : '操作失败'}'),
                subtitle: Text(
                    '${operation.automatic ? '自动批准' : '用户确认'} · ${operation.delivery}'),
                childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SelectableText(
                      '任务：${operation.call.executionId}\n调用：${operation.call.callId}',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  SelectableText(
                      operation.result.error ?? operation.result.output),
                ],
              ))),
      ]);
}

class DeviceView extends StatelessWidget {
  const DeviceView(
      {super.key, required this.controller, required this.onAuthorize});
  final EnterpriseController controller;
  final VoidCallback onAuthorize;
  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(24), children: [
        Text('你的企业工作空间', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 24),
        WorkspacePanel(
            title: '企业连接',
            icon: Icons.business_outlined,
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('当前身份：${controller.session?.displayName ?? ''}'),
              const SizedBox(height: 12),
              SelectableText('Server：${controller.serverAddress ?? ''}'),
              const SizedBox(height: 12),
              Text(controller.deviceId == null
                  ? '本机工具连接不可用，可继续云端工作。'
                  : '本机工具已连接，等待任务请求。'),
              if (controller.deviceId != null) ...[
                const SizedBox(height: 8),
                SelectableText('设备会话：${controller.deviceId}',
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ])),
        const SizedBox(height: 20),
        WorkspacePanel(
            title: '目录授权',
            icon: Icons.folder_open_outlined,
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SelectableText(controller.workspacePath ?? '尚未授权本机工作目录'),
              const SizedBox(height: 12),
              const Text('目录授权本身不等于工具批准。请在每次任务的输入区选择批准模式：'),
              const SizedBox(height: 6),
              const Text('• 请求批准：每次读取、写入或执行命令前确认。'),
              const Text('• 帮我批准：仅目录、元数据和文件名搜索自动处理。'),
              Text(
                controller.supportsAutomaticShell
                    ? '• 完全访问权限：授权目录内文件操作自动处理，命令仅在系统隔离可用时自动执行。'
                    : '• 完全访问权限：授权目录内文件操作自动处理，命令仍需逐次确认。',
              ),
              const SizedBox(height: 6),
              const Text('授权仅对当前会话有效，可随时撤销；企业风险审批与 Server 鉴权仍然生效。'),
              const SizedBox(height: 20),
              Wrap(spacing: 12, runSpacing: 8, children: [
                OutlinedButton.icon(
                    onPressed:
                        controller.canReleaseWorkspace ? onAuthorize : null,
                    icon: const Icon(Icons.folder_open_outlined, size: 18),
                    label: Text(
                        controller.workspacePath == null ? '授权工作目录' : '更换目录')),
                if (controller.workspacePath != null)
                  TextButton(
                      key: const Key('revokeWorkspace'),
                      onPressed: controller.canReleaseWorkspace
                          ? controller.revokeWorkspace
                          : null,
                      child: const Text('撤销目录授权')),
              ]),
              if (!controller.canReleaseWorkspace)
                const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text('当前仍有运行任务、待处理操作或结果，完成后可更改授权。')),
            ])),
        const SizedBox(height: 20),
        WorkspacePanel(
            title: '登录会话',
            icon: Icons.lock_outline,
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('登录状态仅在本次使用期间保留。退出后可重新登录，从 Server 恢复最近任务。'),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                  key: const Key('disconnect'),
                  onPressed: controller.disconnect,
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text('退出登录')),
            ])),
      ]);
}

class ArtifactsView extends StatelessWidget {
  const ArtifactsView(
      {super.key,
      required this.controller,
      required this.onTask,
      required this.onSave});
  final EnterpriseController controller;
  final ValueChanged<EnterpriseTask> onTask;
  final ValueChanged<String> onSave;
  @override
  Widget build(BuildContext context) {
    final tasks =
        controller.tasks.where((task) => task.output.isNotEmpty).toList();
    return ListView(padding: const EdgeInsets.all(24), children: [
      Text('把工作成果带走', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      const Text('汇集已加载任务的文本产出与企业产物链接。'),
      const SizedBox(height: 16),
      Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
              onPressed: () => showArtifactLinkDialog(context, controller),
              icon: const Icon(Icons.add_link, size: 18),
              label: const Text('打开产物链接'))),
      const SizedBox(height: 24),
      if (tasks.isEmpty)
        const WorkspaceEmpty(
            icon: Icons.inventory_2_outlined,
            title: '工作产物将在这里汇集',
            message: '任务产生文本或企业产物链接后，可回到任务、预览或保存。'),
      for (final task in tasks)
        Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: WorkspacePanel(
                title: task.prompt,
                icon: Icons.article_outlined,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(task.agent.name,
                          style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 12),
                      Text(task.output,
                          maxLines: 3, overflow: TextOverflow.ellipsis),
                      ArtifactSection(
                          controller: controller, output: task.output),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, children: [
                        TextButton(
                            onPressed: () => onTask(task),
                            child: const Text('回到任务')),
                        TextButton.icon(
                            onPressed: () => onSave(task.output),
                            icon: const Icon(Icons.save_alt, size: 17),
                            label: const Text('保存文本产出')),
                      ]),
                    ]))),
    ]);
  }
}
