import 'package:shared_preferences/shared_preferences.dart';

/// First-run and guided-play flags are kept locally so tutorials never block
/// normal play after they have been completed or skipped.
class FirstRunService {
  static const _welcomeKey = 'lughz_first_run_welcome_seen_v1';

  static Future<bool> shouldShowWelcomePrompt() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_welcomeKey) != true;
  }

  static Future<void> markWelcomePromptSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_welcomeKey, true);
  }

  static String _tutorialKey(int world, int number) =>
      'lughz_tutorial_done_w${world}_l${number}_v1';

  static Future<bool> tutorialWasSeen(int world, int number) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_tutorialKey(world, number)) == true;
  }

  static Future<void> markTutorialSeen(int world, int number) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_tutorialKey(world, number), true);
  }

  static String _modeTutorialKey(String mode) =>
      'lughz_mode_tutorial_${mode}_v1';

  static Future<bool> modeTutorialWasSeen(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_modeTutorialKey(mode)) == true;
  }

  static Future<void> markModeTutorialSeen(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_modeTutorialKey(mode), true);
  }

  static Future<void> replayAllTutorials() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tutorialKey(1, 1));
    await prefs.remove(_tutorialKey(1, 2));
    for (final key in prefs.getKeys()) {
      if (key.startsWith('lughz_mode_tutorial_')) {
        await prefs.remove(key);
      }
    }
  }

  /// Kept for compatibility with existing callers and older app versions.
  static Future<void> replayFirstTwoTutorials() => replayAllTutorials();
}
