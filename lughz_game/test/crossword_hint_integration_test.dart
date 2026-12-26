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

  Future<void> invokeOutlinedButton(
    WidgetTester tester,
    Finder finder,
  ) async {
    expect(finder, findsOneWidget);
    await tester.ensureVisible(finder);
    await tester.pump();

    final button = tester.widget<OutlinedButton>(finder);
    final callback = button.onPressed;
    expect(callback, isNotNull, reason: 'The hint button must be enabled.');

    // Match the working async-callback pattern used by
    // relation_hint_actions_test.dart. SharedPreferences work must complete
    // outside FakeAsync; otherwise the UI callback Future can remain pending
    // while the test keeps pumping frames that cannot complete that Future.
    await tester.runAsync(() async {
      final result = Function.apply(callback!, const <Object?>[]);
      if (result is Future) {
        await result.timeout(const Duration(seconds: 5));
      }
    });
    await tester.pump();
  }

  Future<Map<String, Object>?> readHintState(
    WidgetTester tester,
    String levelId,
  ) {
    return tester.runAsync(() async {
      return <String, Object>{
        'entitled': await hints.hasFirstHint(levelId),
        'hearts': await hints.hearts(),
      };
    });
  }

  testWidgets(
    'first crossword hint consumes one heart and shares its letter at crossings',
    (tester) async {
      final level = bundledPictureCrosswordLevels.first;
      final layout = level.crosswordLayout!;
      final anchor = layout.entries.first;
      final crossingIndex =
          List<int>.generate(anchor.length, (index) => index).firstWhere(
        (index) => layout.entries.skip(1).any(
          (other) => List<int>.generate(other.length, (i) => i)
              .any((i) => other.cellAt(i) == anchor.cellAt(index)),
        ),
      );
      final position = anchor.cellAt(crossingIndex);
      final crossingEntry = layout.entries.skip(1).firstWhere(
        (other) => List<int>.generate(other.length, (i) => i)
            .any((i) => other.cellAt(i) == position),
      );
      final expectedLetter =
          String.fromCharCode(anchor.answer.runes.elementAt(crossingIndex));
      final cellFinder = find.byKey(
        ValueKey('crossword-cell-${position.row}-${position.column}'),
      );

      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CrosswordGridEngine(level: level)),
        ),
      );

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

      // Wait for _restoreStartupState to finish before interacting.
      var firstButtonEnabled = false;
      for (var attempt = 0; attempt < 40; attempt++) {
        await tester.pump(const Duration(milliseconds: 50));
        firstButtonEnabled =
            tester.widget<OutlinedButton>(firstHintButton).onPressed != null;
        if (firstButtonEnabled) break;
      }
      expect(
        firstButtonEnabled,
        isTrue,
        reason: 'crossword draft and wallet restoration must finish before hint use',
      );

      // Exercise the real first-use path. Do not seed/unlock the entitlement
      // before the player action: this callback must reserve the heart, save
      // the entitlement, and apply the revealed letter as one operation.
      await invokeOutlinedButton(tester, firstHintButton);

      final usedFirstHintLabel = find.text('استُخدم التلميح الأول');
      expect(
        usedFirstHintLabel,
        findsOneWidget,
        reason: 'the completed callback must update the crossword hint control',
      );

      final wallet = await readHintState(tester, level.id);
      expect(wallet, isNotNull);
      expect(
        wallet!['entitled'],
        isTrue,
        reason: 'first use must persist its local entitlement',
      );
      expect(
        wallet['hearts'],
        4,
        reason: 'first use must consume exactly one heart',
      );

      expect(cellFinder, findsOneWidget);
      await tester.ensureVisible(cellFinder);
      await tester.pump();
      await tester.tap(cellFinder);
      await tester.pump();

      final visibleLetter = find.descendant(
        of: cellFinder,
        matching: find.text(expectedLetter),
      );
      expect(
        visibleLetter,
        findsOneWidget,
        reason: 'the hinted letter must remain visible at the crossing',
      );
      expect(crossingEntry.answer.runes, isNotEmpty);

      // The action is now consumed and cannot charge the same stage again.
      expect(
        tester.widget<OutlinedButton>(firstHintButton).onPressed,
        isNull,
      );
      final walletAfterRebuild = await readHintState(tester, level.id);
      expect(walletAfterRebuild, isNotNull);
      expect(walletAfterRebuild!['hearts'], 4);

      expect(RewardedHintAds.canRequestAds, isFalse);
      expect(
        tester.widget<OutlinedButton>(secondHintButton).onPressed,
        isNull,
        reason: 'the second hint remains disabled when rewarded ads are unavailable',
      );
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );
}
