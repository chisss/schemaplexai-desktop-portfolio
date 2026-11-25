import 'package:flutter/material.dart';
import '../execution_status.dart';

class TaskStatusBadge extends StatelessWidget {
  const TaskStatusBadge({super.key, required this.status});
  final String status;
  @override
  Widget build(BuildContext context) {
    final value = ExecutionStatus(status);
    final scheme = Theme.of(context).colorScheme;
    final color = value.failed ? scheme.error : scheme.primary;
    return Align(
        widthFactor: 1,
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
              color: color.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(6)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(
                value.failed
                    ? Icons.error_outline
                    : value.waiting
                        ? Icons.pause_circle_outline
                        : value.terminal
                            ? Icons.check_circle_outline
                            : Icons.timelapse,
                size: 14,
                color: color),
            const SizedBox(width: 6),
            Text(value.label, style: TextStyle(fontSize: 12, color: color)),
          ]),
        ));
  }
}

class WorkspaceEmpty extends StatelessWidget {
  const WorkspaceEmpty(
      {super.key,
      required this.icon,
      required this.title,
      required this.message,
      this.action});
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 32, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 20),
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        Text(message, style: Theme.of(context).textTheme.bodyMedium),
        if (action != null) ...[const SizedBox(height: 20), action!],
      ]));
}

class WorkspaceNotice extends StatelessWidget {
  const WorkspaceNotice({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
        width: double.infinity,
        color: scheme.errorContainer,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(children: [
          Icon(Icons.info_outline, size: 18, color: scheme.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
              child: Text(message,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: scheme.onErrorContainer))),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('重试同步')),
        ]));
  }
}

class WorkspacePanel extends StatelessWidget {
  const WorkspacePanel(
      {super.key, required this.title, required this.child, this.icon});
  final String title;
  final Widget child;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              if (icon != null) ...[
                Icon(icon, size: 18),
                const SizedBox(width: 8)
              ],
              Expanded(
                  child: Text(title,
                      style: Theme.of(context).textTheme.titleMedium)),
            ]),
            const SizedBox(height: 16),
            child,
          ])));
}
