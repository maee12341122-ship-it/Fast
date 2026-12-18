import 'package:flutter_test/flutter_test.dart';
import 'package:lughz/src/content.dart';
import 'package:lughz/src/models.dart';
import 'package:lughz/src/services/answer_normalizer.dart';

void main() {
  test('content exposes sixteen distinct puzzle engines', () {
    expect(PuzzleType.values.length, 17);
  });

  test('game contains ten worlds and seventy unique starter levels', () {
    expect(worlds.length, 11);
    expect(levels.length, 76);
    expect(levels.map((e) => e.id).toSet().length, 76);
  });

  test('world level counts match the content catalogue', () {
    for (final world in worlds) {
      expect(
        levelsForWorld(world.id).length,
        world.levelCount,
        reason: world.name,
      );
    }
  });

  test('choice challenges have valid choices matching the answer', () {
    const choiceTypes = {
      PuzzleType.numberPattern,
      PuzzleType.mathChallenge,
      PuzzleType.visualPattern,
      PuzzleType.quickChoice,
      PuzzleType.logicRiddle,
      PuzzleType.oddOneOut,
      PuzzleType.sequenceChallenge,
      PuzzleType.pictureLogic,
    };

    for (final level in levels.where(
      (item) => choiceTypes.contains(item.type),
    )) {
      expect(level.options, isNotEmpty, reason: level.id);

      expect(
        level.correctChoice,
        inInclusiveRange(0, level.options.length - 1),
        reason: level.id,
      );

      expect(
        level.options[level.correctChoice],
        level.answer,
        reason: level.id,
      );
    }
  });

  test('pair-link challenges contain valid unique relationships', () {
    final pairLevels = levels.where((item) => item.type == PuzzleType.connectPairs);
    expect(pairLevels.length, 6);
    for (final level in pairLevels) {
      expect(level.options.length, 4, reason: level.id);
      expect(level.options.every((pair) => pair.split('::').length == 2), isTrue, reason: level.id);
    }
  });

  test('memory challenges have matching pairs', () {
    final memoryLevels = levels.where(
      (item) => item.type == PuzzleType.memoryMatch,
    );

    expect(memoryLevels, isNotEmpty);

    for (final level in memoryLevels) {
      expect(
        level.memoryCards.length.isEven,
        isTrue,
        reason: level.id,
      );

      expect(
        level.memoryCards.toSet().every(
          (card) =>
              level.memoryCards.where((x) => x == card).length == 2,
        ),
        isTrue,
        reason: level.id,
      );
    }
  });

  test('maze levels have valid endpoints and unblocked start and exit', () {
    final mazeLevels = levels.where(
      (item) => item.type == PuzzleType.mazePath,
    );

    expect(mazeLevels.length, 10);

    for (final level in mazeLevels) {
      expect(
        level.mazeBlocked.contains(level.mazeStart),
        isFalse,
        reason: level.id,
      );

      expect(
        level.mazeBlocked.contains(level.mazeEnd),
        isFalse,
        reason: level.id,
      );

      expect(
        level.mazeStart,
        greaterThanOrEqualTo(0),
        reason: level.id,
      );

      expect(
        level.mazeEnd,
        greaterThanOrEqualTo(0),
        reason: level.id,
      );

      expect(
        level.mazeStart,
        lessThan(level.mazeRows * level.mazeCols),
        reason: level.id,
      );

      expect(
        level.mazeEnd,
        lessThan(level.mazeRows * level.mazeCols),
        reason: level.id,
      );
    }
  });

  test('maze puzzles always have a valid path from entrance to exit', () {
    final mazeLevels = levels.where(
      (item) => item.type == PuzzleType.mazePath,
    );

    for (final level in mazeLevels) {
      final pending = <int>[level.mazeStart];
      final visited = <int>{level.mazeStart};

      while (pending.isNotEmpty) {
        final current = pending.removeAt(0);

        final row = current ~/ level.mazeCols;
        final col = current % level.mazeCols;

        final neighbors = <int>[
          if (row > 0) current - level.mazeCols,
          if (row + 1 < level.mazeRows)
            current + level.mazeCols,
          if (col > 0) current - 1,
          if (col + 1 < level.mazeCols)
            current + 1,
        ];

        for (final next in neighbors) {
          if (!level.mazeBlocked.contains(next) &&
              visited.add(next)) {
            pending.add(next);
          }
        }
      }

      expect(
        visited.contains(level.mazeEnd),
        isTrue,
        reason: level.id,
      );
    }
  });

  test('worlds unlock sequentially after completing the previous world', () {
    expect(isWorldUnlocked(1, <String>{}), isTrue);
    expect(isWorldUnlocked(2, <String>{}), isFalse);

    final firstWorld = levelsForWorld(1)
        .map((item) => item.id)
        .toSet();

    expect(isWorldUnlocked(2, firstWorld), isTrue);

    expect(
      isLevelUnlocked(levelById('L005')!, firstWorld),
      isTrue,
    );

    expect(
      isLevelUnlocked(levelById('L006')!, firstWorld),
      isFalse,
    );

    expect(
      isLevelUnlocked(levelById('L006')!, {...firstWorld, 'L005'}),
      isTrue,
    );
  });

  test(
    'Arabic answer normalization ignores tashkeel, tatweel and common alif forms',
    () {
      expect(
        AnswerNormalizer.equals('إِبْدَاع', 'ابداع'),
        isTrue,
      );

      expect(
        AnswerNormalizer.equals('هٰذَا', 'هذا'),
        isTrue,
      );

      expect(
        AnswerNormalizer.equals('فتى', 'فتي'),
        isTrue,
      );
    },
  );
}
