import 'package:flutter/material.dart';

import '../services/cloud_service.dart';
import '../services/in_app_notification_service.dart';
import '../theme.dart';
import 'competition_screen.dart';
import 'journey_screen.dart';
import 'missions_screen.dart';
import 'profile_screen.dart';

/// Interactive inbox for local encouragement and cloud friend/challenge items.
/// Local messages work for guest players and do not require a database change.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> localNotifications = [];
  List<Map<String, dynamic>> friendRequests = [];
  List<Map<String, dynamic>> challengeInvites = [];
  bool loading = false;
  String message = '';
  String? busyRequest;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (mounted) {
      setState(() {
        loading = true;
        message = '';
      });
    }

    final local = await InAppNotificationService.all();
    await InAppNotificationService.unreadCount();
    if (!mounted) return;
    setState(() => localNotifications = local);

    final client = CloudService.client;
    final userId = CloudService.currentUser?.id;
    if (client == null || userId == null) {
      if (mounted) {
        setState(() {
          friendRequests = [];
          challengeInvites = [];
          message = local.isEmpty
              ? 'اللعب الفردي متاح دون حساب. ستظهر رسائل التشجيع هنا أثناء تقدمك.'
              : '';
          loading = false;
        });
      }
      return;
    }

    try {
      final results = await Future.wait([
        client
            .from('friendships')
            .select('id,requester_id,created_at,status')
            .eq('addressee_id', userId)
            .eq('status', 'pending')
            .order('created_at', ascending: false),
        client
            .from('player_challenges')
            .select('id,challenger_id,level_id,created_at,status')
            .eq('opponent_id', userId)
            .eq('status', 'pending')
            .order('created_at', ascending: false),
      ]);
      if (!mounted) return;
      setState(() {
        friendRequests = (results[0] as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
        challengeInvites = (results[1] as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
      });
    } catch (_) {
      if (mounted) {
        setState(() => message =
            'تعذر تحميل طلبات الأصدقاء الآن. رسائل التشجيع المحفوظة ما زالت متاحة.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _markAllRead() async {
    await InAppNotificationService.markAllRead();
    await load();
  }

  Future<void> _openLocal(Map<String, dynamic> item) async {
    final id = item['id']?.toString() ?? '';
    await InAppNotificationService.markRead(id);
    if (mounted) {
      setState(() {
        for (final notification in localNotifications) {
          if (notification['id'] == id) notification['read'] = true;
        }
      });
    }

    if (!mounted) return;
    final action = item['action']?.toString() ?? 'journey';
    Widget? destination;
    switch (action) {
      case 'missions':
        destination = const MissionsScreen();
        break;
      case 'competition':
        destination = const CompetitionScreen();
        break;
      case 'profile':
        destination = const ProfileScreen();
        break;
      case 'journey':
      default:
        destination = const JourneyScreen();
        break;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => destination!),
    );
    await load();
  }

  Future<void> _respond(
    Map<String, dynamic> item, {
    required bool friend,
    required bool accept,
  }) async {
    final client = CloudService.client;
    if (client == null) return;
    final id = item['id']?.toString();
    if (id == null || id.isEmpty || busyRequest != null) return;
    setState(() {
      busyRequest = id;
      message = '';
    });
    try {
      final result = await client.rpc(
        friend ? 'respond_to_friend_request' : 'respond_to_challenge',
        params: friend
            ? {'p_request_id': id, 'p_accept': accept}
            : {'p_challenge_id': id, 'p_accept': accept},
      );
      final data = result is Map
          ? Map<String, dynamic>.from(result)
          : <String, dynamic>{};
      if (data['ok'] != true) {
        if (mounted) {
          setState(() => message =
              'تعذر تحديث الطلب؛ ربما تمت معالجته من جهاز آخر. حدّث القائمة.');
        }
        return;
      }
      await load();
      if (mounted) {
        setState(() => message = accept ? 'تم قبول الطلب بنجاح.' : 'تم رفض الطلب.');
      }
    } catch (_) {
      if (mounted) setState(() => message = 'لم يتم تحديث الطلب. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => busyRequest = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSignedIn = CloudService.currentUser != null;
    final unread = localNotifications.where((item) => item['read'] != true).length;
    final total = localNotifications.length + friendRequests.length + challengeInvites.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('الإشعارات'),
        actions: [
          if (unread > 0)
            TextButton.icon(
              onPressed: _markAllRead,
              icon: const Icon(Icons.done_all_rounded, size: 18),
              label: const Text('قراءة الكل'),
            ),
          IconButton(
            tooltip: 'تحديث',
            onPressed: loading ? null : load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: const LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [Color(0xFF3E376D), Color(0xFF1C2941), Color(0xFF183C43)],
                ),
                border: Border.all(color: LughzTheme.mint.withOpacity(.23)),
                boxShadow: [
                  BoxShadow(
                    color: LughzTheme.violet.withOpacity(.13),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(.10),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.notifications_active_rounded,
                        color: LughzTheme.gold, size: 26),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('رسائلك في لُغز',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                        const SizedBox(height: 4),
                        Text(
                          unread > 0
                              ? 'لديك $unread رسائل جديدة. كل إنجاز يستحق الاحتفال!'
                              : 'تابع إنجازاتك ودعوات اللعب من مكان واحد.',
                          style: const TextStyle(color: Colors.white70, fontSize: 11, height: 1.45),
                        ),
                      ],
                    ),
                  ),
                  Text('$total',
                      style: const TextStyle(color: LughzTheme.gold, fontSize: 25, fontWeight: FontWeight.w900)),
                ],
              ),
            ),
            if (message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(message,
                    style: const TextStyle(color: LughzTheme.muted, height: 1.5)),
              ),
            _sectionTitle('رسائل تشجيعك', Icons.auto_awesome_rounded),
            if (localNotifications.isEmpty)
              _emptyCard(
                Icons.waving_hand_rounded,
                'إنجازك القادم سيظهر هنا',
                'أكمل مرحلة وستصلك رسالة تشجيعية مع مكافأتك.',
              ),
            ...localNotifications.map(_localCard),
            if (isSignedIn) ...[
              _sectionTitle('طلبات الصداقة', Icons.group_add_rounded),
              if (friendRequests.isEmpty)
                _emptyCard(Icons.people_outline_rounded,
                    'لا توجد طلبات صداقة جديدة', 'ستظهر هنا عندما يرسل لك لاعب طلباً.'),
              ...friendRequests.map((item) => _requestCard(
                    item,
                    friend: true,
                    title: 'طلب صداقة جديد',
                    subtitle: 'هناك لاعب يريد إضافتك إلى قائمة أصدقائه.',
                  )),
              _sectionTitle('دعوات التحدي', Icons.bolt_rounded),
              if (challengeInvites.isEmpty)
                _emptyCard(Icons.sports_esports_outlined,
                    'لا توجد دعوات تحدٍ جديدة', 'استعد للمنافسة عندما تصلك دعوة.'),
              ...challengeInvites.map((item) => _requestCard(
                    item,
                    friend: false,
                    title: 'دعوة للمنافسة',
                    subtitle: 'تحدٍ جديد بانتظارك • المرحلة ${item['level_id'] ?? 'غير محددة'}',
                  )),
            ] else ...[
              _sectionTitle('المنافسات', Icons.emoji_events_outlined),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.login_rounded, color: LughzTheme.mint),
                  title: const Text('اربط حسابك لاستقبال الدعوات'),
                  subtitle: const Text('اللعب الفردي ورسائل التشجيع متاحة دون تسجيل.'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ProfileScreen()),
                  ),
                ),
              ),
            ],
            if (loading)
              const Padding(
                padding: EdgeInsets.all(22),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }

  Widget _localCard(Map<String, dynamic> item) {
    final isRead = item['read'] == true;
    final icon = item['icon']?.toString() ?? '✨';
    final id = item['id']?.toString() ?? '';
    final actionLabel = item['actionLabel']?.toString() ?? 'افتح';
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: LughzTheme.panel,
        borderRadius: BorderRadius.circular(19),
        child: InkWell(
          onTap: () => _openLocal(item),
          borderRadius: BorderRadius.circular(19),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(19),
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: isRead
                    ? [LughzTheme.panel, LughzTheme.panel]
                    : [const Color(0xFF28375A), const Color(0xFF1B3041)],
              ),
              border: Border.all(
                color: isRead
                    ? Colors.white.withOpacity(.05)
                    : LughzTheme.mint.withOpacity(.22),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: LughzTheme.gold.withOpacity(.13),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Text(icon, style: const TextStyle(fontSize: 22)),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item['title']?.toString() ?? 'رسالة من لُغز',
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                            ),
                          ),
                          if (!isRead)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: LughzTheme.coral.withOpacity(.16),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Text('جديد', style: TextStyle(color: LughzTheme.coral, fontSize: 9, fontWeight: FontWeight.w900)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        item['body']?.toString() ?? '',
                        style: const TextStyle(color: LughzTheme.muted, fontSize: 11, height: 1.5),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: () => _openLocal(item),
                            icon: const Icon(Icons.arrow_back_rounded, size: 15),
                            label: Text(actionLabel),
                            style: TextButton.styleFrom(
                              foregroundColor: LughzTheme.mint,
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                          const Spacer(),
                          if (id.isNotEmpty)
                            Text(
                              _timeLabel(item['createdAt']?.toString()),
                              style: const TextStyle(color: LughzTheme.muted, fontSize: 9),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _timeLabel(String? raw) {
    if (raw == null) return '';
    final date = DateTime.tryParse(raw)?.toLocal();
    if (date == null) return '';
    final elapsed = DateTime.now().difference(date);
    if (elapsed.inMinutes < 1) return 'الآن';
    if (elapsed.inHours < 1) return 'قبل ${elapsed.inMinutes} د';
    if (elapsed.inDays < 1) return 'قبل ${elapsed.inHours} س';
    return 'قبل ${elapsed.inDays} يوم';
  }

  Widget _requestCard(
    Map<String, dynamic> item, {
    required bool friend,
    required String title,
    required String subtitle,
  }) {
    final id = item['id']?.toString();
    final busy = id != null && id == busyRequest;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
        child: Column(
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: LughzTheme.mint.withOpacity(.13),
                child: Icon(
                  friend ? Icons.person_add_alt_1 : Icons.emoji_events,
                  color: friend ? LughzTheme.mint : LughzTheme.gold,
                ),
              ),
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(subtitle,
                  style: const TextStyle(color: LughzTheme.muted, fontSize: 11)),
            ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy || busyRequest != null
                        ? null
                        : () => _respond(item, friend: friend, accept: false),
                    child: const Text('رفض'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _gradientButton(
                    label: 'قبول',
                    icon: Icons.check_rounded,
                    loading: busy,
                    onTap: busy || busyRequest != null
                        ? null
                        : () => _respond(item, friend: friend, accept: true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, IconData icon) => Padding(
        padding: const EdgeInsets.only(top: 19, bottom: 9),
        child: Row(
          children: [
            Icon(icon, color: LughzTheme.mint, size: 19),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          ],
        ),
      );

  Widget _emptyCard(IconData icon, String title, String body) => Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: LughzTheme.panel.withOpacity(.8),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: Colors.white.withOpacity(.05)),
        ),
        child: Row(
          children: [
            Icon(icon, color: LughzTheme.muted, size: 23),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                  const SizedBox(height: 3),
                  Text(body, style: const TextStyle(color: LughzTheme.muted, fontSize: 11, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _gradientButton({
    required String label,
    required IconData icon,
    required VoidCallback? onTap,
    bool loading = false,
  }) => Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Ink(
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: onTap == null
                  ? const LinearGradient(colors: [LughzTheme.panel2, LughzTheme.panel2])
                  : const LinearGradient(colors: [LughzTheme.mint, Color(0xFF56B7E8)]),
              boxShadow: onTap == null
                  ? const []
                  : [BoxShadow(color: LughzTheme.mint.withOpacity(.16), blurRadius: 12, offset: const Offset(0, 5))],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (loading)
                  const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                else
                  Icon(icon, size: 17, color: const Color(0xFF102A31)),
                const SizedBox(width: 6),
                Text(label, style: const TextStyle(color: Color(0xFF102A31), fontWeight: FontWeight.w900)),
              ],
            ),
          ),
        ),
      );
}
