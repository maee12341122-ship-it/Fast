import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'cloud_service.dart';
import 'hint_service.dart';
import 'progress_service.dart';
import 'level_session_service.dart';
import 'in_app_notification_service.dart';

/// Idempotent upload queue. All game state is saved locally before this service
/// is called; transient failures deliberately leave queued work untouched.
class SyncService {
  final ProgressService _progress = ProgressService();
  static Future<void> _syncTail = Future<void>.value();

  /// Serialize all sync entry points (startup, resume, reconnect and UI).
  /// This prevents two callers from consuming the same queue concurrently.
  Future<int> syncPending() async {
    final previous = _syncTail;
    final release = Completer<void>();
    _syncTail = release.future;
    await previous;
    try {
      return await _syncPendingForCurrentAccount();
    } finally {
      release.complete();
    }
  }

  Future<int> _syncPendingForCurrentAccount() async {
    final client = CloudService.client;
    final user = CloudService.currentUser;
    if (client == null || user == null) return 0;
    final ownerId = user.id;

    // Recover guest-owned local data into the signed-in namespace before the
    // normal queue/snapshot flow. Both operations are idempotent and keep the
    // original guest copy intact if the network is unavailable.
    try {
      await _progress.mergeGuestProgressLocally(accountId: ownerId);
      if (CloudService.currentUser?.id != ownerId) return 0;
      await _progress.syncGuestProgressImport();
      if (CloudService.currentUser?.id != ownerId) return 0;
    } catch (error, stack) {
      debugPrint('GUEST PROGRESS RECOVERY DEFERRED: $error');
      debugPrintStack(stackTrace: stack);
    }
    try {
      if (CloudService.currentUser?.id != ownerId) return 0;
      await LevelSessionService.instance.mergeGuestSessionToAccount();
      if (CloudService.currentUser?.id != ownerId) return 0;
      await LevelSessionService.instance.restoreCloudSession();
    } catch (error, stack) {
      debugPrint('CLOUD GAME SESSION RECOVERY DEFERRED: $error');
      debugPrintStack(stackTrace: stack);
    }

    final queue = await _progress.pendingSync(scope: ownerId);
    // Never upload legacy/unowned entries or records created by another
    // account. They remain in their own local namespace for later recovery.
    final ownedQueue = queue.where((item) => item['ownerId'] == ownerId).toList();
    var synced = 0;

    // Register offline hint use before level completions so the server can
    // derive no-hint eligibility from its own hint ledger.
    await _syncHintEntitlements(client, ownerId);
    if (CloudService.currentUser?.id != ownerId) return 0;

    final ordered = [...ownedQueue]..sort((a, b) {
      final aMission = a['type'] == 'mission' || a['type'] == 'weekly_mission' ? 1 : 0;
      final bMission = b['type'] == 'mission' || b['type'] == 'weekly_mission' ? 1 : 0;
      return aMission.compareTo(bMission);
    });

    for (final item in ordered) {
      if (CloudService.currentUser?.id != ownerId) break;
      final type = item['type'] as String? ?? 'level';
      final queueKey = item['queueKey'] as String? ?? (item['levelId'] as String? ?? '');
      if (queueKey.isEmpty) continue;
      try {
        if (type == 'mission' || type == 'weekly_mission') {
          final code = item['missionCode'] as String?;
          if (code == null) continue;
          final result = type == 'mission'
              ? code == 'daily_challenge'
                  ? await client.rpc('claim_daily_challenge_secure', params: {
                      'p_level_id': item['levelId'],
                      'p_activity_date': item['activityDate'],
                    })
                  : await client.rpc('claim_daily_mission_secure', params: {
                      'p_code': code,
                      'p_activity_date': item['activityDate'],
                    })
              : await client.rpc('claim_weekly_mission_secure', params: {
                  'p_code': code,
                  'p_week_start': item['weekStart'],
                });
          final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
          if (data['ok'] == true && CloudService.currentUser?.id == ownerId) {
            final localXp = (item['xpEarned'] as num?)?.toInt() ?? 0;
            await _progress.removePending(
              queueKey,
              scope: ownerId,
              xpIncludedInCloud: data['already_claimed'] == true ? 0 : localXp,
              xpDiscardedLocally: data['already_claimed'] == true ? localXp : 0,
            );
            synced++;
          }
          continue;
        }

        final levelId = item['levelId'] as String?;
        if (levelId == null) continue;
        final proof = item['proof'];
        final dynamic result;
        if (proof is Map) {
          result = await client.rpc('complete_interactive_level_secure', params: {
            'p_level_id': levelId,
            'p_proof': Map<String, dynamic>.from(proof),
            'p_used_hint': item['usedHint'] == true,
            'p_stars': (item['starsEarned'] as num?)?.toInt() ?? 3,
            'p_activity_date': item['activityDate'],
          });
        } else {
          result = await client.rpc('complete_level_secure', params: {
            'p_level_id': levelId,
            'p_answer': item['answer'] as String? ?? '',
            'p_used_hint': item['usedHint'] == true,
            'p_stars': (item['starsEarned'] as num?)?.toInt() ?? 3,
            'p_activity_date': item['activityDate'],
          });
        }
        final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
        if (data['ok'] == true && CloudService.currentUser?.id == ownerId) {
          final earnedCoins = (data['reward_coins'] as num?)?.toInt() ?? 0;
          if (earnedCoins > 0) {
            unawaited(InAppNotificationService.add(
              id: 'level-reward:$queueKey',
              title: 'وصلت مكافأة المرحلة! 🪙',
              body: 'أضاف الخادم $earnedCoins عملة إلى محفظتك.',
              icon: '🪙',
              action: 'home',
              actionLabel: 'متابعة اللعب',
            ));
          }
          final alreadyCompleted = data['already_completed'] == true;
          await _progress.removePending(
            queueKey,
            scope: ownerId,
            xpIncludedInCloud: alreadyCompleted ? 0 : ((item['xpEarned'] as num?)?.toInt() ?? 0),
            xpDiscardedLocally: alreadyCompleted ? ((item['xpEarned'] as num?)?.toInt() ?? 0) : 0,
            starsIncludedInCloud: (data['stars_added'] as num?)?.toInt() ?? 0,
          );
          synced++;
        }
      } on PostgrestException {
        // Keep failed server validations in the queue, to retry after a safe
        // content/schema correction. Never discard a player's offline record.
      } catch (_) {
        // Network interruption: preserve local work and retry later.
      }
    }

    if (CloudService.currentUser?.id != ownerId) return synced;
    await _syncAchievements(client, ownerId);

    try {
      if (CloudService.currentUser?.id != ownerId) return synced;
      final userId = ownerId;
      final progressRows = await client
          .from('player_progress')
          .select('level_id,is_completed,stars')
          .eq('player_id', userId);
      final stats = await client
          .from('player_stats')
          .select('xp,total_stars,competition_points')
          .eq('player_id', userId)
          .maybeSingle();
      final wallet = await client
          .from('wallets')
          .select('coins')
          .eq('player_id', userId)
          .maybeSingle();
      final achievementRows = await client
          .from('player_achievements')
          .select('achievement_code')
          .eq('player_id', userId);
      final hintRows = await client
          .from('player_hint_unlocks')
          .select('level_id,hint_number')
          .eq('player_id', userId);
      final hintWallet = await client
          .from('player_hint_wallets')
          .select('hearts,next_heart_at')
          .eq('player_id', userId)
          .maybeSingle();
      if (CloudService.currentUser?.id != ownerId) return synced;
      final ids = progressRows
          .where((row) => row['is_completed'] == true)
          .map<String>((row) => row['level_id'] as String)
          .toList();
      final levelStars = <String, int>{};
      for (final row in progressRows) {
        final levelId = row['level_id'];
        final stars = row['stars'];
        if (levelId is String && stars is num) {
          levelStars[levelId] = stars.toInt().clamp(0, 3).toInt();
        }
      }
      final cloudTotalStars = (stats?['total_stars'] as num?)?.toInt() ??
          levelStars.values.fold<int>(0, (sum, value) => sum + value);
      await _progress.mergeCloudState(
        scope: ownerId,
        completedIds: ids,
        cloudCoins: (wallet?['coins'] as num?)?.toInt(),
        cloudXp: (stats?['xp'] as num?)?.toInt(),
        cloudStars: cloudTotalStars,
        cloudLevelStars: levelStars,
        cloudAchievementIds: achievementRows.map((e) => e['achievement_code'] as String).toList(),
      );
      final firstHints = <String>[];
      final secondHints = <String>[];
      for (final row in hintRows) {
        if (row['hint_number'] == 1) firstHints.add(row['level_id'] as String);
        if (row['hint_number'] == 2) secondHints.add(row['level_id'] as String);
      }
      await HintService.instance.mergeCloudState(
        firstHints: firstHints,
        secondHints: secondHints,
        hearts: (hintWallet?['hearts'] as num?)?.toInt(),
        nextHeartAt: DateTime.tryParse(hintWallet?['next_heart_at'] as String? ?? ''),
        scope: ownerId,
      );
    } catch (_) {
      // An upload may have succeeded even if the follow-up snapshot is offline.
    }
    if (CloudService.currentUser?.id == ownerId) {
      // Mirror the latest local draft after the cloud progress snapshot. A
      // transient failure leaves the local session untouched for retry.
      await LevelSessionService.instance.syncToCloud();
      CloudService.progressRevisionNotifier.value++;
    }
    return synced;
  }

  Future<void> _syncHintEntitlements(SupabaseClient client, String ownerId) async {
    final pending = await HintService.instance.pendingEntitlements(scope: ownerId);
    if (CloudService.currentUser?.id != ownerId) return;
    for (final event in pending) {
      if (CloudService.currentUser?.id != ownerId) break;
      final type = event['type'] as String?;
      final levelId = event['levelId'] as String?;
      final eventKey = event['eventKey'] as String?;
      if (levelId == null || eventKey == null) continue;
      try {
        final rpc = type == 'first_hint' ? 'unlock_first_hint_heart_secure' : 'claim_rewarded_second_hint_secure';
        final result = await client.rpc(rpc, params: {'p_level_id': levelId});
        final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
        if (data['ok'] == true && CloudService.currentUser?.id == ownerId) {
          await HintService.instance.removePending(eventKey, scope: ownerId);
          if (type == 'first_hint' && data['hearts'] is num) {
            await HintService.instance.mergeCloudState(
              firstHints: [levelId], secondHints: const [],
              hearts: (data['hearts'] as num).toInt(),
              nextHeartAt: DateTime.tryParse(data['next_heart_at'] as String? ?? ''),
              scope: ownerId,
            );
          }
        }
      } catch (_) {
        // A local entitlement is already active. It is safe to retry its
        // idempotent server registration on the next sync cycle.
      }
    }
  }

  Future<void> _syncAchievements(SupabaseClient client, String ownerId) async {
    if (CloudService.currentUser?.id != ownerId) return;
    try {
      final codes = (await _progress.achievements(scope: ownerId)).toList()..sort();
      if (codes.isNotEmpty && CloudService.currentUser?.id == ownerId) {
        await client.rpc('sync_player_achievements_secure', params: {'p_codes': codes});
      }
    } catch (_) {
      // Local achievement unlocks remain available offline.
    }
  }

  Future<List<Map<String, dynamic>>> globalLeaderboard({int limit = 50}) async {
    final client = CloudService.client;
    if (client == null) return [];
    final rows = await client.from('leaderboard_global').select()
        .order('competition_points', ascending: false)
        .order('xp', ascending: false)
        .limit(limit);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }
}
