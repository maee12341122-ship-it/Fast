import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lughz/src/bonus_crossword_levels.dart';
import 'package:lughz/src/content.dart';
import 'package:lughz/src/models.dart';

void main() {
  test('every world has exactly five new connected picture-crossword stages', () {
    expect(bundledPictureCrosswordLevels, hasLength(100));
    expect(bundledCrosswordStageIds, hasLength(100));

    final byWorld = <int, List<PuzzleLevel>>{};
    for (final level in bundledPictureCrosswordLevels) {
      (byWorld[level.world] ??= <PuzzleLevel>[]).add(level);
    }
    expect(byWorld.keys.toSet(), {for (var id = 1; id <= 20; id++) id});

    for (var world = 1; world <= 20; world++) {
      final stages = byWorld[world]!..sort((a, b) => a.number.compareTo(b.number));
      expect(stages, hasLength(5), reason: 'world $world');
      expect(stages.map((stage) => stage.number).toSet(), {51, 52, 53, 54, 55},
          reason: 'world $world stage sequence');
      final difficulties = stages.map((stage) => stage.difficulty).toList();
      for (var index = 1; index < difficulties.length; index++) {
        expect(difficulties[index], greaterThanOrEqualTo(difficulties[index - 1]),
            reason: 'difficulty must not decrease in world $world');
      }
    }

    // These three IDs were present in the earlier preview migration. Keeping
    // them stable preserves any existing player_progress rows.
    expect(bundledCrosswordStageIds, containsAll({'W20X01', 'W20X02', 'W20X03'}));
    expect(bundledPictureCrosswordLevels.map((level) => level.id).toSet().length, 100);
    expect(bundledPictureCrosswordLevels.map((level) => level.id).toSet().intersection(
      levels.map((level) => level.id).toSet()), isEmpty,
      reason: 'crossword IDs must not collide with the original 1,000 stages');
  });

  test('all 100 crossword boards have matching intersections and playable letter banks', () {
    for (final level in bundledPictureCrosswordLevels) {
      final layout = level.crosswordLayout;
      expect(level.type, PuzzleType.crossword, reason: level.id);
      expect(layout, isNotNull, reason: level.id);
      expect(level.imageUrl.startsWith('assets/images/crossword/'), isTrue,
          reason: level.id);
      expect(File(level.imageUrl).lengthSync(), greaterThan(10 * 1024),
          reason: level.id);
      expect(layout!.entries, hasLength(5), reason: level.id);
      expect(layout.entries.first.direction, CrosswordDirection.across,
          reason: '${level.id}: the shared anchor must be horizontal');
      expect(layout.entries.skip(1).every((entry) =>
          entry.direction == CrosswordDirection.down), isTrue, reason: level.id);
      expect(layout.hasValidDimensions, isTrue, reason: level.id);
      expect(level.answer, layout.canonicalAnswer, reason: level.id);
      expect(level.hint.trim(), isNotEmpty, reason: level.id);
      expect(level.secondHint.trim(), isNotEmpty, reason: level.id);
      expect(level.secondHint, isNot(level.hint), reason: level.id);

      final grid = <CrosswordCellPosition, String>{};
      final crossings = <String, Set<String>>{
        for (final entry in layout.entries) entry.id: <String>{},
      };
      for (final entry in layout.entries) {
        expect(entry.id.trim(), isNotEmpty, reason: level.id);
        expect(entry.answer.runes.length, greaterThanOrEqualTo(2), reason: entry.id);
        expect(entry.clue.trim(), isNotEmpty, reason: entry.id);
        final runes = entry.answer.runes.toList();
        for (var index = 0; index < runes.length; index++) {
          final cell = entry.cellAt(index);
          expect(cell.row, inInclusiveRange(0, layout.rows - 1), reason: entry.id);
          expect(cell.column, inInclusiveRange(0, layout.columns - 1), reason: entry.id);
          final letter = String.fromCharCode(runes[index]);
          final old = grid[cell];
          expect(old == null || old == letter, isTrue,
              reason: '${level.id}: inconsistent crossing at ${cell.row},${cell.column}');
          if (old != null) {
            for (final other in layout.entries) {
              if (other.id == entry.id) continue;
              for (var otherIndex = 0; otherIndex < other.length; otherIndex++) {
                if (other.cellAt(otherIndex) == cell) {
                  crossings[entry.id]!.add(other.id);
                  crossings[other.id]!.add(entry.id);
                }
              }
            }
          }
          grid[cell] = letter;
        }

        final needed = <String, int>{};
        for (final rune in runes) {
          final letter = String.fromCharCode(rune);
          needed.update(letter, (count) => count + 1, ifAbsent: () => 1);
        }
        final available = <String, int>{};
        for (final letter in layout.letterBank) {
          available.update(letter, (count) => count + 1, ifAbsent: () => 1);
        }
        for (final required in needed.entries) {
          expect(available[required.key] ?? 0, greaterThanOrEqualTo(required.value),
              reason: '${level.id}: letter bank cannot form ${entry.answer}');
        }
      }

      for (final entry in layout.entries) {
        expect(crossings[entry.id], isNotEmpty,
            reason: '${level.id}: ${entry.id} does not cross another word');
      }

      final reached = <String>{layout.entries.first.id};
      final queue = <String>[layout.entries.first.id];
      while (queue.isNotEmpty) {
        final current = queue.removeAt(0);
        for (final neighbour in crossings[current]!) {
          if (reached.add(neighbour)) queue.add(neighbour);
        }
      }
      expect(reached, {for (final entry in layout.entries) entry.id},
          reason: '${level.id}: entries must be one connected crossword');
    }
  });

  test('the Supabase seed keeps answers private and preserves the legacy W20 IDs', () {
    final sql = File('supabase/migrations/023_distributed_crossword_worlds.sql')
        .readAsStringSync();
    expect(sql, contains('insert into public.levels'));
    expect(sql, contains('insert into private.level_answers'));
    expect(sql, contains("'W20X01'"));
    expect(sql, contains("'W20X02'"));
    expect(sql, contains("'W20X03'"));
    expect(sql, contains('is_live_managed = false'));
    expect(sql, contains('on conflict (id) do update'));
    expect(sql, isNot(contains('delete from public.player_progress')));
    for (final level in bundledPictureCrosswordLevels) {
      expect(sql, contains("'${level.id}'"), reason: level.id);
      expect(sql, contains(level.title), reason: level.id);
    }
  });

  test('crossword gameplay uses the shared heart and rewarded hint flows', () {
    final source = File('lib/src/screens/crossword_grid_engine.dart')
        .readAsStringSync();
    expect(source, contains('HintService.instance.unlockFirstHint'));
    expect(source, contains('RewardedHintAds.showSecondHintReward'));
    expect(source, contains('LevelSessionService.instance.loadDraft'));
    expect(source, contains('LevelSessionService.instance.saveDraft'));
    expect(source, contains('_progress.complete'));
    expect(source, contains('SyncService().syncPending'));
    expect(source, contains('_hintedLetterAt'));
    expect(source, contains('!_draftReady'));
    expect(source, contains('if (!mounted || _won) return'));
  });
}
