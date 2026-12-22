/// Shared rules for fair, consistent stage difficulty.
class LevelRules {
  LevelRules._();

  /// Two wrong attempts are allowed before a 30-second cooldown.
  static const int maxMistakes = 2;

  /// Time limit in seconds. Higher difficulty means less time.
  static int secondsForDifficulty(int difficulty) => switch (difficulty) {
        1 => 150,
        2 => 130,
        3 => 110,
        4 => 90,
        _ => 75,
      };

  static int remainingAttempts(int mistakes) =>
      (maxMistakes - mistakes).clamp(0, maxMistakes).toInt();
}
