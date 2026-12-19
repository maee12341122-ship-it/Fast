import 'package:supabase_flutter/supabase_flutter.dart';
import 'cloud_service.dart';
import 'progress_service.dart';

class SyncService {
  final ProgressService _progress = ProgressService();

  Future<int> syncPending() async {
    final client = CloudService.client;
    if (client == null || CloudService.currentUser == null) return 0;
    final queue = await _progress.pendingSync();
    var synced = 0;

    // Process queued level answers before mission claims. This allows the server
    // to calculate the daily mission progress from verified completions.
    final ordered = [...queue]..sort((a, b) {
        final aMission = a['type'] == 'mission' ? 1 : 0;
        final bMission = b['type'] == 'mission' ? 1 : 0;
        return aMission.compareTo(bMission);
      });

    for (final item in ordered) {
      final type = item['type'] as String? ?? 'level';
      final queueKey =
          item['queueKey'] as String? ?? (item['levelId'] as String? ?? '');
      if (queueKey.isEmpty) continue;
      try {
        if (type == 'mission') {
          final code = item['missionCode'] as String?;
          if (code == null) continue;
          final result =
              await client.rpc('claim_daily_mission_secure', params: {
            'p_code': code,
          });
          final data = result is Map
              ? Map<String, dynamic>.from(result)
              : <String, dynamic>{};
          if (data['ok'] == true) {
            await _progress.removePending(
              queueKey,
              xpIncludedInCloud: (item['xpEarned'] as num?)?.toInt() ?? 0,
            );
            synced++;
          }
          continue;
        }

        final levelId = item['levelId'] as String?;
        final answer = item['answer'] as String?;
        if (levelId == null || answer == null) continue;
        final result = await client.rpc('complete_level_secure', params: {
          'p_level_id': levelId,
          'p_answer': answer,
          'p_used_hint': item['usedHint'] == true,
          'p_stars': (item['starsEarned'] as num?)?.toInt() ?? 3,
        });
        final data = result is Map
            ? Map<String, dynamic>.from(result)
            : <String, dynamic>{};
        if (data['ok'] == true) {
          final alreadyCompleted = data['already_completed'] == true;
          await _progress.removePending(
            queueKey,
            // The server does not pay XP twice for a level completed on another device.
            xpIncludedInCloud: alreadyCompleted
                ? 0
                : ((item['xpEarned'] as num?)?.toInt() ?? 0),
            xpDiscardedLocally: alreadyCompleted
                ? ((item['xpEarned'] as num?)?.toInt() ?? 0)
                : 0,
            // A completed server record already contains at least this local star rating.
            starsIncludedInCloud: (item['starsEarned'] as num?)?.toInt() ?? 0,
          );
          synced++;
        }
      } on PostgrestException {
        // Keep rejected/temporarily unavailable work for inspection and retry.
      } catch (_) {
        // Network interruption: preserve the local queue.
      }
    }

    try {
      final userId = CloudService.currentUser!.id;
      final progressRows = await client
          .from('player_progress')
          .select('level_id,is_completed')
          .eq('player_id', userId);
      final stats = await client
          .from('player_stats')
          .select('xp,total_stars')
          .eq('player_id', userId)
          .maybeSingle();
      final wallet = await client
          .from('wallets')
          .select('coins')
          .eq('player_id', userId)
          .maybeSingle();
      final ids = progressRows
          .where((row) => row['is_completed'] == true)
          .map<String>((row) => row['level_id'] as String)
          .toList();
      await _progress.mergeCloudState(
        completedIds: ids,
        cloudCoins: (wallet?['coins'] as num?)?.toInt(),
        cloudXp: (stats?['xp'] as num?)?.toInt(),
        cloudStars: (stats?['total_stars'] as num?)?.toInt(),
      );
    } catch (_) {
      // An upload can succeed while the follow-up snapshot is temporarily unavailable.
    }
    return synced;
  }

  Future<List<Map<String, dynamic>>> globalLeaderboard({int limit = 50}) async {
    final client = CloudService.client;
    if (client == null) return [];
    final rows = await client
        .from('leaderboard_global')
        .select()
        .order('xp', ascending: false)
        .order('completed_levels', ascending: false)
        .limit(limit);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }
}
