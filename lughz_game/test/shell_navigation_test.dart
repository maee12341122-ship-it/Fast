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
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: LughzTheme.dark(),
        home: const ShellScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // ShellScreen intentionally builds only the active tab and switches it
    // with AnimatedSwitcher; assert the active tab identity rather than an
    // implementation detail from the previous IndexedStack layout.
    expect(find.byKey(const ValueKey('tab-home')), findsOneWidget);
    expect(find.text('الرئيسية'), findsWidgets);

    await tester.tap(find.text('المهام').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('tab-missions')), findsOneWidget);
    expect(find.text('مهمات اليوم'), findsOneWidget);

    await tester.tap(find.text('الرحلة').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('tab-journey')), findsOneWidget);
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
