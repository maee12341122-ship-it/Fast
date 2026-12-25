import 'dart:async';
import 'package:flutter/material.dart';
import '../content.dart';
import '../models.dart';
import '../services/daily_service.dart';
import '../services/cloud_service.dart';
import '../services/progress_service.dart';
import '../services/sync_service.dart';
import '../services/in_app_notification_service.dart';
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
  PuzzleLevel? _dailyChallenge;
  final Set<String> _claimingDaily = <String>{};
  final Set<String> _claimingWeekly = <String>{};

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
      if (daily['day'] != null && daily['day'] != day && !loading) load();
    });
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  Future<void> load() async {
    if (!mounted) return;
    setState(() => loading = true);
    try {
      final values = await Future.wait<dynamic>([
        _progress.dailyState(),
        _progress.weeklyState(),
        _progress.completed(),
      ]);
      final loadedDaily = Map<String, dynamic>.from(values[0] as Map);
      final loadedCompleted = values[2] as Set<String>;
      final savedChallengeId = loadedDaily['challengeLevelId']?.toString();
      PuzzleLevel? selectedChallenge;
      if (savedChallengeId != null && savedChallengeId.isNotEmpty) {
        for (final level in levels) {
          if (level.id == savedChallengeId) {
            selectedChallenge = level;
            break;
          }
        }
      }
      final challenge = selectedChallenge ?? _todayChallenge(loadedCompleted);
      if (loadedDaily['challengeLevelId'] != challenge.id) {
        await _progress.saveDailyChallengeLevel(challenge.id);
        loadedDaily['challengeLevelId'] = challenge.id;
      }
      if (mounted) {
        setState(() {
          daily = loadedDaily;
          weekly = values[1] as Map<String, dynamic>;
          completed = loadedCompleted;
          _dailyChallenge = challenge;
          loading = false;
        });
      }
    } catch (error, stack) {
      debugPrint('MISSIONS LOAD ERROR: $error');
      debugPrintStack(stackTrace: stack);
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> claim(String code, int reward, {String? challengeLevelId}) async {
    if (!_claimingDaily.add(code)) return;
    if (mounted) setState(() {});
    var ok = false;
    try {
      // The local wallet and claim marker are persisted first. Do not wait for
      // Supabase before telling the player the reward has arrived.
      ok = await _progress.claimDailyMission(
        code,
        rewardXp: reward,
        challengeLevelId: challengeLevelId,
      );
      if (ok && mounted) {
        final updated = Map<String, dynamic>.from(daily);
        final claimed = (updated['claimed'] as List? ?? const [])
            .whereType<String>().toSet()
          ..add(code);
        updated['claimed'] = claimed.toList()..sort();
        setState(() => daily = updated);
        unawaited(InAppNotificationService.add(
          id: 'daily-reward:$code:${updated['day'] ?? DateTime.now().toIso8601String().substring(0, 10)}',
          title: 'استلمت مكافأة المهمة! 🎁',
          body: 'أضيفت $reward نقطة خبرة إلى رصيدك.',
          icon: '🎁',
          action: 'profile',
          actionLabel: 'عرض رصيدي',
        ));
        unawaited(SyncService().syncPending().then<void>((_) {}).catchError((error) {
          debugPrint('BACKGROUND DAILY REWARD SYNC ERROR: $error');
        }));
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? 'تم استلام $reward نقطة خبرة وإضافتها لرصيدك.'
            : 'أكمل المهمة أولاً أو سبق أن استلمت جائزتها.'),
      ));
    } catch (error, stack) {
      debugPrint('DAILY MISSION CLAIM ERROR: $error');
      debugPrintStack(stackTrace: stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر استلام المكافأة الآن. حاول مجدداً.')),
        );
      }
    } finally {
      _claimingDaily.remove(code);
      if (mounted) setState(() {});
    }
  }

  Future<void> claimWeekly(String code, int reward) async {
    if (!_claimingWeekly.add(code)) return;
    if (mounted) setState(() {});
    try {
      final ok = await _progress.claimWeeklyMission(code, rewardXp: reward);
      if (ok && mounted) {
        final updated = Map<String, dynamic>.from(weekly);
        final claimed = (updated['claimed'] as List? ?? const [])
            .whereType<String>().toSet()
          ..add(code);
        updated['claimed'] = claimed.toList()..sort();
        setState(() => weekly = updated);
        unawaited(InAppNotificationService.add(
          id: 'weekly-reward:$code:${updated['week'] ?? DateTime.now().toIso8601String().substring(0, 10)}',
          title: 'استلمت مكافأة الأسبوع! 🏅',
          body: 'أضيفت $reward نقطة خبرة إلى رصيدك الأسبوعي.',
          icon: '🏅',
          action: 'profile',
          actionLabel: 'عرض رصيدي',
        ));
        unawaited(SyncService().syncPending().then<void>((_) {}).catchError((error) {
          debugPrint('BACKGROUND WEEKLY REWARD SYNC ERROR: $error');
        }));
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? 'تم استلام $reward نقطة خبرة وإضافتها لرصيد الأسبوع.'
            : 'أكمل المهمة الأسبوعية أولاً أو سبق استلامها.'),
      ));
    } catch (error, stack) {
      debugPrint('WEEKLY MISSION CLAIM ERROR: $error');
      debugPrintStack(stackTrace: stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر استلام مكافأة الأسبوع الآن. حاول مجدداً.')),
        );
      }
    } finally {
      _claimingWeekly.remove(code);
      if (mounted) setState(() {});
    }
  }

  PuzzleLevel _todayChallenge([Set<String>? completedLevels]) {
    final progressIds = completedLevels ?? completed;
    // The daily challenge is intentionally harder than an ordinary stage.
    // Prefer unlocked stages with difficulty 3-5 so the bonus is earned by a
    // meaningful challenge rather than by repeating an easy level.
    final challengingLevels = levels.where(
      (level) => !level.isRemote && level.difficulty >= 3,
    ).toList();
    final eligible = challengingLevels
        .where((level) => isLevelUnlocked(level, progressIds))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    final pool = eligible.isNotEmpty
        ? eligible
        : (challengingLevels.isNotEmpty
            ? challengingLevels
            : levels.where((level) => !level.isRemote).toList());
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
    final claimed =
        (daily['claimed'] as List? ?? const []).cast<String>().toSet();
    final weeklySolved = weekly['solved'] as int? ?? 0;
    final weeklyNoHint = weekly['withoutHint'] as int? ?? 0;
    final weeklyClaimed =
        (weekly['claimed'] as List? ?? const []).cast<String>().toSet();
    final dailyCompletedIds =
        (daily['completedIds'] as List? ?? const []).cast<String>().toSet();
    final dailyChallengeClaimed = claimed.contains('daily_challenge');
    final dailyChallenge = _dailyChallenge ?? _todayChallenge();
    final dailyChallengeDone = dailyCompletedIds.contains(dailyChallenge.id);
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('مهمات اليوم',
              style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          const Text('أنجز أهدافاً يومية واكسب خبرة إضافية.',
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
          _dailyPuzzleCard(
            dailyChallenge,
            completedToday: dailyChallengeDone,
            rewardClaimed: dailyChallengeClaimed,
            rewardClaiming: _claimingDaily.contains('daily_challenge'),
            challengeReady: !loading && _dailyChallenge != null,
          ),
          const SizedBox(height: 18),
          if (loading)
            const Center(child: CircularProgressIndicator())
          else ...[
            _mission(Icons.extension_rounded, 'حل 3 ألغاز',
                'أكمل ثلاث مراحل اليوم', solved, 3, 30, 'solve_three', claimed,
                claiming: _claimingDaily),
            _mission(
                Icons.lightbulb_outline,
                'فكر دون مساعدة',
                'أكمل مرحلة دون استخدام تلميح',
                noHint,
                1,
                20,
                'no_hint',
                claimed,
                claiming: _claimingDaily),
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
                40,
                'solve_fifteen',
                weeklyClaimed,
                claiming: _claimingWeekly,
                onClaim: () => claimWeekly('solve_fifteen', 40)),
            _mission(
                Icons.center_focus_strong,
                'خمس مراحل دون تلميح',
                'حل خمس مراحل دون استخدام مساعدة',
                weeklyNoHint,
                5,
                30,
                'no_hint_five',
                weeklyClaimed,
                claiming: _claimingWeekly,
                onClaim: () => claimWeekly('no_hint_five', 30)),
          ],
          if (CloudService.currentUser == null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Row(children: [
                  const Icon(Icons.cloud_sync_outlined, color: LughzTheme.blue, size: 27),
                  const SizedBox(width: 11),
                  const Expanded(child: Text('أنجز مهامك اليومية، وسجّل الدخول عندما ترغب في منافسة اللاعبين وإضافة الأصدقاء.', style: TextStyle(color: LughzTheme.muted, fontSize: 12, height: 1.5))),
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
                      'ستظهر الفعاليات الجديدة هنا عند انطلاقها.'),
                  trailing: Icon(Icons.event_available_outlined))),
        ],
      ),
    );
  }

  Widget _dailyPuzzleCard(
    PuzzleLevel level, {
    required bool completedToday,
    required bool rewardClaimed,
    required bool rewardClaiming,
    required bool challengeReady,
  }) {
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
          const Expanded(child: Text('تحدي اليوم المتقدم', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
          Text(dayLabel, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ]),
        const SizedBox(height: 9),
        Row(children: [
          Text(level.emoji, style: const TextStyle(fontSize: 37)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(level.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
            const SizedBox(height: 4),
            Text('${level.type.label} • صعوبة ${level.difficulty}/5 (تحدٍّ متقدم)', style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ])),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          const Icon(Icons.workspace_premium_rounded, color: LughzTheme.gold, size: 19),
          const SizedBox(width: 6),
          const Expanded(child: Text('مكافأة التحدي: 60 نقطة خبرة XP', style: TextStyle(color: LughzTheme.gold, fontWeight: FontWeight.w900, fontSize: 12))),
          if (completedToday) const Text('مكتمل اليوم', style: TextStyle(color: LughzTheme.mint, fontSize: 11, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: !challengeReady || rewardClaimed || rewardClaiming
                ? null
                : completedToday
                    ? () => claim('daily_challenge', 60, challengeLevelId: level.id)
                    : () => _playDailyChallenge(level),
            icon: rewardClaiming
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(rewardClaimed
                    ? Icons.check_circle_rounded
                    : completedToday
                        ? Icons.card_giftcard_rounded
                        : Icons.play_arrow_rounded),
            label: Text(rewardClaiming
                ? 'جارٍ استلام المكافأة...'
                : rewardClaimed
                    ? 'تم استلام 60 XP'
                    : completedToday
                        ? 'استلم مكافأة اليوم'
                        : 'ابدأ تحدي اليوم'),
            style: FilledButton.styleFrom(
              backgroundColor: rewardClaimed ? Colors.white12 : LughzTheme.mint,
              foregroundColor: rewardClaimed ? Colors.white70 : const Color(0xFF102A31),
              minimumSize: const Size(double.infinity, 48),
            ),
          ),
        ),
        const SizedBox(height: 5),
        const Text('حل المرحلة المختارة اليوم لتحصل على المكافأة. إعادة حل المرحلة لا تمنح نقاط خبرة المرحلة مجدداً.',
            style: TextStyle(color: Colors.white60, fontSize: 10, height: 1.4)),
      ]),
    );
  }

  Widget _mission(IconData icon, String title, String desc, int value,
      int target, int reward, String code, Set<String> claimed,
      {VoidCallback? onClaim, Set<String>? claiming}) {
    final progress = (value / target).clamp(0.0, 1.0).toDouble();
    final isClaimed = claimed.contains(code);
    final ready = value >= target;
    final isClaiming = claiming?.contains(code) == true;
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
          if (ready)
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  isClaimed
                      ? 'أحسنت! أكملت المهمة واستلمت مكافأتها.'
                      : 'أحسنت! أكملت المهمة، ومكافأتك جاهزة للاستلام.',
                  style: const TextStyle(
                    color: LughzTheme.mint,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          Row(children: [
            Expanded(
              child: Text('المكافأة: $reward XP',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: LughzTheme.gold,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 132,
              height: 42,
              child: FilledButton.tonal(
                onPressed: ready && !isClaimed && !isClaiming
                    ? (onClaim ?? () => claim(code, reward))
                    : null,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  isClaiming
                      ? 'جارٍ الاستلام...'
                      : isClaimed
                          ? 'تم الاستلام'
                          : ready
                              ? 'استلام المكافأة'
                              : 'واصل اللعب',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
