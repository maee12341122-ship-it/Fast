import 'package:supabase_flutter/supabase_flutter.dart';
import 'cloud_service.dart';
import 'hint_service.dart';
import 'progress_service.dart';

/// Idempotent upload queue. All game state is saved locally before this service
/// is called; transient failures deliberately leave queued work untouched.
class SyncService {
  final ProgressService _progress = ProgressService();

  Future<int> syncPending() async {
    final client = CloudService.client;
    final user = CloudService.currentUser;
    if (client == null || user == null) return 0;
    final queue = await _progress.pendingSync();
    var synced = 0;

    // Register offline hint use before level completions so the server can
    // derive no-hint eligibility from its own hint ledger.
    await _syncHintEntitlements(client);

    final ordered = [...queue]..sort((a, b) {
      final aMission = a['type'] == 'mission' || a['type'] == 'weekly_mission' ? 1 : 0;
      final bMission = b['type'] == 'mission' || b['type'] == 'weekly_mission' ? 1 : 0;
      return aMission.compareTo(bMission);
    });

    for (final item in ordered) {
      final type = item['type'] as String? ?? 'level';
      final queueKey = item['queueKey'] as String? ?? (item['levelId'] as String? ?? '');
      if (queueKey.isEmpty) continue;
      try {
        if (type == 'mission' || type == 'weekly_mission') {
          final code = item['missionCode'] as String?;
          if (code == null) continue;
          final result = type == 'mission'
              ? await client.rpc('claim_daily_mission_secure', params: {
                  'p_code': code,
                  'p_activity_date': item['activityDate'],
                })
              : await client.rpc('claim_weekly_mission_secure', params: {
                  'p_code': code,
                  'p_week_start': item['weekStart'],
                });
          final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
          if (data['ok'] == true) {
            final localXp = (item['xpEarned'] as num?)?.toInt() ?? 0;
            await _progress.removePending(
              queueKey,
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
        if (data['ok'] == true) {
          final alreadyCompleted = data['already_completed'] == true;
          await _progress.removePending(
            queueKey,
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

    await _syncAchievements(client);

    try {
      final userId = user.id;
      final progressRows = await client
          .from('player_progress')
          .select('level_id,is_completed')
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
      final ids = progressRows.where((row) => row['is_completed'] == true).map<String>((row) => row['level_id'] as String).toList();
      await _progress.mergeCloudState(
        completedIds: ids,
        cloudCoins: (wallet?['coins'] as num?)?.toInt(),
        cloudXp: (stats?['xp'] as num?)?.toInt(),
        cloudStars: (stats?['total_stars'] as num?)?.toInt(),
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
      );
    } catch (_) {
      // An upload may have succeeded even if the follow-up snapshot is offline.
    }
    return synced;
  }

  Future<void> _syncHintEntitlements(SupabaseClient client) async {
    final pending = await HintService.instance.pendingEntitlements();
    for (final event in pending) {
      final type = event['type'] as String?;
      final levelId = event['levelId'] as String?;
      final eventKey = event['eventKey'] as String?;
      if (levelId == null || eventKey == null) continue;
      try {
        final rpc = type == 'first_hint' ? 'unlock_first_hint_heart_secure' : 'claim_rewarded_second_hint_secure';
        final result = await client.rpc(rpc, params: {'p_level_id': levelId});
        final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
        if (data['ok'] == true) {
          await HintService.instance.removePending(eventKey);
          if (type == 'first_hint' && data['hearts'] is num) {
            await HintService.instance.mergeCloudState(
              firstHints: [levelId], secondHints: const [],
              hearts: (data['hearts'] as num).toInt(),
              nextHeartAt: DateTime.tryParse(data['next_heart_at'] as String? ?? ''),
            );
          }
        }
      } catch (_) {
        // A local entitlement is already active. It is safe to retry its
        // idempotent server registration on the next sync cycle.
      }
    }
  }

  Future<void> _syncAchievements(SupabaseClient client) async {
    try {
      final codes = (await _progress.achievements()).toList()..sort();
      if (codes.isNotEmpty) {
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
