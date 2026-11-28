import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

import 'employee_api.dart';

enum ScheduleRepeat {
  once('单次'),
  daily('每天'),
  weekdays('每个工作日'),
  weekly('每周'),
  monthly('每月'),
  advanced('高级 Cron');

  const ScheduleRepeat(this.label);
  final String label;
}

const _weekdayCodes = {
  1: 'MON',
  2: 'TUE',
  3: 'WED',
  4: 'THU',
  5: 'FRI',
  6: 'SAT',
  7: 'SUN',
};

const _weekdayLabels = {
  1: '周一',
  2: '周二',
  3: '周三',
  4: '周四',
  5: '周五',
  6: '周六',
  7: '周日',
};

bool _timeZonesInitialized = false;

void _ensureTimeZones() {
  if (_timeZonesInitialized) return;
  timezone_data.initializeTimeZones();
  _timeZonesInitialized = true;
}

Future<String?> deviceTimeZone() async {
  final environment = Platform.environment['TZ']?.trim();
  if (environment != null &&
      RegExp(r'^[A-Za-z_]+(?:/[A-Za-z0-9_+\-]+)+$').hasMatch(environment)) {
    return environment;
  }
  try {
    final info = await FlutterTimezone.getLocalTimezone();
    return isValidIanaTimeZone(info.identifier) ? info.identifier : null;
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  } on ArgumentError {
    return null;
  }
}

bool isValidIanaTimeZone(String value) {
  _ensureTimeZones();
  try {
    timezone.getLocation(value.trim());
    return true;
  } on timezone.LocationNotFoundException {
    return false;
  }
}

ScheduleRepeat repeatFromRule(Json rule) {
  if ('${rule['kind']}' == 'once') return ScheduleRepeat.once;
  final expression = '${rule['expression'] ?? ''}'.trim();
  if (expression.isEmpty) return ScheduleRepeat.weekdays;
  if (RegExp(r'^0 \d{1,2} \d{1,2} \* \* \*$').hasMatch(expression)) {
    return ScheduleRepeat.daily;
  }
  if (RegExp(r'^0 \d{1,2} \d{1,2} \* \* MON-FRI$').hasMatch(expression)) {
    return ScheduleRepeat.weekdays;
  }
  if (RegExp(r'^0 \d{1,2} \d{1,2} \* \* (MON|TUE|WED|THU|FRI|SAT|SUN)$')
      .hasMatch(expression)) {
    return ScheduleRepeat.weekly;
  }
  if (RegExp(r'^0 \d{1,2} \d{1,2} \d{1,2} \* \*$').hasMatch(expression)) {
    return ScheduleRepeat.monthly;
  }
  return ScheduleRepeat.advanced;
}

TimeOfDay timeFromRule(Json rule) {
  final expression = '${rule['expression'] ?? ''}'.trim().split(RegExp(r'\s+'));
  if (expression.length >= 3) {
    final minute = int.tryParse(expression[1]);
    final hour = int.tryParse(expression[2]);
    if (hour != null && minute != null && hour < 24 && minute < 60) {
      return TimeOfDay(hour: hour, minute: minute);
    }
  }
  final runAt = DateTime.tryParse('${rule['runAt'] ?? ''}')?.toLocal();
  return runAt == null
      ? const TimeOfDay(hour: 9, minute: 0)
      : TimeOfDay.fromDateTime(runAt);
}

int weekdayFromRule(Json rule) {
  final expression = '${rule['expression'] ?? ''}'.trim().split(RegExp(r'\s+'));
  final code = expression.lastOrNull;
  return _weekdayCodes.entries
          .where((entry) => entry.value == code)
          .map((entry) => entry.key)
          .firstOrNull ??
      1;
}

int dayOfMonthFromRule(Json rule) {
  final expression = '${rule['expression'] ?? ''}'.trim().split(RegExp(r'\s+'));
  return expression.length >= 4 ? int.tryParse(expression[3]) ?? 1 : 1;
}

DateTime? onceFromRule(Json rule) {
  final parsed = DateTime.tryParse('${rule['runAt'] ?? ''}');
  if (parsed == null) return null;
  final zone = '${rule['timezone'] ?? ''}'.trim();
  if (zone.isEmpty || !isValidIanaTimeZone(zone)) return parsed.toLocal();
  _ensureTimeZones();
  return timezone.TZDateTime.from(parsed.toUtc(), timezone.getLocation(zone));
}

String cronExpression(
  ScheduleRepeat repeat,
  TimeOfDay time, {
  int weekday = 1,
  int dayOfMonth = 1,
  String advanced = '',
}) {
  if (repeat == ScheduleRepeat.advanced) return advanced.trim();
  final minute = time.minute.toString().padLeft(2, '0');
  final hour = time.hour.toString().padLeft(2, '0');
  return switch (repeat) {
    ScheduleRepeat.daily => '0 $minute $hour * * *',
    ScheduleRepeat.weekdays => '0 $minute $hour * * MON-FRI',
    ScheduleRepeat.weekly =>
      '0 $minute $hour * * ${_weekdayCodes[weekday] ?? 'MON'}',
    ScheduleRepeat.monthly => '0 $minute $hour $dayOfMonth * *',
    ScheduleRepeat.once || ScheduleRepeat.advanced => advanced.trim(),
  };
}

String humanScheduleDescription(
  ScheduleRepeat repeat,
  TimeOfDay time, {
  DateTime? once,
  int weekday = 1,
  int dayOfMonth = 1,
}) {
  final clock = _clock(time);
  return switch (repeat) {
    ScheduleRepeat.once when once != null =>
      '${once.year}年${once.month}月${once.day}日 $clock 执行一次',
    ScheduleRepeat.once => '选择单次执行日期与时间',
    ScheduleRepeat.daily => '每天 $clock',
    ScheduleRepeat.weekdays => '每个工作日 $clock',
    ScheduleRepeat.weekly => '每${_weekdayLabels[weekday] ?? '周一'} $clock',
    ScheduleRepeat.monthly when dayOfMonth >= 29 =>
      '每月 $dayOfMonth 日 $clock（短月无此日期时跳过）',
    ScheduleRepeat.monthly => '每月 $dayOfMonth 日 $clock',
    ScheduleRepeat.advanced => '按高级 Cron 规则执行',
  };
}

String isoInTimeZone(DateTime date, TimeOfDay time, String zoneName) {
  _ensureTimeZones();
  final value = timezone.TZDateTime(
    timezone.getLocation(zoneName),
    date.year,
    date.month,
    date.day,
    time.hour,
    time.minute,
  );
  final offset = value.timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  final absolute = offset.abs();
  return '${_dateClock(value)}'
      '$sign${absolute.inHours.toString().padLeft(2, '0')}:'
      '${(absolute.inMinutes % 60).toString().padLeft(2, '0')}';
}

bool isFutureInTimeZone(DateTime date, TimeOfDay time, String zoneName) {
  _ensureTimeZones();
  final value = timezone.TZDateTime(
    timezone.getLocation(zoneName),
    date.year,
    date.month,
    date.day,
    time.hour,
    time.minute,
  );
  return value.toUtc().isAfter(DateTime.now().toUtc());
}

String formatInstantInTimeZone(Object? value, String zoneName) {
  final instant = DateTime.tryParse('${value ?? ''}')?.toUtc();
  if (instant == null || !isValidIanaTimeZone(zoneName)) {
    return '时间未知 · $zoneName';
  }
  _ensureTimeZones();
  final local = timezone.TZDateTime.from(
    instant,
    timezone.getLocation(zoneName),
  );
  return '${_dateClock(local)} · $zoneName';
}

String _dateClock(DateTime value) =>
    '${value.year}-${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}T'
    '${value.hour.toString().padLeft(2, '0')}:'
    '${value.minute.toString().padLeft(2, '0')}:00';

String _clock(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
