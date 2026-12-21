import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/services/progress_service.dart';
import 'package:lughz/src/screens/hard_mode_clock.dart';
import 'package:lughz/src/services/game_settings_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GameSettingsService.resetForTesting();
  });

  test('Hard challenge profile is enabled by default', () async {
    await GameSettingsService.load();
    expect(GameSettingsService.hardModeEnabled.value, isTrue);
  });

  test('legacy opt-out cannot disable automatic difficulty or timing', () async {
    SharedPreferences.setMockInitialValues({
      'lughz_settings_hard_mode_v1': false,
    });
    await GameSettingsService.load();
    expect(GameSettingsService.hardModeEnabled.value, isTrue);
    await GameSettingsService.setHardMode(false);
    expect(GameSettingsService.hardModeEnabled.value, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('lughz_settings_hard_mode_v1'), isFalse);
  });

  test('Hard time budget tightens with authored stage difficulty', () {
    expect(HardModeClock.secondsForDifficulty(1), 150);
    expect(HardModeClock.secondsForDifficulty(2), 130);
    expect(HardModeClock.secondsForDifficulty(3), 110);
    expect(HardModeClock.secondsForDifficulty(4), 90);
    expect(HardModeClock.secondsForDifficulty(5), 75);
  });

  test('changing Hard preference does not alter saved stage progress', () async {
    final progress = ProgressService();
    await progress.complete('L001', starsEarned: 0, xpEarned: 0);
    await GameSettingsService.setHardMode(false);
    await GameSettingsService.setHardMode(true);
    expect(await progress.completed(), contains('L001'));
  });
}
