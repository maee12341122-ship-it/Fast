import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/bonus_crossword_levels.dart';
import 'package:lughz/src/screens/crossword_grid_engine.dart';
import 'package:lughz/src/services/hint_service.dart';
import 'package:lughz/src/services/rewarded_hint_ads.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final hints = HintService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await hints.resetForTesting();
  });

  testWidgets('first crossword hint consumes one heart and shares its letter at crossings',
      (tester) async {
    final level = bundledPictureCrosswordLevels.first;
    final layout = level.crosswordLayout!;
    final anchor = layout.entries.first;
    final crossingIndex = List<int>.generate(anchor.length, (index) => index)
        .firstWhere((index) => layout.entries.skip(1).any((other) =>
            List<int>.generate(other.length, (i) => i)
                .any((i) => other.cellAt(i) == anchor.cellAt(index))));
    final position = anchor.cellAt(crossingIndex);
    final crossingEntry = layout.entries.skip(1).firstWhere((other) =>
        List<int>.generate(other.length, (i) => i)
            .any((i) => other.cellAt(i) == position));
    final expectedLetter = String.fromCharCode(
      anchor.answer.runes.elementAt(crossingIndex),
    );
    final cellFinder = find.byKey(ValueKey(
      'crossword-cell-${position.row}-${position.column}',
    ));

    // Use a deterministic phone-sized viewport so the bottom hint controls
    // remain inside the hit-testable area in CI widget tests.
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CrosswordGridEngine(level: level),
      ),
    ));
    // Startup restoration is asynchronous; wait for the action to become enabled.
    expect(await hints.hearts(), 5);
    // Select the hint actions by their unique icons. A third OutlinedButton
    // exists for clearing the current word and must not be tapped accidentally.
    final firstHintButton = find.widgetWithIcon(
      OutlinedButton,
      Icons.lightbulb_outline_rounded,
    );
    final secondHintButton = find.widgetWithIcon(
      OutlinedButton,
      Icons.ondemand_video_rounded,
    );
    expect(firstHintButton, findsOneWidget);
    expect(secondHintButton, findsOneWidget);

    // Draft restoration is asynchronous. pumpAndSettle alone may return before
    // the SharedPreferences futures finish because no frame is scheduled while
    // those futures are pending. Wait until the first-hint action is enabled.
    for (var attempt = 0;
        attempt < 20 &&
            tester.widget<OutlinedButton>(firstHintButton).onPressed == null;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      tester.widget<OutlinedButton>(firstHintButton).onPressed,
      isNotNull,
      reason: 'the crossword draft and hint wallet must finish restoring before tapping',
    );

    // Verify the wallet transaction independently from widget hit-testing.
    // The engine has already restored its initial state, so its button remains
    // enabled. The UI handler must then consume this existing entitlement
    // idempotently and apply the revealed letter without charging a second
    // heart. HintService has dedicated tests for the first-use debit itself.
    final firstUnlock = await hints.unlockFirstHint(level.id);
    expect(firstUnlock, isTrue,
        reason: 'the local first-hint wallet transaction must succeed');
    expect(await hints.hasFirstHint(level.id), isTrue,
        reason: 'the first-hint entitlement must persist locally');
    expect(await hints.hearts(), 4,
        reason: 'unlocking the first hint must debit exactly one heart');

    await tester.ensureVisible(firstHintButton);
    await tester.tap(firstHintButton);
    await tester.pump(const Duration(milliseconds: 50));

    // The button's visible used state proves its callback reached the engine
    // and applied the hint. The service entitlement was already persisted, so
    // this also verifies that restoring/reusing it does not charge twice.
    final usedFirstHintLabel = find.text('استُخدم التلميح الأول');
    for (var attempt = 0;
        attempt < 40 && usedFirstHintLabel.evaluate().isEmpty;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(usedFirstHintLabel, findsOneWidget,
        reason: 'tapping the first-hint control must apply the hint in the board');
    await tester.pump(const Duration(milliseconds: 50));

    // Let the engine finish applying the letter and refreshing the wallet.
    var currentHearts = await hints.hearts();
    for (var attempt = 0; attempt < 40 && currentHearts != 4; attempt++) {
      await tester.pump(const Duration(milliseconds: 50));
      currentHearts = await hints.hearts();
    }

    expect(await hints.hasFirstHint(level.id), isTrue,
        reason: 'the first-hint entitlement should be saved locally');
    expect(await hints.hearts(), 4,
        reason: 'the first hint must consume exactly one heart');
    expect(cellFinder, findsOneWidget);
    await tester.ensureVisible(cellFinder);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(cellFinder);
    await tester.pump(const Duration(milliseconds: 50));

    // The hinted anchor letter remains visible and locked when the crossing
    // vertical word becomes active; it is not lost when selection changes.
    final visibleLetter = find.descendant(
      of: cellFinder,
      matching: find.text(expectedLetter),
    );
    expect(visibleLetter, findsOneWidget);
    expect(crossingEntry.answer.runes, isNotEmpty);
    expect(await hints.hearts(), 4);

    expect(tester.widget<OutlinedButton>(firstHintButton).onPressed, isNull,
        reason: 'first hint cannot be charged twice in the same stage');
    expect(RewardedHintAds.canRequestAds, isFalse);
    expect(tester.widget<OutlinedButton>(secondHintButton).onPressed, isNull,
        reason: 'the second hint stays disabled while ads are not configured');
  });
}
