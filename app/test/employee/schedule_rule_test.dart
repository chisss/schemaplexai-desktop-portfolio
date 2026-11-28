import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/employee/schedule_rule.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('常见频率生成六段 Cron，不要求用户输入 Cron', () {
    expect(
      cronExpression(ScheduleRepeat.daily, const TimeOfDay(hour: 9, minute: 5)),
      '0 05 09 * * *',
    );
    expect(
      cronExpression(
        ScheduleRepeat.weekdays,
        const TimeOfDay(hour: 18, minute: 30),
      ),
      '0 30 18 * * MON-FRI',
    );
    expect(
      cronExpression(
        ScheduleRepeat.weekly,
        const TimeOfDay(hour: 8, minute: 0),
        weekday: 3,
      ),
      '0 00 08 * * WED',
    );
    expect(
      cronExpression(
        ScheduleRepeat.monthly,
        const TimeOfDay(hour: 8, minute: 0),
        dayOfMonth: 15,
      ),
      '0 00 08 15 * *',
    );
  });

  test('已有规则可反向恢复为人类可读模式', () {
    expect(
      repeatFromRule({'kind': 'cron', 'expression': '0 30 09 * * MON-FRI'}),
      ScheduleRepeat.weekdays,
    );
    expect(
      timeFromRule({'expression': '0 30 09 * * MON-FRI'}),
      const TimeOfDay(hour: 9, minute: 30),
    );
    expect(
      humanScheduleDescription(
        ScheduleRepeat.weekdays,
        const TimeOfDay(hour: 9, minute: 30),
      ),
      '每个工作日 09:30',
    );
  });

  test('设备时区通过系统通道读取 IANA 标识并拒绝非法值', () async {
    final channel = const MethodChannel('flutter_timezone');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getLocalTimezone') return 'Asia/Shanghai';
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
    expect(await deviceTimeZone(), 'Asia/Shanghai');
    expect(isValidIanaTimeZone('Asia/Shanghai'), isTrue);
    expect(isValidIanaTimeZone('CST'), isFalse);
    expect(isValidIanaTimeZone('UTC+08:00'), isFalse);
  });

  test('单次时间按目标 IANA 时区计算并使用对应 DST 偏移', () {
    final summer = isoInTimeZone(
      DateTime(2026, 7, 1),
      const TimeOfDay(hour: 9, minute: 30),
      'America/New_York',
    );
    final winter = isoInTimeZone(
      DateTime(2026, 12, 1),
      const TimeOfDay(hour: 9, minute: 30),
      'America/New_York',
    );
    final kolkata = isoInTimeZone(
      DateTime(2026, 12, 1),
      const TimeOfDay(hour: 9, minute: 30),
      'Asia/Kolkata',
    );
    expect(summer, endsWith('-04:00'));
    expect(winter, endsWith('-05:00'));
    expect(kolkata, endsWith('+05:30'));
  });

  test('已有 29–31 日规则可解析并明确短月策略', () {
    expect(dayOfMonthFromRule({'expression': '0 0 9 31 * *'}), 31);
    expect(
      humanScheduleDescription(
        ScheduleRepeat.monthly,
        const TimeOfDay(hour: 9, minute: 0),
        dayOfMonth: 31,
      ),
      contains('短月无此日期时跳过'),
    );
  });
}
