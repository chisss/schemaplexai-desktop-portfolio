import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'employee_api.dart';
import 'employee_components.dart';

class EmployeeDataPage extends StatefulWidget {
  const EmployeeDataPage(
      {super.key, required this.api, this.conversation, this.onActivity});
  final EmployeeApi api;
  final Json? conversation;
  final VoidCallback? onActivity;
  @override
  State<EmployeeDataPage> createState() => _EmployeeDataPageState();
}

class _EmployeeDataPageState extends State<EmployeeDataPage> {
  final _input = TextEditingController();
  final _chart = GlobalKey();
  final _createRequest = requestId();
  final _requests = <String, String>{};
  late Future<List<Json>> _catalog = _loadCatalog();
  late Json? _conversation = widget.conversation;
  Json? _query, _result;
  List<Json> _history = [];
  String? _dataset;
  bool _busy = false;
  String? _error;
  int _view = 0, _page = 0;
  String? _sort;
  bool _ascending = true;

  @override
  void initState() {
    super.initState();
    if (widget.conversation != null) _loadHistory();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  String get _path =>
      '/desktop/data/conversations/${keyOf(_conversation!)}/queries';
  Future<List<Json>> _loadCatalog() async =>
      items(await widget.api.get('/desktop/data/catalog'));

  Future<void> _loadHistory() async {
    try {
      final history = items(await widget.api.get(_path));
      if (!mounted) return;
      setState(() => _history = history);
      if (history.isNotEmpty) await _show(history.first);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _ask(String dataset) async {
    final question = _input.text.trim();
    if (question.isEmpty || _input.value.composing.isValid) return;
    await _perform(() async {
      _conversation ??= await widget.api.post(
          '/desktop/data/conversations', {'clientRequestId': _createRequest});
      final key = '$dataset:$question';
      final query = await widget.api.post(_path, {
        'datasetId': dataset,
        'question': question,
        'clientRequestId': _requests.putIfAbsent(key, requestId),
      });
      _requests.remove(key);
      if (!mounted) return;
      setState(() {
        _query = query;
        _result = null;
        _history = [
          query,
          ..._history.where((row) => row['id'] != query['id'])
        ];
      });
      if (_input.text.trim() == question) _input.clear();
      widget.onActivity?.call();
    });
  }

  Future<void> _show(Json query) => _perform(() async {
        setState(() {
          _query = query;
          _result = null;
          _dataset = query['datasetId']?.toString();
        });
        if (query['resultId'] case final id?) {
          final result = object(await widget.api
              .get('/desktop/data/results/${Uri.encodeComponent('$id')}'));
          if (mounted) _showResult(result);
        }
      });

  void _showResult(Json result) {
    setState(() {
      _result = result;
      _page = 0;
      _sort = null;
      _view = 0;
    });
  }

  Future<void> _execute() => _perform(() async {
        final query = _query!;
        final result = await widget.api.post(
            '$_path/${keyOf(query)}/execute', {'planHash': query['planHash']});
        if (!mounted) return;
        final updated = {...query, 'resultId': result['id']};
        setState(() {
          _query = updated;
          _history = [
            for (final row in _history)
              if (row['id'] == query['id']) updated else row
          ];
        });
        _showResult(result);
      });

  Future<void> _export(String format) async {
    final result = _result!;
    final keys =
        items(result['columns']).map((column) => '${column['key']}').toList();
    final selection = {...keys};
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
                title: Text('导出 ${format.toUpperCase()}'),
                content: SizedBox(
                    width: 440,
                    child: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('当前快照 · ${result['rowCount']} 行'),
                      if (result['truncated'] == true)
                        const Text('数据已截断，文件仅包含当前结果。'),
                      if (format != 'png')
                        for (final key in keys)
                          CheckboxListTile(
                              title: Text(key),
                              value: selection.contains(key),
                              onChanged: (value) => update(() {
                                    if (value == true) {
                                      selection.add(key);
                                    } else {
                                      selection.remove(key);
                                    }
                                  })),
                    ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('取消')),
                  FilledButton(
                      onPressed: selection.isEmpty
                          ? null
                          : () => Navigator.pop(context, true),
                      child: const Text('继续')),
                ],
              )),
    );
    if (!mounted || accepted != true) return;
    await _perform(() async {
      List<int> bytes;
      String name;
      if (format == 'png') {
        final renderObject = _chart.currentContext?.findRenderObject();
        if (renderObject is! RenderRepaintBoundary) throw StateError('图表暂不可导出');
        final image = await renderObject.toImage(pixelRatio: 2);
        try {
          final encoded =
              await image.toByteData(format: ui.ImageByteFormat.png);
          if (encoded == null) throw StateError('图表编码失败');
          bytes = encoded.buffer.asUint8List();
        } finally {
          image.dispose();
        }
        name = '查询图表.png';
      } else {
        final chosen = keys.where(selection.contains).toList();
        final key = '${result['id']}:$format:${chosen.join(',')}';
        final output = await widget.api.post('/desktop/data/exports', {
          'resultId': result['id'],
          'snapshotRevision': result['snapshotRevision'],
          'format': format,
          'scope': 'currentResult',
          'columns': chosen,
          'clientRequestId': _requests.putIfAbsent(key, requestId),
        });
        bytes =
            await widget.api.session.downloadWorkspaceExport('${output['id']}');
        _requests.remove(key);
        name = '${output['filename']}';
      }
      if (!mounted) return;
      final save = await getSaveLocation(suggestedName: name);
      if (save != null) {
        await XFile.fromData(Uint8List.fromList(bytes), name: name)
            .saveTo(save.path);
      }
    });
  }

  Widget _plan(Json query, bool canQuery) {
    final plan = object(query['plan']);
    final ready = query['planHash'] != null;
    return Card(
        child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${query['question']}',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        if (ready) ...[
          Text(
              '查询字段 · ${items(plan['columns']).map((c) => c['key']).join('、')}'),
          if (plan['filters'] is List && (plan['filters'] as List).isNotEmpty)
            Text('筛选条件 · ${plan['filters']}'),
          if (plan['timeRange'] != null) Text('时间范围 · ${plan['timeRange']}'),
          Text('行数上限 · ${plan['rowLimit']}'),
          if (query['resultId'] == null)
            FilledButton(
                onPressed: canQuery && !_busy ? _execute : null,
                child: const Text('确认查询')),
        ] else
          for (final reason in (plan['reasons'] as List? ?? []))
            Text('$reason'),
      ]),
    ));
  }

  Widget _table(Json result) {
    final columns =
        items(result['columns']).map((column) => '${column['key']}').toList();
    final rows = items(result['rows']);
    if (_sort case final key?) {
      rows.sort((a, b) {
        final left = a[key], right = b[key];
        final order = left is num && right is num
            ? left.compareTo(right)
            : '${left ?? ''}'.compareTo('${right ?? ''}');
        return _ascending ? order : -order;
      });
    }
    final visible = rows.skip(_page * 25).take(25);
    if (columns.isEmpty || rows.isEmpty) {
      return const EmployeeMessage('当前查询没有结果');
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            sortColumnIndex: _sort == null ? null : columns.indexOf(_sort!),
            sortAscending: _ascending,
            columns: [
              for (final column in columns)
                DataColumn(
                    label: Text(column),
                    onSort: (_, ascending) => setState(() {
                          _sort = column;
                          _ascending = ascending;
                          _page = 0;
                        }))
            ],
            rows: [
              for (final row in visible)
                DataRow(cells: [
                  for (final column in columns)
                    DataCell(Text('${row[column] ?? '—'}'), onTap: () {
                      Clipboard.setData(
                          ClipboardData(text: '${row[column] ?? ''}'));
                    }),
                ])
            ],
          )),
      OverflowBar(children: [
        TextButton(
            onPressed: _page > 0 ? () => setState(() => _page--) : null,
            child: const Text('上一页')),
        Text('第 ${_page + 1} 页'),
        TextButton(
            onPressed: (_page + 1) * 25 < rows.length
                ? () => setState(() => _page++)
                : null,
            child: const Text('下一页')),
      ]),
    ]);
  }

  Widget _results(Json result, bool canExport) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (index, label) in const ['图表', '表格', '说明'].indexed)
          ChoiceChip(
              label: Text(label),
              selected: index == _view,
              onSelected: (_) => setState(() => _view = index)),
        PopupMenuButton<String>(
            tooltip: canExport ? '导出当前结果' : '当前数据集未授权导出',
            enabled: canExport && !_busy,
            onSelected: _export,
            itemBuilder: (_) => [
                  const PopupMenuItem(
                      value: 'xlsx', child: Text('Excel (.xlsx)')),
                  const PopupMenuItem(value: 'csv', child: Text('CSV (.csv)')),
                  if (_view == 0)
                    const PopupMenuItem(value: 'png', child: Text('图表 (.png)')),
                ],
            icon: const Icon(Icons.download_outlined)),
      ]),
      const SizedBox(height: 8),
      if (result['truncated'] == true)
        const EmployeeMessage('结果已截断。图表和导出仅包含当前快照。'),
      switch (_view) {
        0 => RepaintBoundary(
            key: _chart,
            child: _DataChart(
                result: result, question: '${_query?['question'] ?? ''}')),
        1 => _table(result),
        _ => Padding(
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('当前快照 · ${result['rowCount']} 行'),
              if (result['expiresAt'] != null)
                Text('有效期至 ${result['expiresAt']}'),
              for (final warning in (result['warnings'] as List? ?? []))
                Text('$warning'),
            ])),
      },
    ]);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _catalog,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return EmployeePage(title: '企业数据', children: [
              EmployeeMessage('${snapshot.error}',
                  retry: () => setState(() => _catalog = _loadCatalog())),
            ]);
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final rows = snapshot.data!;
          if (rows.isEmpty) {
            return const EmployeePage(title: '企业数据', children: [
              EmployeeMessage('当前账号暂无获准查询的数据集，请联系管理员。'),
            ]);
          }
          final dataset = rows.firstWhere((row) => row['id'] == _dataset,
              orElse: () => rows.first);
          final id = '${dataset['id']}';
          final query = _query;
          final result = _result;
          final queryDataset =
              rows.where((row) => row['id'] == query?['datasetId']).firstOrNull;
          return Column(children: [
            Expanded(
                child: EmployeePage(title: '企业数据', actions: [
              if (_history.isNotEmpty)
                PopupMenuButton<Json>(
                    tooltip: '查询记录',
                    onSelected: _show,
                    itemBuilder: (_) => [
                          for (final row in _history)
                            PopupMenuItem(
                                value: row,
                                child: Text('${row['question']}', maxLines: 1)),
                        ],
                    icon: const Icon(Icons.history)),
            ], children: [
              DropdownButtonFormField<String>(
                  key: ValueKey(id),
                  initialValue: id,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: '已授权数据集'),
                  items: [
                    for (final row in rows)
                      DropdownMenuItem(
                          value: '${row['id']}', child: Text('${row['name']}'))
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _dataset = value)),
              const SizedBox(height: 16),
              if (_busy) const LinearProgressIndicator(),
              if (_error case final error?) EmployeeMessage(error),
              if (query == null) const EmployeeMessage('输入业务问题，确认查询范围后查看结果。'),
              if (query != null)
                _plan(query, queryDataset?['canQuery'] == true),
              if (result != null) ...[
                const SizedBox(height: 16),
                _results(result, queryDataset?['canExport'] == true)
              ],
            ])),
            const Divider(height: 1),
            Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Expanded(
                      child: TextField(
                          controller: _input,
                          minLines: 1,
                          maxLines: 3,
                          maxLength: 2000,
                          decoration: const InputDecoration(
                              hintText: '输入要查询的业务问题…', counterText: ''))),
                  const SizedBox(width: 8),
                  FilledButton(
                      onPressed: _busy ? null : () => _ask(id),
                      child: const Text('生成查询计划')),
                ])),
          ]);
        },
      );
}

class _DataChart extends StatelessWidget {
  const _DataChart({required this.result, required this.question});
  final Json result;
  final String question;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final columns = items(result['columns']);
    final rows = items(result['rows']);
    String? metric;
    for (final column in columns.where((row) => row['role'] == 'metric')) {
      final key = '${column['key']}';
      if (rows.any((row) => row[key] is num)) {
        metric = key;
        break;
      }
    }
    final dimension = columns
        .where((column) => column['role'] == 'dimension')
        .firstOrNull?['key'];
    final maximum = rows.fold<double>(
        1,
        (value, row) =>
            math.max(value, ((row[metric] as num?) ?? 0).abs().toDouble()));
    final trend = dimension != null &&
        rows.isNotEmpty &&
        DateTime.tryParse('${rows.first[dimension]}') != null;
    final observations =
        rows.where((row) => row[metric] is num).take(20).toList();
    return ColoredBox(
        color: colors.surface,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(question, style: Theme.of(context).textTheme.titleMedium),
            Text(
                '当前快照 · ${result['rowCount']} 行${result['truncated'] == true ? ' · 已截断' : ''}'),
            const SizedBox(height: 12),
            if (metric == null)
              const Text('无可绘制的数值指标')
            else if (rows.length == 1 && dimension == null)
              Text('$metric  ${rows.first[metric]}',
                  style: Theme.of(context).textTheme.headlineMedium)
            else ...[
              Text('$metric · 前 ${observations.length} 个有效值'),
              if (trend)
                SizedBox(
                    height: 160,
                    child: CustomPaint(
                        painter: _Trend(
                            observations
                                .map((row) => (row[metric] as num).toDouble())
                                .toList(),
                            colors.primary))),
              for (final (i, row) in observations.indexed)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      SizedBox(
                          width: 110,
                          child: Text('${row[dimension] ?? i + 1}',
                              overflow: TextOverflow.ellipsis)),
                      if (!trend)
                        Expanded(
                            child: Align(
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor:
                                      (row[metric] as num).abs().toDouble() /
                                          maximum,
                                  child: Container(
                                      height: 14,
                                      color: (row[metric] as num) < 0
                                          ? colors.error
                                          : colors.primary),
                                )))
                      else
                        const Spacer(),
                      const SizedBox(width: 8),
                      Text('${row[metric]}'),
                    ])),
            ],
          ]),
        ));
  }
}

class _Trend extends CustomPainter {
  const _Trend(this.values, this.color);
  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final min = values.reduce(math.min), max = values.reduce(math.max);
    final span = max == min ? 1.0 : max - min;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    Offset? previous;
    for (final (index, value) in values.indexed) {
      final point = Offset(
          8 + (size.width - 16) * index / math.max(1, values.length - 1),
          size.height - 8 - (size.height - 16) * (value - min) / span);
      if (previous != null) canvas.drawLine(previous, point, paint);
      canvas.drawCircle(point, 3, paint);
      previous = point;
    }
  }

  @override
  bool shouldRepaint(_Trend oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}
