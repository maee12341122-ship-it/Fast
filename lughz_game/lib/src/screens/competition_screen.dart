import 'dart:async';

import 'package:flutter/material.dart';
import '../services/cloud_service.dart';
import '../theme.dart';
import '../services/sync_service.dart';
import '../services/in_app_notification_service.dart';
import 'live_match_screen.dart';

class CompetitionScreen extends StatefulWidget {
  const CompetitionScreen({super.key});
  @override
  State<CompetitionScreen> createState() => _CompetitionScreenState();
}

class _CompetitionScreenState extends State<CompetitionScreen> {
  List<Map<String, dynamic>> leaderboard = [];
  List<Map<String, dynamic>> seasons = [];
  List<Map<String, dynamic>> events = [];
  List<Map<String, dynamic>> challenges = [];
  List<Map<String, dynamic>> friends = [];
  List<Map<String, dynamic>> matches = [];
  Map<String, dynamic>? myStanding;
  final Map<String, List<Map<String, dynamic>>> eventScores = {};
  final Map<String, List<Map<String, dynamic>>> seasonLeaderboards = {};
  final Map<String, Map<String, dynamic>> mySeasonResults = {};
  final Set<String> seasonLoading = {};
  final Set<String> seasonClaiming = {};
  final Set<String> seasonClaimed = {};
  final Map<String, String> seasonMessages = {};
  bool loading = false;
  bool busy = false;
  String message = '';
  final Map<String, String> _names = {};
  final Set<String> _loadFailures = <String>{};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<List<Map<String, dynamic>>> _safeRows(
    String section,
    Future<dynamic> Function() query,
  ) async {
    try {
      final raw = await query();
      return (raw as List)
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    } catch (error, stack) {
      _loadFailures.add(section);
      debugPrint('COMPETITION $section QUERY ERROR: $error');
      debugPrintStack(stackTrace: stack);
      return <Map<String, dynamic>>[];
    }
  }

  Future<Map<String, dynamic>?> _safeSingle(
    String section,
    Future<dynamic> Function() query,
  ) async {
    try {
      final raw = await query();
      return raw is Map ? Map<String, dynamic>.from(raw) : null;
    } catch (error, stack) {
      _loadFailures.add(section);
      debugPrint('COMPETITION $section QUERY ERROR: $error');
      debugPrintStack(stackTrace: stack);
      return null;
    }
  }

  Future<void> load() async {
    final client = CloudService.client;
    final user = CloudService.currentUser;
    if (client == null || user == null) {
      if (mounted) {
        setState(() {
          loading = false;
          message = 'سجّل الدخول من حسابي للانضمام إلى المنافسات.';
        });
      }
      return;
    }
    if (mounted) setState(() { loading = true; message = ''; });
    _loadFailures.clear();
    try {
      // Load each competition section independently. A missing season column
      // or a temporary friendship query failure must not blank the leaderboard
      // and all the other working sections.
      final results = await Future.wait<dynamic>([
        _safeRows('leaderboard', () => client.from('leaderboard_global').select()
            .order('competition_points', ascending: false)
            .order('xp', ascending: false)
            .order('completed_levels', ascending: false).limit(30)),
        _safeSingle('player standing', () => client.from('leaderboard_global').select()
            .eq('player_id', user.id).maybeSingle()),
        _safeRows('seasons (migration 019)', () => client.from('seasons')
            .select('id,code,title,starts_at,ends_at,finalized_at')
            .eq('is_published', true)
            .order('starts_at', ascending: false)),
        _safeRows('events', () => client.from('game_events')
            .select('id,code,title,description,starts_at,ends_at,event_type')
            .eq('is_published', true).order('starts_at')),
        _safeRows('outgoing challenges', () => client.from('player_challenges')
            .select('id,challenger_id,opponent_id,level_id,status,challenger_score,opponent_score,created_at')
            .eq('challenger_id', user.id)),
        _safeRows('incoming challenges', () => client.from('player_challenges')
            .select('id,challenger_id,opponent_id,level_id,status,challenger_score,opponent_score,created_at')
            .eq('opponent_id', user.id)),
        _safeRows('outgoing friends', () => client.from('friendships')
            .select('id,requester_id,addressee_id,status,created_at')
            .eq('requester_id', user.id)),
        _safeRows('incoming friends', () => client.from('friendships')
            .select('id,requester_id,addressee_id,status,created_at')
            .eq('addressee_id', user.id)),
        _safeRows('player one matches', () => client.from('live_matches')
            .select('id,player_one,player_two,status,player_one_score,player_two_score,created_at,completed_at')
            .eq('player_one', user.id).order('created_at', ascending: false).limit(10)),
        _safeRows('player two matches', () => client.from('live_matches')
            .select('id,player_one,player_two,status,player_one_score,player_two_score,created_at,completed_at')
            .eq('player_two', user.id).order('created_at', ascending: false).limit(10)),
      ]);

      final board = results[0] as List<Map<String, dynamic>>;
      final ownBoardRow = results[1] as Map<String, dynamic>?;
      final seasonRows = results[2] as List<Map<String, dynamic>>;
      final eventRows = results[3] as List<Map<String, dynamic>>;

      final combinedChallenges = <String, Map<String, dynamic>>{};
      for (final row in [...(results[4] as List), ...(results[5] as List)]) {
        final item = Map<String, dynamic>.from(row as Map);
        combinedChallenges[item['id'].toString()] = item;
      }
      final combinedFriends = <String, Map<String, dynamic>>{};
      for (final row in [...(results[6] as List), ...(results[7] as List)]) {
        final item = Map<String, dynamic>.from(row as Map);
        combinedFriends[item['id'].toString()] = item;
      }
      final combinedMatches = <String, Map<String, dynamic>>{};
      for (final row in [...(results[8] as List), ...(results[9] as List)]) {
        final item = Map<String, dynamic>.from(row as Map);
        combinedMatches[item['id'].toString()] = item;
      }

      final friendRows = combinedFriends.values.toList();
      final challengeRows = combinedChallenges.values.toList();
      final matchRows = combinedMatches.values.toList()
        ..sort((a, b) => (b['created_at'] ?? '').toString()
            .compareTo((a['created_at'] ?? '').toString()));

      final loadedEventScores = <String, List<Map<String, dynamic>>>{};
      final eventIds = eventRows.map((row) => row['id'].toString()).toList();
      if (eventIds.isNotEmpty) {
        try {
          final scoreRows = await client.from('player_event_scores')
              .select('event_id,player_id,score')
              .inFilter('event_id', eventIds)
              .order('score', ascending: false)
              .limit(500);
          for (final raw in scoreRows as List) {
            final row = Map<String, dynamic>.from(raw as Map);
            final eventId = row['event_id'].toString();
            (loadedEventScores[eventId] ??= <Map<String, dynamic>>[]).add(row);
          }
          // Add the current player's row independently of the top 500 so the
          // player's own score remains visible even in a large event.
          final ownScores = await client.from('player_event_scores')
              .select('event_id,player_id,score')
              .eq('player_id', user.id)
              .inFilter('event_id', eventIds);
          for (final raw in ownScores as List) {
            final row = Map<String, dynamic>.from(raw as Map);
            final eventId = row['event_id'].toString();
            final rows = loadedEventScores[eventId] ??= <Map<String, dynamic>>[];
            if (!rows.any((existing) => existing['player_id'] == user.id)) {
              rows.add(row);
            }
          }
        } catch (_) {
          // Event titles remain visible if a deployment has not enabled score reads.
        }
      }

      final profileIds = <String>{};
      for (final row in friendRows) {
        profileIds.add(row['requester_id'].toString());
        profileIds.add(row['addressee_id'].toString());
      }
      for (final row in challengeRows) {
        profileIds.add(row['challenger_id'].toString());
        profileIds.add(row['opponent_id'].toString());
      }
      for (final row in matchRows) {
        profileIds.add(row['player_one'].toString());
        profileIds.add(row['player_two'].toString());
      }
      for (final rows in loadedEventScores.values) {
        for (final row in rows) {
          profileIds.add(row['player_id'].toString());
        }
      }
      final names = <String, String>{};
      for (final row in board) {
        names[row['player_id'].toString()] = row['display_name']?.toString() ?? 'لاعب';
      }
      if (ownBoardRow != null) {
        names[user.id] = ownBoardRow['display_name']?.toString() ?? 'لاعب';
      }
      profileIds.remove(user.id);
      final missingIds = profileIds.where((id) => !names.containsKey(id)).toList();
      if (missingIds.isNotEmpty) {
        try {
          // This RPC returns display names only for players this account is
          // allowed to identify (friends, challenges, matches, and public boards).
          final publicNames = await client.rpc(
            'get_competition_player_names_secure',
            params: {'p_player_ids': missingIds},
          );
          for (final raw in publicNames as List) {
            final item = Map<String, dynamic>.from(raw as Map);
            names[item['player_id'].toString()] =
                item['display_name']?.toString() ?? 'لاعب';
          }
        } catch (_) {
          // Keep the competition usable with the neutral fallback name when
          // migration 020 has not yet been applied or the network is offline.
        }
      }
      if (!mounted) return;
      setState(() {
        leaderboard = board;
        myStanding = ownBoardRow;
        seasons = seasonRows;
        events = eventRows;
        challenges = challengeRows;
        friends = friendRows;
        matches = matchRows;
        eventScores
          ..clear()
          ..addAll(loadedEventScores);
        _names
          ..clear()
          ..addAll(names);
        if (_loadFailures.isNotEmpty) {
          final missing019 = _loadFailures.contains('seasons (migration 019)');
          message = missing019
              ? 'تم تحميل الأقسام المتاحة، لكن قسم المواسم يحتاج تطبيق ترحيل قاعدة البيانات 019 ثم تحديث مخطط Supabase.'
              : 'تم تحميل الأقسام المتاحة؛ تعذر تحميل: ${_loadFailures.join('، ')}. استخدم السحب للتحديث.';
        }
      });
    } catch (error, stack) {
      debugPrint('COMPETITION LOAD ERROR: $error');
      debugPrintStack(stackTrace: stack);
      if (mounted) {
        setState(() => message = 'تعذر تحميل بيانات ساحة التنافس. افحص اتصال الإنترنت وصلاحيات قاعدة البيانات، ثم أعد المحاولة.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String _nameOf(String id) {
    final cached = _names[id];
    if (cached != null && cached.isNotEmpty) return cached;
    for (final row in leaderboard) {
      if (row['player_id'] == id) return row['display_name']?.toString() ?? 'لاعب';
    }
    return 'لاعب';
  }

  String? _friendStatus(String otherId) {
    for (final row in friends) {
      final a = row['requester_id'].toString();
      final b = row['addressee_id'].toString();
      if (a == otherId || b == otherId) return row['status']?.toString();
    }
    return null;
  }

  Future<void> _sendFriendRequest(String targetId) async {
    final client = CloudService.client;
    final uid = CloudService.currentUser?.id;
    if (client == null || uid == null || targetId == uid) return;
    setState(() { busy = true; message = ''; });
    try {
      final raw = await client.rpc('send_friend_request_secure', params: {
        'p_addressee_id': targetId,
      });
      final result = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      if (result['ok'] != true) {
        final code = result['code']?.toString();
        if (mounted) {
          setState(() => message = switch (code) {
            'already_friends' => 'هذا اللاعب موجود بالفعل في قائمة أصدقائك.',
            'incoming_request_exists' => 'لديك طلب صداقة وارد من هذا اللاعب؛ افتح الإشعارات لقبوله.',
            'blocked' => 'لا يمكن إرسال طلب صداقة لهذا اللاعب.',
            'request_already_pending' => 'طلب الصداقة مرسل بالفعل وينتظر الرد.',
            _ => 'تعذر إرسال طلب الصداقة. حاول مرة أخرى.',
          });
        }
        return;
      }
      if (mounted) setState(() => message = 'تم إرسال طلب الصداقة.');
      await load();
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر إرسال الطلب. قد تكون الدعوة موجودة بالفعل.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _sendChallenge(String targetId) async {
    final client = CloudService.client;
    final uid = CloudService.currentUser?.id;
    if (client == null || uid == null || targetId == uid) return;
    if (_friendStatus(targetId) != 'accepted') {
      setState(() => message = 'أضف اللاعب إلى أصدقائك أولًا.');
      return;
    }
    setState(() { busy = true; message = ''; });
    try {
      final raw = await client.rpc('create_player_challenge_secure', params: {
        'p_opponent_id': targetId,
        // The match RPC selects five published answer-backed levels itself.
        'p_level_id': null,
      });
      final result = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      if (result['ok'] != true) {
        final code = result['code']?.toString();
        if (mounted) {
          setState(() => message = code == 'accepted_friendship_required'
              ? 'أضف اللاعب إلى أصدقائك أولًا.'
              : code == 'challenge_already_pending'
                  ? 'توجد دعوة مباراة معلّقة بينكما بالفعل.'
                  : 'تعذر إرسال دعوة المباراة. حاول مرة أخرى.');
        }
        return;
      }
      if (mounted) setState(() => message = 'أُرسلت دعوة المباراة.');
      await load();
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر إرسال الدعوة. تحقق من حالة الصداقة أو وجود دعوة سابقة.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _respond(String id, bool accept, {required bool friend}) async {
    final client = CloudService.client;
    if (client == null) return;
    setState(() { busy = true; message = ''; });
    try {
      final result = await client.rpc(
        friend ? 'respond_to_friend_request' : 'respond_to_challenge',
        params: friend
            ? {'p_request_id': id, 'p_accept': accept}
            : {'p_challenge_id': id, 'p_accept': accept},
      );
      final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      if (data['ok'] != true) {
        if (mounted) setState(() => message = 'لم يعد هذا الطلب متاحًا.');
        return;
      }
      await load();
      if (!friend && accept) await _openMatch(id);
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر تحديث الطلب الآن.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _openMatch(String challengeId) async {
    final client = CloudService.client;
    if (client == null) return;
    try {
      final result = await client.rpc('start_live_friend_match', params: {'p_challenge_id': challengeId});
      final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      if (data['ok'] != true) {
        if (mounted) setState(() => message = data['code'] == 'accepted_friendship_required'
            ? 'يجب أن تكونا صديقين قبل بدء المباراة.'
            : 'المباراة غير متاحة الآن.');
        return;
      }
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => LiveMatchScreen(matchData: data)));
      await load();
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر فتح المباراة الآن.');
    }
  }


  Future<void> _loadSeasonLeaderboard(String seasonId) async {
    final client = CloudService.client;
    final user = CloudService.currentUser;
    if (client == null || user == null || seasonLoading.contains(seasonId) ||
        seasonLeaderboards.containsKey(seasonId)) return;
    setState(() => seasonLoading.add(seasonId));
    try {
      final results = await Future.wait<dynamic>([
        client.rpc('get_season_leaderboard_secure', params: {
          'p_season_id': seasonId,
          'p_limit': 20,
        }),
        client.from('season_results').select('player_id,season_points,final_rank')
            .eq('season_id', seasonId).eq('player_id', user.id).maybeSingle(),
      ]);
      final rows = (results[0] as List)
          .map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final mine = results[1] == null
          ? null
          : Map<String, dynamic>.from(results[1] as Map);
      if (mine != null) {
        final index = rows.indexWhere((row) => row['player_id'] == user.id);
        if (index < 0) rows.add(mine);
      }
      final missingIds = rows
          .where((row) => row['display_name'] == null)
          .map((row) => row['player_id'].toString())
          .where((id) => id != user.id)
          .toSet().toList();
      if (missingIds.isNotEmpty) {
        try {
          final publicNames = await client.rpc(
            'get_competition_player_names_secure',
            params: {'p_player_ids': missingIds},
          );
          for (final raw in publicNames as List) {
            final profile = Map<String, dynamic>.from(raw as Map);
            _names[profile['player_id'].toString()] =
                profile['display_name']?.toString() ?? 'لاعب';
          }
        } catch (_) {
          // Missing names remain private and are displayed as the neutral label.
        }
      }
      if (!mounted) return;
      setState(() {
        seasonLeaderboards[seasonId] = rows;
        if (mine != null) mySeasonResults[seasonId] = mine;
      });
    } catch (_) {
      if (mounted) setState(() => seasonMessages[seasonId] = 'تعذر تحميل ترتيب هذا الموسم.');
    } finally {
      if (mounted) setState(() => seasonLoading.remove(seasonId));
    }
  }

  Future<void> _claimSeasonReward(String seasonId) async {
    final client = CloudService.client;
    if (client == null || seasonClaiming.contains(seasonId) ||
        seasonClaimed.contains(seasonId)) return;
    setState(() {
      seasonClaiming.add(seasonId);
      seasonMessages.remove(seasonId);
    });
    try {
      final raw = await client.rpc('claim_season_reward_secure', params: {
        'p_season_id': seasonId,
      });
      final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      if (data['ok'] == true) {
        final already = data['already_claimed'] == true;
        final coins = (data['coins'] as num?)?.toInt() ?? 0;
        final xp = (data['xp'] as num?)?.toInt() ?? 0;
        if (mounted) {
          setState(() {
            seasonClaimed.add(seasonId);
            seasonMessages[seasonId] = already
                ? 'سبق أن استلمت مكافأة هذا الموسم.'
                : 'تم استلام مكافأتك: $coins عملة و$xp XP.';
          });
        }
        if (!already) {
          unawaited(InAppNotificationService.add(
            id: 'season-reward:$seasonId',
            title: 'وصلت مكافأة الموسم! 🏆',
            body: 'أضيفت مكافأتك: $coins عملة و$xp XP إلى حسابك.',
            icon: '🏆',
            action: 'profile',
            actionLabel: 'عرض رصيدي',
          ));
        }
        // The claim RPC is authoritative. Refresh the cached wallet/XP now so
        // the top resource bar updates without requiring a screen restart.
        unawaited(SyncService().syncPending().then<void>((_) {}).catchError((error) {
          debugPrint('SEASON REWARD SNAPSHOT DEFERRED: $error');
        }));
      } else {
        final code = data['code']?.toString();
        final text = switch (code) {
          'no_season_result' => 'لم تحصل على مركز مؤهل في هذا الموسم.',
          'no_reward_for_rank' => 'لا توجد مكافأة مضبوطة لمركزك في هذا الموسم.',
          'auth_required' => 'انتهت جلسة الدخول. سجّل الدخول مجددًا.',
          _ => 'تعذر استلام المكافأة (${code ?? 'unknown'}).',
        };
        if (mounted) setState(() => seasonMessages[seasonId] = text);
      }
    } catch (_) {
      if (mounted) setState(() => seasonMessages[seasonId] = 'تعذر الاتصال لاستلام المكافأة. أعد المحاولة.');
    } finally {
      if (mounted) setState(() => seasonClaiming.remove(seasonId));
    }
  }

  Widget _seasonCard(Map<String, dynamic> season) {
    final id = season['id'].toString();
    final finalized = season['finalized_at'] != null;
    final rows = seasonLeaderboards[id] ?? const <Map<String, dynamic>>[];
    final mine = mySeasonResults[id];
    final visibleRows = rows.take(20).toList();
    if (mine != null &&
        !visibleRows.any((row) => row['player_id'] == CloudService.currentUser?.id)) {
      visibleRows.add(mine);
    }
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.workspace_premium, color: LughzTheme.gold),
        title: Text(season['title']?.toString() ?? 'موسم'),
        subtitle: Text('موسم ${season['code']} • ${finalized ? 'أُعلنت النتائج' : 'مفتوح أو بانتظار الإقفال'}'),
        onExpansionChanged: (expanded) {
          if (expanded && finalized) _loadSeasonLeaderboard(id);
        },
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Text('من ${season['starts_at']} إلى ${season['ends_at']}', style: const TextStyle(fontSize: 11, color: LughzTheme.muted)),
          const SizedBox(height: 8),
          if (!finalized)
            const Text('تُحتسب نقاط الموسم من نتائج المباريات التنافسية، وسيظهر الترتيب بعد إقفال الموسم من الإدارة.'),
          if (finalized && seasonLoading.contains(id))
            const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()),
          if (finalized && !seasonLoading.contains(id) && rows.isEmpty && mine == null)
            const Text('لا توجد نتائج منشورة لهذا الموسم بعد.'),
          ...visibleRows.map((row) {
            final playerId = row['player_id'].toString();
            final isMe = playerId == CloudService.currentUser?.id;
            final displayName = row['display_name']?.toString() ??
                (isMe ? 'أنت' : _nameOf(playerId));
            return ListTile(
              dense: true,
              leading: CircleAvatar(radius: 15, child: Text('#${row['final_rank'] ?? '—'}', style: const TextStyle(fontSize: 10))),
              title: Text(isMe ? '$displayName (أنت)' : displayName),
              trailing: Text('${row['season_points'] ?? 0} نقطة'),
            );
          }),
          if (finalized)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                onPressed: seasonClaiming.contains(id) || seasonClaimed.contains(id)
                    ? null
                    : () => _claimSeasonReward(id),
                icon: seasonClaiming.contains(id)
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(seasonClaimed.contains(id) ? Icons.check_circle : Icons.card_giftcard),
                label: Text(seasonClaimed.contains(id) ? 'تمت المطالبة' : 'استلام مكافأة الموسم'),
              ),
            ),
          if (seasonMessages[id] != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(alignment: AlignmentDirectional.centerStart, child: Text(seasonMessages[id]!, style: const TextStyle(color: LughzTheme.gold))),
            ),
        ],
      ),
    );
  }

  Widget _eventCard(Map<String, dynamic> event) {
    final id = event['id'].toString();
    final rows = eventScores[id] ?? const <Map<String, dynamic>>[];
    Map<String, dynamic>? mine;
    for (final row in rows) {
      if (row['player_id'] == CloudService.currentUser?.id) { mine = row; break; }
    }
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.event, color: LughzTheme.violet),
        title: Text(event['title']?.toString() ?? 'فعالية'),
        subtitle: Text(event['description']?.toString() ?? ''),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          if (mine != null)
            Align(alignment: AlignmentDirectional.centerStart, child: Text('نتيجتك في الفعالية: ${mine['score']} نقطة', style: const TextStyle(color: LughzTheme.mint, fontWeight: FontWeight.w800))),
          if (rows.isEmpty)
            const Align(alignment: AlignmentDirectional.centerStart, child: Text('لم تُسجل نقاط في هذه الفعالية بعد.', style: TextStyle(color: LughzTheme.muted))),
          ...rows.take(5).toList().asMap().entries.map((entry) {
            final row = entry.value;
            final playerId = row['player_id'].toString();
            return ListTile(
              dense: true,
              leading: CircleAvatar(radius: 14, child: Text('${entry.key + 1}', style: const TextStyle(fontSize: 11))),
              title: Text(playerId == CloudService.currentUser?.id ? 'أنت' : _nameOf(playerId)),
              trailing: Text('${row['score'] ?? 0}'),
            );
          }),
          Text('من ${event['starts_at']} إلى ${event['ends_at']}', style: const TextStyle(fontSize: 10, color: LughzTheme.muted)),
        ],
      ),
    );
  }

  String _leagueName(String? value) => switch (value) {
    'silver' => 'الفضي',
    'gold' => 'الذهبي',
    'platinum' => 'البلاتيني',
    'diamond' => 'الماسي',
    _ => 'البرونزي',
  };

  int _nextLeaguePoints(int points) => points < 250 ? 250 : points < 750 ? 750 : points < 1500 ? 1500 : points < 3000 ? 3000 : points;

  @override
  Widget build(BuildContext context) {
    final user = CloudService.currentUser;
    final standing = myStanding;
    final points = (standing?['competition_points'] as num?)?.toInt() ?? 0;
    final next = _nextLeaguePoints(points);
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text('ساحة التنافس', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          const Text('تحدّ أصدقاءك وتقدّم في الدوريات.', style: TextStyle(color: LughzTheme.muted)),
          if (message.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(message, style: const TextStyle(color: LughzTheme.gold, fontSize: 12))),
          if (user == null) const Card(child: ListTile(leading: Icon(Icons.lock_outline), title: Text('المنافسات تنتظرك'), subtitle: Text('سجّل الدخول من صفحة حسابي لبدء التحديات.')))
          else ...[
            const SizedBox(height: 12),
            Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [const Icon(Icons.military_tech, color: LughzTheme.gold, size: 28), const SizedBox(width: 8), Text('الدوري ${_leagueName(standing?['league']?.toString())}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)), const Spacer(), Text(standing == null ? '—' : '#${standing['competition_rank']}', style: const TextStyle(fontSize: 17, color: LughzTheme.mint, fontWeight: FontWeight.w900))]),
              const SizedBox(height: 7),
              Text('$points نقطة تنافس', style: const TextStyle(color: LughzTheme.muted)),
              if (next > points) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(value: points / next, minHeight: 7, backgroundColor: Colors.white10, color: LughzTheme.mint),
                const SizedBox(height: 5),
                Text('باقي ${next - points} نقطة للدوري التالي', style: const TextStyle(fontSize: 12, color: LughzTheme.muted)),
              ] else const Padding(padding: EdgeInsets.only(top: 7), child: Text('وصلت إلى أعلى دوري حاليًا!', style: TextStyle(color: LughzTheme.gold))),
            ]))),
            _sectionTitle('المنافسون', Icons.emoji_events_rounded),
            if (leaderboard.isEmpty) const Card(child: ListTile(title: Text('لا توجد نتائج بعد'), subtitle: Text('سيظهر اللاعبون هنا بعد أول مباراة تنافسية.'))),
            ...leaderboard.where((row) => row['player_id'] != user.id).take(20).map((row) {
              final id = row['player_id'].toString();
              final status = _friendStatus(id);
              final rank = row['competition_rank'] ?? '—';
              return Card(child: ListTile(
                leading: CircleAvatar(backgroundColor: LughzTheme.panel2, child: Text('#$rank')),
                title: Text(row['display_name']?.toString() ?? 'لاعب', style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('${_leagueName(row['league']?.toString())} • ${row['competition_points'] ?? 0} نقطة'),
                trailing: status == 'accepted'
                    ? TextButton(onPressed: busy ? null : () => _sendChallenge(id), child: const Text('تحدّاه'))
                    : status == 'pending'
                        ? const Text('بانتظار الرد', style: TextStyle(fontSize: 11, color: LughzTheme.muted))
                        : TextButton(onPressed: busy ? null : () => _sendFriendRequest(id), child: const Text('إضافة صديق')),
              ));
            }),
            _sectionTitle('طلبات الصداقة', Icons.people_alt_outlined),
            if (friends.isEmpty) const Card(child: ListTile(title: Text('ابدأ بإضافة منافسين من القائمة أعلاه.'))),
            ...friends.map((row) {
              final incoming = row['addressee_id'] == user.id && row['status'] == 'pending';
              final outgoing = row['requester_id'] == user.id && row['status'] == 'pending';
              final other = incoming ? row['requester_id'].toString() : row['addressee_id'].toString();
              return Card(child: ListTile(
                title: Text(_nameOf(other)),
                subtitle: Text(incoming ? 'طلب صداقة وارد' : outgoing ? 'بانتظار قبول الطلب' : 'صديق'),
                trailing: incoming ? Wrap(children: [IconButton(onPressed: busy ? null : () => _respond(row['id'].toString(), true, friend: true), icon: const Icon(Icons.check, color: LughzTheme.mint)), IconButton(onPressed: busy ? null : () => _respond(row['id'].toString(), false, friend: true), icon: const Icon(Icons.close, color: LughzTheme.coral))]) : null,
              ));
            }),
            _sectionTitle('دعوات المباريات', Icons.bolt_rounded),
            if (challenges.isEmpty) const Card(child: ListTile(title: Text('لا توجد دعوات حالية.'))),
            ...challenges.map((row) {
              final incoming = row['opponent_id'] == user.id && row['status'] == 'pending';
              final other = incoming ? row['challenger_id'].toString() : row['opponent_id'].toString();
              final accepted = row['status'] == 'accepted';
              return Card(child: ListTile(
                title: Text('مباراة مع ${_nameOf(other)}'),
                subtitle: Text(incoming ? 'دعوة واردة' : accepted ? 'تم قبول الدعوة' : 'حالة الدعوة: ${row['status']}'),
                trailing: incoming ? Wrap(children: [IconButton(onPressed: busy ? null : () => _respond(row['id'].toString(), true, friend: false), icon: const Icon(Icons.check, color: LughzTheme.mint)), IconButton(onPressed: busy ? null : () => _respond(row['id'].toString(), false, friend: false), icon: const Icon(Icons.close, color: LughzTheme.coral))]) : accepted ? TextButton(onPressed: busy ? null : () => _openMatch(row['id'].toString()), child: const Text('دخول المباراة')) : null,
              ));
            }),
            _sectionTitle('نتائج المباريات', Icons.history),
            if (matches.isEmpty) const Card(child: ListTile(title: Text('لم تلعب أي مباراة بعد.'))),
            ...matches.take(8).map((row) {
              final isOne = row['player_one'] == user.id;
              final myScore = (isOne ? row['player_one_score'] : row['player_two_score']) as num? ?? 0;
              final otherScore = (isOne ? row['player_two_score'] : row['player_one_score']) as num? ?? 0;
              final other = (isOne ? row['player_two'] : row['player_one']).toString();
              final label = row['status'] == 'completed' ? (myScore > otherScore ? 'فوز' : myScore < otherScore ? 'خسارة' : 'تعادل') : 'غير مكتملة';
              return Card(child: ListTile(leading: Icon(myScore > otherScore ? Icons.emoji_events : Icons.sports_esports, color: myScore > otherScore ? LughzTheme.gold : LughzTheme.muted), title: Text('ضد ${_nameOf(other)}'), subtitle: Text(label), trailing: Text('$myScore : $otherScore', style: const TextStyle(fontWeight: FontWeight.w900))));
            }),
            _sectionTitle('المواسم والفعاليات', Icons.calendar_month),
            if (seasons.isEmpty && events.isEmpty) const Card(child: ListTile(title: Text('لا توجد فعاليات منشورة حاليًا.'))),
            ...seasons.map(_seasonCard),
            ...events.map(_eventCard),
          ],
          if (loading) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, IconData icon) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Row(children: [Icon(icon, color: LughzTheme.mint), const SizedBox(width: 8), Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900))]),
  );
}
