import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../enterprise_controller.dart';

class TaskComposer extends StatelessWidget {
  const TaskComposer(
      {super.key,
      required this.controller,
      required this.prompt,
      required this.focusNode,
      required this.onSend,
      required this.onDirectory});
  final EnterpriseController controller;
  final TextEditingController prompt;
  final FocusNode focusNode;
  final VoidCallback onSend;
  final VoidCallback onDirectory;
  @override
  Widget build(BuildContext context) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter, meta: true): onSend,
          const SingleActivator(LogicalKeyboardKey.enter, control: true):
              onSend,
        },
        child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
            child: Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant)),
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextField(
                            key: const Key('taskPrompt'),
                            controller: prompt,
                            focusNode: focusNode,
                            minLines: 2,
                            maxLines: 4,
                            decoration: const InputDecoration(
                                hintText: '描述任务、补充信息，或继续与 Agent 对话…',
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none)),
                        const SizedBox(height: 8),
                        Row(children: [
                          IconButton(
                              tooltip: controller.workspacePath == null
                                  ? '授权工作目录（可选）'
                                  : '管理工作目录',
                              onPressed: onDirectory,
                              icon: const Icon(Icons.folder_open_outlined,
                                  size: 19)),
                          Expanded(
                              child: Text(
                                  controller.selectedTask?.running == true
                                      ? '当前任务执行中，可停止后继续'
                                      : controller.workspacePath == null
                                          ? '本机目录可选'
                                          : '本机操作逐次确认',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      Theme.of(context).textTheme.bodySmall)),
                          const SizedBox(width: 8),
                          ValueListenableBuilder<TextEditingValue>(
                              valueListenable: prompt,
                              builder: (context, value, _) => FilledButton.icon(
                                  key: const Key('submitTask'),
                                  onPressed: controller.canSend &&
                                          value.text.trim().isNotEmpty
                                      ? onSend
                                      : null,
                                  icon:
                                      const Icon(Icons.arrow_upward, size: 18),
                                  label: Text(controller.sending
                                      ? '提交中…'
                                      : controller.selectedTask == null
                                          ? '发送任务'
                                          : '继续对话'))),
                        ]),
                      ])),
            )),
      );
}
