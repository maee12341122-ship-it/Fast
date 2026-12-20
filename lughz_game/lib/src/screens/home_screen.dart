import 'package:flutter/material.dart';

import '../content.dart';
import '../models.dart';
import '../services/first_run_service.dart';
import '../services/progress_service.dart';
import '../services/in_app_notification_service.dart';
import '../theme.dart';
import 'competition_screen.dart';
import 'hard_mode_clock.dart';
import 'profile_screen.dart';
import 'puzzle_screen.dart';
import 'remote_puzzle_screen.dart';
import 'settings_screen.dart';
import 'world_atlas_widget.dart';
import 'world_detail_screen.dart';
import 'notifications_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ProgressService progress = ProgressService();

  Set<String> completed = {};
  int coins = 30;
  int xp = 0;
  int stars = 0;
  int streak = 0;
  int achievements = 0;
  int unreadNotifications = 0;
  Map<String, dynamic> daily = {};
  bool loading = true;

  @override
  void initState() {
    super.initState();
    refresh();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showFirstRunPrompt());
  }

  Future<void> _showFirstRunPrompt() async {
    bool shouldShow;
    try {
      shouldShow = await FirstRunService.shouldShowWelcomePrompt();
    } catch (error, stack) {
      debugPrint('WELCOME PROMPT STORAGE ERROR: $error');
      debugPrintStack(stackTrace: stack);
      return;
    }
    if (!shouldShow || !mounted) return;
    final restore = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        title: const Row(children: [
          Icon(Icons.waving_hand_rounded, color: LughzTheme.gold),
          SizedBox(width: 9),
          Expanded(child: Text('أهلاً بك في لُغز!')),
        ]),
        content: const Text(
          'هل لعبت لُغز من قبل؟ إذا كان لديك حساب سابق، سجّل بالبريد الإلكتروني نفسه ورمز التحقق لاستعادة تقدمك. ويمكنك اللعب الآن دون تسجيل.',
          style: TextStyle(height: 1.65),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('سأبدأ من جديد'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.restore_rounded),
            label: const Text('استعادة تقدمي'),
          ),
        ],
      ),
    );
    if (restore == null || !mounted) return;
    try {
      await FirstRunService.markWelcomePromptSeen();
    } catch (error, stack) {
      debugPrint('WELCOME PROMPT SAVE ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (restore == true && mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ProfileScreen()),
      );
      await refresh();
    }
  }

  Future<void> refresh() async {
    if (mounted) setState(() => loading = true);

    try {
      final values = await Future.wait<dynamic>([
        progress.completed(),
        progress.coins(),
        progress.xp(),
        progress.stars(),
        progress.streak(),
        progress.achievements(),
        progress.dailyState(),
        InAppNotificationService.unreadCount(),
      ]);
      if (!mounted) return;
      setState(() {
        completed = values[0] as Set<String>;
        coins = values[1] as int;
        xp = values[2] as int;
        stars = values[3] as int;
        streak = values[4] as int;
        achievements = (values[5] as Set<String>).length;
        daily = values[6] as Map<String, dynamic>;
        unreadNotifications = values[7] as int;
        loading = false;
      });
    } catch (error, stack) {
      // A damaged/temporarily unavailable local preference must not make the
      // first screen unusable. Keep safe defaults and let the player continue.
      debugPrint('HOME PROGRESS LOAD ERROR: $error');
      debugPrintStack(stackTrace: stack);
      if (!mounted) return;
      setState(() => loading = false);
    }
  }

  Future<void> _openWorld(WorldInfo world) async {
    final unlocked = isWorldUnlocked(world.id, completed);
    if (!unlocked) {
      final prerequisite = prerequisiteWorldId(world.id);
      final requiredWorld = prerequisite == null ? null : worldById(prerequisite);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(requiredWorld == null
              ? 'هذه الوجهة لم تُفتح بعد.'
              : 'أكمل ${countryNameForWorld(requiredWorld)} أولاً لفتح هذه الوجهة.'),
        ),
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => WorldDetailScreen(world: world)),
    );
    await refresh();
  }

  Future<void> _playNext() async {
    final next = nextPlayableLevel(completed);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => next.isRemote
            ? RemotePuzzleScreen(level: next)
            : PuzzleScreen(level: next),
      ),
    );
    await refresh();
  }

  PuzzleLevel _todayChallenge() {
    final eligible = levels
        .where((level) => !level.isRemote && isLevelUnlocked(level, completed))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    final pool = eligible.isEmpty
        ? levels.where((level) => !level.isRemote).toList()
        : eligible;
    final dayNumber = DateTime.now().difference(DateTime(2020, 1, 1)).inDays;
    return pool[dayNumber % pool.length];
  }

  Future<void> _playDailyChallenge() async {
    final level = _todayChallenge();
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PuzzleScreen(level: level)),
    );
    await refresh();
  }

  Future<void> _openCompetition() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('ساحة التنافس')),
          body: const CompetitionScreen(),
        ),
      ),
    );
    await refresh();
  }

  @override
  Widget build(BuildContext context) {
    final next = nextPlayableLevel(completed);
    final nextWorld = worldById(next.world) ?? worlds.first;
    final unlockedWorlds = worlds
        .where((world) => isWorldUnlocked(world.id, completed))
        .length;
    final visitedWorlds = worlds
        .where((world) => levelsForWorld(world.id)
            .any((level) => completed.contains(level.id)))
        .length;

    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: [
          _topBar(),
          const SizedBox(height: 18),
          _welcomeHero(next, nextWorld),
          const SizedBox(height: 20),
          _sectionHeading(
            'خريطة رحلتك',
            'اختر وجهتك التالية واكتشف عوالم جديدة',
            trailing: TextButton.icon(
              onPressed: _openFullAtlas,
              icon: const Icon(Icons.open_in_full_rounded, size: 16),
              label: const Text('كامل الخريطة'),
            ),
          ),
          WorldAtlasWidget(
            completedIds: completed,
            compact: true,
            height: 316,
            onWorldTap: _openWorld,
          ),
          const SizedBox(height: 12),
          _atlasLegend(visitedWorlds, unlockedWorlds),
          if (loading)
            const Padding(
              padding: EdgeInsets.only(top: 18),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: LughzTheme.panel.withOpacity(.72),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withOpacity(.06)),
            ),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome_rounded,
                    color: LughzTheme.gold, size: 19),
                const SizedBox(width: 9),
                const Expanded(
                  child: Text(
                    'كل ما تحتاجه في الأسفل: الرحلة، المهام، التنافس وحسابك.',
                    style: TextStyle(
                      color: LughzTheme.muted,
                      fontSize: 11,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openFullAtlas() async {
    // The bottom navigation keeps the full atlas as a dedicated section. A
    // pushed copy is also available from the home map without losing context.
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('أطلس لُغز')),
          body: _FullAtlasPage(completedIds: completed, onWorldTap: _openWorld),
        ),
      ),
    );
    await refresh();
  }

  Widget _topBar() => Row(children: [
        Builder(
          builder: (drawerContext) => IconButton(
            tooltip: 'القائمة الرئيسية',
            onPressed: () => Scaffold.of(drawerContext).openDrawer(),
            icon: const Icon(Icons.menu_rounded, color: LughzTheme.mint),
          ),
        ),
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: LughzTheme.mint.withOpacity(.15),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(Icons.psychology_alt_rounded,
              color: LughzTheme.mint, size: 28),
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('لُغز',
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
            Text('عالم من التفكير والاكتشاف',
                style: TextStyle(color: LughzTheme.muted, fontSize: 11)),
          ]),
        ),
        _coinPill(coins),
        const SizedBox(width: 3),
        IconButton(
          tooltip: 'الإشعارات',
          onPressed: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
            );
            await refresh();
          },
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              const Icon(Icons.notifications_active_rounded,
                  color: LughzTheme.blue),
              if (unreadNotifications > 0)
                Positioned(
                  top: -5,
                  right: -5,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                    decoration: const BoxDecoration(
                      color: LughzTheme.coral,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      unreadNotifications > 9 ? '9+' : '$unreadNotifications',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 8,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'الإعدادات',
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SettingsScreen()),
          ),
          icon: const Icon(Icons.settings_rounded, color: LughzTheme.gold),
        ),
      ]);

  Widget _welcomeHero(PuzzleLevel next, WorldInfo world) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF284C55), Color(0xFF243047), Color(0xFF1D203D)],
          ),
          border: Border.all(color: LughzTheme.mint.withOpacity(.30)),
          boxShadow: [
            BoxShadow(
              color: LughzTheme.mint.withOpacity(.08),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.public_rounded, color: LughzTheme.gold, size: 18),
            const SizedBox(width: 7),
            const Expanded(
              child: Text('مغامرتك العالمية تبدأ من هنا',
                  style: TextStyle(
                      color: LughzTheme.gold, fontWeight: FontWeight.w900)),
            ),
            _pill('HARD', LughzTheme.coral),
          ]),
          const SizedBox(height: 12),
          const Text('فكّر. اكتشف. سيطر على الألغاز.',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
          const SizedBox(height: 7),
          Text(
            'أنت في ${countryNameForWorld(world)} ${countryFlagForWorld(world)} • المرحلة ${next.number} من ${world.levelCount}.',
            style: const TextStyle(color: Colors.white70, height: 1.55),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _playNext,
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(completed.isEmpty ? 'ابدأ المغامرة' : 'تابع اللعب'),
                style: FilledButton.styleFrom(
                  backgroundColor: LughzTheme.mint,
                  foregroundColor: const Color(0xFF102A31),
                ),
              ),
            ),
            const SizedBox(width: 9),
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.08),
                borderRadius: BorderRadius.circular(16),
              ),
              child: IconButton(
                tooltip: 'حسابي',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ProfileScreen()),
                ),
                icon: const Icon(Icons.person_outline_rounded,
                    color: Colors.white),
              ),
            ),
          ]),
          const SizedBox(height: 15),
          Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: LinearProgressIndicator(
                  value: completed.length / levels.length,
                  minHeight: 7,
                  backgroundColor: Colors.white12,
                  color: LughzTheme.gold,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text('${(completed.length / levels.length * 100).round()}%',
                style: const TextStyle(
                    color: LughzTheme.gold, fontWeight: FontWeight.w900)),
          ]),
        ]),
      );

  Widget _statsGrid(int unlockedWorlds) => GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 9,
        crossAxisSpacing: 9,
        childAspectRatio: 2.25,
        children: [
          _statCard(Icons.bolt_rounded, '$xp', 'نقاط الخبرة', LughzTheme.gold),
          _statCard(Icons.star_rounded, '$stars', 'النجوم', LughzTheme.mint),
          _statCard(Icons.local_fire_department_rounded, '$streak', 'أيام متتالية', LughzTheme.coral),
          _statCard(Icons.flag_rounded, '$unlockedWorlds/20', 'عوالم مفتوحة', LughzTheme.violet),
        ],
      );

  Widget _statCard(IconData icon, String value, String label, Color color) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: LughzTheme.panel,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withOpacity(.20)),
        ),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withOpacity(.13),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 19),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: LughzTheme.muted, fontSize: 10)),
              ],
            ),
          ),
        ]),
      );

  Widget _sectionHeading(String title, String subtitle, {Widget? trailing}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 11),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 3),
              Text(subtitle,
                  style: const TextStyle(color: LughzTheme.muted, fontSize: 11)),
            ]),
          ),
          if (trailing != null) trailing,
        ]),
      );

  Widget _atlasLegend(int visited, int unlocked) => Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        runSpacing: 8,
        children: [
          _legendDot(LughzTheme.mint, 'متاح'),
          _legendDot(LughzTheme.violet, 'بدأتها'),
          _legendDot(LughzTheme.gold, 'مكتمل'),
          _legendDot(Colors.white54, 'مقفل'),
          Text('$visited/20 زرتها • $unlocked مفتوحة',
              style: const TextStyle(color: LughzTheme.muted, fontSize: 10)),
        ],
      );

  Widget _legendDot(Color color, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(color: LughzTheme.muted, fontSize: 10)),
      ]);

  Widget _visitedDestinations() {
    final visited = worlds.where((world) => levelsForWorld(world.id)
        .any((level) => completed.contains(level.id))).toList();
    if (visited.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: LughzTheme.panel,
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Row(children: [
          Icon(Icons.explore_outlined, color: LughzTheme.gold),
          SizedBox(width: 10),
          Expanded(child: Text('أول دولة تنتظرك! أكمل مرحلة لتظهر هنا وجهاتك التي زرتها.', style: TextStyle(color: LughzTheme.muted, fontSize: 12, height: 1.5))),
        ]),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionHeading('الدول التي زرتها', 'سجل رحلتك يظهر هنا مباشرة'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: visited.map((world) => ActionChip(
          avatar: Text(countryFlagForWorld(world)),
          label: Text(countryNameForWorld(world)),
          onPressed: () => _openWorld(world),
          backgroundColor: LughzTheme.panel,
          side: BorderSide(color: world.color.withOpacity(.35)),
        )).toList(),
      ),
    ]);
  }

  Widget _achievementQuickCard() => InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ProfileScreen()),
        ),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: LughzTheme.panel,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: LughzTheme.gold.withOpacity(.2)),
          ),
          child: Row(children: [
            const Icon(Icons.military_tech_rounded, color: LughzTheme.gold, size: 25),
            const SizedBox(width: 10),
            const Expanded(child: Text('إنجازاتك وأوسمتك', style: TextStyle(fontWeight: FontWeight.w800))),
            Text('$achievements', style: const TextStyle(color: LughzTheme.gold, fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(width: 5),
            const Icon(Icons.chevron_left_rounded, color: LughzTheme.muted),
          ]),
        ),
      );

  Widget _dailyChallengeCard(int solved) => Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: LughzTheme.panel,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: LughzTheme.gold.withOpacity(.22)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.today_rounded, color: LughzTheme.gold),
            const SizedBox(width: 8),
            const Expanded(child: Text('تحدي اليوم', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
            _pill('$solved/3', LughzTheme.gold),
          ]),
          const SizedBox(height: 7),
          const Text('حل ثلاث مراحل اليوم، واجمع نقاط الخبرة والعملات، وحافظ على سلسلة انتصاراتك.',
              style: TextStyle(color: LughzTheme.muted, fontSize: 12, height: 1.5)),
          const SizedBox(height: 11),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: LinearProgressIndicator(
              value: (solved / 3).clamp(0, 1).toDouble(),
              minHeight: 6,
              backgroundColor: Colors.white10,
              color: LughzTheme.gold,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _playDailyChallenge,
              icon: const Icon(Icons.bolt_rounded),
              label: const Text('ابدأ تحدي اليوم'),
            ),
          ),
        ]),
      );

  Widget _competitionCard() => InkWell(
        onTap: _openCompetition,
        borderRadius: BorderRadius.circular(22),
        child: Ink(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              colors: [Color(0xFF45376E), Color(0xFF242B4C)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            border: Border.all(color: LughzTheme.violet.withOpacity(.42)),
          ),
          child: Row(children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: LughzTheme.gold.withOpacity(.14),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.emoji_events_rounded, color: LughzTheme.gold, size: 27),
            ),
            const SizedBox(width: 12),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ساحة المنافسة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              SizedBox(height: 4),
              Text('الترتيب العالمي • الأصدقاء • المواسم والتحديات', style: TextStyle(color: Colors.white70, fontSize: 11, height: 1.4)),
            ])),
            const Icon(Icons.chevron_left_rounded, color: Colors.white70),
          ]),
        ),
      );

  Widget _modeGrid() => Wrap(
        spacing: 7,
        runSpacing: 7,
        children: PuzzleType.values.map((type) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: LughzTheme.panel,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: Colors.white.withOpacity(.06)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(type.icon, style: const TextStyle(fontSize: 15)),
            const SizedBox(width: 6),
            Text(type.label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
          ]),
        )).toList(),
      );

  Widget _nextDestinationCard(PuzzleLevel next, WorldInfo world) => InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: _playNext,
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: LughzTheme.panel,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: world.color.withOpacity(.35)),
          ),
          child: Row(children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: world.color.withOpacity(.15),
                borderRadius: BorderRadius.circular(17),
              ),
              alignment: Alignment.center,
              child: Text(countryFlagForWorld(world), style: const TextStyle(fontSize: 29)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${countryNameForWorld(world)} • ${world.name}', style: const TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text('المرحلة ${next.number} • ${next.type.label} • الصعوبة ${next.difficulty}/5', style: const TextStyle(color: LughzTheme.muted, fontSize: 11)),
            ])),
            const Icon(Icons.play_circle_fill_rounded, size: 32, color: LughzTheme.mint),
          ]),
        ),
      );

  Widget _pill(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: color.withOpacity(.14),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: color.withOpacity(.28)),
        ),
        child: Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w900)),
      );

  Widget _coinPill(int value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: LughzTheme.gold.withOpacity(.13),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.monetization_on_rounded, color: LughzTheme.gold, size: 18),
          const SizedBox(width: 5),
          Text('$value', style: const TextStyle(color: LughzTheme.gold, fontWeight: FontWeight.w900)),
        ]),
      );
}

class _FullAtlasPage extends StatelessWidget {
  const _FullAtlasPage({required this.completedIds, required this.onWorldTap});

  final Set<String> completedIds;
  final ValueChanged<WorldInfo> onWorldTap;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
        children: [
          Text('${completedIds.length}/${levels.length} مرحلة مكتملة',
              style: const TextStyle(color: LughzTheme.mint, fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          WorldAtlasWidget(
            completedIds: completedIds,
            onWorldTap: onWorldTap,
            height: 660,
            compact: false,
          ),
          const SizedBox(height: 13),
          const Text('كل علامة تمثل وجهة في الرحلة. افتح الدول المتاحة وتعرّف على مراحلها وأنماط ألغازها.',
              style: TextStyle(color: LughzTheme.muted, height: 1.6)),
        ],
      );
}
