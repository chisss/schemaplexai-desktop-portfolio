import 'dart:math';

import 'package:flutter/material.dart';

import 'employee_git.dart';

Future<void> showEmployeeGitReview(
  BuildContext context, {
  required String directory,
  bool openDiff = false,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _GitReviewDialog(directory: directory, openDiff: openDiff),
  );
}

class _GitReviewDialog extends StatefulWidget {
  const _GitReviewDialog({required this.directory, required this.openDiff});

  final String directory;
  final bool openDiff;

  @override
  State<_GitReviewDialog> createState() => _GitReviewDialogState();
}

class _GitReviewDialogState extends State<_GitReviewDialog>
    with SingleTickerProviderStateMixin {
  late final _repository = EmployeeGitRepository(widget.directory);
  late final _tabs = TabController(
    length: 2,
    initialIndex: widget.openDiff ? 1 : 0,
    vsync: this,
  );
  late Future<EmployeeGitSnapshot> _snapshot = _repository.read();
  (String, bool)? _selectedFile;
  EmployeeGitArea? _selectedArea;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _refresh() => setState(() => _snapshot = _repository.read());

  void _select(EmployeeGitChange change) {
    final file = (change.path, change.untracked);
    if (_selectedFile != file) {
      setState(() {
        _selectedFile = file;
        _selectedArea = change.areas.first;
      });
    }
    _tabs.animateTo(1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1060, maxHeight: 720),
        child: SizedBox(
          width: double.infinity,
          height: double.infinity,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(9),
                        child: Icon(
                          Icons.source_outlined,
                          size: 20,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('代码审阅', style: theme.textTheme.titleMedium),
                          Tooltip(
                            message: widget.directory,
                            child: Text(
                              widget.directory,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _refresh,
                      tooltip: '刷新 Git 状态',
                      icon: const Icon(Icons.refresh),
                    ),
                    IconButton(
                      onPressed: Navigator.of(context).pop,
                      tooltip: '关闭代码审阅',
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TabBar(
                  controller: _tabs,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  tabs: const [Tab(text: 'Git'), Tab(text: 'Diff')],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: FutureBuilder<EmployeeGitSnapshot>(
                  future: _snapshot,
                  builder: (context, state) {
                    if (state.connectionState != ConnectionState.done) {
                      return const _ReviewLoading(message: '正在读取本机 Git 状态');
                    }
                    if (state.hasError) {
                      final error = state.error;
                      return _ReviewMessage(
                        icon: Icons.folder_off_outlined,
                        title: '无法打开 Git',
                        description: error is EmployeeGitFailure
                            ? error.message
                            : '读取本机工作区失败。',
                        action: TextButton(
                          onPressed: _refresh,
                          child: const Text('重试'),
                        ),
                      );
                    }
                    final snapshot = state.requireData;
                    return TabBarView(
                      controller: _tabs,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _StatusPane(snapshot: snapshot, onSelect: _select),
                        _diffPane(snapshot),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _diffPane(EmployeeGitSnapshot snapshot) {
    if (snapshot.changes.isEmpty) {
      return _ReviewMessage(
        icon: Icons.difference_outlined,
        title: snapshot.truncated ? '无法列出文件' : '没有待审阅的变更',
        description: snapshot.truncated
            ? 'Git 状态已达到显示上限。请选择较小的项目目录。'
            : '工作区出现变更后，刷新即可查看。',
      );
    }
    final change = snapshot.changes.firstWhere(
      (change) => (change.path, change.untracked) == _selectedFile,
      orElse: () => snapshot.changes.first,
    );
    final areas = change.areas;
    final area = areas.contains(_selectedArea) ? _selectedArea! : areas.first;
    final files = _DiffFileList(
      snapshot: snapshot,
      selectedChange: change,
      onSelect: _select,
    );
    final patch = _PatchPane(
      key: ValueKey((snapshot, change.path, area)),
      load: () => _repository.diff(snapshot, change, area),
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          child: Wrap(
            spacing: 12,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Tooltip(
                message: change.path,
                child: Text(
                  change.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (areas.length > 1)
                SegmentedButton<EmployeeGitArea>(
                  segments: [
                    for (final option in areas)
                      ButtonSegment(value: option, label: Text(option.label)),
                  ],
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  showSelectedIcon: false,
                  selected: {area},
                  onSelectionChanged: (value) => setState(() {
                    _selectedFile = (change.path, change.untracked);
                    _selectedArea = value.single;
                  }),
                )
              else
                Text(change.untracked ? '未跟踪' : area.label,
                    style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(child: patch),
      ],
    );
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth < 680) {
        return Column(
          children: [
            SizedBox(
                height: min(124, constraints.maxHeight * .33), child: files),
            const Divider(height: 1),
            Expanded(child: content),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 258, child: files),
          const VerticalDivider(width: 1),
          Expanded(child: content),
        ],
      );
    });
  }
}

class _StatusPane extends StatelessWidget {
  const _StatusPane({required this.snapshot, required this.onSelect});

  final EmployeeGitSnapshot snapshot;
  final ValueChanged<EmployeeGitChange> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final staged =
        snapshot.changes.where((change) => change.indexCode != '.').length;
    final working = snapshot.changes
        .where((change) => change.worktreeCode != '.' && !change.untracked)
        .length;
    final untracked =
        snapshot.changes.where((change) => change.untracked).length;
    final revision = snapshot.revision;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: scheme.surfaceContainerLow,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.alt_route, size: 20, color: scheme.primary),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tooltip(
                      message: snapshot.root,
                      child: Text(
                        snapshot.branch,
                        style: theme.textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      [
                        if (revision == null)
                          '尚无提交'
                        else
                          revision.substring(0, min(8, revision.length)),
                        if (snapshot.upstream case final upstream?) upstream,
                        if (snapshot.ahead > 0) '领先 ${snapshot.ahead}',
                        if (snapshot.behind > 0) '落后 ${snapshot.behind}',
                      ].join('   '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (snapshot.changes.isNotEmpty)
                Text(
                    '${snapshot.changes.length}${snapshot.truncated ? '+' : ''} 个文件',
                    style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        const Divider(height: 1),
        if (snapshot.changes.isEmpty)
          Expanded(
            child: _ReviewMessage(
              icon: Icons.check_circle_outline,
              title: snapshot.truncated ? '无法列出文件' : '没有待审阅的变更',
              description: snapshot.truncated
                  ? 'Git 状态已达到显示上限。请选择较小的项目目录。'
                  : '当前目录正在使用 ${snapshot.branch}。',
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                Text('已暂存 $staged', style: theme.textTheme.bodySmall),
                Text('未暂存 $working', style: theme.textTheme.bodySmall),
                Text('未跟踪 $untracked', style: theme.textTheme.bodySmall),
                if (snapshot.truncated)
                  Text('仅显示前 256 KiB', style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(10, 5, 10, 10),
              itemCount: snapshot.changes.length,
              itemBuilder: (context, index) {
                final change = snapshot.changes[index];
                return _ChangeTile(
                  change: change,
                  onTap: () => onSelect(change),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _DiffFileList extends StatelessWidget {
  const _DiffFileList({
    required this.snapshot,
    required this.selectedChange,
    required this.onSelect,
  });

  final EmployeeGitSnapshot snapshot;
  final EmployeeGitChange selectedChange;
  final ValueChanged<EmployeeGitChange> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: ListView.builder(
        padding: const EdgeInsets.all(6),
        itemCount: snapshot.changes.length,
        itemBuilder: (context, index) {
          final change = snapshot.changes[index];
          return _ChangeTile(
            change: change,
            selected: selectedChange == change,
            compact: true,
            onTap: () => onSelect(change),
          );
        },
      ),
    );
  }
}

class _ChangeTile extends StatelessWidget {
  const _ChangeTile({
    required this.change,
    required this.onTap,
    this.selected = false,
    this.compact = false,
  });

  final EmployeeGitChange change;
  final VoidCallback onTap;
  final bool selected;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final split = change.path.lastIndexOf('/');
    final parent = split < 0 ? '' : change.path.substring(0, split);
    return Tooltip(
      message: change.path,
      child: ListTile(
        dense: true,
        selected: selected,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        leading: Icon(
          change.untracked
              ? Icons.note_add_outlined
              : Icons.description_outlined,
          size: 18,
        ),
        title: Text(
          change.path.substring(split + 1),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style:
              theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          compact
              ? [
                  if (parent.isNotEmpty) parent,
                  change.status(change.areas.first)
                ].join('  ')
              : [
                  if (change.originalPath case final original?)
                    '原文件 $original'
                  else if (parent.isNotEmpty)
                    parent,
                  for (final area in change.areas)
                    change.untracked
                        ? '未跟踪'
                        : '${area.label} ${change.status(area)}',
                ].join('   '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
        trailing: compact ? null : const Icon(Icons.chevron_right, size: 18),
        onTap: onTap,
      ),
    );
  }
}

class _PatchPane extends StatefulWidget {
  const _PatchPane({super.key, required this.load});

  final Future<EmployeeGitPatch> Function() load;

  @override
  State<_PatchPane> createState() => _PatchPaneState();
}

class _PatchPaneState extends State<_PatchPane> {
  late Future<EmployeeGitPatch> _patch = widget.load();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<EmployeeGitPatch>(
      future: _patch,
      builder: (context, state) {
        if (state.connectionState != ConnectionState.done) {
          return const _ReviewLoading(message: '正在读取文件差异');
        }
        if (state.hasError) {
          final error = state.error;
          return _ReviewMessage(
            icon: Icons.error_outline,
            title: '无法打开文件差异',
            description:
                error is EmployeeGitFailure ? error.message : '读取文件差异失败。',
            action: TextButton(
              onPressed: () => setState(() => _patch = widget.load()),
              child: const Text('重试'),
            ),
          );
        }
        final patch = state.requireData;
        if (patch.text.isEmpty) {
          return const _ReviewMessage(
            icon: Icons.difference_outlined,
            title: '没有可显示的差异',
            description: '文件可能刚刚变更。刷新 Git 状态后重试。',
          );
        }
        final rows = _PatchLine.parse(patch.text);
        if (rows.any((row) => row.kind == _LineKind.binary)) {
          return const _ReviewMessage(
            icon: Icons.insert_drive_file_outlined,
            title: '二进制文件已变更',
            description: '此文件格式不支持逐行比较。',
          );
        }
        return Column(
          children: [
            if (patch.truncated)
              const ListTile(
                dense: true,
                leading: Icon(Icons.info_outline, size: 18),
                title: Text('差异超出显示上限，仅显示前 256 KiB。'),
              ),
            Expanded(child: _PatchLines(rows: rows)),
          ],
        );
      },
    );
  }
}

enum _LineKind { context, added, removed, hunk, metadata, binary }

class _PatchLine {
  const _PatchLine(this.kind, this.content, [this.before, this.after]);

  final _LineKind kind;
  final String content;
  final int? before;
  final int? after;

  static final _hunk = RegExp(r'^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@');

  static List<_PatchLine> parse(String patch) {
    final rows = <_PatchLine>[];
    int? before;
    int? after;
    for (final line in patch.split('\n')) {
      if (line.isEmpty) continue;
      final content =
          line.endsWith('\r') ? line.substring(0, line.length - 1) : line;
      final range = _hunk.firstMatch(content);
      if (range != null) {
        before = int.parse(range.group(1)!);
        after = int.parse(range.group(2)!);
        rows.add(_PatchLine(_LineKind.hunk, content));
      } else if (content.startsWith('diff --')) {
        before = after = null;
      } else if (before != null && after != null && content.startsWith('+')) {
        rows.add(_PatchLine(_LineKind.added, content, null, after++));
      } else if (before != null && after != null && content.startsWith('-')) {
        rows.add(_PatchLine(_LineKind.removed, content, before++));
      } else if (before != null && after != null && content.startsWith(' ')) {
        rows.add(_PatchLine(_LineKind.context, content, before++, after++));
      } else if (content.startsWith('Binary files ')) {
        rows.add(_PatchLine(_LineKind.binary, content));
      } else if (!content.startsWith('index ') &&
          !content.startsWith('--- ') &&
          !content.startsWith('+++ ')) {
        rows.add(_PatchLine(_LineKind.metadata, content));
      }
    }
    return rows;
  }
}

class _PatchLines extends StatefulWidget {
  const _PatchLines({required this.rows});

  final List<_PatchLine> rows;

  @override
  State<_PatchLines> createState() => _PatchLinesState();
}

class _PatchLinesState extends State<_PatchLines> {
  final _horizontal = ScrollController();
  final _vertical = ScrollController();

  @override
  void dispose() {
    _horizontal.dispose();
    _vertical.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final code = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: const ['Menlo', 'Consolas'],
      fontSize: 12,
      height: 1.55,
      color: theme.colorScheme.onSurface,
    );
    // 限制单行渲染成本，同时保留普通长行的横向滚动。
    const maxChars = 1500;
    final longest = widget.rows.fold<int>(
      0,
      (length, row) => max(length, min(maxChars, row.content.length)),
    );
    final width = MediaQuery.textScalerOf(context).scale(longest * 13.0 + 115);
    return LayoutBuilder(builder: (context, bounds) {
      return ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: Scrollbar(
          controller: _vertical,
          notificationPredicate: (event) => event.metrics.axis == Axis.vertical,
          child: Scrollbar(
            controller: _horizontal,
            notificationPredicate: (event) =>
                event.metrics.axis == Axis.horizontal,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _horizontal,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: max(bounds.maxWidth, width),
                child: SelectionArea(
                  child: ListView.builder(
                    controller: _vertical,
                    itemCount: widget.rows.length,
                    itemBuilder: (context, index) {
                      final row = widget.rows[index];
                      final content = row.content.length > maxChars
                          ? '${row.content.substring(0, maxChars)} …'
                          : row.content;
                      return _CodeRow(row: row, content: content, style: code);
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _CodeRow extends StatelessWidget {
  const _CodeRow({
    required this.row,
    required this.content,
    required this.style,
  });

  final _PatchLine row;
  final String content;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final (Color background, Color foreground) = switch (row.kind) {
      _LineKind.added => (
          Color(dark ? 0xFF182F27 : 0xFFE7F5EB),
          Color(dark ? 0xFFACE1C1 : 0xFF135D3A),
        ),
      _LineKind.removed => (
          Color(dark ? 0xFF3B2429 : 0xFFFCECEF),
          Color(dark ? 0xFFFFBDC5 : 0xFF983246),
        ),
      _LineKind.hunk => (scheme.primaryContainer, scheme.onPrimaryContainer),
      _LineKind.metadata => (
          scheme.surfaceContainerLow,
          scheme.onSurfaceVariant
        ),
      _ => (scheme.surface, scheme.onSurface),
    };
    return ColoredBox(
      color: background,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 1, 16, 1),
        child: Row(
          children: [
            _number(row.before, scheme.onSurfaceVariant),
            _number(row.after, scheme.onSurfaceVariant),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                content.replaceAll('\t', '    '),
                softWrap: false,
                overflow: TextOverflow.clip,
                style: style.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _number(int? value, Color color) {
    return SizedBox(
      width: 40,
      child: Text(
        value?.toString() ?? '',
        textAlign: TextAlign.right,
        maxLines: 1,
        style: style.copyWith(fontSize: 11, color: color),
      ),
    );
  }
}

class _ReviewLoading extends StatelessWidget {
  const _ReviewLoading({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: 24,
        height: 24,
        child:
            CircularProgressIndicator(strokeWidth: 2, semanticsLabel: message),
      ),
    );
  }
}

class _ReviewMessage extends StatelessWidget {
  const _ReviewMessage({
    required this.icon,
    required this.title,
    required this.description,
    this.action,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 28, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 10),
            Text(title,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text(description,
                style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
            if (action != null) action!,
          ],
        ),
      ),
    );
  }
}
