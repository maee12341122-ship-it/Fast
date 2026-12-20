import 'package:flutter/material.dart';
import '../content.dart';
import '../models.dart';
import '../services/progress_service.dart';
import '../theme.dart';
import 'puzzle_screen.dart';

class WorldDetailScreen extends StatefulWidget {
  const WorldDetailScreen({super.key, required this.world});
  final WorldInfo world;

  @override
  State<WorldDetailScreen> createState() => _WorldDetailScreenState();
}

class _WorldDetailScreenState extends State<WorldDetailScreen> {
  final _progress = ProgressService();
  Set<String> _completed = <String>{};
  Map<String, int> _levelStars = <String, int>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final values = await Future.wait<Object?>([
      _progress.completed(),
      _progress.levelStars(),
    ]);
    if (!mounted) return;
    setState(() {
      _completed = values[0] as Set<String>;
      _levelStars = values[1] as Map<String, int>;
      _loading = false;
    });
  }

  Future<void> _openLevel(PuzzleLevel level) async {
    if (!isLevelUnlocked(level, _completed)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هذه المرحلة مغلقة. أكمل المرحلة السابقة أولاً.')),
      );
      return;
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PuzzleScreen(level: level)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final world = widget.world;
    final items = levelsForWorld(world.id);
    final done = items.where((level) => _completed.contains(level.id)).length;
    final ratio = (done / items.length).clamp(0.0, 1.0).toDouble();

    return Scaffold(
      appBar: AppBar(
        title: Text('${world.flag} ${world.country}'),
        actions: [IconButton(onPressed: _load, tooltip: 'تحديث التقدم', icon: const Icon(Icons.refresh_rounded))],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          children: [
            _WorldHero(world: world, done: done, ratio: ratio),
            const SizedBox(height: 21),
            Row(children: [
              const Expanded(child: Text('مسار المغامرة', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
              Text('${items.length} بوابات', style: const TextStyle(color: LughzTheme.muted, fontSize: 11)),
            ]),
            const SizedBox(height: 5),
            const Text('كل بوابة تختبر مهارة مختلفة. افتحها بالترتيب واجمع النجوم.', style: TextStyle(color: LughzTheme.muted, fontSize: 12)),
            const SizedBox(height: 16),
            if (_loading)
              const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
            else
              ...items.asMap().entries.map((entry) => _LevelRouteNode(
                level: entry.value,
                world: world,
                completed: _completed.contains(entry.value.id),
                unlocked: isLevelUnlocked(entry.value, _completed),
                stars: _levelStars[entry.value.id] ?? 0,
                boss: entry.key == items.length - 1,
                last: entry.key == items.length - 1,
                onTap: () => _openLevel(entry.value),
              )),
            const SizedBox(height: 10),
            if (done == items.length)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: LughzTheme.gold.withOpacity(.12), borderRadius: BorderRadius.circular(22), border: Border.all(color: LughzTheme.gold.withOpacity(.35))),
                child: const Row(children: [
                  Text('🏆', style: TextStyle(fontSize: 30)),
                  SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('تم فتح هذه الوجهة بالكامل!', style: TextStyle(fontWeight: FontWeight.w900)),
                    Text('أحسنت. الطريق إلى القارة التالية أصبح أقرب.', style: TextStyle(color: LughzTheme.muted, fontSize: 11)),
                  ])),
                ]),
              ),
          ],
        ),
      ),
    );
  }
}

class _WorldHero extends StatelessWidget {
  const _WorldHero({required this.world, required this.done, required this.ratio});
  final WorldInfo world;
  final int done;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [world.color.withOpacity(.32), LughzTheme.panel, const Color(0xFF211A27)]),
        border: Border.all(color: world.color.withOpacity(.38)),
      ),
      child: Stack(children: [
        Positioned(left: 0, top: -8, child: Text(world.emoji, style: TextStyle(fontSize: 86, color: Colors.white.withOpacity(.12)))),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(world.flag, style: const TextStyle(fontSize: 28)),
            const SizedBox(width: 8),
            Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: world.color.withOpacity(.17), borderRadius: BorderRadius.circular(20)), child: Text(world.continent, style: TextStyle(color: world.color, fontSize: 11, fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 13),
          Text(world.name, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
          const SizedBox(height: 3),
          Text('${world.country} • ${world.landmark}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 17),
          Row(children: [
            Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(value: ratio, minHeight: 8, backgroundColor: Colors.white12, color: world.color))),
            const SizedBox(width: 12),
            Text('$done/${world.levelCount}', style: const TextStyle(fontWeight: FontWeight.w900, color: LughzTheme.gold)),
          ]),
          const SizedBox(height: 6),
          const Text('تقدّمك في هذه الوجهة', style: TextStyle(color: LughzTheme.muted, fontSize: 10)),
        ]),
      ]),
    );
  }
}

class _LevelRouteNode extends StatelessWidget {
  const _LevelRouteNode({
    required this.level,
    required this.world,
    required this.completed,
    required this.unlocked,
    required this.stars,
    required this.boss,
    required this.last,
    required this.onTap,
  });

  final PuzzleLevel level;
  final WorldInfo world;
  final bool completed;
  final bool unlocked;
  final int stars;
  final bool boss;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = completed ? LughzTheme.gold : unlocked ? world.color : LughzTheme.muted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 48,
          child: Column(children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accent.withOpacity(.16),
                shape: BoxShape.circle,
                border: Border.all(color: accent.withOpacity(.65), width: 2),
                boxShadow: unlocked ? [BoxShadow(color: accent.withOpacity(.13), blurRadius: 10)] : null,
              ),
              child: Icon(completed ? Icons.check_rounded : unlocked ? (boss ? Icons.workspace_premium_rounded : Icons.play_arrow_rounded) : Icons.lock_rounded, color: accent, size: boss ? 21 : 19),
            ),
            if (!last) Container(width: 2, height: 90, margin: const EdgeInsets.symmetric(vertical: 4), color: world.color.withOpacity(.28)),
          ]),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: LughzTheme.panel,
              borderRadius: BorderRadius.circular(19),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(19),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(19), border: Border.all(color: boss ? LughzTheme.gold.withOpacity(.45) : accent.withOpacity(unlocked ? .27 : .10))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text('المرحلة ${level.number.toString().padLeft(2, '0')}', style: TextStyle(color: accent, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: .4)),
                      const Spacer(),
                      if (boss) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: LughzTheme.gold.withOpacity(.13), borderRadius: BorderRadius.circular(12)), child: const Text('الزعيم الأخير', style: TextStyle(color: LughzTheme.gold, fontSize: 9, fontWeight: FontWeight.w900))),
                    ]),
                    const SizedBox(height: 6),
                    Row(children: [
                      Expanded(child: Text(level.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15))),
                      if (!unlocked) const Icon(Icons.lock_outline, color: LughzTheme.muted, size: 16),
                    ]),
                    const SizedBox(height: 4),
                    Text('${level.type.icon} ${level.type.label}  •  ${'★' * level.difficulty}', style: const TextStyle(color: LughzTheme.muted, fontSize: 10)),
                    const SizedBox(height: 8),
                    Row(children: [
                      Text(completed ? 'مكتملة' : unlocked ? 'جاهزة للعب' : 'أكمل السابقة لفتحها', style: TextStyle(color: completed ? LughzTheme.gold : unlocked ? world.color : LughzTheme.muted, fontSize: 10, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      if (completed) ...List.generate(3, (index) => Padding(padding: const EdgeInsets.only(right: 2), child: Icon(Icons.star_rounded, size: 15, color: index < stars ? LughzTheme.gold : Colors.white12)))
                      else Text('+${5 + level.difficulty} 🪙', style: const TextStyle(color: LughzTheme.gold, fontSize: 10, fontWeight: FontWeight.w900)),
                    ]),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
