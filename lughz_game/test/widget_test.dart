import 'package:flutter_test/flutter_test.dart';
import 'package:lughz/src/content.dart';
import 'package:lughz/src/models.dart';

void main() {
  test('content contains six puzzle modes', () {
    expect(PuzzleType.values.length, 6);
  });

  test('starter content contains 24 unique levels', () {
    expect(levels.length, 24);
    expect(levels.map((e) => e.id).toSet().length, 24);
  });

  test('each world has four levels', () {
    for (final world in worlds) {
      expect(levelsForWorld(world.id).length, 4);
    }
  });
}
