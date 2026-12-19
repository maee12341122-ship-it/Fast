import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class ProgressService {
  static const _completedKey = 'lughz_completed_levels_v1';
  static const _coinsKey = 'lughz_coins_v1';
  static const _hintKey = 'lughz_hints_v1';
  static const _xpKey = 'lughz_xp_v1';
  static const _starsKey = 'lughz_stars_v1';
  static const _streakKey = 'lughz_streak_v1';
  static const _lastDayKey = 'lughz_last_day_v1';
  static const _dailyKey = 'lughz_daily_state_v1';
  static const _weeklyKey = 'lughz_weekly_state_v1';
  static const _pendingKey = 'lughz_pending_cloud_v1';
  static const _syncedKey = 'lughz_last_sync_v1';
  static const _cloudXpKey = 'lughz_cloud_xp_v1';
  static const _cloudStarsKey = 'lughz_cloud_stars_v1';
  static const _syncedLocalXpKey = 'lughz_synced_local_xp_v1';
  static const _syncedLocalStarsKey = 'lughz_synced_local_stars_v1';
  static const _achievementKey = 'lughz_achievements_v1';

  String _dayKey([DateTime? now]) {
    final d = now ?? DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  String _weekKey([DateTime? now]) {
    final d = now ?? DateTime.now();
    final monday = DateTime(d.year, d.month, d.day)
        .subtract(Duration(days: d.weekday - 1));
    return _dayKey(monday);
  }

  Map<String, dynamic> _emptyWeekly() => {
        'week': _weekKey(),
        'completedIds': <String>[],
        'solved': 0,
        'withoutHint': 0,
        'coinsEarned': 0,
        'claimed': <String>[],
      };

  Future<Map<String, dynamic>> weeklyState() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_weeklyKey);
    if (raw == null) return _emptyWeekly();
    final data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    if (data['week'] != _weekKey()) return _emptyWeekly();
    return data;
  }

  Future<Set<String>> completed() async {
    final p = await SharedPreferences.getInstance();
    return (p.getStringList(_completedKey) ?? <String>[]).toSet();
  }

  Future<int> coins() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_coinsKey) ?? 30;
  }

  Future<int> hintsUsed() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_hintKey) ?? 0;
  }

  Future<int> xp() async {
    final p = await SharedPreferences.getInstance();
    final local = p.getInt(_xpKey) ?? 0;
    final cloud = p.getInt(_cloudXpKey) ?? 0;
    final alreadyIncluded = p.getInt(_syncedLocalXpKey) ?? 0;
    // Cloud totals include the local operations already acknowledged by RPC.
    // Add only local XP not yet represented in the latest cloud snapshot.
    return cloud + (local - alreadyIncluded).clamp(0, 1 << 30).toInt();
  }

  Future<int> stars() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_starsKey);
    final data = raw == null
        ? <String, dynamic>{}
        : jsonDecode(raw) as Map<String, dynamic>;
    final local =
        data.values.fold<int>(0, (sum, value) => sum + (value as num).toInt());
    final cloud = p.getInt(_cloudStarsKey) ?? 0;
    final alreadyIncluded = p.getInt(_syncedLocalStarsKey) ?? 0;
    return cloud + (local - alreadyIncluded).clamp(0, 1 << 30).toInt();
  }

  Future<int> streak() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_streakKey) ?? 0;
  }

  Future<Set<String>> achievements() async {
    final p = await SharedPreferences.getInstance();
    return (p.getStringList(_achievementKey) ?? <String>[]).toSet();
  }

  Future<Map<String, dynamic>> dailyState() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_dailyKey);
    if (raw == null) return _emptyDaily();
    final data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    if (data['day'] != _dayKey()) return _emptyDaily();
    return data;
  }

  Map<String, dynamic> _emptyDaily() => {
        'day': _dayKey(),
        'completedIds': <String>[],
        'solved': 0,
        'withoutHint': 0,
        'hints': 0,
        'coinsEarned': 0,
        'claimed': <String>[],
      };

  Future<void> complete(
    String levelId, {
    int reward = 5,
    int difficulty = 1,
    int starsEarned = 3,
    bool usedHint = false,
    String? answer,
    int? xpEarned,
  }) async {
    final p = await SharedPreferences.getInstance();
    final awardedXp =
        xpEarned ?? (reward * 2 + difficulty * 2 + starsEarned * 2);
    final done = (p.getStringList(_completedKey) ?? <String>[]).toSet();
    final isNew = done.add(levelId);
    final daily = await dailyState();
    final dailyIds = (daily['completedIds'] as List).cast<String>().toSet();
    final newToday = dailyIds.add(levelId);
    if (isNew) {
      await p.setStringList(_completedKey, done.toList()..sort());
      await p.setInt(_coinsKey, (p.getInt(_coinsKey) ?? 30) + reward);
      await p.setInt(_xpKey, (p.getInt(_xpKey) ?? 0) + awardedXp);
      final rawStars = p.getString(_starsKey);
      final starMap = rawStars == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(rawStars) as Map);
      final oldStars = (starMap[levelId] as num?)?.toInt() ?? 0;
      starMap[levelId] = starsEarned.clamp(oldStars, 3);
      await p.setString(_starsKey, jsonEncode(starMap));

      final today = _dayKey();
      final lastDay = p.getString(_lastDayKey);
      var currentStreak = p.getInt(_streakKey) ?? 0;
      if (lastDay != today) {
        final yesterday =
            _dayKey(DateTime.now().subtract(const Duration(days: 1)));
        currentStreak = lastDay == yesterday ? currentStreak + 1 : 1;
        await p.setInt(_streakKey, currentStreak);
        await p.setString(_lastDayKey, today);
      }
    }
    final weekly = await weeklyState();
    final weeklyIds = (weekly['completedIds'] as List).cast<String>().toSet();
    if (weeklyIds.add(levelId)) {
      weekly['completedIds'] = weeklyIds.toList();
      weekly['solved'] = weeklyIds.length;
      if (!usedHint)
        weekly['withoutHint'] = (weekly['withoutHint'] as int? ?? 0) + 1;
      weekly['coinsEarned'] =
          (weekly['coinsEarned'] as int? ?? 0) + (isNew ? reward : 0);
      await p.setString(_weeklyKey, jsonEncode(weekly));
    }

    // Achievements are permanent once earned, even if a daily streak later resets.
    final earnedAchievements = await achievements();
    if (done.isNotEmpty) earnedAchievements.add('first_step');
    if (done.length >= 10) earnedAchievements.add('explorer_10');
    if (!usedHint && isNew) earnedAchievements.add('no_hint');
    if ((p.getInt(_streakKey) ?? 0) >= 3) earnedAchievements.add('streak_3');
    final rawStarsForAchievements = p.getString(_starsKey);
    if (rawStarsForAchievements != null) {
      final values =
          Map<String, dynamic>.from(jsonDecode(rawStarsForAchievements) as Map)
              .values;
      final total =
          values.fold<int>(0, (sum, value) => sum + (value as num).toInt());
      if (total >= 15) earnedAchievements.add('star_collector');
    }
    if (done.length >= 50) earnedAchievements.add('master_50');
    await p.setStringList(_achievementKey, earnedAchievements.toList()..sort());

    if (newToday) {
      dailyIds.add(levelId);
      daily['completedIds'] = dailyIds.toList();
      daily['solved'] = dailyIds.length;
      if (!usedHint)
        daily['withoutHint'] = (daily['withoutHint'] as int? ?? 0) + 1;
      daily['coinsEarned'] =
          (daily['coinsEarned'] as int? ?? 0) + (isNew ? reward : 0);
      await p.setString(_dailyKey, jsonEncode(daily));
    }

    if (answer != null && answer.isNotEmpty) {
      final queue = await pendingSync();
      if (!queue.any((e) => e['levelId'] == levelId)) {
        queue.add({
          'type': 'level',
          'queueKey': 'level:$levelId',
          'levelId': levelId,
          'answer': answer,
          'usedHint': usedHint,
          'starsEarned': starsEarned.clamp(1, 3),
          'xpEarned': awardedXp,
          'queuedAt': DateTime.now().toUtc().toIso8601String()
        });
        await p.setString(_pendingKey, jsonEncode(queue));
      }
    }
  }

  Future<bool> spendCoins(int amount) async {
    if (amount <= 0) return false;
    final p = await SharedPreferences.getInstance();
    final current = p.getInt(_coinsKey) ?? 30;
    if (current < amount) return false;
    await p.setInt(_coinsKey, current - amount);
    await p.setInt(_hintKey, (p.getInt(_hintKey) ?? 0) + 1);
    final daily = await dailyState();
    daily['hints'] = (daily['hints'] as int? ?? 0) + 1;
    await p.setString(_dailyKey, jsonEncode(daily));
    return true;
  }

  Future<bool> claimDailyMission(String code,
      {required int rewardCoins}) async {
    final p = await SharedPreferences.getInstance();
    final daily = await dailyState();
    final claimed =
        (daily['claimed'] as List? ?? const []).cast<String>().toSet();
    if (claimed.contains(code)) return false;
    final solved = daily['solved'] as int? ?? 0;
    final noHint = daily['withoutHint'] as int? ?? 0;
    final earned = daily['coinsEarned'] as int? ?? 0;
    final eligible = switch (code) {
      'solve_three' => solved >= 3,
      'no_hint' => noHint >= 1,
      'earn_coins' => earned >= 10,
      _ => false,
    };
    if (!eligible) return false;
    claimed.add(code);
    daily['claimed'] = claimed.toList();
    await p.setString(_dailyKey, jsonEncode(daily));
    await p.setInt(_coinsKey, (p.getInt(_coinsKey) ?? 30) + rewardCoins);
    await p.setInt(_xpKey, (p.getInt(_xpKey) ?? 0) + rewardCoins * 2);
    final queue = await pendingSync();
    final queueKey = 'mission:$code:${_dayKey()}';
    if (!queue.any((item) => item['queueKey'] == queueKey)) {
      queue.add({
        'type': 'mission',
        'queueKey': queueKey,
        'missionCode': code,
        'xpEarned': rewardCoins * 2,
        'queuedAt': DateTime.now().toUtc().toIso8601String()
      });
      await p.setString(_pendingKey, jsonEncode(queue));
    }
    return true;
  }

  Future<bool> claimWeeklyMission(String code,
      {required int rewardCoins}) async {
    final p = await SharedPreferences.getInstance();
    final weekly = await weeklyState();
    final claimed =
        (weekly['claimed'] as List? ?? const []).cast<String>().toSet();
    if (claimed.contains(code)) return false;
    final solved = weekly['solved'] as int? ?? 0;
    final withoutHint = weekly['withoutHint'] as int? ?? 0;
    final earned = weekly['coinsEarned'] as int? ?? 0;
    final eligible = switch (code) {
      'solve_fifteen' => solved >= 15,
      'no_hint_five' => withoutHint >= 5,
      'earn_hundred' => earned >= 100,
      _ => false,
    };
    if (!eligible) return false;
    claimed.add(code);
    weekly['claimed'] = claimed.toList();
    await p.setString(_weeklyKey, jsonEncode(weekly));
    await p.setInt(_coinsKey, (p.getInt(_coinsKey) ?? 30) + rewardCoins);
    await p.setInt(_xpKey, (p.getInt(_xpKey) ?? 0) + rewardCoins * 2);
    return true;
  }

  Future<List<Map<String, dynamic>>> pendingSync() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_pendingKey);
    if (raw == null) return <Map<String, dynamic>>[];
    return (jsonDecode(raw) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<void> removePending(
    String queueKey, {
    int xpIncludedInCloud = 0,
    int xpDiscardedLocally = 0,
    int starsIncludedInCloud = 0,
  }) async {
    final p = await SharedPreferences.getInstance();
    final queue = await pendingSync();
    queue.removeWhere(
        (e) => e['queueKey'] == queueKey || e['levelId'] == queueKey);
    await p.setString(_pendingKey, jsonEncode(queue));
    if (xpIncludedInCloud > 0) {
      await p.setInt(_syncedLocalXpKey,
          (p.getInt(_syncedLocalXpKey) ?? 0) + xpIncludedInCloud);
    }
    if (xpDiscardedLocally > 0) {
      final localXp = p.getInt(_xpKey) ?? 0;
      await p.setInt(
          _xpKey, (localXp - xpDiscardedLocally).clamp(0, 1 << 30).toInt());
    }
    if (starsIncludedInCloud > 0) {
      await p.setInt(_syncedLocalStarsKey,
          (p.getInt(_syncedLocalStarsKey) ?? 0) + starsIncludedInCloud);
    }
    await p.setString(_syncedKey, DateTime.now().toUtc().toIso8601String());
  }

  Future<String?> lastSyncedAt() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_syncedKey);
  }

  Future<void> mergeCloudState({
    required List<String> completedIds,
    int? cloudCoins,
    int? cloudXp,
    int? cloudStars,
  }) async {
    final p = await SharedPreferences.getInstance();
    final local = (p.getStringList(_completedKey) ?? <String>[]).toSet();
    local.addAll(completedIds);
    await p.setStringList(_completedKey, local.toList()..sort());
    final queue = await pendingSync();
    if (queue.isEmpty && cloudCoins != null)
      await p.setInt(_coinsKey, cloudCoins);
    if (cloudXp != null) await p.setInt(_cloudXpKey, cloudXp);
    if (cloudStars != null) await p.setInt(_cloudStarsKey, cloudStars);
    await p.setString(_syncedKey, DateTime.now().toUtc().toIso8601String());
  }

  Future<void> resetForTesting() async {
    final p = await SharedPreferences.getInstance();
    for (final key in [
      _completedKey,
      _coinsKey,
      _hintKey,
      _xpKey,
      _starsKey,
      _streakKey,
      _lastDayKey,
      _dailyKey,
      _weeklyKey,
      _pendingKey,
      _syncedKey,
      _cloudXpKey,
      _cloudStarsKey,
      _syncedLocalXpKey,
      _syncedLocalStarsKey,
      _achievementKey
    ]) {
      await p.remove(key);
    }
  }
}
