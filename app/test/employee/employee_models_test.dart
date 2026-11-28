import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/employee/employee_models.dart';

Map<String, dynamic> page(int count, int total, {int size = 20}) => {
      'records': [
        for (var index = 0; index < count; index++) {'id': '$index'},
      ],
      'total': total,
      'current': 1,
      'size': size,
      'pages': (total + size - 1) ~/ size,
    };

void main() {
  test('分页状态使用 Server total/current/size/pages，不依赖满页猜测', () {
    final empty = PageSlice<Map<String, dynamic>>.fromResponse(page(0, 0));
    expect(empty.total, 0);
    expect(empty.pages, 1);
    expect(empty.hasNext, isFalse);

    final exact = PageSlice<Map<String, dynamic>>.fromResponse(page(20, 20));
    expect(exact.hasNext, isFalse);

    final next = PageSlice<Map<String, dynamic>>.fromResponse(page(20, 21));
    expect(next.hasNext, isTrue);
    expect(next.pages, 2);

    final custom = PageSlice<Map<String, dynamic>>.fromResponse(
      page(7, 14, size: 7),
      fallbackSize: 20,
    );
    expect(custom.hasNext, isTrue);
    expect(custom.pages, 2);
  });

  test('能力字段缺失为未知，显式 false 为不可用', () {
    expect(capabilityState({}, 'canRun'), CapabilityState.unknown);
    expect(
      capabilityState({'canRun': false}, 'canRun'),
      CapabilityState.unavailable,
    );
    expect(
      capabilityState({'canRun': true}, 'canRun'),
      CapabilityState.allowed,
    );
  });

  test('pending 按业务上下文翻译', () {
    expect(employeeStatusLabel('pending'), '待处理');
    expect(
      employeeStatusLabel(
        'pending',
        context: EmployeeStatusContext.approval,
      ),
      '待审批',
    );
    expect(
      employeeStatusLabel(
        'pending',
        context: EmployeeStatusContext.workflowInstance,
      ),
      '待启动',
    );
    expect(
      employeeStatusLabel(
        'pending',
        context: EmployeeStatusContext.workflowNode,
      ),
      '待执行',
    );
  });
}
