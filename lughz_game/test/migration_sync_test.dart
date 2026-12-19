import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:lughz/src/content.dart';
import '../tool/migration_generator.dart';

void main() {
  test('migration 004 is generated from the current Dart content', () {
    final generated = buildPhase4Migration();
    final file = File(migrationPath);
    if (Platform.environment['GENERATE_MIGRATION'] == '1') {
      file.writeAsStringSync(generated);
    }
    expect(file.existsSync(), isTrue,
        reason:
            'run: GENERATE_MIGRATION=1 flutter test test/migration_sync_test.dart');
    expect(file.readAsStringSync(), generated,
        reason:
            'content changed; regenerate with GENERATE_MIGRATION=1 flutter test test/migration_sync_test.dart');
  });

  test('every level in the app exists in a migration file', () {
    final sql = StringBuffer();
    for (final name in [
      '003_full_game_systems.sql',
      '004_phase4_relations_admin.sql',
      '006_world_mode_expansion.sql',
      '007_catalogue_1000.sql'
    ]) {
      sql.write(File('supabase/migrations/$name').readAsStringSync());
    }
    final text = sql.toString();
    for (final level in levels) {
      expect(text.contains("'${level.id}'"), isTrue, reason: level.id);
    }
  });
}
