import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/screens/shell_screen.dart';
import 'package:lughz/src/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'lughz_first_run_welcome_seen_v1': true,
    });
  });

  testWidgets('tab switching keeps a visible page instead of a blank body',
      (tester) async {
    await tester.view.setPhysicalSize(const Size(900, 1800));
    await tester.view.setDevicePixelRatio(1);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: LughzTheme.dark(),
        home: const ShellScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(IndexedStack), findsOneWidget);
    expect(find.text('الرئيسية'), findsWidgets);

    await tester.tap(find.text('المهام').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('مهمات اليوم'), findsOneWidget);

    await tester.tap(find.text('الرحلة').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('أطلس لُغز'), findsOneWidget);

    final bodyBackground = tester.widget<ColoredBox>(
      find.descendant(
        of: find.byType(ShellScreen),
        matching: find.byWidgetPredicate(
          (widget) => widget is ColoredBox && widget.color == LughzTheme.ink,
        ),
      ).first,
    );
    expect(bodyBackground.color, LughzTheme.ink);
  });
}
