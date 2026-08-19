import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/sample_home_data.dart';

void main() {
  test('sample home snapshot keeps the first-screen contract', () {
    expect(sampleHomeSnapshot.projects, isNotEmpty);
    expect(sampleHomeSnapshot.conversations, isNotEmpty);
    expect(sampleHomeSnapshot.pendingActions, isNotEmpty);
    expect(sampleHomeSnapshot.projects.first.id, isNotEmpty);
    expect(sampleHomeSnapshot.projects.first.path, startsWith('/workspace/'));
    expect(sampleHomeSnapshot.conversations.first.updatedAt,
        contains('2026-05-20'));
    expect(sampleHomeSnapshot.pendingActions.first.risk, RiskLevel.medium);
  });
}
