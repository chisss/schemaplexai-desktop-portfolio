import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/features/home/data/home_repository.dart';
import 'package:schemaplexai_desktop/native/native_desktop_client.dart';

void main() {
  test('home repository loads first-screen data from native client', () async {
    const client = SampleNativeDesktopClient();
    const repository = HomeRepository(client);

    final snapshot = await repository.loadSnapshot();

    expect(snapshot.projects, isNotEmpty);
    expect(snapshot.conversations, isNotEmpty);
    expect(snapshot.pendingActions, isNotEmpty);
  });
}
