import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/services/first_run_service.dart';
import 'package:lughz/src/services/game_settings_service.dart';
import 'package:lughz/src/services/progress_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    GameSettingsService.resetForTesting();
  });

  test('welcome recovery prompt appears only once', () async {
    expect(await FirstRunService.shouldShowWelcomePrompt(), isTrue);
    await FirstRunService.markWelcomePromptSeen();
    expect(await FirstRunService.shouldShowWelcomePrompt(), isFalse);
  });

  test('tutorial completion is stored independently per first level', () async {
    expect(await FirstRunService.tutorialWasSeen(1, 1), isFalse);
    await FirstRunService.markTutorialSeen(1, 1);
    expect(await FirstRunService.tutorialWasSeen(1, 1), isTrue);
    expect(await FirstRunService.tutorialWasSeen(1, 2), isFalse);
  });

  test('settings survive service reload', () async {
    await GameSettingsService.setSound(false);
    await GameSettingsService.setVibration(false);
    await GameSettingsService.setConfirmExit(false);

    GameSettingsService.resetForTesting();
    await GameSettingsService.load();

    expect(GameSettingsService.soundEnabled.value, isFalse);
    expect(GameSettingsService.vibrationEnabled.value, isFalse);
    expect(GameSettingsService.confirmExitEnabled.value, isFalse);
  });


  test('cloud account restoration merges remote completed levels and wallet coins', () async {
    final progress = ProgressService();
    await progress.mergeCloudState(
      completedIds: ['L001', 'L002'],
      cloudCoins: 245,
      cloudXp: 480,
      cloudStars: 6,
    );
    expect(await progress.completed(), containsAll(['L001', 'L002']));
    expect(await progress.coins(), 245);
    expect(await progress.xp(), 480);
  });

  test('engine tutorials are stored independently per puzzle mode', () async {
    expect(await FirstRunService.modeTutorialWasSeen('memory_match'), isFalse);
    await FirstRunService.markModeTutorialSeen('memory_match');
    expect(await FirstRunService.modeTutorialWasSeen('memory_match'), isTrue);
    expect(await FirstRunService.modeTutorialWasSeen('maze_path'), isFalse);
  });

  test('replay action resets onboarding and every engine tutorial', () async {
    await FirstRunService.markTutorialSeen(1, 1);
    await FirstRunService.markTutorialSeen(1, 2);
    await FirstRunService.markModeTutorialSeen('memory_match');
    await FirstRunService.markModeTutorialSeen('maze_path');
    await FirstRunService.replayAllTutorials();
    expect(await FirstRunService.tutorialWasSeen(1, 1), isFalse);
    expect(await FirstRunService.tutorialWasSeen(1, 2), isFalse);
    expect(await FirstRunService.modeTutorialWasSeen('memory_match'), isFalse);
    expect(await FirstRunService.modeTutorialWasSeen('maze_path'), isFalse);
  });
}
