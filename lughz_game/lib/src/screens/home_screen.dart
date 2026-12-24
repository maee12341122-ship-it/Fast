import 'package:flutter/material.dart';

import '../content.dart';
import '../models.dart';
import '../services/progress_service.dart';
import '../services/cloud_service.dart';
import '../services/level_session_service.dart';
import '../services/in_app_notification_service.dart';
import '../theme.dart';
import 'puzzle_screen.dart';
import 'remote_puzzle_screen.dart';
import 'settings_screen.dart';
import 'world_atlas_widget.dart';
import 'world_detail_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ProgressService progress = ProgressService();

  Set<String> completed = {};
  int coins = 0;
  int xp = 0;
  bool loading = true;
  String? _activeLevelId;

  @override
  void initState() {
    super.initState();
    CloudService.progressRevisionNotifier.addListener(_refreshAfterSync);
    refresh();
  }

  void _refreshAfterSync() {
    if (mounted) refresh();
  }

  @override
  void dispose() {
    CloudService.progressRevisionNotifier.removeListener(_refreshAfterSync);
    super.dispose();
  }

  Future<void> refresh() async {
    if (mounted) setState(() => loading = true);
    try {
      final values = await Future.wait<dynamic>([
        progress.completed(),
        progress.coins(),
        progress.xp(),
        InAppNotificationService.unreadCount(),
        LevelSessionService.instance.activeLevelId(),
      ]);
      if (!mounted) return;
      setState(() {
        completed = values[0] as Set<String>;
        coins = values[1] as int;
        xp = values[2] as int;
        _activeLevelId = values[4] as String?;
        loading = false;
      });
    } catch (error, stack) {
      // A storage/notification error must never leave the home tab blank.
      debugPrint('HOME REFRESH ERROR: $error');
      debugPrintStack(stackTrace: stack);
      if (mounted) setState(() => loading = false);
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

  PuzzleLevel _nextToPlay() {
    final activeId = _activeLevelId;
    if (activeId != null && !completed.contains(activeId)) {
      final active = levelById(activeId);
      if (active != null && isLevelUnlocked(active, completed)) return active;
    }
    return nextPlayableLevel(completed);
  }

  Future<void> _playNext() async {
    final next = _nextToPlay();
    await LevelSessionService.instance.activate(next.id);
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

  @override
  Widget build(BuildContext context) {
    final next = _nextToPlay();
    final hasSavedSession =
        _activeLevelId == next.id && !completed.contains(next.id);
    final nextWorld = worldById(next.world) ??
        (worlds.isNotEmpty ? worlds.first : fallbackWorld);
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
          _welcomeHero(next, nextWorld, hasSavedSession),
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

  Widget _topBar() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Builder(
                builder: (drawerContext) => IconButton(
                  tooltip: 'القائمة الرئيسية',
                  onPressed: () => Scaffold.of(drawerContext).openDrawer(),
                  icon: const Icon(Icons.menu_rounded, color: LughzTheme.mint),
                ),
              ),
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: LughzTheme.mint.withOpacity(.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.psychology_alt_rounded,
                    color: LughzTheme.mint, size: 26),
              ),
              const SizedBox(width: 9),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('لُغز',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w900)),
                    Text('عالم من التفكير والاكتشاف',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: LughzTheme.muted, fontSize: 10.5)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'دليل الاستخدام والتعريفات',
                onPressed: _showQuickGuide,
                icon: const Icon(Icons.help_outline_rounded,
                    color: LughzTheme.gold),
              ),
              ValueListenableBuilder<int>(
                valueListenable: InAppNotificationService.unreadCountNotifier,
                builder: (context, unreadNotifications, _) => IconButton(
                  tooltip: 'الإشعارات',
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const NotificationsScreen()),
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
                            constraints: const BoxConstraints(
                                minWidth: 16, minHeight: 16),
                            decoration: const BoxDecoration(
                              color: LughzTheme.coral,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              unreadNotifications > 9
                                  ? '9+'
                                  : '$unreadNotifications',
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
              ),
              IconButton(
                tooltip: 'الإعدادات',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                ),
                icon: const Icon(Icons.settings_rounded,
                    color: LughzTheme.muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _resourcePill(
                  label: 'الخبرة',
                  value: '$xp XP',
                  description: 'نقاط الخبرة تقيس تقدمك وإنجازك في اللعبة.',
                  icon: Icons.bolt_rounded,
                  color: LughzTheme.lime,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _resourcePill(
                  label: 'العملات',
                  value: '$coins',
                  description:
                      'رصيدك داخل اللعبة، ويظهر في المكافآت والأنشطة التي تدعمه.',
                  icon: Icons.monetization_on_rounded,
                  color: LughzTheme.gold,
                ),
              ),
            ],
          ),
        ],
      );

  Widget _resourcePill({
    required String label,
    required String value,
    required String description,
    required IconData icon,
    required Color color,
  }) => Tooltip(
        message: description,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: color.withOpacity(.09),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: color.withOpacity(.22)),
          ),
          child: Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label,
                        style: const TextStyle(
                            color: LughzTheme.muted, fontSize: 10)),
                    const SizedBox(height: 2),
                    Text(value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: color,
                            fontSize: 13,
                            fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
              Icon(Icons.info_outline_rounded,
                  color: color.withOpacity(.72), size: 15),
            ],
          ),
        ),
      );

  void _showQuickGuide() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: LughzTheme.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .78,
        minChildSize: .48,
        maxChildSize: .94,
        builder: (context, scrollController) => ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Row(
              children: [
                Icon(Icons.menu_book_rounded,
                    color: LughzTheme.gold, size: 25),
                SizedBox(width: 10),
                Expanded(
                  child: Text('دليل لُغز السريع',
                      style: TextStyle(
                          fontSize: 21, fontWeight: FontWeight.w900)),
                ),
              ],
            ),
            const SizedBox(height: 5),
            const Text(
              'تعرف على معنى مؤشراتك ووظيفة كل قسم قبل أن تبدأ.',
              style: TextStyle(color: LughzTheme.muted, height: 1.5),
            ),
            const SizedBox(height: 18),
            _guideRow(
              Icons.bolt_rounded,
              'الخبرة (XP)',
              'رصيد يعبّر عن تقدمك وإنجازاتك في حل المراحل.',
              LughzTheme.lime,
            ),
            _guideRow(
              Icons.monetization_on_rounded,
              'العملات',
              'رصيد داخل اللعبة يظهر في المكافآت والأنشطة التي تدعمه.',
              LughzTheme.gold,
            ),
            _guideRow(
              Icons.star_rounded,
              'النجوم',
              'تُسجّل مستوى إتقانك لكل مرحلة؛ حاول تحسين نتيجتك وجمع المزيد.',
              LughzTheme.gold,
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 9),
              child: Divider(color: Colors.white12),
            ),
            const Text('أقسام اللعبة',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            _guideRow(
              Icons.home_rounded,
              'الرئيسية',
              'ابدأ المرحلة التالية، تابع تقدمك، وافتح خريطة العوالم.',
              LughzTheme.mint,
            ),
            _guideRow(
              Icons.explore_rounded,
              'الرحلة',
              'استكشف العوالم والمراحل وتعرّف على ما تم فتحه وما يزال مقفلاً.',
              LughzTheme.violet,
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 9),
              child: Divider(color: Colors.white12),
            ),
            const Text('معاني ألوان خريطة العوالم',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            _guideRow(
              Icons.circle,
              'متاح',
              'يمكنك فتح العالم والبدء في مراحله.',
              LughzTheme.mint,
            ),
            _guideRow(
              Icons.circle,
              'بدأتها',
              'أنجزت مرحلة واحدة على الأقل في هذا العالم.',
              LughzTheme.violet,
            ),
            _guideRow(
              Icons.check_circle_rounded,
              'مكتمل',
              'أنهيت جميع مراحل هذا العالم.',
              LughzTheme.gold,
            ),
            _guideRow(
              Icons.lock_rounded,
              'مقفل',
              'أكمل العالم السابق حتى تفتح هذه الوجهة.',
              Colors.white54,
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 9),
              child: Divider(color: Colors.white12),
            ),
            _guideRow(
              Icons.bolt_rounded,
              'المهام',
              'تابع التحديات اليومية والإنجازات والمكافآت المتاحة.',
              LughzTheme.lime,
            ),
            _guideRow(
              Icons.emoji_events_rounded,
              'التنافس',
              'تابع المنافسات والنتائج ولوحة الترتيب عندما تكون متاحة.',
              LughzTheme.gold,
            ),
            _guideRow(
              Icons.person_rounded,
              'حسابي',
              'راجع إحصاءاتك وإنجازاتك، وسجّل الدخول لمزامنة تقدمك.',
              LughzTheme.blue,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => Navigator.pop(sheetContext),
              icon: const Icon(Icons.check_rounded),
              label: const Text('فهمت، لنبدأ'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _guideRow(
    IconData icon,
    String title,
    String description,
    Color color,
  ) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withOpacity(.13),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 3),
                  Text(description,
                      style: const TextStyle(
                          color: LughzTheme.muted,
                          fontSize: 12,
                          height: 1.45)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _welcomeHero(
    PuzzleLevel next,
    WorldInfo world,
    bool hasSavedSession,
  ) =>
      Container(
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
            Tooltip(
              message: 'درجة صعوبة هذه المرحلة من 1 إلى 5.',
              child: _pill('صعوبة ${next.difficulty}/5', LughzTheme.coral),
            ),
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
                label: Text(hasSavedSession
                    ? 'استكمل مرحلتك'
                    : completed.isEmpty
                        ? 'ابدأ المغامرة'
                        : 'تابع اللعب'),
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

  Widget _pill(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: color.withOpacity(.14),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: color.withOpacity(.28)),
        ),
        child: Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w900)),
      );

  Widget _xpPill(int value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: LughzTheme.violet.withOpacity(.20),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: LughzTheme.violet.withOpacity(.42)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.bolt_rounded, color: LughzTheme.lime, size: 17),
          const SizedBox(width: 3),
          Text('$value XP', style: const TextStyle(color: LughzTheme.lime, fontSize: 10, fontWeight: FontWeight.w900)),
        ]),
      );

  Widget _coinPill(int value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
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
