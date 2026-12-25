import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('021 contains additive, idempotent recovery and level reward operations', () {
    final sql = File('supabase/migrations/021_rewards_recovery_sessions.sql')
        .readAsStringSync();
    expect(sql.toLowerCase(), contains('begin;'));
    expect(sql.toLowerCase(), contains('commit;'));
    expect(sql, contains('import_guest_progress_secure'));
    expect(sql, contains('player_progress_import_batches'));
    expect(sql, contains('save_player_game_session_secure'));
    expect(sql, contains('get_player_game_session_secure'));
    expect(sql, contains('clear_player_game_session_secure'));
    expect(sql, contains('private.lughz_validate_interaction'));
    expect(sql, contains('private.level_answers'));
    expect(sql, contains('l.reward_coins'));
    expect(sql, contains('level_completion'));
    expect(sql.toLowerCase(), isNot(contains('drop table')));
    expect(sql.toLowerCase(), isNot(contains('truncate ')));
  });

  test('022 seeds three published picture-crossword stages with private answers', () {
    final sql = File('supabase/migrations/022_picture_crossword_stages.sql')
        .readAsStringSync();
    for (final id in ['W20X01', 'W20X02', 'W20X03']) {
      expect(sql, contains("'$id'"));
    }
    expect(sql, contains('private.level_answers'));
    expect(sql, contains('answerLength'));
    expect(sql.toLowerCase(), contains('begin;'));
    expect(sql.toLowerCase(), contains('commit;'));
    expect(sql.toLowerCase(), isNot(contains('drop table')));
    expect(sql.toLowerCase(), isNot(contains('truncate ')));
  });
}
