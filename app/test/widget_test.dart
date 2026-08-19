import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/schema_plex_desktop_app.dart';
import 'package:schemaplexai_desktop/native/native_desktop_client.dart';

void main() {
  testWidgets('app shell renders the desktop home screen', (tester) async {
    await tester.pumpWidget(
      const SchemaPlexDesktopApp(client: SampleNativeDesktopClient()),
    );
    await tester.pump();

    expect(find.text('SchemaPlexAI Desktop'), findsOneWidget);
  });
}
