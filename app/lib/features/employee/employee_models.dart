import 'package:flutter/material.dart';

import 'employee_api.dart';

/// Server 返回的一页数据。分页状态必须来自响应元数据，不能由记录数量猜测。
class PageSlice<T> {
  const PageSlice({
    required this.records,
    required this.page,
    required this.size,
    required this.total,
    required this.pages,
  });

  final List<T> records;
  final int page;
  final int size;
  final int total;
  final int pages;

  bool get hasPrevious => page > 1;
  bool get hasNext => page < pages;
  bool get isEmpty => records.isEmpty;

  factory PageSlice.fromResponse(
    dynamic response, {
    int fallbackPage = 1,
    int fallbackSize = 20,
  }) {
    final envelope = object(response);
    final rawRecords = response is List
        ? response
        : envelope['records'] ?? envelope['data'] ?? const [];
    final values = rawRecords is List
        ? rawRecords.whereType<Map>().map(object).toList()
        : <Json>[];
    final page =
        _positive(envelope['current'] ?? envelope['page'], fallbackPage);
    final size = _positive(envelope['size'], fallbackSize);
    final total = _nonNegative(envelope['total'], values.length);
    final pages = _positive(
      envelope['pages'],
      total == 0 ? 1 : (total + size - 1) ~/ size,
    );
    return PageSlice<T>(
      records: values.cast<T>(),
      page: page,
      size: size,
      total: total,
      pages: pages,
    );
  }

  static int _positive(Object? value, int fallback) {
    final parsed = value is num ? value.toInt() : int.tryParse('$value');
    return parsed == null || parsed < 1 ? fallback : parsed;
  }

  static int _nonNegative(Object? value, int fallback) {
    final parsed = value is num ? value.toInt() : int.tryParse('$value');
    return parsed == null || parsed < 0 ? fallback : parsed;
  }
}

PageSlice<Json> jsonPage(dynamic response) => response is PageSlice<Json>
    ? response
    : PageSlice<Json>.fromResponse(response);

enum CapabilityState { allowed, unavailable, unknown }

CapabilityState capabilityState(Json source, String key) {
  if (!source.containsKey(key) || source[key] == null) {
    return CapabilityState.unknown;
  }
  return source[key] == true
      ? CapabilityState.allowed
      : CapabilityState.unavailable;
}

String capabilityLabel(CapabilityState state) => switch (state) {
      CapabilityState.allowed => '可用',
      CapabilityState.unavailable => '当前不可用',
      CapabilityState.unknown => '能力状态未同步',
    };

enum EmployeeStatusContext {
  generic,
  approval,
  workflowInstance,
  workflowNode,
  scheduleRun,
}

String employeeStatusLabel(
  Object? value, {
  EmployeeStatusContext context = EmployeeStatusContext.generic,
}) {
  final status = '${value ?? ''}'.trim().toLowerCase();
  if (status == 'pending') {
    return switch (context) {
      EmployeeStatusContext.approval => '待审批',
      EmployeeStatusContext.workflowInstance => '待启动',
      EmployeeStatusContext.workflowNode ||
      EmployeeStatusContext.scheduleRun =>
        '待执行',
      EmployeeStatusContext.generic => '待处理',
    };
  }
  return switch (status) {
    '' => '未知状态',
    'queued' || 'submitting' => '排队中',
    'running' || 'active' => '进行中',
    'completed' || 'success' || 'succeeded' || 'passed' => '已完成',
    'completed_with_fallback' => '降级完成',
    'failed' || 'error' => '失败',
    'stopped' || 'cancelled' || 'canceled' => '已停止',
    'paused' || 'interrupted' || 'waiting' => '等待继续',
    'waiting_approval' ||
    'pending_approval' ||
    'waiting_for_approval' =>
      '等待审批',
    'blocked' => '已阻塞',
    'draft' => '草稿',
    'published' => '已发布',
    'archived' => '已归档',
    'unread' => '未读',
    'read' => '已读',
    'enabled' => '已启用',
    'disabled' => '已暂停',
    'not_checked' => '未校验',
    'matched' => '已对账',
    'mismatch' => '对账不一致',
    'complete' => '完整结果',
    'empty' => '空结果',
    'truncated' => '已截断',
    _ => status.replaceAll('_', ' '),
  };
}

String employeeResourceTypeLabel(Object? value) {
  final type = '${value ?? ''}'.trim().toLowerCase();
  return switch (type) {
    '' => '未分类',
    'approval' => '审批',
    'review_session' || 'workflow_review' => '工作流评审',
    'workflow_instance' => '工作流运行',
    'workflow' => '企业工作流',
    'schedule' => '定时任务',
    'notification' => '通知',
    'execution' => '任务执行',
    'artifact' => '工作产物',
    'project' => '项目',
    'conversation' => '会话',
    _ => type.replaceAll('_', ' '),
  };
}

String employeeDateTimeText(BuildContext context, Object? value,
    {bool includeTime = true}) {
  final parsed = value is DateTime
      ? value
      : DateTime.tryParse('${value ?? ''}')?.toLocal();
  if (parsed == null) return '时间未知';
  final localizations = MaterialLocalizations.of(context);
  final date = localizations.formatMediumDate(parsed);
  if (!includeTime) return date;
  final time = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(parsed),
  );
  return '$date $time';
}
