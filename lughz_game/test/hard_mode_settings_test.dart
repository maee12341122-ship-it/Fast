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

  test('Hard challenge preference persists after service reload', () async {
    await GameSettingsService.setHardMode(false);
    GameSettingsService.resetForTesting();
    await GameSettingsService.load();
    expect(GameSettingsService.hardModeEnabled.value, isFalse);

    await GameSettingsService.setHardMode(true);
    GameSettingsService.resetForTesting();
    await GameSettingsService.load();
    expect(GameSettingsService.hardModeEnabled.value, isTrue);
  });

  test('Hard time budget tightens with authored stage difficulty', () {
    expect(HardModeClock.secondsForDifficulty(1), 180);
    expect(HardModeClock.secondsForDifficulty(2), 165);
    expect(HardModeClock.secondsForDifficulty(3), 150);
    expect(HardModeClock.secondsForDifficulty(4), 135);
    expect(HardModeClock.secondsForDifficulty(5), 120);
  });

  test('changing Hard preference does not alter saved stage progress', () async {
    final progress = ProgressService();
    await progress.complete('L001', reward: 0, xpEarned: 0);
    await GameSettingsService.setHardMode(false);
    await GameSettingsService.setHardMode(true);
    expect(await progress.completed(), contains('L001'));
  });
}
