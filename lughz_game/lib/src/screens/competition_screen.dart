import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../content.dart';
import '../services/cloud_service.dart';
import '../theme.dart';
import 'profile_screen.dart';
import 'live_match_screen.dart';

class CompetitionScreen extends StatefulWidget {
  const CompetitionScreen({super.key});
  @override
  State<CompetitionScreen> createState() => _CompetitionScreenState();
}

class _CompetitionScreenState extends State<CompetitionScreen> {
  final _opponentId = TextEditingController();
  List<Map<String, dynamic>> leaderboard = [];
  List<Map<String, dynamic>> seasons = [];
  List<Map<String, dynamic>> events = [];
  List<Map<String, dynamic>> challenges = [];
  List<Map<String, dynamic>> friends = [];
  List<Map<String, dynamic>> friendsLeaderboard = [];
  bool loading = false;
  String message = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _opponentId.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final client = CloudService.client;
    if (client == null || CloudService.currentUser == null) {
      if (mounted)
        setState(() {
          message =
              'سجّل الدخول لحفظ نتائجك ومنافسة اللاعبين عالمياً. يمكنك مواصلة اللعب الفردي دون حساب.';
        });
      return;
    }
    setState(() {
      loading = true;
      message = '';
    });
    try {
      final uid = CloudService.currentUser!.id;
      final results = await Future.wait([
        client
            .from('leaderboard_global')
            .select()
            .order('xp', ascending: false)
            .order('completed_levels', ascending: false)
            .limit(30),
        client
            .from('seasons')
            .select('id,code,title,starts_at,ends_at')
            .eq('is_published', true)
            .order('starts_at', ascending: false),
        client
            .from('game_events')
            .select('id,code,title,description,starts_at,ends_at,event_type')
            .eq('is_published', true)
            .order('starts_at'),
        client.from('player_challenges').select().eq('challenger_id', uid),
        client.from('player_challenges').select().eq('opponent_id', uid),
        client.from('friendships').select().eq('requester_id', uid),
        client.from('friendships').select().eq('addressee_id', uid),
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
      // Build a friends-only leaderboard from accepted relationships. The
      // existing leaderboard view remains the sole source of ranking scores.
      final friendIds = <String>{uid};
      for (final relation in combinedFriends.values) {
        if (relation['status'] != 'accepted') continue;
        final otherId = relation['requester_id'] == uid
            ? relation['addressee_id']
            : relation['requester_id'];
        if (otherId is String && otherId.isNotEmpty) friendIds.add(otherId);
      }
      final friendRows = await client
          .from('leaderboard_global')
          .select()
          .inFilter('player_id', friendIds.toList())
          .order('xp', ascending: false)
          .order('completed_levels', ascending: false)
          .limit(50);
      if (!mounted) return;
      setState(() {
        leaderboard = (results[0] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        seasons = (results[1] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        events = (results[2] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        challenges = combinedChallenges.values.toList();
        friends = combinedFriends.values.toList();
        friendsLeaderboard = friendRows
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      });
    } catch (e) {
      if (mounted) setState(() => message = 'تعذر تحميل المنافسات حالياً. تحقق من الاتصال وحاول مجدداً.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> sendFriendRequest() async {
    final client = CloudService.client;
    final uid = CloudService.currentUser?.id;
    final target = _opponentId.text.trim();
    if (client == null || uid == null) return;
    if (target.isEmpty || target == uid) {
      setState(() => message = 'أدخل UUID لاعب آخر صحيحاً.');
      return;
    }
    try {
      await client.from('friendships').insert(
          {'requester_id': uid, 'addressee_id': target, 'status': 'pending'});
      if (!mounted) return;
      setState(() {
        message = 'تم إرسال طلب الصداقة.';
        _opponentId.clear();
      });
      await load();
    } catch (e) {
      if (mounted)
        setState(() =>
            message = 'تعذر إرسال الطلب. تأكد من UUID وأن الطلب غير مكرر.');
    }
  }

  Future<void> sendChallenge() async {
    final client = CloudService.client;
    final uid = CloudService.currentUser?.id;
    final target = _opponentId.text.trim();
    if (client == null || uid == null) return;
    if (target.isEmpty || target == uid) {
      setState(() => message = 'أدخل UUID لاعب آخر صحيحاً.');
      return;
    }
    try {
      final friendship = await client.from('friendships').select('id')
          .eq('status', 'accepted').or(
            'and(requester_id.eq.$uid,addressee_id.eq.$target),and(requester_id.eq.$target,addressee_id.eq.$uid)')
          .limit(1);
      if ((friendship as List).isEmpty) {
        if (mounted) setState(() => message = 'أرسل طلب صداقة وانتظر قبوله قبل إرسال تحدٍ مباشر.');
        return;
      }
      await client.from('player_challenges').insert({
        'challenger_id': uid,
        'opponent_id': target,
        'level_id': levels.first.id,
        'status': 'pending',
      });
      if (!mounted) return;
      setState(() {
        message = 'تم إرسال دعوة المباراة المباشرة. بعد قبولها سيظهر زر بدء المباراة.';
        _opponentId.clear();
      });
      await load();
    } catch (e) {
      if (mounted)
        setState(() => message = 'تعذر إرسال الدعوة. تحقق من UUID والاتصال.');
    }
  }

  Future<void> openLiveMatch(String challengeId) async {
    final client = CloudService.client;
    if (client == null) return;
    setState(() { loading = true; message = ''; });
    try {
      final result = await client.rpc('start_live_friend_match', params: {
        'p_challenge_id': challengeId,
      });
      final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      if (data['ok'] != true) {
        if (mounted) setState(() => message = 'تعذر بدء المباراة: ${data['code'] ?? 'unknown'}');
        return;
      }
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(
        builder: (_) => LiveMatchScreen(matchData: data),
      ));
      await load();
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر الاتصال بخدمة المباريات المباشرة. تأكد من تطبيق Migration 009.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> respond(String id, bool accept, {required bool friend}) async {
    final client = CloudService.client;
    if (client == null) return;
    try {
      final params = friend
          ? <String, dynamic>{'p_request_id': id, 'p_accept': accept}
          : <String, dynamic>{'p_challenge_id': id, 'p_accept': accept};
      final result = await client.rpc(
          friend ? 'respond_to_friend_request' : 'respond_to_challenge',
          params: params);
      final data = result is Map
          ? Map<String, dynamic>.from(result)
          : <String, dynamic>{};
      if (data['ok'] != true) {
        if (mounted)
          setState(
              () => message = 'الطلب لم يعد متاحاً أو لا تملك صلاحية الرد.');
        return;
      }
      await load();
    } catch (e) {
      if (mounted) setState(() => message = 'تعذر تحديث الطلب. تحقق من حالة الحساب والاتصال.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = CloudService.currentUser;
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text('ساحة التنافس',
              style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          const Text('الترتيب والمواسم وتحديات الأصدقاء.',
              style: TextStyle(color: LughzTheme.muted)),
          if (message.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(message,
                    style: const TextStyle(
                        color: LughzTheme.gold, fontSize: 12, height: 1.5))),
          if (user == null) ...[
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(children: [
                  const Icon(Icons.emoji_events_outlined, size: 58, color: LughzTheme.gold),
                  const SizedBox(height: 10),
                  const Text('المنافسة تبدأ بحساب مجاني', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 7),
                  const Text('أنشئ حساباً لحفظ نتائجك، وظهور اسمك في الترتيب العالمي، وإرسال تحديات للأصدقاء. لا تحتاج إلى حساب للعب المراحل الفردية.', textAlign: TextAlign.center, style: TextStyle(color: LughzTheme.muted, height: 1.6)),
                  const SizedBox(height: 14),
                  FilledButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())), icon: const Icon(Icons.login), label: const Text('إنشاء حساب أو تسجيل الدخول')),
                ]),
              ),
            ),
          ] else ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: LughzTheme.mint.withOpacity(.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.badge_outlined, color: LughzTheme.mint),
                  ),
                  const SizedBox(width: 11),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('معرّف اللاعب', style: TextStyle(fontWeight: FontWeight.w900)),
                      const SizedBox(height: 3),
                      Text(user.id, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: LughzTheme.muted, fontSize: 10)),
                    ],
                  )),
                  IconButton(
                    tooltip: 'نسخ معرّف اللاعب',
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: user.id));
                      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم نسخ معرّف اللاعب. شاركه مع أصدقائك لإضافتك.')),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, color: LughzTheme.gold),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 6),
            _sectionTitle('الترتيب العالمي', Icons.emoji_events),
            if (leaderboard.isEmpty)
              const Card(
                  child: ListTile(
                      title: Text('لا توجد نتائج بعد'),
                      subtitle: Text(
                          'ستظهر النتائج بعد اعتماد أول مراحل اللاعبين على الخادم.')))
            else
              ...leaderboard.take(10).toList().asMap().entries.map((entry) {
                final row = entry.value;
                return Card(
                    child: ListTile(
                  leading: CircleAvatar(
                      backgroundColor: entry.key < 3
                          ? LughzTheme.gold.withOpacity(.2)
                          : LughzTheme.panel2,
                      child: Text('${entry.key + 1}')),
                  title: Text('${row['display_name'] ?? 'لاعب'}'),
                  subtitle: Text(
                      '${row['completed_levels'] ?? 0} مرحلة • ${row['total_stars'] ?? 0} نجمة'),
                  trailing: Text('${row['xp'] ?? 0} XP',
                      style: const TextStyle(
                          color: LughzTheme.gold, fontWeight: FontWeight.w900)),
                ));
              }),
            const SizedBox(height: 12),
            _sectionTitle('ترتيب الأصدقاء', Icons.people_alt),
            if (friendsLeaderboard.isEmpty)
              const Card(
                  child: ListTile(
                      title: Text('لا يوجد ترتيب للأصدقاء بعد'),
                      subtitle: Text('أرسل طلبات صداقة وانتظر قبولها لعرض ترتيبكم هنا.')))
            else
              ...friendsLeaderboard.asMap().entries.map((entry) {
                final row = entry.value;
                return Card(
                    child: ListTile(
                  leading: CircleAvatar(child: Text('${entry.key + 1}')),
                  title: Text('${row['display_name'] ?? 'لاعب'}'),
                  subtitle: Text('${row['completed_levels'] ?? 0} مرحلة • ${row['total_stars'] ?? 0} نجمة'),
                  trailing: Text('${row['xp'] ?? 0} XP',
                      style: const TextStyle(color: LughzTheme.gold, fontWeight: FontWeight.w900)),
                ));
              }),
            _sectionTitle('الأصدقاء والتحديات 1 ضد 1', Icons.group_add),
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(children: [
                      TextField(
                        controller: _opponentId,
                        decoration: const InputDecoration(
                            labelText: 'معرّف حساب الصديق (UUID)',
                            hintText: 'الصق المعرّف الذي أرسله لك صديقك'),
                      ),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                            child: OutlinedButton(
                                onPressed: sendFriendRequest,
                                child: const Text('طلب صداقة'))),
                        const SizedBox(width: 8),
                        Expanded(
                            child: FilledButton(
                                onPressed: sendChallenge,
                                child: const Text('إرسال تحدٍ'))),
                      ]),
                    ]))),
            _sectionTitle('طلبات الصداقة', Icons.people_alt_outlined),
            if (friends.isEmpty)
              const Card(
                  child: ListTile(title: Text('لا توجد طلبات أو أصدقاء')))
            else
              ...friends.map((f) {
                final incoming =
                    f['addressee_id'] == user.id && f['status'] == 'pending';
                return Card(
                    child: ListTile(
                  title: Text(incoming ? 'طلب صداقة وارد' : 'علاقة صداقة'),
                  subtitle: Text(
                      '${f['status']} • ${incoming ? f['requester_id'] : f['addressee_id']}'),
                  trailing: incoming
                      ? Wrap(children: [
                          IconButton(
                              onPressed: () => respond(f['id'].toString(), true,
                                  friend: true),
                              icon: const Icon(Icons.check,
                                  color: LughzTheme.mint)),
                          IconButton(
                              onPressed: () => respond(
                                  f['id'].toString(), false, friend: true),
                              icon: const Icon(Icons.close,
                                  color: LughzTheme.coral))
                        ])
                      : null,
                ));
              }),
            _sectionTitle('دعوات التحدي', Icons.bolt),
            if (challenges.isEmpty)
              const Card(child: ListTile(title: Text('لا توجد دعوات حالياً')))
            else
              ...challenges.map((c) {
                final incoming =
                    c['opponent_id'] == user.id && c['status'] == 'pending';
                return Card(
                    child: ListTile(
                  title: Text(incoming ? 'دعوة تحدٍ واردة' : 'دعوة تحدٍ مرسلة'),
                  subtitle: Text(
                      '${c['status']} • المرحلة ${c['level_id'] ?? 'غير محددة'}'),
                  trailing: incoming
                      ? Wrap(children: [
                          IconButton(
                              onPressed: () => respond(c['id'].toString(), true,
                                  friend: false),
                              icon: const Icon(Icons.check,
                                  color: LughzTheme.mint)),
                          IconButton(
                              onPressed: () => respond(
                                  c['id'].toString(), false, friend: false),
                              icon: const Icon(Icons.close,
                                  color: LughzTheme.coral))
                        ])
                      : c['status'] == 'accepted'
                          ? IconButton(
                              tooltip: 'بدء مباراة مباشرة',
                              onPressed: () => openLiveMatch(c['id'].toString()),
                              icon: const Icon(Icons.bolt_rounded, color: LughzTheme.gold))
                          : null,
                ));
              }),
            _sectionTitle('المواسم والفعاليات', Icons.calendar_month),
            if (seasons.isEmpty && events.isEmpty)
              const Card(
                  child: ListTile(
                      title: Text('لا توجد فعاليات منشورة حالياً'),
                      subtitle:
                          Text('يمكن نشرها لاحقاً من أدوات إدارة المحتوى.'))),
            ...seasons.map((s) => Card(
                child: ListTile(
                    leading: const Icon(Icons.workspace_premium,
                        color: LughzTheme.gold),
                    title: Text('${s['title']}'),
                    subtitle: Text('موسم ${s['code']}')))),
            ...events.map((e) => Card(
                child: ListTile(
                    leading: const Icon(Icons.event, color: LughzTheme.violet),
                    title: Text('${e['title']}'),
                    subtitle: Text('${e['description'] ?? ''}')))),
          ],
          if (loading)
            const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator())),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, IconData icon) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Row(children: [
          Icon(icon, color: LughzTheme.mint),
          const SizedBox(width: 8),
          Text(title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900))
        ]),
      );
}
