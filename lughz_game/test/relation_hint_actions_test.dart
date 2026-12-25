import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/content.dart';
import 'package:lughz/src/models.dart';
import 'package:lughz/src/screens/challenge_engine.dart';
import 'package:lughz/src/screens/relation_engine.dart';
import 'package:lughz/src/services/game_settings_service.dart';
import 'package:lughz/src/services/hint_service.dart';
import 'package:lughz/src/services/level_session_service.dart';
import 'package:lughz/src/theme.dart';
import 'package:lughz/src/widgets/puzzle_symbol.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpUntil(
    WidgetTester tester,
    bool Function() condition, {
    String description = 'expected UI state',
    int maxFrames = 80,
  }) async {
    for (var i = 0; i < maxFrames; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (condition()) return;
    }
    fail('Timed out waiting for $description.');
  }

  bool firstHintEnabled(WidgetTester tester) {
    final label = find.text('التلميح الأول • قلب');
    if (label.evaluate().isEmpty) return false;
    final action = find.ancestor(of: label, matching: find.byType(InkWell));
    if (action.evaluate().isEmpty) return false;
    return tester.widget<InkWell>(action.first).onTap != null;
  }

  Future<void> pumpUntilHintReady(WidgetTester tester) => pumpUntil(
        tester,
        () => firstHintEnabled(tester),
        description: 'first hint button to become ready',
      );

  Future<void> tapVisible(WidgetTester tester, Finder target) async {
    expect(target, findsOneWidget);
    // The relation board is taller than a phone viewport. A found widget may
    // still be outside the hit-test area, so reveal it before tapping.
    await tester.ensureVisible(target);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(target);
    await tester.pump();
  }

  int firstWrongOption(PuzzleLevel level) => List<int>.generate(
        level.options.length,
        (index) => index,
      ).firstWhere((index) => index != level.correctChoice);

  Future<void> expectOptionEliminated(
    WidgetTester tester,
    PuzzleLevel level,
  ) async {
    final wrongIndex = firstWrongOption(level);
    final eliminatedKey = ValueKey('relation-option-eliminated-$wrongIndex');
    await pumpUntil(
      tester,
      () => find.byKey(eliminatedKey).evaluate().isNotEmpty,
      description: 'the wrong option to be visibly crossed out',
    );

    final button = tester.widget<FilledButton>(find.byKey(eliminatedKey));
    expect(button.onPressed, isNull);
    expect(find.descendant(
      of: find.byKey(eliminatedKey),
      matching: find.byIcon(Icons.remove_circle_outline_rounded),
    ), findsOneWidget);
  }

  setUp(() async {
    // Keep this suite deterministic and fully offline: no AdMob/audio/haptics
    // plugins and no signed-in Supabase heart reservation calls.
    SharedPreferences.setMockInitialValues({
      'lughz_settings_sound_v1': false,
      'lughz_settings_vibration_v1': false,
    });
    GameSettingsService.resetForTesting();
    await HintService.instance.resetForTesting(scope: 'guest_device');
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
    await pumpUntilHintReady(tester);

    final hintButton = find.text('التلميح الأول • قلب');
    expect(hintButton, findsOneWidget);
    await tapVisible(tester, hintButton);
    await expectOptionEliminated(tester, level);

    expect(await HintService.instance.hearts(), 4);

    final usedHintButton = find.text('تم استخدام التلميح الأول');
    expect(usedHintButton, findsOneWidget);
    final hintAction = tester.widget<InkWell>(
      find.ancestor(of: usedHintButton, matching: find.byType(InkWell)).first,
    );
    expect(hintAction.onTap, isNull);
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

    // Simulate a player who paid for the hint before the visual draft was saved.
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
    await pumpUntilHintReady(tester);

    await tapVisible(tester, find.text('التلميح الأول • قلب'));
    await expectOptionEliminated(tester, level);
    expect(await HintService.instance.hearts(), 4);
  });

  testWidgets('restored rewarded entitlement reapplies the second hint without another ad or heart',
      (tester) async {
    final level = levels.firstWhere(
      (item) => item.type == PuzzleType.commonLink &&
          item.options.length >= 3 &&
          item.correctChoice >= 0 &&
          item.correctChoice < item.options.length,
    );

    expect(await HintService.instance.grantRewardedSecondHint(level.id), isTrue);
    expect(await HintService.instance.hearts(), 5);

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
    await pumpUntilHintReady(tester);
    await tapVisible(tester, find.text('التلميح الثاني • إعلان'));

    final wrongIndexes = List<int>.generate(
      level.options.length,
      (index) => index,
    ).where((index) => index != level.correctChoice).toList();
    await pumpUntil(
      tester,
      () => wrongIndexes
              .where((index) => find
                  .byKey(ValueKey('relation-option-eliminated-$index'))
                  .evaluate()
                  .isNotEmpty)
              .length >=
          2,
      description: 'two wrong options to be visibly crossed out',
    );
    expect(await HintService.instance.hearts(), 5);
  });

  testWidgets('stale applied flag restores a missing first-hint effect without another heart',
      (tester) async {
    final level = levels.firstWhere(
      (item) => item.type == PuzzleType.commonLink &&
          item.options.length >= 3 &&
          item.correctChoice >= 0 &&
          item.correctChoice < item.options.length,
    );

    expect(await HintService.instance.unlockFirstHint(level.id), isTrue);
    expect(await HintService.instance.hearts(), 4);
    await LevelSessionService.instance.saveDraft(level.id, {
      'firstHintApplied': true,
      'hintEliminatedOptions': <int>[],
    });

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
    await pumpUntilHintReady(tester);
    await tapVisible(tester, find.text('التلميح الأول • قلب'));
    await expectOptionEliminated(tester, level);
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
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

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
