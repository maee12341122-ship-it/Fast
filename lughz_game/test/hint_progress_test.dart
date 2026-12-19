import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/services/progress_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('per-level hint entitlements', () {
    test('first hint charges coins only once for a stage', () async {
      final progress = ProgressService();

      expect(await progress.coins(), 30);
      expect(await progress.unlockFirstHint('L001'), isTrue);
      expect(await progress.coins(), 18);
      expect(await progress.unlockFirstHint('L001'), isTrue);
      expect(await progress.coins(), 18);
      expect(await progress.hasFirstHint('L001'), isTrue);
    });

    test('first hint entitlement is independent between stages', () async {
      final progress = ProgressService();

      expect(await progress.unlockFirstHint('L001'), isTrue);
      expect(await progress.unlockFirstHint('L002'), isTrue);
      expect(await progress.coins(), 6);
      expect(await progress.hasFirstHint('L001'), isTrue);
      expect(await progress.hasFirstHint('L002'), isTrue);
    });

    test('second hint is granted idempotently after ad reward callback',
        () async {
      final progress = ProgressService();

      expect(await progress.hasSecondHint('L001'), isFalse);
      expect(await progress.grantRewardedSecondHint('L001'), isTrue);
      expect(await progress.hasSecondHint('L001'), isTrue);
      expect(await progress.grantRewardedSecondHint('L001'), isTrue);
      expect(await progress.coins(), 30);
    });

    test('first hint does not unlock the rewarded second hint', () async {
      final progress = ProgressService();

      expect(await progress.unlockFirstHint('L010'), isTrue);
      expect(await progress.hasFirstHint('L010'), isTrue);
      expect(await progress.hasSecondHint('L010'), isFalse);
    });

    test('first hint is not granted when the wallet is empty', () async {
      SharedPreferences.setMockInitialValues({'lughz_coins_v1': 0});
      final progress = ProgressService();

      expect(await progress.unlockFirstHint('L020'), isFalse);
      expect(await progress.hasFirstHint('L020'), isFalse);
      expect(await progress.hasSecondHint('L020'), isFalse);
    });
  });
}
