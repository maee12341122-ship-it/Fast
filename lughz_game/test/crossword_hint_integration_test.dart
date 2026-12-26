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

  testWidgets(
    'first crossword hint applies its saved entitlement and shares its letter at crossings',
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

      // Keep the bottom controls reachable and deterministic in CI.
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

      // Wait for the engine's asynchronous draft/wallet restoration.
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
        reason: 'draft and wallet restoration must finish before hint interaction',
      );

      // The wallet transaction itself is covered by hint_progress_test.dart:
      // it verifies first use debits one heart and repeat use never debits again.
      // Seed that already-tested entitlement only after this widget has finished
      // restoring, so the UI does not pre-disable its first-hint button.
      final firstUnlock = await tester.runAsync(
        () => hints.unlockFirstHint(level.id),
      );
      expect(
        firstUnlock,
        isTrue,
        reason: 'the independently tested local wallet transaction must succeed',
      );

      final savedWallet = await tester.runAsync(() async {
        return <String, Object>{
          'entitled': await hints.hasFirstHint(level.id),
          'hearts': await hints.hearts(),
        };
      });
      expect(savedWallet, isNotNull);
      expect(savedWallet!['entitled'], isTrue);
      expect(savedWallet['hearts'], 4);

      await tester.ensureVisible(firstHintButton);
      await tester.pump();
      await tester.tap(firstHintButton);
      await tester.pump();

      // The button must update only after the engine's actual onPressed
      // callback has consumed/reused the entitlement and applied its letter.
      final usedFirstHintLabel = find.text('استُخدم التلميح الأول');
      var hintApplied = false;
      for (var attempt = 0; attempt < 60; attempt++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (usedFirstHintLabel.evaluate().isNotEmpty) {
          hintApplied = true;
          break;
        }
      }
      expect(
        hintApplied,
        isTrue,
        reason: 'the first-hint button callback must apply the saved entitlement',
      );

      final finalWallet = await tester.runAsync(() async {
        return <String, Object>{
          'entitled': await hints.hasFirstHint(level.id),
          'hearts': await hints.hearts(),
        };
      });
      expect(finalWallet, isNotNull);
      expect(finalWallet!['entitled'], isTrue);
      expect(
        finalWallet['hearts'],
        4,
        reason: 'reapplying a saved hint must not debit a second heart',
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

      expect(
        tester.widget<OutlinedButton>(firstHintButton).onPressed,
        isNull,
        reason: 'the first hint cannot be charged twice in the same stage',
      );
      expect(RewardedHintAds.canRequestAds, isFalse);
      expect(
        tester.widget<OutlinedButton>(secondHintButton).onPressed,
        isNull,
        reason: 'the second hint stays disabled while rewarded ads are unavailable',
      );
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );
}
