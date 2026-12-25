import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/content.dart';
import 'package:lughz/src/models.dart';
import 'package:lughz/src/screens/challenge_engine.dart';
import 'package:lughz/src/screens/relation_engine.dart';
import 'package:lughz/src/services/game_settings_service.dart';
import 'package:lughz/src/services/hint_service.dart';
import 'package:lughz/src/services/level_attempt_service.dart';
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

  Future<void> invokeVisibleAction(WidgetTester tester, Finder target) async {
    expect(target, findsOneWidget);
    final actionFinder =
        find.ancestor(of: target, matching: find.byType(InkWell)).first;
    await tester.ensureVisible(actionFinder);
    await tester.pump();

    final action = tester.widget<InkWell>(actionFinder);
    final callback = action.onTap;
    expect(callback, isNotNull, reason: 'The hint action must be enabled.');

    // HintService persists through SharedPreferences. Widget tests use a fake
    // clock, so run the real async callback outside fake_async and await the
    // actual Future returned by the async onTap handler. This avoids mistaking
    // an uncompleted platform/mock Future for a visual rendering failure.
    await tester.runAsync(() async {
      final result = Function.apply(callback!, const <Object?>[]);
      if (result is Future) {
        await result.timeout(const Duration(seconds: 3));
      }
    });
    await tester.pump();
  }

  Future<int> readHearts(WidgetTester tester) async {
    final value = await tester.runAsync(() => HintService.instance.hearts());
    expect(value, isNotNull, reason: 'The local hint wallet must be readable.');
    return value!;
  }

  void seedRestoredFirstHint(PuzzleLevel level, {Map<String, dynamic>? draft}) {
    final values = <String, Object>{
      'lughz_settings_sound_v1': false,
      'lughz_settings_vibration_v1': false,
      'lughz_hint_v2_first_guest_device': <String>[level.id],
      'lughz_hint_v2_second_guest_device': <String>[],
      'lughz_hint_v2_wallet_guest_device': jsonEncode({
        'hearts': 4,
        'nextHeartAt': null,
      }),
      'lughz_hint_v2_legacy_migrated_guest_device': true,
    };
    if (draft != null) {
      values['lughz_level_draft_v1_guest_device_${level.id}'] =
          jsonEncode(draft);
    }
    SharedPreferences.setMockInitialValues(values);
    GameSettingsService.resetForTesting();
  }

  void seedRestoredSecondHint(PuzzleLevel level) {
    SharedPreferences.setMockInitialValues({
      'lughz_settings_sound_v1': false,
      'lughz_settings_vibration_v1': false,
      'lughz_hint_v2_first_guest_device': <String>[],
      'lughz_hint_v2_second_guest_device': <String>[level.id],
      'lughz_hint_v2_wallet_guest_device': jsonEncode({
        'hearts': 5,
        'nextHeartAt': null,
      }),
      'lughz_hint_v2_legacy_migrated_guest_device': true,
    });
    GameSettingsService.resetForTesting();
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
    SharedPreferences.setMockInitialValues({
      'lughz_settings_sound_v1': false,
      'lughz_settings_vibration_v1': false,
    });
    GameSettingsService.resetForTesting();
    LevelAttemptService.resetForTesting(scope: 'guest_device');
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
        home: Scaffold(body: RelationEngine(level: level, skipAttemptRestorationForTesting: true)),
      ),
    );
    await pumpUntilHintReady(tester);

    final hintButton = find.text('التلميح الأول • قلب');
    expect(hintButton, findsOneWidget);
    await invokeVisibleAction(tester, hintButton);
    await expectOptionEliminated(tester, level);

    expect(await readHearts(tester), 4);

    final usedHintButton = find.text('تم استخدام التلميح الأول');
    expect(usedHintButton, findsOneWidget);
    final hintAction = tester.widget<InkWell>(
      find.ancestor(of: usedHintButton, matching: find.byType(InkWell)).first,
    );
    expect(hintAction.onTap, isNull);
    expect(await readHearts(tester), 4);
  });

  testWidgets('restored hint entitlement reapplies its action without another heart',
      (tester) async {
    final level = levels.firstWhere(
      (item) => item.type == PuzzleType.commonLink &&
          item.options.length >= 3 &&
          item.correctChoice >= 0 &&
          item.correctChoice < item.options.length,
    );

    // Simulate a previously purchased entitlement directly in the mocked
    // persistence layer. The widget test must not await the wallet service
    // before its first pump (that can stall the fake-async test clock).
    seedRestoredFirstHint(level);

    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: LughzTheme.dark(),
        home: Scaffold(body: RelationEngine(level: level, skipAttemptRestorationForTesting: true)),
      ),
    );
    await pumpUntilHintReady(tester);

    await invokeVisibleAction(tester, find.text('التلميح الأول • قلب'));
    await expectOptionEliminated(tester, level);
    expect(await readHearts(tester), 4);
  });

  testWidgets('restored rewarded entitlement reapplies the second hint without another ad or heart',
      (tester) async {
    final level = levels.firstWhere(
      (item) => item.type == PuzzleType.commonLink &&
          item.options.length >= 3 &&
          item.correctChoice >= 0 &&
          item.correctChoice < item.options.length,
    );

    // Restore the server-confirmed rewarded entitlement from local storage;
    // do not invoke the asynchronous grant flow during widget-test setup.
    seedRestoredSecondHint(level);

    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: LughzTheme.dark(),
        home: Scaffold(body: RelationEngine(level: level, skipAttemptRestorationForTesting: true)),
      ),
    );
    await pumpUntilHintReady(tester);
    await invokeVisibleAction(tester, find.text('التلميح الثاني • إعلان'));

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
    expect(await readHearts(tester), 5);
  });

  testWidgets('stale applied flag restores a missing first-hint effect without another heart',
      (tester) async {
    final level = levels.firstWhere(
      (item) => item.type == PuzzleType.commonLink &&
          item.options.length >= 3 &&
          item.correctChoice >= 0 &&
          item.correctChoice < item.options.length,
    );

    seedRestoredFirstHint(level, draft: {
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
        home: Scaffold(body: RelationEngine(level: level, skipAttemptRestorationForTesting: true)),
      ),
    );
    await pumpUntilHintReady(tester);
    await invokeVisibleAction(tester, find.text('التلميح الأول • قلب'));
    await expectOptionEliminated(tester, level);
    expect(await readHearts(tester), 4);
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
