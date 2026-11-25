import 'package:flutter_test/flutter_test.dart';
import 'package:schemaplexai_desktop/app/schema_plex_desktop_app.dart';

void main() {
  testWidgets('production starts disconnected without local sample data',
      (tester) async {
    await tester.pumpWidget(const SchemaPlexDesktopApp());
    expect(find.text('SchemaPlex Desktop'), findsOneWidget);
    expect(find.text('连接企业工作空间'), findsOneWidget);
    expect(find.text('连接并开始工作'), findsOneWidget);
  });
}
