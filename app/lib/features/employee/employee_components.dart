import 'dart:async';

import 'package:flutter/material.dart';

import 'employee_api.dart';
import 'employee_models.dart';
import 'employee_widgets.dart';

class EmployeeMessage extends StatelessWidget {
  const EmployeeMessage(this.text, {super.key, this.retry});
  final String text;
  final VoidCallback? retry;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      liveRegion: retry != null,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          border: Border.all(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(
              retry == null ? Icons.info_outline : Icons.error_outline,
              color: retry == null ? scheme.onSurfaceVariant : scheme.error,
              size: 17,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            if (retry != null) ...[
              const SizedBox(width: 8),
              TextButton(onPressed: retry, child: const Text('重试')),
            ],
          ],
        ),
      ),
    );
  }
}

class EmployeePage extends StatelessWidget {
  const EmployeePage(
      {super.key,
      required this.title,
      required this.children,
      this.controller,
      this.actions = const [],
      this.showTitle = true});
  final String title;
  final List<Widget> actions;
  final List<Widget> children;
  final ScrollController? controller;
  final bool showTitle;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final gutter = constraints.maxWidth < 640 ? 16.0 : 28.0;
          return ListView(
            controller: controller,
            padding: EdgeInsets.fromLTRB(gutter, 24, gutter, 32),
            children: [
              Wrap(
                spacing: 16,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  if (showTitle)
                    Semantics(
                      header: true,
                      child: Text(title,
                          style: Theme.of(context).textTheme.headlineSmall),
                    )
                  else
                    const SizedBox.shrink(),
                  if (actions.isNotEmpty)
                    Wrap(spacing: 8, runSpacing: 8, children: actions),
                ],
              ),
              if (showTitle || actions.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Divider(height: 1),
                const SizedBox(height: 20),
              ],
              ...children,
            ],
          );
        },
      );
}

class EmployeeList extends StatefulWidget {
  const EmployeeList({
    super.key,
    required this.title,
    required this.load,
    required this.tile,
    this.actions,
    this.empty = '暂无记录',
    this.emptyDescription = '当前没有可显示的内容。',
    this.emptyKind = EmployeeEmptyKind.notCreated,
    this.emptyState,
    this.search = true,
    this.groupByDate = false,
    this.refreshInterval,
  });
  final String title;
  final Future<dynamic> Function(int page, String query) load;
  final Widget Function(
      BuildContext context, Map<String, dynamic> row, VoidCallback reload) tile;
  final List<Widget> Function(VoidCallback reload)? actions;
  final String empty;
  final String emptyDescription;
  final EmployeeEmptyKind emptyKind;
  final Widget Function(VoidCallback reload)? emptyState;
  final bool search;
  final bool groupByDate;
  final Duration? refreshInterval;

  @override
  State<EmployeeList> createState() => _EmployeeListState();
}

class _EmployeeListState extends State<EmployeeList> {
  final _search = TextEditingController();
  var _records = <Json>[];
  int _page = 1;
  int _pages = 1;
  int _total = 0;
  int _request = 0;
  var _loading = false;
  Timer? _timer;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load(reset: true));
    if (widget.refreshInterval case final interval?) {
      _timer = Timer.periodic(interval, (_) => _reload());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _reload() {
    unawaited(_load());
  }

  Future<void> _load({bool reset = false, int? target}) async {
    final request = ++_request;
    final requestedPage = reset ? 1 : (target ?? _page);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final slice =
          jsonPage(await widget.load(requestedPage, _search.text.trim()));
      if (!mounted || request != _request) return;
      setState(() {
        _records = slice.records;
        _page = slice.page;
        _pages = slice.pages;
        _total = slice.total;
      });
    } catch (error) {
      if (mounted && request == _request) setState(() => _error = error);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim();
    final searching = query.isNotEmpty;
    final empty = widget.emptyState?.call(_reload) ??
        EmployeeEmptyState(
          title: searching ? '没有匹配结果' : widget.empty,
          description: searching
              ? '没有找到与“$query”匹配的内容，可以清除筛选后查看全部。'
              : widget.emptyDescription,
          kind: searching ? EmployeeEmptyKind.noMatches : widget.emptyKind,
          actionLabel: searching ? '清除筛选' : null,
          onAction: searching
              ? () {
                  _search.clear();
                  unawaited(_load(reset: true));
                }
              : null,
        );
    final tiles = <Widget>[];
    String? previousGroup;
    for (final row in _records) {
      if (widget.groupByDate) {
        final group = _dateGroup(row);
        if (group != previousGroup) {
          tiles.add(Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
            child: Text(
              group,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ));
          previousGroup = group;
        }
      }
      tiles.add(widget.tile(context, row, _reload));
    }
    return EmployeePage(
      title: widget.title,
      actions: widget.actions?.call(_reload) ?? [],
      children: [
        if (widget.search)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => unawaited(_load(reset: true)),
              decoration: InputDecoration(
                hintText: '搜索',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: query.isEmpty
                    ? IconButton(
                        tooltip: '搜索',
                        icon: const Icon(Icons.arrow_forward),
                        onPressed: () => unawaited(_load(reset: true)),
                      )
                    : IconButton(
                        tooltip: '清除搜索',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          unawaited(_load(reset: true));
                        },
                      ),
              ),
            ),
          ),
        if (_loading) const LinearProgressIndicator(),
        if (_error case final error?) EmployeeMessage('$error', retry: _reload),
        if (!_loading && _error == null && _records.isEmpty) empty,
        ...tiles,
        if (_records.isNotEmpty && (_pages > 1 || _total > _records.length))
          OverflowBar(
            alignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: !_loading && _page > 1
                    ? () {
                        unawaited(_load(target: _page - 1));
                      }
                    : null,
                child: const Text('上一页'),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Text('第 $_page / $_pages 页 · 共 $_total 条'),
              ),
              TextButton(
                onPressed: !_loading && _page < _pages
                    ? () {
                        unawaited(_load(target: _page + 1));
                      }
                    : null,
                child: const Text('下一页'),
              ),
            ],
          ),
      ],
    );
  }

  String _dateGroup(Json row) {
    final time = DateTime.tryParse(
      '${row['lastActivityAt'] ?? row['updatedAt'] ?? row['createdAt'] ?? ''}',
    )?.toLocal();
    if (time == null) return '更早';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(time.year, time.month, time.day);
    if (date == today) return '今天';
    if (date == today.subtract(const Duration(days: 1))) return '昨天';
    return '更早';
  }
}

Future<String?> textDialog(BuildContext context, String title,
    {String initial = '',
    String label = '名称',
    bool allowEmpty = false,
    int lines = 1}) async {
  var value = initial;
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SizedBox(
          width: 480,
          child: TextFormField(
            initialValue: initial,
            maxLines: lines,
            autofocus: true,
            decoration: InputDecoration(labelText: label),
            onChanged: (text) => value = text,
            onFieldSubmitted: (_) {
              if (allowEmpty || value.trim().isNotEmpty) {
                Navigator.pop(context, value.trim());
              }
            },
          )),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('取消')),
        FilledButton(
            onPressed: () {
              if (allowEmpty || value.trim().isNotEmpty) {
                Navigator.pop(context, value.trim());
              }
            },
            child: const Text('确认')),
      ],
    ),
  );
}

void reportError(BuildContext context, Object error) {
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$error')));
  }
}

Future<bool> confirmAction(
        BuildContext context, String title, String description) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认')),
        ],
      ),
    ) ??
    false;

class EmployeeTabs extends StatefulWidget {
  const EmployeeTabs(
      {super.key,
      required this.title,
      this.initialIndex = 0,
      required this.labels,
      required this.builder});
  final String title;
  final int initialIndex;
  final List<String> labels;
  final Widget Function(int) builder;
  @override
  State<EmployeeTabs> createState() => _EmployeeTabsState();
}

class _EmployeeTabsState extends State<EmployeeTabs> {
  late int _index = widget.initialIndex;
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
            child: Semantics(
              label: widget.title,
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 0; i < widget.labels.length; i++)
                  ChoiceChip(
                    label: Text(widget.labels[i]),
                    selected: _index == i,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _index = i),
                  ),
              ]),
            ),
          ),
          const Divider(height: 1),
          Expanded(child: widget.builder(_index)),
        ],
      );
}
