import 'package:flutter/material.dart';

import 'employee_api.dart';
import 'employee_components.dart';
import 'employee_models.dart';
import 'employee_repository.dart';
import 'employee_widgets.dart';
import 'schedule_rule.dart';

class EmployeeSchedulePage extends StatefulWidget {
  const EmployeeSchedulePage({super.key, required this.api});
  final EmployeeApi api;

  @override
  State<EmployeeSchedulePage> createState() => _EmployeeSchedulePageState();
}

class _EmployeeSchedulePageState extends State<EmployeeSchedulePage> {
  late final _repo = EmployeeRepository(widget.api);
  late final Future<String?> _detectedTimeZone = deviceTimeZone();
  final _prompt = TextEditingController();
  final _requests = <String, String>{};
  Json? _history;
  int _refresh = 0;
  bool _parsing = false;

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  Future<void> _open({Json? row, String? suggestion}) async {
    if (_parsing) return;
    Json? draft;
    try {
      if (suggestion != null) {
        setState(() => _parsing = true);
        final timezone = await _detectedTimeZone;
        if (timezone != null) {
          draft = await widget.api.post('/desktop/schedules/draft', {
            'text': suggestion,
            'timezone': timezone,
          });
        }
      }
      if (!mounted) return;
      final timezone = await _detectedTimeZone;
      if (!mounted) return;
      final saved = await showDialog<bool>(
        context: context,
        builder: (_) => _ScheduleForm(
          api: widget.api,
          row: row,
          draft: draft,
          detectedTimeZone: timezone,
          suggestedText: draft == null ? suggestion : null,
        ),
      );
      if (saved == true && mounted) {
        setState(() => _refresh++);
        _prompt.clear();
      }
    } catch (error) {
      if (mounted) reportError(context, error);
    } finally {
      if (mounted) setState(() => _parsing = false);
    }
  }

  Future<void> _change(Json row, String action, VoidCallback reload) async {
    if (action == 'run' || action == 'delete') {
      final accepted = await confirmAction(
          context,
          action == 'run' ? '立即运行' : '删除定时任务',
          action == 'run' ? 'Server 将立即启动一次执行。' : '此任务将停止触发，已经生成的运行记录会保留。');
      if (!accepted || !mounted) return;
    }
    final id = keyOf(row);
    final key = '$id:$action';
    try {
      if (action == 'delete') {
        await widget.api.session.workspaceRequest(
            'DELETE', '/desktop/schedules/$id',
            query: {'expectedRevision': '${row['revision']}'});
      } else {
        await widget.api.post('/desktop/schedules/$id/$action', {
          'clientRequestId': _requests.putIfAbsent(key, requestId),
          'expectedRevision': row['revision'],
        });
      }
      _requests.remove(key);
      reload();
    } catch (error) {
      if (mounted) reportError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final history = _history;
    if (history != null) {
      return EmployeeList(
        title: '运行记录 · ${object(history['definition'])['name']}',
        search: false,
        actions: (_) => [
          TextButton(
              onPressed: () => setState(() => _history = null),
              child: const Text('返回定时任务'))
        ],
        load: (page, _) => widget.api.get(
            '/desktop/schedules/${keyOf(history)}/runs', {'page': '$page'}),
        tile: (_, run, __) => ListTile(
          title: Row(children: [
            EmployeeStatusBadge(
              run['status'],
              compact: true,
              context: EmployeeStatusContext.scheduleRun,
            ),
            const SizedBox(width: 8),
            Expanded(child: EmployeeDateTimeText(run['scheduledAt'])),
          ]),
          subtitle: Text('${run['errorSummary'] ?? run['executionId'] ?? ''}'),
        ),
      );
    }
    return Column(children: [
      Expanded(
          child: EmployeeTabs(
              title: '定时任务',
              labels: const ['我的任务', '推荐模板'],
              builder: (index) {
                if (index == 1) {
                  return EmployeePage(title: '推荐模板', children: [
                    for (final suggestion in const [
                      '每个工作日 09:00 汇总工作日报',
                      '每天 17:30 整理项目进展',
                      '每个工作日 10:00 提醒处理待办',
                      '每天 09:30 检查数据指标',
                    ])
                      ListTile(
                          leading: const Icon(Icons.schedule),
                          title: Text(suggestion),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: _parsing
                              ? null
                              : () => _open(suggestion: suggestion)),
                  ]);
                }
                return EmployeeList(
                  key: ValueKey(_refresh),
                  title: '我的任务',
                  search: false,
                  empty: '安排一项定时工作，或手动新建任务。',
                  actions: (reload) => [
                    IconButton(
                        onPressed: reload,
                        tooltip: '刷新',
                        icon: const Icon(Icons.refresh)),
                    FilledButton.icon(
                        onPressed: () => _open(),
                        icon: const Icon(Icons.add),
                        label: const Text('新建')),
                  ],
                  load: (page, _) => _repo.schedules(page: page),
                  tile: (_, row, reload) {
                    final definition = object(row['definition']);
                    final enabled = row['enabled'] == true;
                    return Card(
                        child: ListTile(
                      leading: Icon(enabled
                          ? Icons.schedule
                          : Icons.pause_circle_outline),
                      title: Text('${definition['name']}'),
                      subtitle: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          EmployeeStatusBadge(
                            enabled ? 'enabled' : 'disabled',
                            compact: true,
                          ),
                          if (row['nextRunAt'] != null)
                            EmployeeDateTimeText(
                              row['nextRunAt'],
                              prefix: '下次',
                            )
                          else
                            const Text('无下一次触发'),
                        ],
                      ),
                      onTap: () => _open(row: row),
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) {
                          if (action == 'history') {
                            setState(() => _history = row);
                          } else {
                            _change(row, action, reload);
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                              value: enabled ? 'disable' : 'enable',
                              child: Text(enabled ? '暂停' : '恢复')),
                          const PopupMenuItem(
                              value: 'run', child: Text('立即运行')),
                          const PopupMenuItem(
                              value: 'history', child: Text('查看历史')),
                          const PopupMenuItem(
                              value: 'delete', child: Text('删除')),
                        ],
                      ),
                    ));
                  },
                );
              })),
      const Divider(height: 1),
      Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(
                child: TextField(
                    controller: _prompt,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                        hintText: '安排一项定时工作…', counterText: ''),
                    onSubmitted: (value) {
                      if (value.trim().isNotEmpty) {
                        _open(suggestion: value.trim());
                      }
                    })),
            const SizedBox(width: 8),
            FilledButton(
                onPressed: _parsing
                    ? null
                    : () {
                        if (_prompt.text.trim().isNotEmpty) {
                          _open(suggestion: _prompt.text.trim());
                        }
                      },
                child: Text(_parsing ? '解析中' : '生成草稿')),
          ])),
    ]);
  }
}

class _ScheduleForm extends StatefulWidget {
  const _ScheduleForm({
    required this.api,
    this.row,
    this.draft,
    this.detectedTimeZone,
    this.suggestedText,
  });
  final EmployeeApi api;
  final Json? row, draft;
  final String? detectedTimeZone;
  final String? suggestedText;
  @override
  State<_ScheduleForm> createState() => _ScheduleFormState();
}

class _ScheduleFormState extends State<_ScheduleForm> {
  final _form = GlobalKey<FormState>();
  final _request = requestId();
  late final _definition = object(widget.row?['definition']);
  late final _rule =
      object(_definition['schedule'] ?? widget.draft?['schedule']);
  late String _name = '${_definition['name'] ?? ''}';
  late String _prompt =
      '${_definition['prompt'] ?? widget.draft?['prompt'] ?? widget.suggestedText ?? ''}';
  late String _targetType =
      '${object(_definition['target'])['type'] ?? 'agent'}';
  late String? _target = object(_definition['target'])['id']?.toString();
  late String? _project = _definition['projectId']?.toString();
  late ScheduleRepeat _repeat = repeatFromRule(_rule);
  late TimeOfDay _time = timeFromRule(_rule);
  late DateTime _onceDate =
      onceFromRule(_rule) ?? DateTime.now().add(const Duration(days: 1));
  late int _weekday = weekdayFromRule(_rule);
  late int _dayOfMonth = dayOfMonthFromRule(_rule);
  late String _timezone =
      '${_rule['timezone'] ?? widget.detectedTimeZone ?? ''}';
  late String _advanced = '${_rule['expression'] ?? '0 0 9 * * MON-FRI'}';
  late bool _notify = _definition['notifyInApp'] == true;
  late Future<List<List<Json>>> _choices = _load();
  String? _error;
  List<dynamic>? _preview;
  bool _busy = false;

  Future<List<List<Json>>> _load() async => (await Future.wait([
        widget.api.get('/desktop/catalog/experts', {'size': '100'}),
        widget.api.get('/desktop/workflows', {'size': '100'}),
        widget.api.get('/desktop/workbenches', {'size': '100'}),
        widget.api.get('/employee-projects', {'size': '100'}),
      ]))
          .map(items)
          .toList();

  Json _rulePayload() => {
        'kind': _repeat == ScheduleRepeat.once ? 'once' : 'cron',
        'timezone': _timezone.trim(),
        if (_repeat == ScheduleRepeat.once)
          'runAt': isoInTimeZone(_onceDate, _time, _timezone.trim())
        else
          'expression': cronExpression(
            _repeat,
            _time,
            weekday: _weekday,
            dayOfMonth: _dayOfMonth,
            advanced: _advanced,
          ),
      };

  Future<void> _submit(bool save) async {
    if (_busy || !_form.currentState!.validate()) return;
    if (_repeat == ScheduleRepeat.advanced && _advanced.trim().isEmpty) {
      setState(() => _error = '高级模式需要填写六段 Cron 表达式。');
      return;
    }
    if (_timezone.trim().isEmpty) {
      setState(() => _error = '请选择或填写设备时区。');
      return;
    }
    if (!isValidIanaTimeZone(_timezone)) {
      setState(() => _error = '请输入有效的 IANA 时区，例如 Asia/Shanghai。');
      return;
    }
    if (_repeat == ScheduleRepeat.once &&
        !isFutureInTimeZone(_onceDate, _time, _timezone.trim())) {
      setState(() => _error = '单次执行时间必须晚于当前时间。');
      return;
    }
    if (save && (_target == null || _preview == null || _preview!.isEmpty)) {
      setState(() => _error = '先选择执行目标并确认预览时间。');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!save) {
        final response =
            await widget.api.post('/desktop/schedules/preview', _rulePayload());
        if (mounted) {
          setState(() => _preview = response['nextRuns'] as List? ?? []);
        }
        return;
      }
      final body = {
        'name': _name.trim(),
        'prompt': _prompt.trim(),
        'target': {'type': _targetType, 'id': _target},
        'projectId': _project,
        'schedule': _rulePayload(),
        'clientRequestId': _request,
        'notifyInApp': _notify,
        if (widget.row != null) 'expectedRevision': widget.row!['revision'],
      };
      if (widget.row == null) {
        await widget.api.post('/desktop/schedules', body);
      } else {
        await widget.api
            .patch('/desktop/schedules/${keyOf(widget.row!)}', body);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String label, String initial, ValueChanged<String> change,
          {int lines = 1, bool affectsRule = false}) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextFormField(
            initialValue: initial,
            maxLines: lines,
            enabled: !_busy,
            decoration: InputDecoration(labelText: label),
            validator: (value) =>
                (value ?? '').trim().isEmpty ? '请输入$label' : null,
            onChanged: (value) {
              change(value);
              if (affectsRule) {
                setState(() {
                  _preview = null;
                  _error = null;
                });
              }
            },
          ));

  void _ruleChanged(VoidCallback change) {
    change();
    if (_preview != null || _error != null) {
      setState(() {
        _preview = null;
        _error = null;
      });
    } else {
      setState(() {});
    }
  }

  Future<void> _chooseDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _onceDate.isBefore(now) ? now : _onceDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5, 12, 31),
      helpText: '选择执行日期',
    );
    if (picked != null && mounted) {
      _ruleChanged(() => _onceDate = picked);
    }
  }

  Future<void> _chooseTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      helpText: '选择执行时间',
    );
    if (picked != null && mounted) {
      _ruleChanged(() => _time = picked);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.row != null
            ? '编辑定时任务'
            : widget.draft != null
                ? '确认定时任务草稿'
                : '新建定时任务'),
        content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
                child: Form(
                    key: _form,
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _field('名称', _name, (v) => _name = v),
                          _field('工作内容', _prompt, (v) => _prompt = v, lines: 3),
                          FutureBuilder(
                              future: _choices,
                              builder: (context, snapshot) {
                                if (snapshot.hasError) {
                                  return EmployeeMessage('${snapshot.error}',
                                      retry: () =>
                                          setState(() => _choices = _load()));
                                }
                                if (!snapshot.hasData) {
                                  return const LinearProgressIndicator();
                                }
                                final sets = snapshot.data!;
                                final rows = switch (_targetType) {
                                  'workflow' => sets[1]
                                      .where((row) => row['canRun'] == true),
                                  'workbench' => sets[2],
                                  _ => sets[0]
                                      .where((row) => row['canUse'] == true),
                                };
                                return Column(children: [
                                  DropdownButtonFormField<String>(
                                      initialValue: _targetType,
                                      decoration: const InputDecoration(
                                          labelText: '目标类型'),
                                      items: const [
                                        DropdownMenuItem(
                                            value: 'agent', child: Text('专家')),
                                        DropdownMenuItem(
                                            value: 'workflow',
                                            child: Text('企业工作流')),
                                        DropdownMenuItem(
                                            value: 'workbench',
                                            child: Text('专属工作台')),
                                      ],
                                      onChanged: _busy
                                          ? null
                                          : (value) => setState(() {
                                                _targetType = value!;
                                                _target = null;
                                              })),
                                  const SizedBox(height: 10),
                                  DropdownButtonFormField<String>(
                                      key: ValueKey(_targetType),
                                      initialValue: rows.any(
                                              (row) => row['id'] == _target)
                                          ? _target
                                          : null,
                                      isExpanded: true,
                                      decoration: const InputDecoration(
                                          labelText: '执行目标'),
                                      items: [
                                        for (final row in rows)
                                          DropdownMenuItem(
                                              value: '${row['id']}',
                                              child: Text('${row['name']}'))
                                      ],
                                      onChanged: _busy
                                          ? null
                                          : (value) =>
                                              setState(() => _target = value)),
                                  const SizedBox(height: 10),
                                  DropdownButtonFormField<String>(
                                      initialValue: sets[3].any(
                                              (row) => row['id'] == _project)
                                          ? _project
                                          : '',
                                      isExpanded: true,
                                      decoration: const InputDecoration(
                                          labelText: '项目'),
                                      items: [
                                        const DropdownMenuItem(
                                            value: '', child: Text('未关联')),
                                        for (final row in sets[3])
                                          DropdownMenuItem(
                                              value: '${row['id']}',
                                              child: Text('${row['name']}'))
                                      ],
                                      onChanged: _busy
                                          ? null
                                          : (value) => _project =
                                              value == '' ? null : value),
                                ]);
                              }),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<ScheduleRepeat>(
                            initialValue: _repeat,
                            decoration:
                                const InputDecoration(labelText: '执行频率'),
                            items: [
                              for (final repeat in ScheduleRepeat.values)
                                DropdownMenuItem(
                                  value: repeat,
                                  child: Text(repeat.label),
                                ),
                            ],
                            onChanged: _busy
                                ? null
                                : (value) {
                                    if (value == null) return;
                                    _ruleChanged(() => _repeat = value);
                                  },
                          ),
                          const SizedBox(height: 10),
                          if (_repeat == ScheduleRepeat.once) ...[
                            Text('日期与时间按下方目标时区解释：$_timezone'),
                            const SizedBox(height: 6),
                            Row(children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _busy ? null : _chooseDate,
                                  icon: const Icon(
                                      Icons.calendar_today_outlined,
                                      size: 17),
                                  label: Text(
                                      '${_onceDate.year}-${_onceDate.month.toString().padLeft(2, '0')}-${_onceDate.day.toString().padLeft(2, '0')}'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _busy ? null : _chooseTime,
                                  icon: const Icon(Icons.schedule_outlined,
                                      size: 17),
                                  label: Text(
                                      '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}'),
                                ),
                              ),
                            ]),
                          ] else if (_repeat != ScheduleRepeat.advanced) ...[
                            if (_repeat == ScheduleRepeat.weekly ||
                                _repeat == ScheduleRepeat.monthly)
                              const SizedBox(height: 10),
                            if (_repeat == ScheduleRepeat.weekly)
                              DropdownButtonFormField<int>(
                                initialValue: _weekday,
                                decoration:
                                    const InputDecoration(labelText: '星期'),
                                items: [
                                  for (var day = 1; day <= 7; day++)
                                    DropdownMenuItem(
                                      value: day,
                                      child: Text(switch (day) {
                                        1 => '周一',
                                        2 => '周二',
                                        3 => '周三',
                                        4 => '周四',
                                        5 => '周五',
                                        6 => '周六',
                                        _ => '周日',
                                      }),
                                    ),
                                ],
                                onChanged: _busy
                                    ? null
                                    : (value) {
                                        if (value == null) return;
                                        _ruleChanged(() => _weekday = value);
                                      },
                              ),
                            if (_repeat == ScheduleRepeat.monthly)
                              DropdownButtonFormField<int>(
                                initialValue: _dayOfMonth,
                                decoration: const InputDecoration(
                                  labelText: '每月日期',
                                  helperText: '29–31 日在不存在该日期的短月跳过',
                                ),
                                items: [
                                  for (var day = 1; day <= 31; day++)
                                    DropdownMenuItem(
                                      value: day,
                                      child: Text('$day 日'),
                                    ),
                                ],
                                onChanged: _busy
                                    ? null
                                    : (value) {
                                        if (value == null) return;
                                        _ruleChanged(() => _dayOfMonth = value);
                                      },
                              ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : _chooseTime,
                              icon:
                                  const Icon(Icons.schedule_outlined, size: 17),
                              label: Text(
                                  '执行时间 ${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}'),
                            ),
                          ] else
                            _field('六段 Cron 表达式', _advanced, (value) {
                              _advanced = value;
                            }, affectsRule: true),
                          const SizedBox(height: 10),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerLow,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(children: [
                                const Icon(Icons.event_repeat_outlined,
                                    size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    humanScheduleDescription(
                                      _repeat,
                                      _time,
                                      once: _onceDate,
                                      weekday: _weekday,
                                      dayOfMonth: _dayOfMonth,
                                    ),
                                  ),
                                ),
                              ]),
                            ),
                          ),
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: const Text('高级设置'),
                            subtitle: Text(_timezone.isEmpty
                                ? '无法自动读取系统时区，请手动填写'
                                : '目标时区 · $_timezone'),
                            children: [
                              _field('目标时区（IANA）', _timezone, (value) {
                                _timezone = value;
                              }, affectsRule: true),
                            ],
                          ),
                          if (_timezone.isEmpty)
                            const EmployeeMessage(
                              '无法读取系统 IANA 时区。请展开高级设置并手动填写，例如 Asia/Shanghai；不会按 UTC 偏移猜测。',
                            ),
                          CheckboxListTile(
                              title: const Text('完成后发送站内通知'),
                              value: _notify,
                              onChanged: _busy
                                  ? null
                                  : (value) =>
                                      setState(() => _notify = value == true)),
                          const Text('同一任务运行中时跳过重复触发。错过的触发不补跑。'),
                          if (_preview case final preview?) ...[
                            const SizedBox(height: 8),
                            Text(preview.isEmpty ? '规则没有未来触发时间' : '未来触发时间'),
                            for (final time in preview)
                              Text(
                                formatInstantInTimeZone(time, _timezone),
                              ),
                          ],
                          if (_error case final error?) EmployeeMessage(error),
                        ])))),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('取消')),
          OutlinedButton(
              onPressed: _busy ? null : () => _submit(false),
              child: const Text('预览')),
          FilledButton(
              onPressed: _busy ? null : () => _submit(true),
              child: const Text('保存')),
        ],
      );
}
