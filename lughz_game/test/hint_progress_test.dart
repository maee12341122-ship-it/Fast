import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/services/hint_service.dart';
import 'package:lughz/src/services/progress_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final hints = HintService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await hints.resetForTesting();
  });

  group('unified hint service', () {
    test('first hint consumes one heart once per level and never coins', () async {
      final progress = ProgressService();
      expect(await progress.coins(), 0);
      expect(await hints.hearts(), 5);
      expect(await progress.unlockFirstHint('L001'), isTrue);
      expect(await hints.hearts(), 4);
      expect(await progress.unlockFirstHint('L001'), isTrue);
      expect(await hints.hearts(), 4);
      expect(await progress.coins(), 0);
      expect(await progress.hasFirstHint('L001'), isTrue);
    });

    test('hearts have a maximum of five and regenerate every thirty minutes', () async {
      var now = DateTime(2026, 1, 1, 12);
      hints.setClockForTesting(() => now);
      for (var i = 0; i < 5; i++) {
        expect(await hints.unlockFirstHint('L00$i'), isTrue);
      }
      expect(await hints.hearts(), 0);
      expect(await hints.unlockFirstHint('L006'), isFalse);
      now = now.add(const Duration(minutes: 30));
      expect(await hints.hearts(), 1);
      expect(await hints.unlockFirstHint('L006'), isTrue);
      expect(await hints.hearts(), 0);
    });

    test('second hint is idempotent and independent from hearts', () async {
      expect(await hints.hearts(), 5);
      expect(await hints.grantRewardedSecondHint('L001'), isTrue);
      expect(await hints.hasSecondHint('L001'), isTrue);
      expect(await hints.grantRewardedSecondHint('L001'), isTrue);
      expect(await hints.hearts(), 5);
      expect(await ProgressService().coins(), 0);
    });

    test('first hint never unlocks the rewarded second hint', () async {
      expect(await hints.unlockFirstHint('L010'), isTrue);
      expect(await hints.hasFirstHint('L010'), isTrue);
      expect(await hints.hasSecondHint('L010'), isFalse);
    });

    test('two simultaneous first-hint requests cannot double-spend a heart', () async {
      final results = await Future.wait([
        hints.unlockFirstHint('L020'),
        hints.unlockFirstHint('L020'),
      ]);
      expect(results, everyElement(isTrue));
      expect(await hints.hearts(), 4);
    });
  });

  test('solo XP uses a fixed formula independent of any coin reward', () async {
    final progress = ProgressService();
    await progress.complete(
      'LOCAL-XP-1',
      difficulty: 4,
      starsEarned: 3,
    );
    expect(await progress.xp(), 24);
  });

  test('offline replay updates pending completion to the best stars', () async {
    final progress = ProgressService();
    await progress.complete('LOCAL-STAR-1', starsEarned: 1, xpEarned: 20);
    await progress.complete('LOCAL-STAR-1', starsEarned: 3, xpEarned: 0);

    final pending = await progress.pendingSync();
    expect(pending, hasLength(1));
    expect(pending.single['starsEarned'], 3);
    expect(pending.single['xpEarned'], 20);
  });

  test('blank-answer interaction completion is queued with proof', () async {
    final progress = ProgressService();
    await progress.complete(
      'LOCAL-MEMORY-1',
      answer: '',
      proof: {'kind': 'memory_match', 'cards': ['A', 'A', 'B', 'B'], 'pairs': [[0, 1], [2, 3]]},
    );
    final pending = await progress.pendingSync();
    expect(pending, hasLength(1));
    expect(pending.single['answer'], '');
    expect(pending.single['proof'], isA<Map>());
    expect(await progress.coins(), 0);
  });
}
