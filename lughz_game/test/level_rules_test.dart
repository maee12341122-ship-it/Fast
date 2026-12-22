import 'package:flutter_test/flutter_test.dart';
import 'package:lughz/src/services/level_rules.dart';

void main() {
  group('LevelRules', () {
    test('allows two wrong attempts before the cooldown', () {
      expect(LevelRules.maxMistakes, 2);
      expect(LevelRules.remainingAttempts(0), 2);
      expect(LevelRules.remainingAttempts(1), 1);
      expect(LevelRules.remainingAttempts(2), 0);
      expect(LevelRules.remainingAttempts(9), 0);
    });

    test('gives less time as difficulty increases', () {
      final times = [1, 2, 3, 4, 5]
          .map(LevelRules.secondsForDifficulty)
          .toList();
      expect(times, [150, 130, 110, 90, 75]);
      for (var i = 1; i < times.length; i++) {
        expect(times[i], lessThan(times[i - 1]));
      }
    });
  });
}
