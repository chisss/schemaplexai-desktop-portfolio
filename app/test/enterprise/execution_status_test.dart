import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/enterprise/execution_status.dart';

void main() {
  test('安全阻断是终态，安全暂停是等待态', () {
    expect(const ExecutionStatus('blocked_by_security').terminal, isTrue);
    expect(
        const ExecutionStatus('blocked_by_security').securityBlocked, isTrue);
    expect(const ExecutionStatus('paused').waiting, isTrue);
    expect(const ExecutionStatus('paused').securityPaused, isTrue);
    expect(const ExecutionStatus('paused').terminal, isFalse);
    expect(const ExecutionStatus('failed_final').terminal, isTrue);
  });
}
