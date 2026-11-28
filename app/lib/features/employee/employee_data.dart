import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'employee_api.dart';
import 'employee_components.dart';
import 'employee_widgets.dart';

const _explorationQueryPath = 'NL2SQL';

String? _queryPathLabel(Object? queryPath) => switch (queryPath) {
      'PUBLISHED_ONTOLOGY' => '已发布业务口径',
      'LEGACY_SEMANTIC' => '旧版语义模型',
      _explorationQueryPath => '探索查询 · NL2SQL',
      _ => null,
    };

String _columnLabel(Json column) {
  final label = column['label'];
  return label is String && label.trim().isNotEmpty
      ? label
      : '${column['key']}';
}

String _compactNumber(double value) {
  if (value.isNaN || value.isInfinite) return '—';
  if (value == value.roundToDouble()) return value.toInt().toString();
  if (value.abs() >= 1000) return value.toStringAsFixed(0);
  if (value.abs() >= 10) return value.toStringAsFixed(1);
  return value.toStringAsFixed(2);
}

String? _timeRange(Json range) {
  String? value(String key) {
    final text = range[key]?.toString();
    return text == null || text == 'null' || text.isEmpty ? null : text;
  }

  final days = value('relativeDays');
  if (days != null) return '最近 $days 天';
  final from = value('from'), to = value('to');
  if (from == null && to == null) return null;
  return '${from ?? '不限起始日期'} 至 ${to ?? '不限结束日期'}';
}

class EmployeeDataPage extends StatefulWidget {
  const EmployeeDataPage(
      {super.key,
      required this.api,
      this.conversation,
      this.onConversationCreated,
      this.onActivity,
      this.onOpenOntology,
      this.capabilityNotice});
  final EmployeeApi api;
  final Json? conversation;
  final ValueChanged<Json>? onConversationCreated;
  final VoidCallback? onActivity;
  final VoidCallback? onOpenOntology;
  final String? capabilityNotice;
  @override
  State<EmployeeDataPage> createState() => _EmployeeDataPageState();
}

class _EmployeeDataPageState extends State<EmployeeDataPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _createRequest = requestId();
  final _requests = <String, String>{};
  late Future<List<Json>> _catalog = _loadCatalog();
  late Json? _conversation = widget.conversation;
  final _turns = <_DataTurn>[];
  bool _busy = false;
  bool _loadingHistory = false, _hasOlder = false;
  int _historyPage = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.conversation != null) _loadHistory();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String get _path =>
      '/desktop/data/conversations/${keyOf(_conversation!)}/queries';
  Future<List<Json>> _loadCatalog() async =>
      items(await widget.api.get('/desktop/data/catalog'));

  Future<void> _loadHistory() async {
    setState(() {
      _loadingHistory = true;
      _error = null;
    });
    try {
      final nextPage = _historyPage + 1;
      final history = items(await widget.api
          .get('$_path/turns', {'page': '$nextPage', 'size': '20'}));
      if (!mounted) return;
      setState(() {
        _historyPage = nextPage;
        _hasOlder = history.length >= 20;
        _turns.insertAll(0, history.reversed.map(_DataTurn.fromHistory));
      });
      if (nextPage == 1) {
        final recent = _turns.lastOrNull;
        if (recent != null) {
          await Future.wait([
            for (final view in recent.queries)
              if (view.query['resultId'] != null) _loadResult(view),
          ]);
        }
        _scrollToLatest();
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _ask() async {
    final question = _input.text.trim();
    final composing = _input.value.composing;
    if (_busy ||
        _loadingHistory ||
        question.isEmpty ||
        (composing.isValid && !composing.isCollapsed)) {
      return;
    }
    final key = _requests.putIfAbsent(question, requestId);
    final turn = _DataTurn(question: question);
    final previous = _turns.indexWhere((row) => row.requestId == key);
    turn.requestId = key;
    setState(() {
      _busy = true;
      if (previous == -1) {
        _turns.add(turn);
      } else {
        _turns[previous] = turn;
      }
    });
    _input.clear();
    _scrollToLatest();
    try {
      if (_conversation == null) {
        _conversation = await widget.api.post(
            '/desktop/data/conversations', {'clientRequestId': _createRequest});
        if (!mounted) return;
        widget.onConversationCreated?.call(_conversation!);
      }
      final request = {
        'question': question,
        'clientRequestId': key,
      };
      await for (final event
          in widget.api.session.workspacePostEvents('$_path/stream', request)) {
        if (!mounted) return;
        final following =
            !_scroll.hasClients || _scroll.position.extentAfter < 100;
        setState(() => turn.apply(event));
        if (turn.error != null) break;
        if (following) _scrollToLatest();
      }
      if (!turn.complete) {
        setState(() => turn.error ??= '查询连接已中断，请重试。');
        if (_input.text.isEmpty) _input.text = question;
        return;
      }
      _requests.remove(question);
      if (!mounted) return;
      widget.onActivity?.call();
    } catch (error) {
      if (!mounted) return;
      setState(() => turn.error = '$error');
      if (_input.text.isEmpty) _input.text = question;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export(String format, _DataQueryView view) async {
    final result = view.result!;
    final validation = _ResultValidation(result);
    if (validation.businessMismatch) return;
    final queryPath = _queryPathLabel(view.queryPath);
    final columnLabels = {
      for (final column in items(result['columns']))
        '${column['key']}': _columnLabel(column),
    };
    final selection = {...columnLabels.keys};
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
                      if (queryPath != null) Text('查询路径 · $queryPath'),
                      if (validation.recorded) Text(validation.summary),
                      if (result['truncated'] == true)
                        const Text('数据已截断，文件仅包含当前结果。'),
                      if (format != 'png')
                        for (final MapEntry(:key, value: label)
                            in columnLabels.entries)
                          CheckboxListTile(
                              title: Text(label),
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
    await _performQuery(view, () async {
      List<int> bytes;
      String name;
      if (format == 'png') {
        final renderObject = view.chart.currentContext?.findRenderObject();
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
        final chosen = columnLabels.keys.where(selection.contains).toList();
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

  Future<void> _performQuery(
    _DataQueryView view,
    Future<void> Function() action,
  ) async {
    if (view.busy) return;
    setState(() {
      view.busy = true;
      view.error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => view.error = '$error');
    } finally {
      if (mounted) setState(() => view.busy = false);
    }
  }

  Future<void> _execute(_DataQueryView view) => _performQuery(view, () async {
        final query = view.query;
        final result = await widget.api.post(
            '$_path/${keyOf(query)}/execute', {'planHash': query['planHash']});
        if (!mounted) return;
        setState(() {
          view.query = {...query, 'resultId': result['id']};
          view.showResult(result);
        });
        widget.onActivity?.call();
      });

  Future<void> _loadResult(_DataQueryView view) =>
      _performQuery(view, () async {
        final id = Uri.encodeComponent('${view.query['resultId']}');
        final result =
            object(await widget.api.get('/desktop/data/results/$id'));
        if (mounted) setState(() => view.showResult(result));
      });

  Widget _plan(_DataQueryView view, Json? dataset, bool catalogLoaded,
      {required bool showQuestion}) {
    final query = view.query;
    final plan = object(query['plan']);
    final ready = query['planHash'] != null;
    final queryPath = _queryPathLabel(plan['queryPath']);
    final datasetName = query['datasetName'] ?? dataset?['name'];
    final canQuery = query['datasetId'] != null &&
        (!catalogLoaded || dataset?['canQuery'] == true);
    return Card(
        child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (showQuestion) ...[
          Text('${query['question']}',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
        ],
        if (datasetName is String && datasetName.trim().isNotEmpty)
          Text('数据集 · $datasetName'),
        if (ready) ...[
          if (queryPath != null && view.result == null)
            Text('查询路径 · $queryPath'),
          const SizedBox(height: 8),
          Text('口径依据', style: Theme.of(context).textTheme.titleSmall),
          if (plan['routeReason'] case final String reason
              when reason.trim().isNotEmpty)
            Text(reason),
          Text('查询字段 · ${items(plan['columns']).map(_columnLabel).join('、')}'),
          for (final filter in (plan['filters'] as List? ?? const []))
            if (filter is List && filter.length == 3)
              Text('筛选条件 · ${filter[0]} ${filter[1]} ${filter[2]}'),
          if (_timeRange(object(plan['timeRange'])) case final range?)
            Text('时间范围 · $range'),
          Text('行数上限 · ${plan['rowLimit']}'),
          if (query['resultId'] == null)
            FilledButton(
                onPressed: canQuery && !view.busy ? () => _execute(view) : null,
                child: const Text('确认查询')),
        ] else ...[
          for (final reason in (plan['reasons'] as List? ?? []))
            Text('$reason'),
          for (final clarification in items(plan['clarifications']))
            if (clarification['question'] case final String question)
              Text(question),
        ],
        if (view.busy) const LinearProgressIndicator(),
        if (view.error case final error?) EmployeeMessage(error),
        if (view.result == null && query['resultId'] != null)
          TextButton(
            onPressed: view.busy ? null : () => _loadResult(view),
            child: const Text('查看历史结果'),
          ),
        if (view.result case final result?)
          _results(view, result, dataset?['canExport'] == true),
      ]),
    ));
  }

  Widget _table(_DataQueryView view, Json result) {
    final columns = items(result['columns']);
    final keys = columns.map((column) => '${column['key']}').toList();
    final rows = items(result['rows']);
    if (view.sort case final key? when keys.contains(key)) {
      rows.sort((a, b) {
        final left = a[key], right = b[key];
        final order = left is num && right is num
            ? left.compareTo(right)
            : '${left ?? ''}'.compareTo('${right ?? ''}');
        return view.ascending ? order : -order;
      });
    }
    final visible = rows.skip(view.page * 25).take(25);
    if (columns.isEmpty || rows.isEmpty) {
      return const EmployeeMessage('当前查询没有结果');
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            sortColumnIndex:
                keys.contains(view.sort) ? keys.indexOf(view.sort!) : null,
            sortAscending: view.ascending,
            columns: [
              for (final column in columns)
                DataColumn(
                    label: Text(_columnLabel(column)),
                    onSort: (_, ascending) => setState(() {
                          view.sort = '${column['key']}';
                          view.ascending = ascending;
                          view.page = 0;
                        }))
            ],
            rows: [
              for (final row in visible)
                DataRow(cells: [
                  for (final key in keys)
                    DataCell(
                      Text('${row[key] ?? '—'}'),
                      onTap: () =>
                          copyEmployeeText(context, '${row[key] ?? ''}'),
                    ),
                ])
            ],
          )),
      OverflowBar(children: [
        TextButton(
            onPressed: view.page > 0 ? () => setState(() => view.page--) : null,
            child: const Text('上一页')),
        Text('第 ${view.page + 1} 页'),
        TextButton(
            onPressed: (view.page + 1) * 25 < rows.length
                ? () => setState(() => view.page++)
                : null,
            child: const Text('下一页')),
      ]),
    ]);
  }

  Widget _results(_DataQueryView view, Json result, bool canExport) {
    final validation = _ResultValidation(result);
    final queryPath = _queryPathLabel(view.queryPath);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (queryPath != null) Text('查询路径 · $queryPath'),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Semantics(liveRegion: true, child: Text(validation.summary)),
          if (validation.recorded)
            TextButton(
              onPressed: () => _showValidation(validation),
              child: const Text('查看本次校验'),
            ),
        ],
      ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (index, label) in const ['图表', '表格', '说明'].indexed)
          ChoiceChip(
              label: Text(label),
              selected: index == view.tab,
              onSelected: (_) => setState(() => view.tab = index)),
        PopupMenuButton<String>(
            tooltip: validation.businessMismatch
                ? '对账不一致，暂不可导出'
                : canExport
                    ? '导出当前结果'
                    : '当前数据集未授权导出',
            enabled: canExport && !view.busy && !validation.businessMismatch,
            onSelected: (format) => _export(format, view),
            itemBuilder: (_) => [
                  const PopupMenuItem(
                      value: 'xlsx', child: Text('Excel (.xlsx)')),
                  const PopupMenuItem(value: 'csv', child: Text('CSV (.csv)')),
                  if (view.tab == 0)
                    const PopupMenuItem(value: 'png', child: Text('图表 (.png)')),
                ],
            icon: const Icon(Icons.download_outlined)),
      ]),
      const SizedBox(height: 8),
      if (result['truncated'] == true)
        const EmployeeMessage('结果已截断。图表和导出仅包含当前快照。'),
      switch (view.tab) {
        0 => RepaintBoundary(
            key: view.chart,
            child: _DataChart(
                result: result, question: '${view.query['question'] ?? ''}')),
        1 => _table(view, result),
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

  Future<void> _showValidation(_ResultValidation validation) =>
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('本次结果校验'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final detail in validation.details(context)) Text(detail),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('关闭'),
            ),
          ],
        ),
      );

  Future<void> _showDatasets() {
    _refreshCatalog();
    return showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('已授权数据集'),
          content: SizedBox(
            width: 440,
            child: FutureBuilder(
              future: _catalog,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return EmployeeMessage('加载授权数据集失败', retry: () {
                    _refreshCatalog();
                    update(() {});
                  });
                }
                final datasets = snapshot.data ?? const [];
                if (datasets.isEmpty) {
                  return const EmployeeMessage('当前账号暂无已授权数据集。');
                }
                return SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final dataset in datasets)
                      ListTile(
                        title: Text('${dataset['name']}'),
                        subtitle: Text([
                          if (dataset['canQuery'] == true) '查询',
                          if (dataset['canExplore'] == true) 'NL2SQL',
                          if (dataset['canExport'] == true) '导出',
                        ].join(' · ')),
                      ),
                  ]),
                );
              },
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('关闭')),
          ],
        ),
      ),
    );
  }

  void _refreshCatalog() {
    final next = _loadCatalog();
    setState(() {
      _catalog = next;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _catalog,
        builder: (context, snapshot) {
          final actions = <Widget>[
            OutlinedButton.icon(
              onPressed: _showDatasets,
              icon: const Icon(Icons.dataset_outlined, size: 18),
              label: const Text('已授权数据集'),
            ),
            if (widget.onOpenOntology != null)
              OutlinedButton.icon(
                onPressed: widget.onOpenOntology,
                icon: const Icon(Icons.account_tree_outlined, size: 18),
                label: const Text('本体配置'),
              ),
          ];
          return Column(children: [
            Expanded(
                child: EmployeePage(
                    title: '企业数据',
                    controller: _scroll,
                    actions: actions,
                    children: [
                  if (_loadingHistory) const LinearProgressIndicator(),
                  if (_error case final error?)
                    EmployeeMessage(error, retry: _loadHistory),
                  if (widget.capabilityNotice case final notice?)
                    EmployeeMessage(notice),
                  if (_hasOlder && !_loadingHistory)
                    TextButton(
                        onPressed: _busy ? null : _loadHistory,
                        child: const Text('加载更早的查询')),
                  for (final turn in _turns) _turn(turn, snapshot.data),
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
                              hintText: '例如，按月统计还款金额', counterText: ''))),
                  const SizedBox(width: 8),
                  FilledButton(
                      onPressed: _busy || _loadingHistory ? null : _ask,
                      child: const Text('生成查询计划')),
                ])),
          ]);
        },
      );

  Widget _turn(_DataTurn turn, List<Json>? catalog) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(
          alignment: Alignment.centerRight,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(turn.question),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (turn.progress.isNotEmpty)
          _QueryProgress(
              messages: turn.progress,
              live: !turn.complete && turn.error == null),
        if (!turn.complete && turn.error == null)
          const LinearProgressIndicator(),
        if (turn.error case final error?) EmployeeMessage(error),
        if (turn.presentation == 'ALIGN_MONTH')
          _MonthlyComparison(queries: turn.queries),
        for (final view in turn.queries)
          _plan(
            view,
            catalog
                ?.where((row) => row['id'] == view.query['datasetId'])
                .firstOrNull,
            catalog != null,
            showQuestion: view.query['question'] != turn.question,
          ),
      ]),
    );
  }
}

class _DataTurn {
  _DataTurn({required this.question});

  factory _DataTurn.fromHistory(Json value) {
    final turn = _DataTurn(question: '${value['question'] ?? ''}');
    turn._read(value);
    turn.complete = true;
    return turn;
  }

  final String question;
  final progress = <String>[];
  final queries = <_DataQueryView>[];
  bool complete = false;
  String? error, requestId;
  String? presentation;

  void apply(Json event) {
    switch (event['type']) {
      case 'progress':
        if (event['message'] case final String message
            when message.isNotEmpty) {
          progress.add(message);
        }
      case 'query':
        _add(object(event['query']));
      case 'complete':
        _read(object(event['turn']));
        complete = true;
      case 'error':
        error = '${event['message'] ?? '查询失败'}';
    }
  }

  void _read(Json value) {
    presentation = value['presentation'] as String?;
    if (value['queries'] is List) {
      for (final query in items(value['queries'])) {
        _add(query);
      }
    } else if (value['id'] != null) {
      _add(value);
    }
    if (value['progress'] is List) {
      final persisted = (value['progress'] as List)
          .map((event) => event is String ? event : object(event)['message'])
          .whereType<String>()
          .where((message) => message.isNotEmpty)
          .toList();
      if (persisted.isNotEmpty) {
        progress
          ..clear()
          ..addAll(persisted);
      }
    }
  }

  void _add(Json query) {
    if (query.isEmpty) return;
    final id = query['id'];
    final view = id == null
        ? null
        : queries.where((item) => item.query['id'] == id).firstOrNull;
    if (view == null) {
      queries.add(_DataQueryView(query));
    } else {
      view.query = query;
    }
  }
}

class _MonthlyComparison extends StatelessWidget {
  const _MonthlyComparison({required this.queries});

  final List<_DataQueryView> queries;

  @override
  Widget build(BuildContext context) {
    if (queries.length < 2) return const SizedBox.shrink();
    final values = <Map<String, Object?>>[];
    final months = <String>{};
    final validMonth = RegExp(r'^\d{4}-(0[1-9]|1[0-2])(-01)?$');
    for (final view in queries) {
      final result = view.result;
      if (result == null ||
          object(view.query['plan'])['comparableMonth'] != true ||
          result['truncated'] == true ||
          object(result['validation'])['technicalStatus'] != 'PASSED') {
        return const SizedBox.shrink();
      }
      final columns = items(result['columns']);
      final dimension =
          columns.where((item) => item['role'] == 'dimension').firstOrNull;
      final metric =
          columns.where((item) => item['role'] == 'metric').firstOrNull;
      if (columns.length != 2 || dimension == null || metric == null) {
        return const SizedBox.shrink();
      }
      final series = <String, Object?>{};
      for (final row in items(result['rows'])) {
        final value = row[dimension['key']];
        if (value is! String || !validMonth.hasMatch(value)) {
          return const SizedBox.shrink();
        }
        final month = value.substring(0, 7);
        if (series.containsKey(month)) return const SizedBox.shrink();
        series[month] = row[metric['key']];
        months.add(month);
      }
      values.add(series);
    }
    return ExpansionTile(
      title: const Text('按月对照'),
      initiallyExpanded: true,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: [
              const DataColumn(label: Text('月份')),
              for (final view in queries)
                DataColumn(label: Text('${view.query['question']}')),
            ],
            rows: [
              for (final month in months.toList()..sort())
                DataRow(cells: [
                  DataCell(Text(month)),
                  for (final series in values)
                    DataCell(Text('${series[month] ?? '—'}')),
                ]),
            ],
          ),
        ),
      ],
    );
  }
}

class _QueryProgress extends StatelessWidget {
  const _QueryProgress({required this.messages, required this.live});

  final List<String> messages;
  final bool live;

  @override
  Widget build(BuildContext context) => live
      ? Semantics(
          liveRegion: true,
          label: messages.isEmpty ? null : '查询进度：${messages.last}',
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final message in messages) Text(message)],
            ),
          ),
        )
      : ExpansionTile(
          title: const Text('查询过程'),
          children: [
            for (final message in messages)
              ListTile(dense: true, title: Text(message)),
          ],
        );
}

class _DataQueryView {
  _DataQueryView(this.query);

  Json query;
  Json? result;
  final chart = GlobalKey();
  bool busy = false, ascending = true;
  int page = 0, tab = 0;
  String? error, sort;

  Object? get queryPath =>
      result?['queryPath'] ?? object(query['plan'])['queryPath'];

  void showResult(Json value) {
    result = value;
    page = 0;
    sort = null;
    ascending = true;
    tab = queryPath == _explorationQueryPath ? 1 : 0;
  }
}

class _ResultValidation {
  _ResultValidation(Json result) : _evidence = object(result['validation']);

  final Json _evidence;

  bool get recorded => _evidence.isNotEmpty;
  bool get businessMismatch => _evidence['businessStatus'] == 'MISMATCH';

  String get _structure => switch (_evidence['technicalStatus']) {
        'PASSED' => '结构校验通过',
        'NOT_CHECKED' => '结构未校验',
        _ => '结构校验状态未记录',
      };

  String? get _resultStatus => switch (_evidence['resultStatus']) {
        'COMPLETE' => '完整结果',
        'EMPTY' => '空结果',
        'TRUNCATED' => '结果已截断',
        _ => null,
      };

  String get _business => switch (_evidence['businessStatus']) {
        'MATCHED' => '已对账',
        'MISMATCH' => '对账不一致，待人工复核',
        'NOT_CHECKED' => '未对账',
        _ => '对账状态未记录',
      };

  String get summary => recorded
      ? [_structure, _resultStatus, _business].whereType<String>().join(' · ')
      : '校验信息不可用';

  List<String> details(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final checkedAt =
        DateTime.tryParse('${_evidence['checkedAt'] ?? ''}')?.toLocal();
    return [
      _structure,
      if (_resultStatus case final status?) status,
      _business,
      if (_evidence['baselineLabel'] case final String baseline
          when baseline.trim().isNotEmpty)
        '对账基准 · $baseline',
      if (_evidence['comparedRows'] case final int rows when rows >= 0)
        '比较行数 · $rows',
      if (_evidence['missingReferenceGroups'] case final int groups
          when groups >= 0)
        '缺少参考分组 · $groups',
      if (_evidence['extraReferenceGroups'] case final int groups
          when groups >= 0)
        '额外参考分组 · $groups',
      if (_evidence['differingGroups'] case final int groups when groups >= 0)
        '数值差异分组 · $groups',
      if (_comparedWindow case final window?)
        '比较区间 · ${window['from']} 至 ${window['to']} · ${window['timeZone']}',
      if (checkedAt != null)
        '校验时间 · ${localizations.formatShortDate(checkedAt)} ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(checkedAt))}',
      if (_evidence['businessReason'] case final String reason
          when reason.trim().isNotEmpty)
        reason,
    ];
  }

  Json? get _comparedWindow {
    final window = _evidence['comparedWindow'];
    if (window is! Map) return null;
    final range = object(window);
    final from = range['from'], to = range['to'], timeZone = range['timeZone'];
    if ([from, to, timeZone]
        .any((value) => value is! String || value.trim().isEmpty)) {
      return null;
    }
    return range;
  }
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
    String? metricLabel;
    Json? metricColumn;
    for (final column in columns.where((row) => row['role'] == 'metric')) {
      final key = '${column['key']}';
      if (rows.any((row) => row[key] is num)) {
        metric = key;
        metricLabel = _columnLabel(column);
        metricColumn = column;
        break;
      }
    }
    final dimensionColumn =
        columns.where((column) => column['role'] == 'dimension').firstOrNull;
    final dimension = dimensionColumn?['key'];
    final unit = '${metricColumn?['unit'] ?? ''}'.trim();
    final unitSuffix = unit.isEmpty ? '' : ' $unit';
    final maximum = rows.fold<double>(
        1,
        (value, row) =>
            math.max(value, ((row[metric] as num?) ?? 0).abs().toDouble()));
    final trend = dimension != null &&
        rows.isNotEmpty &&
        DateTime.tryParse('${rows.first[dimension]}') != null;
    final allObservations =
        rows.where((row) => row[metric] is num).toList(growable: false);
    if (trend && dimension != null) {
      allObservations.sort((left, right) {
        final leftTime = DateTime.tryParse('${left[dimension]}');
        final rightTime = DateTime.tryParse('${right[dimension]}');
        if (leftTime == null || rightTime == null) return 0;
        return leftTime.compareTo(rightTime);
      });
    }
    final observations = allObservations.take(20).toList(growable: false);
    final numericValues =
        observations.map((row) => (row[metric] as num).toDouble()).toList();
    final minimum =
        numericValues.isEmpty ? 0.0 : numericValues.reduce(math.min);
    final maximumValue =
        numericValues.isEmpty ? 0.0 : numericValues.reduce(math.max);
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
              Text('$metricLabel  ${rows.first[metric]}',
                  style: Theme.of(context).textTheme.headlineMedium)
            else ...[
              Text('$metricLabel · 前 ${observations.length} 个有效值'),
              if (unit.isNotEmpty || observations.isNotEmpty)
                Text(
                  [
                    if (unit.isNotEmpty) '单位 $unit',
                    if (observations.isNotEmpty)
                      '范围 ${_compactNumber(minimum)}$unitSuffix 至 ${_compactNumber(maximumValue)}$unitSuffix',
                  ].join(' · '),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              if (trend)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 58,
                        height: 150,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('${_compactNumber(maximumValue)}$unitSuffix',
                                style: Theme.of(context).textTheme.bodySmall),
                            Text('${_compactNumber(minimum)}$unitSuffix',
                                style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          children: [
                            SizedBox(
                              height: 132,
                              child: CustomPaint(
                                painter: _Trend(numericValues, colors.primary),
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${observations.first[dimension]}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                Text(
                                  '${observations.last[dimension]}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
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
                      Text('${row[metric]}$unitSuffix'),
                    ])),
              if (allObservations.length > observations.length)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '图表只展示前 ${observations.length} 个有效值；完整数据请查看表格或导出当前快照。',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ),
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
