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

      // Wait only for the widget's explicit readiness state. Each wait is
      // bounded so a failed restore cannot leave `flutter test` hanging.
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
        reason: 'crossword draft and heart wallet must restore before hint use',
      );

      // Exercise the real user path: do NOT pre-unlock the entitlement here.
      // The first tap itself must persist the entitlement and debit one heart.
      await tester.ensureVisible(firstHintButton);
      await tester.pump();
      await tester.tap(firstHintButton);
      await tester.pump();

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
        reason: 'tapping the first hint must finish and update the crossword UI',
      );

      // Read the persisted wallet after the widget callback has completed.
      // runAsync keeps platform-backed preference work out of FakeAsync.
      final walletState = await tester.runAsync(() async {
        return <String, Object>{
          'entitled': await hints.hasFirstHint(level.id),
          'hearts': await hints.hearts(),
        };
      });
      expect(walletState, isNotNull);
      expect(
        walletState!['entitled'],
        isTrue,
        reason: 'the first tap must persist its local entitlement',
      );
      expect(
        walletState['hearts'],
        4,
        reason: 'the first hint must consume exactly one heart',
      );

      expect(cellFinder, findsOneWidget);
      await tester.ensureVisible(cellFinder);
      await tester.pump();
      await tester.tap(cellFinder);
      await tester.pump();

      // The hinted anchor letter must remain visible and locked when the
      // crossing word becomes active.
      final visibleLetter = find.descendant(
        of: cellFinder,
        matching: find.text(expectedLetter),
      );
      expect(visibleLetter, findsOneWidget);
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
  );
}
