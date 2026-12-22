import 'package:flutter_test/flutter_test.dart';
import 'package:lughz/src/content.dart';
import 'package:lughz/src/content_v3.dart';
import 'package:lughz/src/models.dart';
import 'package:lughz/src/services/answer_normalizer.dart';
import 'package:lughz/src/services/relation_logic.dart';

int _shortestPath(PuzzleLevel level) {
  final dist = <int, int>{level.mazeStart: 0};
  final pending = <int>[level.mazeStart];
  while (pending.isNotEmpty) {
    final current = pending.removeAt(0);
    final row = current ~/ level.mazeCols;
    final col = current % level.mazeCols;
    for (final next in <int>[
      if (row > 0) current - level.mazeCols,
      if (row + 1 < level.mazeRows) current + level.mazeCols,
      if (col > 0) current - 1,
      if (col + 1 < level.mazeCols) current + 1,
    ]) {
      if (level.mazeBlocked.contains(next) || dist.containsKey(next)) continue;
      dist[next] = dist[current]! + 1;
      pending.add(next);
    }
  }
  return dist[level.mazeEnd] ?? -1;
}

void main() {
  group('catalogue', () {
    test('journey order lists every world exactly once and starts with world 1',
        () {
      final ids = worlds.map((w) => w.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(ids.first, 1);
      expect(ids.toSet(), {for (var i = 1; i <= 20; i++) i});
    });

    test('the bridge world mixes relationship and reasoning modes', () {
      final bridge = levelsForWorld(11);
      expect(worldById(11)!.name, 'جسر العلاقات');
      expect(bridge.length, 50);
      expect(bridge.take(6).every((l) => l.type == PuzzleType.connectPairs), isTrue);
      expect(bridge.map((l) => l.type).toSet(), activePuzzleTypes);
    });

    test('every world contains multiple distinct puzzle modes', () {
      for (final world in worlds) {
        final modes = levelsForWorld(world.id).map((level) => level.type).toSet();
        expect(modes, activePuzzleTypes, reason: world.name);
      }
    });

    test('every level has sane metadata and a hint', () {
      for (final level in levels) {
        expect(level.difficulty, inInclusiveRange(1, 5), reason: level.id);
        expect(level.title.trim(), isNotEmpty, reason: level.id);
        expect(level.clue.trim(), isNotEmpty, reason: level.id);
        expect(level.hint.trim(), isNotEmpty, reason: level.id);
        expect(levelsForWorld(level.world).contains(level), isTrue,
            reason: level.id);
      }
    });

    test('every level exposes a distinct type-aware second hint', () {
      for (final level in levels) {
        expect(level.secondHint.trim(), isNotEmpty, reason: level.id);
        expect(level.secondHint, isNot(level.hint), reason: level.id);
        expect(level.secondHint, isNot(level.answer), reason: level.id);
      }
    });

    test('published local catalogue contains exactly 1,000 levels across 20 worlds', () {
      expect(worlds.length, 20);
      expect(levels.length, 1000);
    });

    test('levels inside each world are numbered 1..n without gaps', () {
      for (final world in worlds) {
        final numbers = levelsForWorld(world.id).map((l) => l.number).toList()
          ..sort();
        expect(numbers, [for (var i = 1; i <= world.levelCount; i++) i],
            reason: world.name);
      }
    });

    test('championship levels are all difficulty 4 or 5', () {
      for (final level in levelsForWorld(16)) {
        expect(level.difficulty, greaterThanOrEqualTo(4), reason: level.id);
      }
    });
  });

  group('relation levels', () {
    test('connectPairs levels have unique, well formed pairs', () {
      for (final level
          in levels.where((l) => l.type == PuzzleType.connectPairs)) {
        expect(level.pairs.length, inInclusiveRange(4, 6), reason: level.id);
        expect(
            level.pairs.map((p) => p.left).toSet().length, level.pairs.length,
            reason: level.id);
        expect(
            level.pairs.map((p) => p.right).toSet().length, level.pairs.length,
            reason: level.id);
        expect(level.answer, pairsAnswer(level.pairs), reason: level.id);
        expect(serverAnswerFor(level), level.answer, reason: level.id);
      }
    });

    test('commonLink levels have four items and one correct option', () {
      for (final level
          in levels.where((l) => l.type == PuzzleType.commonLink)) {
        expect(level.groupItems.length, 4, reason: level.id);
        expect(level.options.length, 4, reason: level.id);
        expect(level.options.toSet().length, 4, reason: level.id);
        expect(level.correctChoice, inInclusiveRange(0, 3), reason: level.id);
        expect(level.options[level.correctChoice], level.answer,
            reason: level.id);
      }
    });

    test('multiSelect levels have a proper subset as the answer', () {
      for (final level
          in levels.where((l) => l.type == PuzzleType.multiSelect)) {
        expect(level.groupItems.toSet().length, level.groupItems.length,
            reason: level.id);
        expect(level.correctIndexes.toSet().length, level.correctIndexes.length,
            reason: level.id);
        expect(level.correctIndexes.length, greaterThanOrEqualTo(2),
            reason: level.id);
        expect(level.correctIndexes.length, lessThan(level.groupItems.length),
            reason: level.id);
        for (final index in level.correctIndexes) {
          expect(index, inInclusiveRange(0, level.groupItems.length - 1),
              reason: level.id);
        }
        expect(level.answer,
            selectionAnswer(level.groupItems, level.correctIndexes),
            reason: level.id);
      }
    });

    test('sequenceOrder levels have distinct items listed in the correct order',
        () {
      for (final level
          in levels.where((l) => l.type == PuzzleType.sequenceOrder)) {
        expect(level.groupItems.length, greaterThanOrEqualTo(4),
            reason: level.id);
        expect(level.groupItems.toSet().length, level.groupItems.length,
            reason: level.id);
        expect(level.answer, orderAnswer(level.groupItems), reason: level.id);
      }
    });

    test('memory and maze levels send no server answer', () {
      for (final level in levels.where((l) =>
          l.type == PuzzleType.memoryMatch || l.type == PuzzleType.mazePath)) {
        expect(serverAnswerFor(level), isNull, reason: level.id);
      }
    });

    test('word levels can be built from the offered letters', () {
      for (final level in phase4Levels.where((l) => l.world == 15)) {
        final pool =
            level.letters.map((c) => AnswerNormalizer.normalize(c)).toList();
        for (final unit in AnswerNormalizer.normalize(level.answer).split('')) {
          expect(pool.remove(unit), isTrue,
              reason: '${level.id} needs "$unit"');
        }
      }
    });
  });

  group('new mazes', () {
    test('all world 14 mazes are solvable and have valid endpoints', () {
      for (final level in levelsForWorld(14).where((item) => item.type == PuzzleType.mazePath)) {
        final steps = _shortestPath(level);
        expect(steps, greaterThan(0), reason: level.id);
        expect(steps, lessThan(level.mazeRows * level.mazeCols),
            reason: level.id);
        expect(level.mazeBlocked.contains(level.mazeStart), isFalse,
            reason: level.id);
        expect(level.mazeBlocked.contains(level.mazeEnd), isFalse,
            reason: level.id);
      }
    });
  });

  group('branching progression', () {
    test('original worlds keep their linear unlock rule', () {
      for (var id = 2; id <= 10; id++) {
        expect(prerequisiteWorldId(id), id - 1);
      }
      expect(prerequisiteWorldId(1), isNull);
    });

    test('new worlds open after their parent world without locking old ones',
        () {
      expect(isWorldUnlocked(11, <String>{}), isFalse);
      final world1 = levelsForWorld(1).map((l) => l.id).toSet();
      final world2 = levelsForWorld(2).map((l) => l.id).toSet();
      expect(isWorldUnlocked(11, {...world1, ...world2}), isTrue);
      expect(isWorldUnlocked(2, world1), isTrue);
      expect(isWorldUnlocked(3, world1), isFalse);
      expect(isWorldUnlocked(16, {...world1, ...world2}), isFalse);
    });

    test('every prerequisite points at an existing, different world', () {
      for (final world in worlds) {
        final prerequisite = prerequisiteWorldId(world.id);
        if (prerequisite == null) continue;
        expect(prerequisite, isNot(world.id), reason: world.name);
        expect(worldById(prerequisite), isNotNull, reason: world.name);
      }
    });

    test('nextPlayableLevel never returns a locked level', () {
      expect(nextPlayableLevel(<String>{}).id, 'L001');
      final done = <String>{};
      for (final world in worlds) {
        for (var i = 0; i < levelsForWorld(world.id).length; i++) {
          final next = nextPlayableLevel(done);
          expect(isLevelUnlocked(next, done) || done.length == levels.length,
              isTrue,
              reason: next.id);
          done.add(next.id);
        }
      }
      expect(done.length, levels.length);
    });

    test('after worlds 1 and 2 the bridge world is offered next', () {
      final done = {
        ...levelsForWorld(1).map((l) => l.id),
        ...levelsForWorld(2).map((l) => l.id),
      };
      expect(nextPlayableLevel(done).id, 'L1101');
    });
  });

  group('relation rules', () {
    test('deterministicOrder is a stable non-identity permutation', () {
      for (var length = 2; length <= 8; length++) {
        final order = deterministicOrder(length, 'seed-$length');
        expect(order.toSet(), {for (var i = 0; i < length; i++) i});
        expect(order, isNot([for (var i = 0; i < length; i++) i]));
        expect(deterministicOrder(length, 'seed-$length'), order);
      }
      expect(deterministicOrder(1, 'x'), [0]);
      expect(deterministicOrder(0, 'x'), isEmpty);
    });

    test('pair columns never leave every pair in place', () {
      for (final level
          in levels.where((l) => l.type == PuzzleType.connectPairs)) {
        final order =
            deterministicOrder(level.pairs.length, '${level.id}:right');
        var fixed = 0;
        for (var i = 0; i < order.length; i++) {
          if (order[i] == i) fixed++;
        }
        expect(fixed, lessThan(order.length), reason: level.id);
      }
    });

    test('selection checking is exact', () {
      expect(selectionIsCorrect({1, 3}, [3, 1]), isTrue);
      expect(selectionIsCorrect({1}, [1, 3]), isFalse);
      expect(selectionIsCorrect({1, 3, 4}, [1, 3]), isFalse);
      expect(selectionDiagnosis({1, 2}, [1, 3]), 'extra');
      expect(selectionDiagnosis({1}, [1, 3]), 'missing');
    });

    test('order checking requires every item in place', () {
      expect(orderIsCorrect([0, 1, 2], 3), isTrue);
      expect(orderIsCorrect([0, 2, 1], 3), isFalse);
      expect(orderIsCorrect([0, 1], 3), isFalse);
    });

    test('pair matching compares indexes', () {
      expect(pairMatches(2, 2), isTrue);
      expect(pairMatches(2, 3), isFalse);
    });
  });
}
