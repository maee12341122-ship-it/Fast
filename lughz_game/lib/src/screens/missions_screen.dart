import 'dart:async';
import 'package:flutter/material.dart';
import '../content.dart';
import '../models.dart';
import '../services/daily_service.dart';
import '../services/cloud_service.dart';
import '../services/progress_service.dart';
import '../services/sync_service.dart';
import '../theme.dart';
import 'profile_screen.dart';
import 'puzzle_screen.dart';
import 'remote_puzzle_screen.dart';

class MissionsScreen extends StatefulWidget {
  const MissionsScreen({super.key});
  @override
  State<MissionsScreen> createState() => _MissionsScreenState();
}

class _MissionsScreenState extends State<MissionsScreen> {
  final _progress = ProgressService();
  late Timer timer;
  Duration remaining = DailyService.remaining();
  Map<String, dynamic> daily = {};
  Map<String, dynamic> weekly = {};
  Set<String> completed = {};
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => remaining = DailyService.remaining());
      final today = DateTime.now();
      final day =
          '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
      if (daily['day'] != null && daily['day'] != day) load();
    });
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final values = await Future.wait<dynamic>([
        _progress.dailyState(),
        _progress.weeklyState(),
        _progress.completed(),
      ]);
      if (mounted) {
        setState(() {
          daily = values[0] as Map<String, dynamic>;
          weekly = values[1] as Map<String, dynamic>;
          completed = values[2] as Set<String>;
          loading = false;
        });
      }
    } catch (error, stack) {
      debugPrint('MISSIONS LOAD ERROR: $error');
      debugPrintStack(stackTrace: stack);
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> claim(String code, int reward) async {
    final ok = await _progress.claimDailyMission(code, rewardCoins: reward);
    try {
      await SyncService().syncPending();
    } catch (_) {/* The local claim remains available offline. */}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? 'تم استلام $reward عملة و${reward * 2} XP.'
          : 'أكمل المهمة أولاً أو سبق أن استلمت جائزتها.'),
    ));
    await load();
  }

  Future<void> claimWeekly(String code, int reward) async {
    final ok = await _progress.claimWeeklyMission(code, rewardCoins: reward);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? 'تم استلام مكافأة الأسبوع: $reward عملة.'
          : 'أكمل المهمة الأسبوعية أولاً أو سبق استلامها.'),
    ));
    await load();
  }

  PuzzleLevel _todayChallenge() {
    final eligible = levels
        .where((level) => !level.isRemote && isLevelUnlocked(level, completed))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    final pool = eligible.isEmpty ? levels.where((l) => !l.isRemote).toList() : eligible;
    // An empty pool used to throw (modulo by zero) and turn the tab grey.
    if (pool.isEmpty) return nextPlayableLevel(completed);
    final dayNumber = DateTime.now().difference(DateTime(2020, 1, 1)).inDays;
    return pool[dayNumber % pool.length];
  }

  Future<void> _playDailyChallenge(PuzzleLevel level) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => level.isRemote
            ? RemotePuzzleScreen(level: level)
            : PuzzleScreen(level: level),
      ),
    );
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final solved = daily['solved'] as int? ?? 0;
    final noHint = daily['withoutHint'] as int? ?? 0;
    final earned = daily['coinsEarned'] as int? ?? 0;
    final claimed =
        (daily['claimed'] as List? ?? const []).cast<String>().toSet();
    final weeklySolved = weekly['solved'] as int? ?? 0;
    final weeklyNoHint = weekly['withoutHint'] as int? ?? 0;
    final weeklyEarned = weekly['coinsEarned'] as int? ?? 0;
    final weeklyClaimed =
        (weekly['claimed'] as List? ?? const []).cast<String>().toSet();
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('مهمات اليوم',
              style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          const Text('أنجز أهدافاً يومية واجمع عملات وخبرة إضافية.',
              style: TextStyle(color: LughzTheme.muted)),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(23),
                gradient: const LinearGradient(
                    colors: [Color(0xFF5B3E68), Color(0xFF283541)])),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('⏳ يتجدد التحدي بعد',
                  style: TextStyle(
                      color: LughzTheme.gold, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(DailyService.format(remaining),
                  style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2)),
              const Text('يعتمد التوقيت على ساعة جهازك.',
                  style: TextStyle(color: Colors.white70, fontSize: 11)),
            ]),
          ),
          const SizedBox(height: 14),
          _dailyPuzzleCard(_todayChallenge()),
          const SizedBox(height: 18),
          if (loading)
            const Center(child: CircularProgressIndicator())
          else ...[
            _mission(Icons.extension_rounded, 'حل 3 ألغاز',
                'أكمل ثلاث مراحل اليوم', solved, 3, 8, 'solve_three', claimed),
            _mission(
                Icons.lightbulb_outline,
                'فكر دون مساعدة',
                'أكمل مرحلة دون استخدام تلميح',
                noHint,
                1,
                6,
                'no_hint',
                claimed),
            _mission(
                Icons.monetization_on_outlined,
                'اجمع 10 عملات',
                'اجمع العملات من حل المراحل',
                earned,
                10,
                6,
                'earn_coins',
                claimed),
            const SizedBox(height: 18),
            const Text('مهمات الأسبوع',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            _mission(
                Icons.calendar_view_week,
                'حل 15 لغزاً',
                'أكمل 15 مرحلة خلال الأسبوع',
                weeklySolved,
                15,
                20,
                'solve_fifteen',
                weeklyClaimed,
                onClaim: () => claimWeekly('solve_fifteen', 20)),
            _mission(
                Icons.center_focus_strong,
                'خمس مراحل دون تلميح',
                'حل خمس مراحل دون استخدام مساعدة',
                weeklyNoHint,
                5,
                15,
                'no_hint_five',
                weeklyClaimed,
                onClaim: () => claimWeekly('no_hint_five', 15)),
            _mission(
                Icons.savings_outlined,
                'اجمع 100 عملة',
                'اجمع 100 عملة من اللعب خلال الأسبوع',
                weeklyEarned,
                100,
                15,
                'earn_hundred',
                weeklyClaimed,
                onClaim: () => claimWeekly('earn_hundred', 15)),
          ],
          if (CloudService.currentUser == null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Row(children: [
                  const Icon(Icons.cloud_sync_outlined, color: LughzTheme.blue, size: 27),
                  const SizedBox(width: 11),
                  const Expanded(child: Text('المهمات اليومية تعمل دون حساب. سجّل بالبريد لمزامنة تقدمك والدخول إلى المنافسات العالمية والأصدقاء.', style: TextStyle(color: LughzTheme.muted, fontSize: 12, height: 1.5))),
                  TextButton(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
                    child: const Text('دخول'),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 14),
          const Text('المواسم والمنافسات',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          const Card(
              child: ListTile(
                  leading: Text('🌐', style: TextStyle(fontSize: 27)),
                  title: Text('المنافسات العالمية والأصدقاء'),
                  subtitle: Text(
                      'من ساحة التنافس يمكنك متابعة الترتيب العالمي وترتيب الأصدقاء وإرسال تحديات 1 ضد 1.'))),
          const Card(
              child: ListTile(
                  leading: Text('🏅', style: TextStyle(fontSize: 27)),
                  title: Text('المواسم والفعاليات'),
                  subtitle: Text(
                      'تظهر الفعاليات المنشورة من الخادم عند تفعيلها من إدارة اللعبة.'),
                  trailing: Icon(Icons.event_available_outlined))),
        ],
      ),
    );
  }

  Widget _dailyPuzzleCard(PuzzleLevel level) {
    final day = DateTime.now();
    final dayLabel = '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF254E5B), Color(0xFF25294A)],
        ),
        border: Border.all(color: LughzTheme.mint.withOpacity(.30)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.bolt_rounded, color: LughzTheme.gold),
          const SizedBox(width: 8),
          const Expanded(child: Text('لغز اليوم', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
          Text(dayLabel, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ]),
        const SizedBox(height: 9),
        Row(children: [
          Text(level.emoji, style: const TextStyle(fontSize: 37)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(level.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
            const SizedBox(height: 4),
            Text('${level.type.label} • صعوبة ${level.difficulty}/5', style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ])),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => _playDailyChallenge(level),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('ابدأ لغز اليوم'),
            style: FilledButton.styleFrom(backgroundColor: LughzTheme.mint, foregroundColor: const Color(0xFF102A31)),
          ),
        ),
        const SizedBox(height: 5),
        const Text('يتغير اللغز يومياً. إذا أعدت حل مرحلة مكتملة، فلن تُحتسب مكافأة المرحلة مرتين.',
            style: TextStyle(color: Colors.white60, fontSize: 10, height: 1.4)),
      ]),
    );
  }

  Widget _mission(IconData icon, String title, String desc, int value,
      int target, int reward, String code, Set<String> claimed,
      {VoidCallback? onClaim}) {
    final progress = (value / target).clamp(0.0, 1.0).toDouble();
    final isClaimed = claimed.contains(code);
    final ready = value >= target;
    final color = code == 'solve_three'
        ? LughzTheme.mint
        : code == 'no_hint'
            ? LughzTheme.gold
            : LughzTheme.coral;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(children: [
          Row(children: [
            CircleAvatar(
                backgroundColor: color.withOpacity(.15),
                child: Icon(icon, color: color)),
            const SizedBox(width: 13),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title,
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                  Text(desc,
                      style: const TextStyle(
                          color: LughzTheme.muted, fontSize: 12)),
                ])),
            Text('$value / $target',
                style: const TextStyle(color: LughzTheme.muted, fontSize: 12)),
          ]),
          const SizedBox(height: 11),
          LinearProgressIndicator(
              value: progress, backgroundColor: Colors.white10, color: color),
          const SizedBox(height: 9),
          Row(children: [
            Text('المكافأة: $reward عملة',
                style: const TextStyle(
                    color: LughzTheme.gold,
                    fontSize: 12,
                    fontWeight: FontWeight.bold)),
            const Spacer(),
            SizedBox(
                height: 34,
                child: FilledButton.tonal(
                  onPressed: ready && !isClaimed
                      ? (onClaim ?? () => claim(code, reward))
                      : null,
                  child: Text(isClaimed
                      ? 'تم الاستلام'
                      : ready
                          ? 'استلام'
                          : 'تابع اللعب'),
                )),
          ]),
        ]),
      ),
    );
  }
}
