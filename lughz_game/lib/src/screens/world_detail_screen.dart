import 'package:flutter/material.dart';
import '../content.dart';
import '../models.dart';
import '../services/progress_service.dart';
import '../theme.dart';
import 'puzzle_screen.dart';
import 'remote_puzzle_screen.dart';

class WorldDetailScreen extends StatefulWidget {
  const WorldDetailScreen({super.key, required this.world});
  final WorldInfo world;
  @override
  State<WorldDetailScreen> createState() => _WorldDetailScreenState();
}

class _WorldDetailScreenState extends State<WorldDetailScreen> {
  final service = ProgressService();
  Set<String> completed = {};
  PuzzleType? filter;
  bool pictureCrosswordFilter = false;
  String loadError = '';
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (mounted) setState(() { loading = true; loadError = ''; });
    try {
      final c = await service.completed();
      if (mounted) setState(() => completed = c);
    } catch (error, stack) {
      debugPrint('WORLD DETAIL LOAD ERROR: $error');
      debugPrintStack(stackTrace: stack);
      if (mounted) setState(() => loadError = 'تعذر تحميل تقدم العالم. يمكنك متابعة المراحل، أو المحاولة مجدداً.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final allItems = levelsForWorld(widget.world.id).toList()
      ..sort((a, b) => a.number.compareTo(b.number));
    final typeCounts = <PuzzleType, int>{};
    for (final item in allItems.where((level) => level.crosswordLayout == null)) {
      typeCounts[item.type] = (typeCounts[item.type] ?? 0) + 1;
    }
    final pictureCrosswordCount =
        allItems.where((level) => level.crosswordLayout != null).length;
    final items = pictureCrosswordFilter
        ? allItems.where((level) => level.crosswordLayout != null).toList()
        : filter == null
            ? allItems
            : allItems.where((level) =>
                level.type == filter && level.crosswordLayout == null).toList();
    final done = allItems.where((e) => completed.contains(e.id)).length;
    final progress = allItems.isEmpty ? 0.0 : done / allItems.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(countryNameForWorld(widget.world)),
        actions: [
          IconButton(onPressed: load, icon: const Icon(Icons.refresh), tooltip: 'تحديث التقدم'),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(17, 8, 17, 28),
          children: [
            if (loadError.isNotEmpty) Card(child: ListTile(leading: const Icon(Icons.warning_amber_rounded), title: Text(loadError), trailing: IconButton(onPressed: load, icon: const Icon(Icons.refresh)))),
            if (loading) const LinearProgressIndicator(minHeight: 2),
            _worldHero(done: done, total: allItems.length, progress: progress),
            const SizedBox(height: 18),
            Row(children: [
              const Expanded(child: Text('مسارات التفكير', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900))),
              Text('${typeCounts.length} أنماط', style: const TextStyle(color: LughzTheme.mint, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 10),
            if (typeCounts.isEmpty)
              const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('ستظهر المسارات هنا بعد نشر مراحل هذا العالم.')))
            else
              SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: typeCounts.length + 1 + (pictureCrosswordCount > 0 ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(width: 9),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return _ModeCard(
                        title: 'كل الأنماط',
                        icon: '✨',
                        count: allItems.length,
                        selected: filter == null && !pictureCrosswordFilter,
                        color: LughzTheme.gold,
                        onTap: () => setState(() {
                          filter = null;
                          pictureCrosswordFilter = false;
                        }),
                      );
                    }
                    if (pictureCrosswordCount > 0 && index == 1) {
                      return _ModeCard(
                        title: 'شبكات صور متقاطعة',
                        icon: '🧩',
                        count: pictureCrosswordCount,
                        selected: pictureCrosswordFilter,
                        color: LughzTheme.mint,
                        onTap: () => setState(() {
                          filter = null;
                          pictureCrosswordFilter = !pictureCrosswordFilter;
                        }),
                      );
                    }
                    final typeIndex = index - 1 - (pictureCrosswordCount > 0 ? 1 : 0);
                    final type = typeCounts.keys.elementAt(typeIndex);
                    return _ModeCard(
                      title: type.label,
                      icon: type.icon,
                      count: typeCounts[type]!,
                      selected: filter == type && !pictureCrosswordFilter,
                      color: widget.world.color,
                      onTap: () => setState(() {
                        pictureCrosswordFilter = false;
                        filter = filter == type ? null : type;
                      }),
                    );
                  },
                ),
              ),
            const SizedBox(height: 18),
            if (pictureCrosswordFilter)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'خمس شبكات مصورة متدرجة الصعوبة. اختر كلمة من الشبكة أو من قائمة التلميحات، ثم كوّنها من بنك الحروف. هذه تحديات إضافية لا تعيد قفل العوالم التي فتحتها.',
                  style: TextStyle(color: LughzTheme.muted, fontSize: 12, height: 1.5),
                ),
              ),
            Row(children: [
              const Expanded(child: Text('مراحل العالم', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900))),
              Text('${items.where((e) => completed.contains(e.id)).length}/${items.length}', style: const TextStyle(color: LughzTheme.muted, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 10),
            if (items.isEmpty)
              const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('لا توجد مراحل ضمن هذا النمط بعد.')))
            else
              ...items.map((level) {
                final isDone = completed.contains(level.id);
                final unlocked = isLevelUnlocked(level, completed);
                return _LevelTile(
                  level: level,
                  completed: isDone,
                  unlocked: unlocked,
                  accent: widget.world.color,
                  onTap: !unlocked ? null : () async {
                    await Navigator.push(context, MaterialPageRoute(
                      builder: (_) => level.isRemote
                          ? RemotePuzzleScreen(level: level)
                          : PuzzleScreen(level: level),
                    ));
                    await load();
                  },
                );
              }),
            const SizedBox(height: 16),
            Card(
              color: LughzTheme.panel2.withValues(alpha: .55),
              child: const Padding(
                padding: EdgeInsets.all(15),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.tips_and_updates_outlined, color: LughzTheme.gold),
                  SizedBox(width: 10),
                  Expanded(child: Text('كل عالم يجمع أكثر من أسلوب للتفكير. بدّل بين الأنماط عندما تحتاج إلى تحدٍ مختلف، وحافظ على نجومك لفتح المسارات التالية.', style: TextStyle(color: Colors.white70, height: 1.55))),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _worldHero({required int done, required int total, required double progress}) {
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [widget.world.color.withValues(alpha: .36), const Color(0xFF202744), LughzTheme.panel],
        ),
        border: Border.all(color: widget.world.color.withValues(alpha: .45)),
        boxShadow: [BoxShadow(color: widget.world.color.withValues(alpha: .08), blurRadius: 22, offset: const Offset(0, 9))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 66,
            height: 66,
            decoration: BoxDecoration(color: Colors.black.withValues(alpha: .17), borderRadius: BorderRadius.circular(20)),
            alignment: Alignment.center,
            child: Text(widget.world.emoji, style: const TextStyle(fontSize: 38)),
          ),
          const SizedBox(width: 13),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${countryFlagForWorld(widget.world)}  ${countryNameForWorld(widget.world)}', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
            const SizedBox(height: 3),
            Text(widget.world.subtitle, style: const TextStyle(color: Colors.white70, height: 1.4)),
            if (countryCodeForWorld(widget.world).isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 5), child: Text(countryCodeForWorld(widget.world), style: const TextStyle(color: LughzTheme.gold, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.2))),
          ])),
        ]),
        const SizedBox(height: 20),
        Row(children: [
          const Expanded(child: Text('تقدمك في العالم', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700))),
          Text('$done / $total', style: const TextStyle(color: LughzTheme.mint, fontWeight: FontWeight.w900)),
        ]),
        const SizedBox(height: 9),
        ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: progress, minHeight: 9, backgroundColor: Colors.black26, color: widget.world.color)),
      ]),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({required this.title, required this.icon, required this.count, required this.selected, required this.color, required this.onTap});
  final String title;
  final String icon;
  final int count;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(17),
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 118,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: selected ? color.withValues(alpha: .20) : LughzTheme.panel,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: selected ? color : Colors.white12, width: selected ? 1.5 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Text(icon, style: const TextStyle(fontSize: 23)), const Spacer(), Text('$count', style: TextStyle(color: selected ? color : LughzTheme.muted, fontWeight: FontWeight.w900))]),
        const Spacer(),
        Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
      ]),
    ),
  );
}

class _LevelTile extends StatelessWidget {
  const _LevelTile({required this.level, required this.completed, required this.unlocked, required this.accent, required this.onTap});
  final PuzzleLevel level;
  final bool completed;
  final bool unlocked;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Material(
      color: LughzTheme.panel,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
          child: Row(children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: completed ? LughzTheme.mint.withValues(alpha: .16) : accent.withValues(alpha: .13), borderRadius: BorderRadius.circular(15)),
              alignment: Alignment.center,
              child: Text(completed ? '★' : (unlocked ? level.type.icon : '🔒'), style: const TextStyle(fontSize: 22)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(level.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text('مرحلة ${level.number} • ${level.type.label} • ${'★' * level.difficulty}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: LughzTheme.muted, fontSize: 11)),
            ])),
            const SizedBox(width: 8),
            Icon(completed ? Icons.check_circle : unlocked ? Icons.play_circle_fill : Icons.lock_outline, color: completed ? LughzTheme.mint : unlocked ? accent : LughzTheme.muted),
          ]),
        ),
      ),
    ),
  );
}
