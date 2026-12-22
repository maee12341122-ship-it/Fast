import 'package:shared_preferences/shared_preferences.dart';

/// One-time local reset for the LUGHZ player-data restart.
/// It deliberately leaves account/session credentials and game settings intact.
class PlayerDataResetService {
  PlayerDataResetService._();

  static const String _marker = 'lughz_player_data_reset_v1_done';
  static Future<bool>? _resetFuture;

  static void resetForTesting() => _resetFuture = null;

  static Future<bool> resetOnce() async {
    final current = _resetFuture;
    if (current != null) return current;

    final pending = _performReset();
    _resetFuture = pending;
    final completed = await pending;
    if (!completed) _resetFuture = null;
    return completed;
  }

  static Future<bool> _performReset() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_marker) == true) return true;

      const exactKeys = <String>{
        'lughz_completed_levels_v1',
        'lughz_coins_v1',
        'lughz_hints_v1',
        'lughz_xp_v1',
        'lughz_stars_v1',
        'lughz_streak_v1',
        'lughz_last_day_v1',
        'lughz_daily_state_v1',
        'lughz_weekly_state_v1',
        'lughz_pending_cloud_v1',
        'lughz_last_sync_v1',
        'lughz_cloud_xp_v1',
        'lughz_cloud_stars_v1',
        'lughz_synced_local_xp_v1',
        'lughz_synced_local_stars_v1',
        'lughz_achievements_v1',
        'lughz_no_hint_levels_v1',
        'lughz_hint1_unlocked_levels_v1',
        'lughz_hint2_unlocked_levels_v1',
        'lughz_in_app_notifications_v1',
      };
      const prefixes = <String>[
        'lughz_progress_',
        'lughz_hint_v2_',
        'lughz_hint1_unlocked_levels_v1_',
        'lughz_hint2_unlocked_levels_v1_',
        'lughz_level_attempts_v1_',
      ];

      final keysToRemove = prefs.getKeys().where((key) {
        return exactKeys.contains(key) ||
            prefixes.any((prefix) => key.startsWith(prefix));
      }).toList(growable: false);

      for (final key in keysToRemove) {
        await prefs.remove(key);
      }
      await prefs.setBool(_marker, true);
      return true;
    } catch (_) {
      return false;
    }
  }
}
