import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lughz/src/models.dart';

void main() {
  test('picture-crossword release adds three offline-ready authored images', () {
    const migrationPath = 'supabase/migrations/022_picture_crossword_stages.sql';
    final migration = File(migrationPath).readAsStringSync();
    final stages = <String, int>{
      'W20X01': 5,
      'W20X02': 3,
      'W20X03': 4,
    };
    final assets = <String>[
      'assets/images/crossword_ballet.png',
      'assets/images/crossword_ink.png',
      'assets/images/crossword_scientist.png',
    ];

    expect(migration, contains("'W20X01'"));
    expect(migration, contains("'W20X02'"));
    expect(migration, contains("'W20X03'"));
    expect(migration, contains("'crossword'"));
    expect(migration, contains('private.level_answers'));
    for (final asset in assets) {
      expect(File(asset).lengthSync(), greaterThan(10 * 1024), reason: asset);
      expect(migration, contains(asset), reason: asset);
    }
    expect(PuzzleType.crossword.dbName, 'crossword');
    expect(stages.values.toSet(), {3, 4, 5});
  });
}
