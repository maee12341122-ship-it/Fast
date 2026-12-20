import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lughz/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('installed app opens the game after its intro', (tester) async {
    app.main();

    await tester.pump();
    expect(find.text('لُغــز'), findsOneWidget);

    // The intro uses a 2.7-second timer followed by a 500ms route transition.
    await tester.pump(const Duration(milliseconds: 3300));
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('خريطة رحلتك'), findsOneWidget);
  });
}
