import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/employee/employee_workflow.dart';

void main() {
  test('运行输入按契约严格解析，不静默转换非法值', () {
    expect(parseWorkflowInputValue('boolean', 'true'), isTrue);
    expect(parseWorkflowInputValue('boolean', 'false'), isFalse);
    expect(
      () => parseWorkflowInputValue('boolean', 'yes'),
      throwsFormatException,
    );
    expect(parseWorkflowInputValue('integer', '12'), 12);
    expect(
      () => parseWorkflowInputValue('integer', '1.5'),
      throwsFormatException,
    );
    expect(parseWorkflowInputValue('number', '1.5'), 1.5);
    expect(parseWorkflowInputValue('object', '{"a":1}'), {'a': 1});
    expect(parseWorkflowInputValue('array', '[1,2]'), [1, 2]);
    expect(
      () => parseWorkflowInputValue('object', '[]'),
      throwsFormatException,
    );
    expect(
      () => parseWorkflowInputValue('array', '{}'),
      throwsFormatException,
    );
  });

  test('无输入契约时不注入 workflowGoal 等预设必填项', () {
    final inputs = workflowRunInputDefinitions({
      'definition': {
        'nodes': [
          {
            'type': 'agent',
            'data': {
              'config': {'agentId': 'agent-1'}
            }
          },
        ],
      },
    });
    expect(inputs, isEmpty);
  });

  test('节点高级 JSON 与表单按实际修改字段合并', () {
    final untouched = mergeWorkflowNodeConfig(
      advancedConfig: {
        'agentId': 'from-advanced',
        'nested': {'keep': true},
      },
      initialFields: {'agentId': 'old', 'timeoutMinutes': ''},
      currentFields: {'agentId': 'old', 'timeoutMinutes': ''},
    );
    expect(untouched['agentId'], 'from-advanced');
    expect(untouched['nested'], {'keep': true});

    final changed = mergeWorkflowNodeConfig(
      advancedConfig: {
        'agentId': 'from-advanced',
        'nested': {'keep': true},
      },
      initialFields: {'agentId': 'old', 'timeoutMinutes': ''},
      currentFields: {'agentId': 'new', 'timeoutMinutes': '15'},
    );
    expect(changed['agentId'], 'new');
    expect(changed['timeoutMinutes'], 15);
    expect(changed['nested'], {'keep': true});

    final removed = mergeWorkflowNodeConfig(
      advancedConfig: {'agentId': 'old'},
      initialFields: {'agentId': 'old'},
      currentFields: {'agentId': ''},
    );
    expect(removed, isNot(contains('agentId')));
  });
}
