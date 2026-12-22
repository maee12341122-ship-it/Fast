import 'package:flutter/material.dart';
import '../content.dart';
import '../services/cloud_service.dart';
import '../theme.dart';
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
  bool loading = false;
  bool busy = false;
  String message = '';
  final Map<String, String> _names = {};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final client = CloudService.client;
    final user = CloudService.currentUser;
    if (client == null || user == null) {
      if (mounted) setState(() { loading = false; message = 'سجّل الدخول من حسابي للانضمام إلى المنافسات.'; });
      return;
    }
    if (mounted) setState(() { loading = true; message = ''; });
    try {
      final results = await Future.wait([
        client.from('leaderboard_global').select().order('competition_points', ascending: false).order('xp', ascending: false).limit(30),
        client.from('seasons').select('id,code,title,starts_at,ends_at').eq('is_published', true).order('starts_at', ascending: false),
        client.from('game_events').select('id,code,title,description,starts_at,ends_at,event_type').eq('is_published', true).order('starts_at'),
        client.from('player_challenges').select('id,challenger_id,opponent_id,level_id,status,challenger_score,opponent_score,created_at').eq('challenger_id', user.id),
        client.from('player_challenges').select('id,challenger_id,opponent_id,level_id,status,challenger_score,opponent_score,created_at').eq('opponent_id', user.id),
        client.from('friendships').select('id,requester_id,addressee_id,status,created_at').eq('requester_id', user.id),
        client.from('friendships').select('id,requester_id,addressee_id,status,created_at').eq('addressee_id', user.id),
        client.from('live_matches').select('id,player_one,player_two,status,player_one_score,player_two_score,created_at,completed_at').eq('player_one', user.id).order('created_at', ascending: false).limit(10),
        client.from('live_matches').select('id,player_one,player_two,status,player_one_score,player_two_score,created_at,completed_at').eq('player_two', user.id).order('created_at', ascending: false).limit(10),
      ]);
      final combinedChallenges = <String, Map<String, dynamic>>{};
      for (final row in [...(results[3] as List), ...(results[4] as List)]) {
        final item = Map<String, dynamic>.from(row as Map);
        combinedChallenges[item['id'].toString()] = item;
      }
      final combinedFriends = <String, Map<String, dynamic>>{};
      for (final row in [...(results[5] as List), ...(results[6] as List)]) {
        final item = Map<String, dynamic>.from(row as Map);
        combinedFriends[item['id'].toString()] = item;
      }
      final combinedMatches = <String, Map<String, dynamic>>{};
      for (final row in [...(results[7] as List), ...(results[8] as List)]) {
        final item = Map<String, dynamic>.from(row as Map);
        combinedMatches[item['id'].toString()] = item;
      }
      final board = (results[0] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final friendRows = combinedFriends.values.toList();
      final challengeRows = combinedChallenges.values.toList();
      final matchRows = combinedMatches.values.toList()
        ..sort((a, b) => (b['created_at'] ?? '').toString().compareTo((a['created_at'] ?? '').toString()));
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
      final names = <String, String>{};
      for (final row in board) {
        names[row['player_id'].toString()] = row['display_name']?.toString() ?? 'لاعب';
      }
      profileIds.remove(user.id);
      final missingIds = profileIds.where((id) => !names.containsKey(id)).toList();
      if (missingIds.isNotEmpty) {
        try {
          final profiles = await client.from('profiles').select('id,display_name').inFilter('id', missingIds);
          for (final row in profiles as List) {
            final item = Map<String, dynamic>.from(row as Map);
            names[item['id'].toString()] = item['display_name']?.toString() ?? 'لاعب';
          }
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        leaderboard = board;
        seasons = (results[1] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        events = (results[2] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        challenges = challengeRows;
        friends = friendRows;
        matches = matchRows;
        _names
          ..clear()
          ..addAll(names);
      });
    } catch (_) {
      if (mounted) setState(() => message = 'ساحة التنافس غير متاحة الآن. حاول مرة أخرى لاحقًا.');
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
        'p_level_id': levels.isEmpty ? null : levels.first.id,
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

  Map<String, dynamic>? get _myStanding {
    final uid = CloudService.currentUser?.id;
    for (final row in leaderboard) {
      if (row['player_id'] == uid) return row;
    }
    return null;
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
    final standing = _myStanding;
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
            ...seasons.map((row) => Card(child: ListTile(leading: const Icon(Icons.workspace_premium, color: LughzTheme.gold), title: Text(row['title']?.toString() ?? ''), subtitle: Text('موسم ${row['code']}')))),
            ...events.map((row) => Card(child: ListTile(leading: const Icon(Icons.event, color: LughzTheme.violet), title: Text(row['title']?.toString() ?? ''), subtitle: Text(row['description']?.toString() ?? '')))),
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
