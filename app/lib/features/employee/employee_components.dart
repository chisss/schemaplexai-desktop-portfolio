import 'dart:async';

import 'package:flutter/material.dart';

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
      this.actions = const []});
  final String title;
  final List<Widget> actions;
  final List<Widget> children;
  final ScrollController? controller;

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
                  Semantics(
                    header: true,
                    child: Text(title,
                        style: Theme.of(context).textTheme.headlineSmall),
                  ),
                  if (actions.isNotEmpty)
                    Wrap(spacing: 8, runSpacing: 8, children: actions),
                ],
              ),
              const SizedBox(height: 18),
              const Divider(height: 1),
              const SizedBox(height: 20),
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
    this.search = true,
    this.refreshInterval,
  });
  final String title;
  final Future<List<Map<String, dynamic>>> Function(int page, String query)
      load;
  final Widget Function(
      BuildContext context, Map<String, dynamic> row, VoidCallback reload) tile;
  final List<Widget> Function(VoidCallback reload)? actions;
  final String empty;
  final bool search;
  final Duration? refreshInterval;

  @override
  State<EmployeeList> createState() => _EmployeeListState();
}

class _EmployeeListState extends State<EmployeeList> {
  final _search = TextEditingController();
  late Future<List<Map<String, dynamic>>> _result;
  int _page = 1;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _result = widget.load(_page, '');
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
    if (mounted) {
      setState(() {
        _result = widget.load(_page, _search.text.trim());
      });
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _result,
        builder: (context, snapshot) {
          final records = snapshot.data ?? [];
          return EmployeePage(
              title: widget.title,
              actions: widget.actions?.call(_reload) ?? [],
              children: [
                if (widget.search)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: TextField(
                      controller: _search,
                      onSubmitted: (_) {
                        _page = 1;
                        _reload();
                      },
                      decoration: InputDecoration(
                        hintText: '搜索',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: IconButton(
                          tooltip: '搜索',
                          icon: const Icon(Icons.arrow_forward),
                          onPressed: () {
                            _page = 1;
                            _reload();
                          },
                        ),
                      ),
                    ),
                  ),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const LinearProgressIndicator(),
                if (snapshot.hasError)
                  EmployeeMessage('${snapshot.error}', retry: _reload),
                if (!snapshot.hasError &&
                    snapshot.connectionState == ConnectionState.done &&
                    records.isEmpty)
                  EmployeeMessage(widget.empty),
                ...records.map((row) => widget.tile(context, row, _reload)),
                if (_page > 1 || records.length >= 20)
                  OverflowBar(children: [
                    TextButton(
                        onPressed: _page > 1
                            ? () {
                                _page--;
                                _reload();
                              }
                            : null,
                        child: const Text('上一页')),
                    Text('第 $_page 页'),
                    TextButton(
                        onPressed: records.length >= 20
                            ? () {
                                _page++;
                                _reload();
                              }
                            : null,
                        child: const Text('下一页')),
                  ]),
              ]);
        },
      );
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
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(widget.title,
                      style: Theme.of(context).textTheme.headlineSmall),
                ),
                const SizedBox(height: 14),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (var i = 0; i < widget.labels.length; i++)
                    ChoiceChip(
                      label: Text(widget.labels[i]),
                      selected: _index == i,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _index = i),
                    ),
                ]),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: widget.builder(_index)),
        ],
      );
}
