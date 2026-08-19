import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/native/native_desktop_client.dart';

class HomeRepository {
  const HomeRepository(this._client);

  final NativeDesktopClient _client;

  Future<HomeSnapshot> loadSnapshot() {
    return _client.loadHomeSnapshot();
  }
}
