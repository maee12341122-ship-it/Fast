import 'package:flutter_test/flutter_test.dart';
import 'package:lughz/src/models.dart';
import 'package:lughz/src/screens/puzzle_guide.dart';

void main() {
  test('every supported puzzle engine has a complete Arabic guide', () {
    expect(PuzzleGuide.content.keys.toSet(), PuzzleType.values.toSet());

    for (final type in PuzzleType.values) {
      final guide = PuzzleGuide.forType(type);
      expect(guide.title.trim(), isNotEmpty, reason: type.dbName);
      expect(guide.summary.trim(), isNotEmpty, reason: type.dbName);
      expect(guide.steps, hasLength(3), reason: type.dbName);
      expect(
        guide.steps.every((step) => step.trim().isNotEmpty),
        isTrue,
        reason: type.dbName,
      );
    }
  });
}
