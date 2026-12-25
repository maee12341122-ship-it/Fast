import 'dart:convert';
import 'dart:async';
import 'dart:math' show max;
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'in_app_notification_service.dart';
import 'hint_service.dart';
import 'game_settings_service.dart';
import 'cloud_service.dart';

class ProgressService {
  ProgressService({String Function()? scopeResolver})
      : _scopeResolver = scopeResolver;

  final String Function()? _scopeResolver;

  String get _activeScope =>
      _scopeResolver?.call() ?? CloudService.currentUser?.id ?? 'guest_device';

  /// Capture the account identity before the first asynchronous operation.
  /// Existing unscoped saves are imported only into the guest-device namespace.
  /// They are never copied into a signed-in account and are never deleted.
  Future<_ScopedProgressPreferences> _preferences({String? scope}) async {
    final activeScope = scope ?? _activeScope;
    final prefs = await SharedPreferences.getInstance();
    if (activeScope == 'guest_device') {
      await _migrateLegacyGuestProgress(prefs);
    }
    return _ScopedProgressPreferences(prefs, activeScope);
  }

  static const _legacyGuestMigrationMarker =
      'lughz_legacy_guest_progress_migrated_v2';

  Future<void> _migrateLegacyGuestProgress(SharedPreferences prefs) async {
    if (prefs.getBool(_legacyGuestMigrationMarker) == true) return;

    const integerKeys = <String>[
      _coinsKey, _hintKey, _xpKey, _streakKey,
      _cloudXpKey, _cloudStarsKey, _syncedLocalXpKey, _syncedLocalStarsKey,
    ];
    const stringKeys = <String>[
      _starsKey,
      _cloudLevelStarsKey,
      _lastDayKey,
      _dailyKey,
      _weeklyKey,
      _pendingKey,
      _syncedKey,
    ];
    const stringListKeys = <String>[
      _completedKey, _achievementKey, _noHintLevelsKey,
    ];
    const prefix = 'lughz_progress_v2_guest_device_';

    for (final key in integerKeys) {
      final value = prefs.getInt(key);
      final target = '$prefix$key';
      if (value != null && !prefs.containsKey(target)) {
        await prefs.setInt(target, value);
      }
    }
    for (final key in stringKeys) {
      final value = prefs.getString(key);
      final target = '$prefix$key';
      if (value != null && !prefs.containsKey(target)) {
        await prefs.setString(target, value);
      }
    }
    for (final key in stringListKeys) {
      final value = prefs.getStringList(key);
      final target = '$prefix$key';
      if (value != null && !prefs.containsKey(target)) {
        await prefs.setStringList(target, value);
      }
    }

    // Keep the original keys as a recoverable copy. The marker only prevents
    // repeated imports; it is not a signal to erase any player data.
    await prefs.setBool(_legacyGuestMigrationMarker, true);
  }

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
  static const _cloudLevelStarsKey = 'lughz_cloud_level_stars_v1';
  static const _syncedLocalXpKey = 'lughz_synced_local_xp_v1';
  static const _syncedLocalStarsKey = 'lughz_synced_local_stars_v1';
  static const _achievementKey = 'lughz_achievements_v1';
  static const _noHintLevelsKey = 'lughz_no_hint_levels_v1';
  static const _guestImportedQueueKeysKey = 'lughz_guest_imported_queue_keys_v1';
  static const _guestImportPendingKey = 'lughz_guest_import_pending_v1';
  static const _guestImportFingerprintKey = 'lughz_guest_import_fingerprint_v1';

  String _newBatchId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((value) => value.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  /// Merge the guest device's local progress into one signed-in account.
  /// The guest namespace is intentionally retained as a recoverable backup.
  /// This method is local-only so the merge itself is safe to unit test.
  Future<int> mergeGuestProgressLocally({required String accountId}) async {
    final id = accountId.trim();
    if (id.isEmpty || id == 'guest_device') return 0;
    final guest = await _preferences(scope: 'guest_device');
    final account = await _preferences(scope: id);
    final guestCompleted = (guest.getStringList(_completedKey) ?? const <String>[]).toSet();
    final guestStarsRaw = guest.getString(_starsKey);
    final guestStars = guestStarsRaw == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(guestStarsRaw) as Map);
    final importIds = <String>{...guestCompleted, ...guestStars.keys};

    final accountCompleted = (account.getStringList(_completedKey) ?? const <String>[]).toSet();
    final mergedCompleted = <String>{...accountCompleted, ...importIds};
    await account.setStringList(_completedKey, mergedCompleted.toList()..sort());

    final accountStarsRaw = account.getString(_starsKey);
    final accountStars = accountStarsRaw == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(accountStarsRaw) as Map);
    for (final entry in guestStars.entries) {
      final incoming = (entry.value as num?)?.toInt() ?? 0;
      final existing = (accountStars[entry.key] as num?)?.toInt() ?? 0;
      if (incoming > existing) accountStars[entry.key] = incoming.clamp(0, 3);
    }
    await account.setString(_starsKey, jsonEncode(accountStars));

    final guestAchievements = (guest.getStringList(_achievementKey) ?? const <String>[]).toSet();
    final accountAchievements = (account.getStringList(_achievementKey) ?? const <String>[]).toSet();
    accountAchievements.addAll(guestAchievements);
    await account.setStringList(_achievementKey, accountAchievements.toList()..sort());

    final guestNoHint = (guest.getStringList(_noHintLevelsKey) ?? const <String>[]).toSet();
    final accountNoHint = (account.getStringList(_noHintLevelsKey) ?? const <String>[]).toSet();
    accountNoHint.addAll(guestNoHint);
    await account.setStringList(_noHintLevelsKey, accountNoHint.toList()..sort());

    final guestQueue = await pendingSync(scope: 'guest_device');
    final completionByLevel = <String, Map<String, dynamic>>{};
    for (final item in guestQueue) {
      if (item['type'] != 'level') continue;
      final id = item['levelId']?.toString();
      if (id == null || id.isEmpty) continue;
      completionByLevel[id] = item;
    }
    final levelsPayload = importIds.toList()..sort();
    final levels = levelsPayload.map((levelId) {
      final completion = completionByLevel[levelId];
      return <String, dynamic>{
        'id': levelId,
        'stars': ((guestStars[levelId] as num?)?.toInt() ??
            (completion?['starsEarned'] as num?)?.toInt() ?? 1).clamp(1, 3),
        'usedHint': completion?['usedHint'] == true &&
            ((guestStars[levelId] as num?)?.toInt() ??
                (completion?['starsEarned'] as num?)?.toInt() ?? 1) <= 1,
        if (completion?['answer'] is String) 'answer': completion!['answer'],
        if (completion?['proof'] is Map) 'proof': completion!['proof'],
      };
    }).toList();
    final achievementCodes = guestAchievements.toList()..sort();
    final fingerprint = jsonEncode({
      'levels': levels,
      'achievements': achievementCodes,
    });

    // A fingerprint avoids resending an unchanged guest snapshot on every
    // resume while allowing a later guest session on this device to be merged.
    if (account.getString(_guestImportPendingKey) == null &&
        importIds.isNotEmpty &&
        account.getString(_guestImportFingerprintKey) != fingerprint) {
      await account.setString(_guestImportPendingKey, jsonEncode({
        'batchId': _newBatchId(),
        'fingerprint': fingerprint,
        'levels': levels,
        'achievements': achievementCodes,
      }));
    }

    if (importIds.isEmpty) {
      await account.setString(_guestImportFingerprintKey, 'empty');
    }
    return importIds.length;
  }

  /// Upload the queued guest import. The SQL RPC derives XP and coin rewards
  /// from the server catalogue and uses a batch UUID to make retries safe.
  Future<bool> syncGuestProgressImport() async {
    final user = CloudService.currentUser;
    final client = CloudService.client;
    if (user == null || client == null) return false;
    final account = await _preferences(scope: user.id);
    final raw = account.getString(_guestImportPendingKey);
    if (raw == null || raw.isEmpty) return false;

    try {
      final payload = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final batchId = payload['batchId'] as String?;
      final levels = (payload['levels'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      final achievements = (payload['achievements'] as List? ?? const [])
          .whereType<String>()
          .toList();
      final fingerprint = payload['fingerprint']?.toString();
      if (batchId == null || levels.length > 1500) return false;
      if (CloudService.currentUser?.id != user.id) return false;
      final result = await client.rpc('import_guest_progress_secure', params: {
        'p_batch_id': batchId,
        'p_levels': levels,
        'p_achievement_codes': achievements,
      }).timeout(const Duration(seconds: 45));
      final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      if (data['ok'] != true || CloudService.currentUser?.id != user.id) return false;
      await account.remove(_guestImportPendingKey);
      if (fingerprint != null && fingerprint.isNotEmpty) {
        await account.setString(_guestImportFingerprintKey, fingerprint);
      }
      CloudService.progressRevisionNotifier.value++;
      return true;
    } catch (error, stack) {
      // Keep the exact batch for retry; never delete guest data on a network
      // error or partial authentication transition.
      debugPrint('GUEST PROGRESS IMPORT DEFERRED: $error');
      debugPrintStack(stackTrace: stack);
      return false;
    }
  }

  /// Full recovery entry point called immediately after email OTP succeeds.
  Future<int> restoreGuestProgressToAccount() async {
    final user = CloudService.currentUser;
    if (user == null) return 0;
    final merged = await mergeGuestProgressLocally(accountId: user.id);
    await syncGuestProgressImport();
    if (CloudService.currentUser?.id == user.id) {
      CloudService.progressRevisionNotifier.value++;
    }
    return merged;
  }

  DateTime _adenDate([DateTime? now]) =>
      (now ?? DateTime.now()).toUtc().add(const Duration(hours: 3));

  String _formatDay(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  String _dayKey([DateTime? now]) => _formatDay(_adenDate(now));

  String _weekKey([DateTime? now]) {
    final aden = _adenDate(now);
    final monday = DateTime.utc(aden.year, aden.month, aden.day)
        .subtract(Duration(days: aden.weekday - 1));
    return _formatDay(monday);
  }

  Map<String, dynamic> _emptyWeekly() => {
        'week': _weekKey(),
        'completedIds': <String>[],
        'withoutHintIds': <String>[],
        'solved': 0,
        'withoutHint': 0,
        'coinsEarned': 0,
        'claimed': <String>[],
      };

  Future<Map<String, dynamic>> weeklyState({String? scope}) async {
    final p = await _preferences(scope: scope);
    final raw = p.getString(_weeklyKey);
    if (raw == null) return _emptyWeekly();
    final data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    if (data['week'] != _weekKey()) return _emptyWeekly();
    return data;
  }

  Future<Set<String>> completed({String? scope}) async {
    final p = await _preferences(scope: scope);
    return (p.getStringList(_completedKey) ?? <String>[]).toSet();
  }

  Future<int> coins({String? scope}) async {
    final p = await _preferences(scope: scope);
    return p.getInt(_coinsKey) ?? 0;
  }

  Future<int> hintsUsed({String? scope}) async {
    final p = await _preferences(scope: scope);
    return p.getInt(_hintKey) ?? 0;
  }

  Future<int> xp({String? scope}) async {
    final p = await _preferences(scope: scope);
    final local = p.getInt(_xpKey) ?? 0;
    final cloud = p.getInt(_cloudXpKey) ?? 0;
    final alreadyIncluded = p.getInt(_syncedLocalXpKey) ?? 0;
    // Cloud totals include the local operations already acknowledged by RPC.
    // Add only local XP not yet represented in the latest cloud snapshot.
    return cloud + (local - alreadyIncluded).clamp(0, 1 << 30).toInt();
  }

  Future<int> stars({String? scope}) async {
    final p = await _preferences(scope: scope);
    final raw = p.getString(_starsKey);
    final localData = raw == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(raw) as Map);
    final cloud = p.getInt(_cloudStarsKey) ?? 0;
    final rawCloudLevels = p.getString(_cloudLevelStarsKey);

    // Once a per-level cloud snapshot is available, count only improvements
    // that are not yet present in that snapshot. This avoids counting stars
    // restored from another device twice (once in cloud total and again in
    // the locally cached per-level map).
    if (rawCloudLevels != null) {
      final cloudLevels = Map<String, dynamic>.from(
        jsonDecode(rawCloudLevels) as Map,
      );
      var unsyncedLocalStars = 0;
      for (final entry in localData.entries) {
        final localValue = (entry.value as num?)?.toInt() ?? 0;
        final cloudValue = (cloudLevels[entry.key] as num?)?.toInt() ?? 0;
        if (localValue > cloudValue) {
          unsyncedLocalStars += localValue - cloudValue;
        }
      }
      return cloud + unsyncedLocalStars;
    }

    // Backward-compatible calculation for installations that have not yet
    // received a per-level cloud snapshot.
    final local = localData.values.fold<int>(
      0,
      (sum, value) => sum + (value as num).toInt(),
    );
    final alreadyIncluded = p.getInt(_syncedLocalStarsKey) ?? 0;
    return cloud + (local - alreadyIncluded).clamp(0, 1 << 30).toInt();
  }

  Future<int> streak({String? scope}) async {
    final p = await _preferences(scope: scope);
    return p.getInt(_streakKey) ?? 0;
  }

  Future<Set<String>> achievements({String? scope}) async {
    final p = await _preferences(scope: scope);
    return (p.getStringList(_achievementKey) ?? <String>[]).toSet();
  }

  Future<Map<String, dynamic>> dailyState({String? scope}) async {
    final p = await _preferences(scope: scope);
    final raw = p.getString(_dailyKey);
    if (raw == null) return _emptyDaily();
    final data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    if (data['day'] != _dayKey()) return _emptyDaily();
    return data;
  }

  Future<void> saveDailyChallengeLevel(String levelId, {String? scope}) async {
    final ownerId = scope ?? _activeScope;
    final p = await _preferences(scope: ownerId);
    final daily = await dailyState(scope: ownerId);
    daily['challengeLevelId'] = levelId;
    await p.setString(_dailyKey, jsonEncode(daily));
  }

  Map<String, dynamic> _emptyDaily() => {
        'day': _dayKey(),
        'completedIds': <String>[],
        'withoutHintIds': <String>[],
        'challengeLevelId': null,
        'solved': 0,
        'withoutHint': 0,
        'hints': 0,
        'coinsEarned': 0,
        'claimed': <String>[],
      };

  Set<String> _activityIds(
    Map<String, dynamic> state,
    String idsKey,
    String countKey,
    String legacyPrefix,
  ) {
    final ids = (state[idsKey] as List? ?? const [])
        .whereType<String>()
        .toSet();
    // Older saves stored counters before storing the exact no-hint IDs. Keep
    // those earned counts when upgrading rather than unexpectedly resetting a mission.
    final legacyCount = (state[countKey] as num?)?.toInt() ?? 0;
    for (var i = 0; ids.length < legacyCount; i++) {
      ids.add('$legacyPrefix$i');
    }
    return ids;
  }

  Future<void> complete(
    String levelId, {
    int difficulty = 1,
    int starsEarned = 3,
    bool usedHint = false,
    String? answer,
    int? xpEarned,
    Map<String, dynamic>? proof,
  }) async {
    final ownerId = _activeScope;
    final p = await _preferences(scope: ownerId);
    // Fixed XP formula is independent of the legacy coin reward field.
    final awardedXp = xpEarned ?? (10 + difficulty * 2 + starsEarned * 2);
    final done = (p.getStringList(_completedKey) ?? <String>[]).toSet();
    final isNew = done.add(levelId);
    final daily = await dailyState(scope: ownerId);
    final dailyIds = _activityIds(daily, 'completedIds', 'solved', 'legacy_daily_solved_');
    // A stage may contribute once per calendar day even if it was completed
    // on an earlier day. Replaying it repeatedly on the same day is deduplicated.
    final newToday = dailyIds.add(levelId);
    final dailyNoHintIds = _activityIds(
      daily, 'withoutHintIds', 'withoutHint', 'legacy_daily_no_hint_',
    );
    final newDailyNoHint = !usedHint && dailyNoHintIds.add(levelId);
    if (isNew) {
      await p.setStringList(_completedKey, done.toList()..sort());
      await p.setInt(_xpKey, (p.getInt(_xpKey) ?? 0) + awardedXp);
    }

    // Best star rating is retained even when a player replays a completed
    // stage. The server applies only the positive difference to total stars.
    final rawStars = p.getString(_starsKey);
    final starMap = rawStars == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(rawStars) as Map);
    final oldStars = (starMap[levelId] as num?)?.toInt() ?? 0;
    final bestStars = starsEarned.clamp(oldStars, 3);
    if (bestStars > oldStars) {
      starMap[levelId] = bestStars;
      await p.setString(_starsKey, jsonEncode(starMap));
    }

    if (isNew) {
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
    final weekly = await weeklyState(scope: ownerId);
    final weeklyIds = _activityIds(weekly, 'completedIds', 'solved', 'legacy_weekly_solved_');
    final newThisWeek = weeklyIds.add(levelId);
    final weeklyNoHintIds = _activityIds(
      weekly, 'withoutHintIds', 'withoutHint', 'legacy_weekly_no_hint_',
    );
    final newWeeklyNoHint = !usedHint && weeklyNoHintIds.add(levelId);
    if (newThisWeek || newWeeklyNoHint) {
      weekly['completedIds'] = weeklyIds.toList();
      weekly['withoutHintIds'] = weeklyNoHintIds.toList();
      weekly['solved'] = weeklyIds.length;
      weekly['withoutHint'] = weeklyNoHintIds.length;
      await p.setString(_weeklyKey, jsonEncode(weekly));
    }

    // Achievements are permanent once earned, even if a daily streak later resets.
    final earnedAchievements = await achievements(scope: ownerId);
    final priorAchievementCount = earnedAchievements.length;
    final noHintLevels = (p.getStringList(_noHintLevelsKey) ?? <String>[]).toSet();
    if (isNew && !usedHint) {
      noHintLevels.add(levelId);
      await p.setStringList(_noHintLevelsKey, noHintLevels.toList()..sort());
    }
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
    // Progressive journey, skill and mastery tiers. These are permanent unlocks.
    if (done.length >= 10) earnedAchievements.add('journey_bronze');
    if (done.length >= 100) earnedAchievements.add('journey_silver');
    if (done.length >= 500) earnedAchievements.add('journey_gold');
    if (noHintLevels.length >= 5) earnedAchievements.add('skill_bronze');
    if (noHintLevels.length >= 25) earnedAchievements.add('skill_silver');
    if (noHintLevels.length >= 100) earnedAchievements.add('skill_gold');
    if (rawStarsForAchievements != null) {
      final totalStars = Map<String, dynamic>.from(jsonDecode(rawStarsForAchievements) as Map)
          .values.fold<int>(0, (sum, value) => sum + (value as num).toInt());
      if (totalStars >= 30) earnedAchievements.add('stars_bronze');
      if (totalStars >= 150) earnedAchievements.add('stars_silver');
      if (totalStars >= 500) earnedAchievements.add('stars_gold');
    }
    await p.setStringList(_achievementKey, earnedAchievements.toList()..sort());
    if (earnedAchievements.length > priorAchievementCount) {
      unawaited(GameSettingsService.achievementFeedback());
    }

    if (isNew) {
      try {
        final milestone = done.length % 10 == 0;
        await InAppNotificationService.add(
          id: 'level-complete:$levelId',
          title: milestone ? 'إنجاز رائع! أنت تتقدم بسرعة' : 'أحسنت! مرحلة جديدة اكتملت',
          body: milestone
              ? 'وصلت إلى ${done.length} مرحلة مكتملة. استمر، مهاراتك تتحسن مع كل لغز!'
              : 'أنهيت مرحلة جديدة وحصلت على $awardedXp نقطة خبرة. خطوتك التالية بانتظارك!',
          icon: milestone ? '🏆' : '✨',
          action: 'journey',
          actionLabel: 'تابع الرحلة',
        );
        if (milestone) {
          await InAppNotificationService.add(
            id: 'milestone:${done.length}',
            title: 'عشر خطوات إضافية نحو القمة',
            body: 'إنجاز ${done.length} مرحلة يستحق الاحتفال. افتح الخريطة وشاهد كيف اتسعت رحلتك.',
            icon: '🌟',
            action: 'journey',
            actionLabel: 'شاهد تقدمك',
          );
        }
      } catch (_) {
        // An optional inbox write must never interrupt saving player progress.
      }
    }

    if (newToday || newDailyNoHint) {
      daily['completedIds'] = dailyIds.toList();
      daily['withoutHintIds'] = dailyNoHintIds.toList();
      daily['solved'] = dailyIds.length;
      daily['withoutHint'] = dailyNoHintIds.length;
      await p.setString(_dailyKey, jsonEncode(daily));
    }

    // Every completion is queued, even when an interaction puzzle has no
    // textual answer. The proof is validated by a dedicated server RPC.
    final queue = await pendingSync(scope: ownerId);
    final activityDate = _dayKey();
    final activityQueueKey = 'level:$levelId:$activityDate';
    final pendingIndex = queue.indexWhere(
      (item) => item['queueKey'] == activityQueueKey,
    );
    if (pendingIndex < 0) {
      queue.add({
        'type': 'level',
        'ownerId': ownerId,
        'queueKey': activityQueueKey,
        'levelId': levelId,
        'activityDate': activityDate,
        'answer': answer ?? '',
        if (proof != null) 'proof': proof,
        'usedHint': usedHint,
        'starsEarned': starsEarned.clamp(1, 3),
        'xpEarned': isNew ? awardedXp : 0,
        'queuedAt': DateTime.now().toUtc().toIso8601String()
      });
      await p.setString(_pendingKey, jsonEncode(queue));
    } else {
      // A player may replay a stage offline and improve the star rating before
      // its first completion reaches the server. Keep the original activity
      // and reward facts, but carry forward the best stars so the server can
      // apply the positive star delta instead of permanently syncing the old
      // lower score.
      final pending = queue[pendingIndex];
      final queuedStars = (pending['starsEarned'] as num?)?.toInt() ?? 1;
      pending['starsEarned'] = queuedStars > starsEarned
          ? queuedStars
          : starsEarned.clamp(1, 3);
      // If any successful replay today was completed without a hint, preserve
      // that stronger daily-mission fact for the server.
      pending['usedHint'] = pending['usedHint'] == true && usedHint;
      await p.setString(_pendingKey, jsonEncode(queue));
    }
    CloudService.progressRevisionNotifier.value++;
  }

  @Deprecated('Hints use HintService hearts and rewarded ads, never coins.')
  Future<bool> spendCoins(int amount) async => false;

  Future<bool> unlockFirstHint(String levelId, {int cost = 12}) =>
      HintService.instance.unlockFirstHint(levelId);

  Future<bool> hasFirstHint(String levelId) =>
      HintService.instance.hasFirstHint(levelId);

  Future<bool> grantRewardedSecondHint(String levelId) =>
      HintService.instance.grantRewardedSecondHint(levelId);

  Future<bool> hasSecondHint(String levelId) =>
      HintService.instance.hasSecondHint(levelId);

  Future<bool> claimDailyMission(String code,
      {required int rewardXp, String? challengeLevelId}) async {
    final ownerId = _activeScope;
    final p = await _preferences(scope: ownerId);
    final daily = await dailyState(scope: ownerId);
    final claimed =
        (daily['claimed'] as List? ?? const []).cast<String>().toSet();
    if (claimed.contains(code)) return false;
    final solved = daily['solved'] as int? ?? 0;
    final noHint = daily['withoutHint'] as int? ?? 0;
    final dailyCompletedIds = _activityIds(
      daily, 'completedIds', 'solved', 'legacy_daily_solved_',
    );
    final eligible = switch (code) {
      'daily_challenge' => challengeLevelId != null &&
          dailyCompletedIds.contains(challengeLevelId),
      'solve_three' => solved >= 3,
      'no_hint' => noHint >= 1,
      _ => false,
    };
    if (!eligible) return false;
    claimed.add(code);
    daily['claimed'] = claimed.toList();
    await p.setString(_dailyKey, jsonEncode(daily));
    await p.setInt(_xpKey, (p.getInt(_xpKey) ?? 0) + rewardXp);
    final queue = await pendingSync(scope: ownerId);
    final queueKey = 'mission:$code:${_dayKey()}';
    if (!queue.any((item) => item['queueKey'] == queueKey)) {
      queue.add({
        'type': 'mission',
        'ownerId': ownerId,
        'queueKey': queueKey,
        'missionCode': code,
        'activityDate': _dayKey(),
        if (code == 'daily_challenge' && challengeLevelId != null)
          'levelId': challengeLevelId,
        'xpEarned': rewardXp,
        'queuedAt': DateTime.now().toUtc().toIso8601String()
      });
      await p.setString(_pendingKey, jsonEncode(queue));
    }
    CloudService.progressRevisionNotifier.value++;
    return true;
  }

  Future<bool> claimWeeklyMission(String code,
      {required int rewardXp}) async {
    final ownerId = _activeScope;
    final p = await _preferences(scope: ownerId);
    final weekly = await weeklyState(scope: ownerId);
    final claimed =
        (weekly['claimed'] as List? ?? const []).cast<String>().toSet();
    if (claimed.contains(code)) return false;
    final solved = weekly['solved'] as int? ?? 0;
    final withoutHint = weekly['withoutHint'] as int? ?? 0;
    final eligible = switch (code) {
      'solve_fifteen' => solved >= 15,
      'no_hint_five' => withoutHint >= 5,
      _ => false,
    };
    if (!eligible) return false;
    claimed.add(code);
    weekly['claimed'] = claimed.toList();
    await p.setString(_weeklyKey, jsonEncode(weekly));
    final earnedXp = rewardXp;
    await p.setInt(_xpKey, (p.getInt(_xpKey) ?? 0) + earnedXp);
    final queue = await pendingSync(scope: ownerId);
    final week = _weekKey();
    final queueKey = 'weekly_mission:$code:$week';
    if (!queue.any((item) => item['queueKey'] == queueKey)) {
      queue.add({
        'type': 'weekly_mission',
        'ownerId': ownerId,
        'queueKey': queueKey,
        'missionCode': code,
        'weekStart': week,
        'xpEarned': earnedXp,
        'queuedAt': DateTime.now().toUtc().toIso8601String(),
      });
      await p.setString(_pendingKey, jsonEncode(queue));
    }
    CloudService.progressRevisionNotifier.value++;
    return true;
  }

  Future<List<Map<String, dynamic>>> pendingSync({String? scope}) async {
    final p = await _preferences(scope: scope);
    final raw = p.getString(_pendingKey);
    if (raw == null) return <Map<String, dynamic>>[];
    return (jsonDecode(raw) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<void> removePending(
    String queueKey, {
    String? scope,
    int xpIncludedInCloud = 0,
    int xpDiscardedLocally = 0,
    int starsIncludedInCloud = 0,
  }) async {
    final p = await _preferences(scope: scope);
    final queue = await pendingSync(scope: scope);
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
    final p = await _preferences();
    return p.getString(_syncedKey);
  }

  Future<void> mergeCloudState({
    String? scope,
    required List<String> completedIds,
    int? cloudCoins,
    int? cloudXp,
    int? cloudStars,
    Map<String, int>? cloudLevelStars,
    List<String>? cloudAchievementIds,
  }) async {
    final p = await _preferences(scope: scope);
    final local = (p.getStringList(_completedKey) ?? <String>[]).toSet();
    local.addAll(completedIds);
    await p.setStringList(_completedKey, local.toList()..sort());
    // Coins are granted only by server-confirmed competition results, never
    // by the pending solo-progress queue. The cloud wallet is therefore always
    // authoritative and safe to refresh even while unrelated progress retries.
    if (cloudCoins != null) await p.setInt(_coinsKey, cloudCoins);
    if (cloudXp != null) await p.setInt(_cloudXpKey, cloudXp);
    if (cloudStars != null) await p.setInt(_cloudStarsKey, cloudStars);
    if (cloudLevelStars != null) {
      final rawLocalStars = p.getString(_starsKey);
      final localStars = rawLocalStars == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(rawLocalStars) as Map);
      final normalizedCloudStars = <String, int>{};

      for (final entry in cloudLevelStars.entries) {
        final levelId = entry.key.trim();
        if (levelId.isEmpty) continue;
        final cloudValue = entry.value.clamp(0, 3).toInt();
        normalizedCloudStars[levelId] = cloudValue;
        final localValue = (localStars[levelId] as num?)?.toInt() ?? 0;
        // Merge by maximum so an older cloud snapshot never downgrades a
        // better result earned locally while offline or on another device.
        if (cloudValue > localValue) {
          localStars[levelId] = cloudValue;
        }
      }

      await p.setString(_starsKey, jsonEncode(localStars));
      await p.setString(
        _cloudLevelStarsKey,
        jsonEncode(normalizedCloudStars),
      );
    }
    if (cloudAchievementIds != null) {
      final localAchievements =
          (p.getStringList(_achievementKey) ?? <String>[]).toSet();
      localAchievements.addAll(cloudAchievementIds);
      await p.setStringList(_achievementKey, localAchievements.toList()..sort());
    }
    await p.setString(_syncedKey, DateTime.now().toUtc().toIso8601String());
  }

  /// Imports locally saved guest progress into the signed-in account.
  ///
  /// The guest copy is deliberately retained. Queue entries are re-owned by
  /// the account and remain subject to the same server answer/proof checks as
  /// ordinary offline progress. Repeated calls are idempotent and merge XP by
  /// the maximum queue reward rather than adding the same reward twice.
  Future<void> mergeGuestProgressIntoAccount({String? accountId}) async {
    final ownerId = (accountId ?? CloudService.currentUser?.id ?? '').trim();
    if (ownerId.isEmpty || ownerId == 'guest_device') return;

    final guest = await _preferences(scope: 'guest_device');
    final account = await _preferences(scope: ownerId);

    // Merge completed stage IDs and best stars monotonically.
    final completed = (account.getStringList(_completedKey) ?? <String>[]).toSet()
      ..addAll(guest.getStringList(_completedKey) ?? const <String>[]);
    await account.setStringList(_completedKey, completed.toList()..sort());

    Map<String, dynamic> decodeMap(String? raw) {
      if (raw == null || raw.isEmpty) return <String, dynamic>{};
      try {
        return Map<String, dynamic>.from(jsonDecode(raw) as Map);
      } catch (_) {
        return <String, dynamic>{};
      }
    }

    final accountStars = decodeMap(account.getString(_starsKey));
    final guestStars = decodeMap(guest.getString(_starsKey));
    for (final entry in guestStars.entries) {
      final incoming = (entry.value as num?)?.toInt() ?? 0;
      final existing = (accountStars[entry.key] as num?)?.toInt() ?? 0;
      if (incoming > existing) accountStars[entry.key] = incoming.clamp(0, 3);
    }
    if (accountStars.isNotEmpty) {
      await account.setString(_starsKey, jsonEncode(accountStars));
    }

    final achievements = (account.getStringList(_achievementKey) ?? <String>[]).toSet()
      ..addAll(guest.getStringList(_achievementKey) ?? const <String>[]);
    await account.setStringList(_achievementKey, achievements.toList()..sort());

    final noHintLevels = (account.getStringList(_noHintLevelsKey) ?? <String>[]).toSet()
      ..addAll(guest.getStringList(_noHintLevelsKey) ?? const <String>[]);
    await account.setStringList(_noHintLevelsKey, noHintLevels.toList()..sort());

    final guestStreak = guest.getInt(_streakKey) ?? 0;
    final accountStreak = account.getInt(_streakKey) ?? 0;
    if (guestStreak > accountStreak) {
      await account.setInt(_streakKey, guestStreak);
    }
    final guestLastDay = guest.getString(_lastDayKey) ?? '';
    final accountLastDay = account.getString(_lastDayKey) ?? '';
    if (guestLastDay.compareTo(accountLastDay) > 0) {
      await account.setString(_lastDayKey, guestLastDay);
    }

    // Preserve the current daily/weekly counters using set union, never sum
    // duplicated IDs from the two local namespaces.
    final guestDaily = await dailyState(scope: 'guest_device');
    final accountDaily = await dailyState(scope: ownerId);
    if (guestDaily['day'] == accountDaily['day']) {
      final dailyIds = _activityIds(accountDaily, 'completedIds', 'solved', 'legacy_daily_solved_')
        ..addAll(_activityIds(guestDaily, 'completedIds', 'solved', 'legacy_daily_solved_'));
      final noHintIds = _activityIds(accountDaily, 'withoutHintIds', 'withoutHint', 'legacy_daily_no_hint_')
        ..addAll(_activityIds(guestDaily, 'withoutHintIds', 'withoutHint', 'legacy_daily_no_hint_'));
      final claimed = (accountDaily['claimed'] as List? ?? const []).whereType<String>().toSet()
        ..addAll((guestDaily['claimed'] as List? ?? const []).whereType<String>());
      accountDaily['completedIds'] = dailyIds.toList()..sort();
      accountDaily['withoutHintIds'] = noHintIds.toList()..sort();
      accountDaily['solved'] = dailyIds.length;
      accountDaily['withoutHint'] = noHintIds.length;
      accountDaily['claimed'] = claimed.toList()..sort();
      accountDaily['hints'] = max((accountDaily['hints'] as num?)?.toInt() ?? 0,
          (guestDaily['hints'] as num?)?.toInt() ?? 0);
      accountDaily['coinsEarned'] = max(
          (accountDaily['coinsEarned'] as num?)?.toInt() ?? 0,
          (guestDaily['coinsEarned'] as num?)?.toInt() ?? 0);
      accountDaily['challengeLevelId'] ??= guestDaily['challengeLevelId'];
      await account.setString(_dailyKey, jsonEncode(accountDaily));
    } else if ((guestDaily['day']?.toString() ?? '')
        .compareTo(accountDaily['day']?.toString() ?? '') > 0) {
      await account.setString(_dailyKey, jsonEncode(guestDaily));
    }

    final guestWeekly = await weeklyState(scope: 'guest_device');
    final accountWeekly = await weeklyState(scope: ownerId);
    if (guestWeekly['week'] == accountWeekly['week']) {
      final weeklyIds = _activityIds(accountWeekly, 'completedIds', 'solved', 'legacy_weekly_solved_')
        ..addAll(_activityIds(guestWeekly, 'completedIds', 'solved', 'legacy_weekly_solved_'));
      final noHintWeeklyIds = _activityIds(accountWeekly, 'withoutHintIds', 'withoutHint', 'legacy_weekly_no_hint_')
        ..addAll(_activityIds(guestWeekly, 'withoutHintIds', 'withoutHint', 'legacy_weekly_no_hint_'));
      final claimed = (accountWeekly['claimed'] as List? ?? const []).whereType<String>().toSet()
        ..addAll((guestWeekly['claimed'] as List? ?? const []).whereType<String>());
      accountWeekly['completedIds'] = weeklyIds.toList()..sort();
      accountWeekly['withoutHintIds'] = noHintWeeklyIds.toList()..sort();
      accountWeekly['solved'] = weeklyIds.length;
      accountWeekly['withoutHint'] = noHintWeeklyIds.length;
      accountWeekly['claimed'] = claimed.toList()..sort();
      accountWeekly['coinsEarned'] = max(
          (accountWeekly['coinsEarned'] as num?)?.toInt() ?? 0,
          (guestWeekly['coinsEarned'] as num?)?.toInt() ?? 0);
      await account.setString(_weeklyKey, jsonEncode(accountWeekly));
    } else if ((guestWeekly['week']?.toString() ?? '')
        .compareTo(accountWeekly['week']?.toString() ?? '') > 0) {
      await account.setString(_weeklyKey, jsonEncode(guestWeekly));
    }

    // Merge offline operations. When both namespaces contain the same daily
    // operation, retain the larger XP/stars reward and avoid a duplicate item.
    final guestQueue = await pendingSync(scope: 'guest_device');
    final accountQueue = await pendingSync(scope: ownerId);
    final importedKeys = (account.getStringList(_guestImportedQueueKeysKey) ?? <String>[]).toSet();
    final queueIndexes = <String, int>{};
    for (var index = 0; index < accountQueue.length; index++) {
      final key = accountQueue[index]['queueKey']?.toString() ?? '';
      if (key.isNotEmpty) queueIndexes[key] = index;
    }
    var additionalXp = 0;
    for (final guestItem in guestQueue) {
      final type = guestItem['type']?.toString() ?? 'level';
      final levelId = guestItem['levelId']?.toString() ?? '';
      final missionCode = guestItem['missionCode']?.toString() ?? '';
      final activityDate = guestItem['activityDate']?.toString() ?? '';
      final weekStart = guestItem['weekStart']?.toString() ?? '';
      final fallbackKey = switch (type) {
        'mission' => 'mission:$missionCode:$activityDate',
        'weekly_mission' => 'weekly_mission:$missionCode:$weekStart',
        _ => levelId.isEmpty ? '' : 'level:$levelId:$activityDate',
      };
      final key = guestItem['queueKey']?.toString() ?? fallbackKey;
      if (key.isEmpty || !importedKeys.add(key)) continue;
      final existingIndex = queueIndexes[key];
      if (existingIndex == null) {
        final copy = Map<String, dynamic>.from(guestItem)..['ownerId'] = ownerId;
        accountQueue.add(copy);
        queueIndexes[key] = accountQueue.length - 1;
        additionalXp += (copy['xpEarned'] as num?)?.toInt() ?? 0;
      } else {
        final existing = accountQueue[existingIndex];
        final oldXp = (existing['xpEarned'] as num?)?.toInt() ?? 0;
        final newXp = (guestItem['xpEarned'] as num?)?.toInt() ?? 0;
        if (newXp > oldXp) {
          additionalXp += newXp - oldXp;
          existing['xpEarned'] = newXp;
        }
        final oldStars = (existing['starsEarned'] as num?)?.toInt() ?? 0;
        final newStars = (guestItem['starsEarned'] as num?)?.toInt() ?? 0;
        if (newStars > oldStars) existing['starsEarned'] = newStars;
        if (existing.containsKey('usedHint') && guestItem.containsKey('usedHint')) {
          existing['usedHint'] = existing['usedHint'] == true && guestItem['usedHint'] == true;
        }
        existing.putIfAbsent('proof', () => guestItem['proof']);
        existing.putIfAbsent('answer', () => guestItem['answer']);
      }
    }
    if (additionalXp > 0) {
      await account.setInt(_xpKey,
          ((account.getInt(_xpKey) ?? 0) + additionalXp).clamp(0, 1 << 30).toInt());
    }
    await account.setString(_pendingKey, jsonEncode(accountQueue));
    await account.setStringList(_guestImportedQueueKeysKey, importedKeys.toList()..sort());
    CloudService.progressRevisionNotifier.value++;
  }

  Future<void> resetForTesting() async {
    final p = await _preferences();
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
      _cloudLevelStarsKey,
      _syncedLocalXpKey,
      _syncedLocalStarsKey,
      _achievementKey,
      _noHintLevelsKey,
      _guestImportedQueueKeysKey,
    ]) {
      await p.remove(key);
    }
  }
}


/// SharedPreferences facade that namespaces every progress key by account.
/// Capturing [scope] when a service method starts prevents a mid-operation
/// auth change from silently changing the key namespace of that operation.
class _ScopedProgressPreferences {
  _ScopedProgressPreferences(this._prefs, this.scope);

  final SharedPreferences _prefs;
  final String scope;

  String _key(String key) => 'lughz_progress_v2_${scope}_$key';

  int? getInt(String key) => _prefs.getInt(_key(key));
  String? getString(String key) => _prefs.getString(_key(key));
  List<String>? getStringList(String key) => _prefs.getStringList(_key(key));

  Future<bool> setInt(String key, int value) => _prefs.setInt(_key(key), value);
  Future<bool> setString(String key, String value) =>
      _prefs.setString(_key(key), value);
  Future<bool> setStringList(String key, List<String> value) =>
      _prefs.setStringList(_key(key), value);
  Future<bool> remove(String key) => _prefs.remove(_key(key));
}
