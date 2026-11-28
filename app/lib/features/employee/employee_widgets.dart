import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'employee_api.dart';
import 'employee_models.dart';

enum EmployeeEmptyKind {
  notCreated,
  noPermission,
  noMatches,
  notConfigured,
  unavailable,
}

class EmployeeStatusBadge extends StatelessWidget {
  const EmployeeStatusBadge(
    this.status, {
    super.key,
    this.label,
    this.compact = false,
    this.context = EmployeeStatusContext.generic,
  });

  final Object? status;
  final String? label;
  final bool compact;
  final EmployeeStatusContext context;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final normalized = '${status ?? ''}'.toLowerCase();
    final (icon, foreground, background) = switch (normalized) {
      'completed' || 'success' || 'succeeded' || 'passed' || 'published' => (
          Icons.check_circle_outline,
          colors.primary,
          colors.primaryContainer
        ),
      'running' || 'active' || 'queued' || 'submitting' => (
          Icons.autorenew,
          colors.tertiary,
          colors.tertiaryContainer
        ),
      'failed' || 'error' || 'blocked' || 'mismatch' => (
          Icons.error_outline,
          colors.error,
          colors.errorContainer
        ),
      'paused' || 'waiting' || 'interrupted' || 'disabled' => (
          Icons.pause_circle_outline,
          colors.onSurfaceVariant,
          colors.surfaceContainerHigh
        ),
      'waiting_approval' || 'pending_approval' || 'waiting_for_approval' => (
          Icons.fact_check_outlined,
          colors.tertiary,
          colors.tertiaryContainer
        ),
      'pending' => (
          switch (this.context) {
            EmployeeStatusContext.approval => Icons.fact_check_outlined,
            EmployeeStatusContext.workflowInstance => Icons.play_circle_outline,
            EmployeeStatusContext.workflowNode ||
            EmployeeStatusContext.scheduleRun =>
              Icons.schedule_outlined,
            EmployeeStatusContext.generic => Icons.pending_actions_outlined,
          },
          colors.tertiary,
          colors.tertiaryContainer
        ),
      _ => (
          Icons.help_outline,
          colors.onSurfaceVariant,
          colors.surfaceContainerHigh
        ),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 7 : 9,
          vertical: compact ? 3 : 4,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: compact ? 13 : 14, color: foreground),
          const SizedBox(width: 4),
          Text(
            label ?? employeeStatusLabel(status, context: this.context),
            style: theme.textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ]),
      ),
    );
  }
}

class EmployeeDateTimeText extends StatelessWidget {
  const EmployeeDateTimeText(
    this.value, {
    super.key,
    this.includeTime = true,
    this.prefix,
  });

  final Object? value;
  final bool includeTime;
  final String? prefix;

  @override
  Widget build(BuildContext context) {
    final text = employeeDateTimeText(context, value, includeTime: includeTime);
    return Text(
      prefix == null ? text : '$prefix · $text',
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
    );
  }
}

class EmployeeEmptyState extends StatelessWidget {
  const EmployeeEmptyState({
    super.key,
    required this.title,
    required this.description,
    this.kind = EmployeeEmptyKind.notCreated,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String description;
  final EmployeeEmptyKind kind;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final icon = switch (kind) {
      EmployeeEmptyKind.notCreated => Icons.add_circle_outline,
      EmployeeEmptyKind.noPermission => Icons.lock_outline,
      EmployeeEmptyKind.noMatches => Icons.search_off_outlined,
      EmployeeEmptyKind.notConfigured => Icons.settings_suggest_outlined,
      EmployeeEmptyKind.unavailable => Icons.construction_outlined,
    };
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Icon(icon, size: 28, color: colors.onSurfaceVariant),
                ),
              ),
              const SizedBox(height: 15),
              Text(
                title,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                description,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 16),
                FilledButton.tonal(
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class EmployeeCapabilityNotice extends StatelessWidget {
  const EmployeeCapabilityNotice({
    super.key,
    required this.state,
    required this.capability,
  });

  final CapabilityState state;
  final String capability;

  @override
  Widget build(BuildContext context) {
    if (state == CapabilityState.allowed) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final text = state == CapabilityState.unknown
        ? '$capability状态未同步，请联系管理员刷新能力配置。'
        : '当前账号没有$capability权限，请联系管理员。';
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline, size: 16, color: colors.onSurfaceVariant),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> copyEmployeeText(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('已复制')));
}

Future<Json?> showEmployeeResourcePicker({
  required BuildContext context,
  required String title,
  required Future<dynamic> Function(int page, String query) load,
  String hint = '搜索',
  bool requireCapability = false,
}) =>
    showDialog<Json>(
      context: context,
      builder: (_) => EmployeeResourcePicker(
        title: title,
        hint: hint,
        load: load,
        requireCapability: requireCapability,
      ),
    );

class EmployeeResourcePicker extends StatefulWidget {
  const EmployeeResourcePicker({
    super.key,
    required this.title,
    required this.load,
    this.hint = '搜索',
    this.requireCapability = false,
  });

  final String title;
  final String hint;
  final Future<dynamic> Function(int page, String query) load;
  final bool requireCapability;

  @override
  State<EmployeeResourcePicker> createState() => _EmployeeResourcePickerState();
}

class _EmployeeResourcePickerState extends State<EmployeeResourcePicker> {
  final _search = TextEditingController();
  final _records = <Json>[];
  var _page = 1;
  var _pages = 1;
  var _loading = false;
  Object? _error;
  Timer? _debounce;
  bool _reloadAfterCurrent = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load(reset: true));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) {
      _reloadAfterCurrent = true;
      return;
    }
    final request = reset ? 1 : _page + 1;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final slice = jsonPage(await widget.load(request, _search.text.trim()));
      if (!mounted) return;
      setState(() {
        if (reset) _records.clear();
        final byId = {for (final row in _records) keyOf(row): row};
        for (final row in slice.records) {
          byId[keyOf(row)] = row;
        }
        _records
          ..clear()
          ..addAll(byId.values);
        _page = slice.page;
        _pages = slice.pages;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        if (_reloadAfterCurrent) {
          _reloadAfterCurrent = false;
          unawaited(_load(reset: true));
        }
      }
    }
  }

  void _query(String value) {
    _debounce?.cancel();
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 280), () {
      if (mounted) unawaited(_load(reset: true));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final visible = query.isEmpty
        ? _records
        : _records
            .where((item) => '${item['name'] ?? ''} ${item['code'] ?? ''} '
                    '${item['description'] ?? ''}'
                .toLowerCase()
                .contains(query))
            .toList();
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 620,
        height: 470,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _search,
              autofocus: true,
              onChanged: _query,
              decoration: InputDecoration(
                hintText: widget.hint,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: '清除搜索',
                        onPressed: () {
                          _search.clear();
                          unawaited(_load(reset: true));
                        },
                        icon: const Icon(Icons.close),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            if (_loading && _records.isEmpty) const LinearProgressIndicator(),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Expanded(child: Text('$error')),
                  TextButton(
                    onPressed: () => unawaited(_load(reset: true)),
                    child: const Text('重试'),
                  ),
                ]),
              ),
            Expanded(
              child: visible.isEmpty && !_loading && _error == null
                  ? EmployeeEmptyState(
                      title: _search.text.trim().isEmpty ? '暂无可选内容' : '没有匹配结果',
                      description: _search.text.trim().isEmpty
                          ? '当前账号没有已配置且可用的资源。'
                          : '请调整关键词后重试。',
                      kind: _search.text.trim().isEmpty
                          ? EmployeeEmptyKind.notConfigured
                          : EmployeeEmptyKind.noMatches,
                    )
                  : ListView.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = visible[index];
                        final capability = _capability(item);
                        return ListTile(
                          enabled: capability.allowed,
                          title: Text(
                            '${item['name'] ?? item['title'] ?? item['id']}',
                          ),
                          subtitle: Text(
                            [
                              if (item['description']?.toString().isNotEmpty ==
                                  true)
                                '${item['description']}',
                              if (!capability.allowed)
                                capability.reason ?? '当前不可用',
                            ].join('\n'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: capability.allowed
                              ? const Icon(Icons.chevron_right)
                              : const Icon(Icons.lock_outline, size: 18),
                          onTap: !capability.allowed
                              ? null
                              : () => Navigator.pop(context, item),
                        );
                      },
                    ),
            ),
            if (_page < _pages)
              Align(
                alignment: Alignment.center,
                child: TextButton(
                  onPressed: _loading ? null : () => unawaited(_load()),
                  child: Text(
                    _loading ? '加载中…' : '加载更多（第 $_page / $_pages 页）',
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                '第 $_page / $_pages 页 · 共 ${_records.isEmpty ? 0 : (_page - 1) * 20 + _records.length} 条已加载',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    );
  }

  ({bool allowed, String? reason}) _capability(Json item) {
    final raw = item.containsKey('canUse')
        ? item['canUse']
        : item.containsKey('canRun')
            ? item['canRun']
            : item.containsKey('available')
                ? item['available']
                : null;
    if (raw == true) return (allowed: true, reason: null);
    if (raw == false) {
      return (
        allowed: false,
        reason: '${item['unavailableReason'] ?? '当前不可用'}',
      );
    }
    if (widget.requireCapability) {
      return (allowed: false, reason: '能力状态未同步，请联系管理员刷新配置');
    }
    return (allowed: true, reason: null);
  }
}
