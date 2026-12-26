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
      final crossingIndex = List<int>.generate(anchor.length, (index) => index)
          .firstWhere((index) => layout.entries.skip(1).any((other) =>
              List<int>.generate(other.length, (i) => i)
                  .any((i) => other.cellAt(i) == anchor.cellAt(index))));
      final position = anchor.cellAt(crossingIndex);
      final crossingEntry = layout.entries.skip(1).firstWhere((other) =>
          List<int>.generate(other.length, (i) => i)
              .any((i) => other.cellAt(i) == position));
      final expectedLetter =
          String.fromCharCode(anchor.answer.runes.elementAt(crossingIndex));
      final cellFinder = find.byKey(ValueKey(
        'crossword-cell-${position.row}-${position.column}',
      ));

      // Fixed viewport keeps the bottom hint controls reachable in CI.
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: CrosswordGridEngine(level: level)),
      ));

      expect(await hints.hearts(), 5);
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

      // Never use pumpAndSettle around this screen: a transient/indeterminate
      // animation can keep it pumping forever. All async waits below are bounded.
      for (var attempt = 0;
          attempt < 40 &&
              tester.widget<OutlinedButton>(firstHintButton).onPressed == null;
          attempt++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(
        tester.widget<OutlinedButton>(firstHintButton).onPressed,
        isNotNull,
        reason: 'draft and wallet restoration must finish before the hint is tapped',
      );

      await tester.ensureVisible(firstHintButton);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(firstHintButton);

      // Wait at most two seconds for the action's local entitlement to persist.
      var firstHintSaved = await hints.hasFirstHint(level.id);
      for (var attempt = 0; attempt < 40 && !firstHintSaved; attempt++) {
        await tester.pump(const Duration(milliseconds: 50));
        firstHintSaved = await hints.hasFirstHint(level.id);
      }
      expect(firstHintSaved, isTrue,
          reason: 'tapping the first hint must persist its local entitlement');

      var currentHearts = await hints.hearts();
      for (var attempt = 0; attempt < 40 && currentHearts != 4; attempt++) {
        await tester.pump(const Duration(milliseconds: 50));
        currentHearts = await hints.hearts();
      }
      expect(currentHearts, 4,
          reason: 'the first hint must consume exactly one heart');

      final usedFirstHintLabel = find.text('استُخدم التلميح الأول');
      for (var attempt = 0;
          attempt < 40 && usedFirstHintLabel.evaluate().isEmpty;
          attempt++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(usedFirstHintLabel, findsOneWidget,
          reason: 'the board must reflect that the first hint was applied');

      expect(cellFinder, findsOneWidget);
      await tester.ensureVisible(cellFinder);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(cellFinder);
      await tester.pump(const Duration(milliseconds: 50));

      final visibleLetter = find.descendant(
        of: cellFinder,
        matching: find.text(expectedLetter),
      );
      expect(visibleLetter, findsOneWidget,
          reason: 'the revealed letter must remain visible at a crossing');
      expect(crossingEntry.answer.runes, isNotEmpty);
      expect(await hints.hearts(), 4);
      expect(await hints.hasFirstHint(level.id), isTrue);
      expect(tester.widget<OutlinedButton>(firstHintButton).onPressed, isNull,
          reason: 'the first hint cannot be charged twice in the same stage');
      expect(RewardedHintAds.canRequestAds, isFalse);
      expect(tester.widget<OutlinedButton>(secondHintButton).onPressed, isNull,
          reason: 'the second hint stays disabled while ads are not configured');
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );
}
