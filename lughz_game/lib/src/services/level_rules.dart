/// Shared rules for fair, consistent stage difficulty.
class LevelRules {
  LevelRules._();

  /// Three total mistakes are allowed in every puzzle mode.
  static const int maxMistakes = 3;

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
