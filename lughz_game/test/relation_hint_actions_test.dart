import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/content.dart';
import 'package:lughz/src/models.dart';
import 'package:lughz/src/screens/challenge_engine.dart';
import 'package:lughz/src/screens/relation_engine.dart';
import 'package:lughz/src/services/hint_service.dart';
import 'package:lughz/src/theme.dart';
import 'package:lughz/src/widgets/puzzle_symbol.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpHintUi(WidgetTester tester) async {
    // The game UI contains repeating decorative animations, so pumpAndSettle
    // can wait forever even after the hint action has completed.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await HintService.instance.resetForTesting();
  });

  testWidgets('common-link first hint crosses out one wrong option once',
      (tester) async {
    final level = levels.firstWhere(
      (item) => item.type == PuzzleType.commonLink &&
          item.options.length >= 3 &&
          item.correctChoice >= 0 &&
          item.correctChoice < item.options.length,
    );

    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: LughzTheme.dark(),
        home: Scaffold(body: RelationEngine(level: level)),
      ),
    );
    await pumpHintUi(tester);

    final hintButton = find.text('التلميح الأول • قلب');
    expect(hintButton, findsOneWidget);
    await tester.tap(hintButton);
    await pumpHintUi(tester);

    List<String> eliminatedOptions() => tester
        .widgetList<Text>(find.byWidgetPredicate((widget) =>
            widget is Text &&
            level.options.contains(widget.data) &&
            widget.style?.decoration == TextDecoration.lineThrough))
        .map((widget) => widget.data!)
        .toList();

    final firstResult = eliminatedOptions();
    expect(firstResult, hasLength(1));
    expect(firstResult.single, isNot(level.options[level.correctChoice]));
    expect(await HintService.instance.hearts(), 4);

    final usedHintButton = find.text('تم استخدام التلميح الأول');
    expect(usedHintButton, findsOneWidget);
    final hintAction = tester.widget<InkWell>(
      find.ancestor(of: usedHintButton, matching: find.byType(InkWell)).first,
    );
    expect(hintAction.onTap, isNull);
    expect(eliminatedOptions(), firstResult);
    expect(await HintService.instance.hearts(), 4);
  });

  testWidgets('restored hint entitlement reapplies its action without another heart',
      (tester) async {
    final level = levels.firstWhere(
      (item) => item.type == PuzzleType.commonLink &&
          item.options.length >= 3 &&
          item.correctChoice >= 0 &&
          item.correctChoice < item.options.length,
    );

    // Simulate a player who already paid for the hint before the level draft
    // was persisted (for example, the app was closed during the transition).
    expect(await HintService.instance.unlockFirstHint(level.id), isTrue);
    expect(await HintService.instance.hearts(), 4);

    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: LughzTheme.dark(),
        home: Scaffold(body: RelationEngine(level: level)),
      ),
    );
    await pumpHintUi(tester);

    await tester.tap(find.text('التلميح الأول • قلب'));
    await pumpHintUi(tester);

    final eliminated = tester
        .widgetList<Text>(find.byWidgetPredicate((widget) =>
            widget is Text &&
            level.options.contains(widget.data) &&
            widget.style?.decoration == TextDecoration.lineThrough))
        .map((widget) => widget.data!)
        .toList();
    expect(eliminated, hasLength(1));
    expect(eliminated.single, isNot(level.options[level.correctChoice]));
    expect(await HintService.instance.hearts(), 4);
  });

  testWidgets('memory card backs use a supported icon instead of a text glyph',
      (tester) async {
    final level = levels.firstWhere(
      (item) =>
          item.type == PuzzleType.memoryMatch &&
          item.memoryCards.length >= 2 &&
          item.memoryCards.length.isEven,
    );

    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: LughzTheme.dark(),
        home: Scaffold(body: ChallengeEngine(level: level)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 2700));
    await pumpHintUi(tester);

    expect(find.byIcon(Icons.help_outline_rounded),
        findsNWidgets(level.memoryCards.length));
  });

  testWidgets('newer puzzle emojis render as stable Material symbols',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              PuzzleSymbol(symbol: '🪷'),
              PuzzleSymbol(symbol: '🛞'),
            ],
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.local_florist), findsOneWidget);
    expect(find.byIcon(Icons.settings), findsOneWidget);
  });
}
