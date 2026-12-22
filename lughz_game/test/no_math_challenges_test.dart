import 'package:flutter_test/flutter_test.dart';
import 'package:lughz/src/content.dart';
import 'package:lughz/src/models.dart';

void main() {
  test('the complete bundled catalogue contains no math challenges', () {
    expect(levels, hasLength(1000));
    expect(levels.where((level) => level.type == PuzzleType.mathChallenge), isEmpty);
    expect(activePuzzleTypes, isNot(contains(PuzzleType.mathChallenge)));
    for (var world = 1; world <= 20; world++) {
      expect(levels.where((level) => level.world == world), hasLength(50));
    }
  });
}
