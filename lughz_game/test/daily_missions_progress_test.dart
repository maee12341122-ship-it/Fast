import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/services/player_data_reset_service.dart';
import 'package:lughz/src/services/progress_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const scope = 'daily-mission-test';
  const completedKey =
      'lughz_progress_v2_daily-mission-test_lughz_completed_levels_v1';

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'lughz_player_data_reset_v1_done': true,
      // This level was completed in a previous session. Replaying it today
      // must contribute to today's mission without paying lifetime XP again.
      completedKey: <String>['REPLAY-LEVEL-1'],
    });
    PlayerDataResetService.resetForTesting();
  });

  test('replaying a lifetime-completed stage counts once per day', () async {
    final progress = ProgressService(scopeResolver: () => scope);

    await progress.complete(
      'REPLAY-LEVEL-1',
      usedHint: true,
      starsEarned: 1,
      xpEarned: 0,
    );
    var daily = await progress.dailyState();
    expect(daily['solved'], 1);
    expect(daily['withoutHint'], 0);

    // A no-hint replay upgrades the no-hint metric but does not add a second solve.
    await progress.complete(
      'REPLAY-LEVEL-1',
      usedHint: false,
      starsEarned: 3,
      xpEarned: 0,
    );
    await progress.complete(
      'REPLAY-LEVEL-1',
      usedHint: false,
      starsEarned: 3,
      xpEarned: 0,
    );

    daily = await progress.dailyState();
    expect(daily['solved'], 1);
    expect(daily['withoutHint'], 1);
    expect(daily['completedIds'], contains('REPLAY-LEVEL-1'));
    expect(daily['withoutHintIds'], contains('REPLAY-LEVEL-1'));

    // Replays never re-award the stage's lifetime XP.
    expect(await progress.xp(), 0);
    final pending = await progress.pendingSync();
    expect(pending, hasLength(1));
    expect(pending.single['usedHint'], false);
    expect(pending.single['xpEarned'], 0);
  });

  test('daily challenge reward is bound to the completed stage and is idempotent', () async {
    final progress = ProgressService(scopeResolver: () => scope);
    await progress.complete(
      'REPLAY-LEVEL-1',
      usedHint: false,
      starsEarned: 3,
      xpEarned: 0,
    );

    expect(
      await progress.claimDailyMission(
        'daily_challenge',
        rewardXp: 60,
        challengeLevelId: 'NOT-COMPLETED',
      ),
      isFalse,
    );
    expect(
      await progress.claimDailyMission(
        'daily_challenge',
        rewardXp: 60,
        challengeLevelId: 'REPLAY-LEVEL-1',
      ),
      isTrue,
    );
    expect(
      await progress.claimDailyMission(
        'daily_challenge',
        rewardXp: 60,
        challengeLevelId: 'REPLAY-LEVEL-1',
      ),
      isFalse,
    );
    expect(await progress.xp(), 60);

    final pending = await progress.pendingSync();
    final mission = pending.singleWhere((item) => item['type'] == 'mission');
    expect(mission['missionCode'], 'daily_challenge');
    expect(mission['levelId'], 'REPLAY-LEVEL-1');
    expect(mission['xpEarned'], 60);
  });
}
