import 'package:flutter_test/flutter_test.dart';
import 'package:lughz/src/bonus_crossword_levels.dart';
import 'package:lughz/src/content.dart';
import 'package:lughz/src/services/remote_content_service.dart';

void main() {
  setUpAll(() {
    RemoteContentService.captureBundledCatalogue();
  });

  test('five crossword challenges are optional and do not relock an unlocked world', () {
    final worldOneBase = levelsForWorld(1)
        .where((level) => level.number <= 50)
        .map((level) => level.id)
        .toSet();

    expect(worldOneBase, hasLength(50));
    expect(isWorldUnlocked(2, worldOneBase), isTrue);

    final firstCrossword = bundledPictureCrosswordLevels
        .singleWhere((level) => level.id == 'W01X01');
    final secondCrossword = bundledPictureCrosswordLevels
        .singleWhere((level) => level.id == 'W01X02');

    expect(isLevelUnlocked(firstCrossword, worldOneBase), isTrue);
    expect(isLevelUnlocked(secondCrossword, worldOneBase), isFalse);

    final afterStandardStage = nextPlayableLevelAfter('W01L50', worldOneBase);
    expect(afterStandardStage, isNotNull,
        reason: 'finishing the original stage 50 must have a next world');
    final standardNext = afterStandardStage!;
    expect(standardNext.world, 2,
        reason: 'finishing the original stage 50 must advance to the next world');
    expect(standardNext.number, 1);

    final afterFirstCrossword = {...worldOneBase, firstCrossword.id};
    expect(isWorldUnlocked(2, afterFirstCrossword), isTrue,
        reason: 'optional crosswords must never relock later worlds');
    expect(isLevelUnlocked(secondCrossword, afterFirstCrossword), isTrue);
    final nextOptionalCrossword =
        nextPlayableLevelAfter(firstCrossword.id, afterFirstCrossword);
    expect(nextOptionalCrossword, isNotNull,
        reason: 'the optional crossword sequence must have a next stage');
    expect(nextOptionalCrossword!.id, secondCrossword.id,
        reason: 'players who enter the optional mode continue through its five stages');

    expect(levelsForWorld(1), hasLength(55));
    expect(levelsForWorld(20), hasLength(55));
  });

  test('the bundled catalogue adds exactly 100 levels without changing the 1,000 original IDs', () {
    expect(levels, hasLength(1100));
    expect(levels.map((level) => level.id).toSet(), hasLength(1100));
    expect(levels.where((level) => level.number > 50), hasLength(100));
    expect(worlds.every((world) => world.levelCount == 55), isTrue);
    for (final world in worlds) {
      expect(
        levelsForWorld(world.id).where(isWorldCrosswordBonus),
        hasLength(5),
        reason: 'world ${world.id} must expose exactly five optional picture crosswords',
      );
    }
  });
}
