import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/services/level_attempt_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('LevelAttemptService', () {
    test('locks for 30 seconds after two wrong attempts', () async {
      final service = LevelAttemptService(scopeResolver: () => 'player-a');

      final first = await service.recordWrong('L1');
      expect(first['wrongAttempts'], 1);
      expect(first['attemptsRemaining'], 1);
      expect(first['locked'], isFalse);

      final second = await service.recordWrong('L1');
      expect(second['wrongAttempts'], 2);
      expect(second['totalWrongAttempts'], 2);
      expect(second['attemptsRemaining'], 0);
      expect(second['locked'], isTrue);
      expect(second['remainingSeconds'], inInclusiveRange(1, 30));
    });

    test('keeps the cooldown after a service is recreated', () async {
      final firstService = LevelAttemptService(scopeResolver: () => 'player-a');
      await firstService.recordWrong('L2');
      await firstService.recordWrong('L2');

      final recreatedService = LevelAttemptService(scopeResolver: () => 'player-a');
      final restored = await recreatedService.state('L2');
      expect(restored['locked'], isTrue);
      expect(restored['totalWrongAttempts'], 2);
    });

    test('keeps attempt state isolated between accounts', () async {
      final playerA = LevelAttemptService(scopeResolver: () => 'player-a');
      final playerB = LevelAttemptService(scopeResolver: () => 'player-b');
      await playerA.recordWrong('L3');

      expect((await playerA.state('L3'))['wrongAttempts'], 1);
      expect((await playerB.state('L3'))['wrongAttempts'], 0);
    });

    test('keeps cumulative mistakes after cooldown expiry', () async {
      const key = 'lughz_level_attempts_v1_player-a_L4';
      SharedPreferences.setMockInitialValues({
        key: jsonEncode({
          'wrongAttempts': 2,
          'totalWrongAttempts': 4,
          'lockedUntilMs': DateTime.now()
              .subtract(const Duration(seconds: 1))
              .millisecondsSinceEpoch,
        }),
      });
      final service = LevelAttemptService(scopeResolver: () => 'player-a');
      final state = await service.state('L4');
      expect(state['locked'], isFalse);
      expect(state['wrongAttempts'], 0);
      expect(state['totalWrongAttempts'], 4);
    });
  });
}
