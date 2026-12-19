import 'package:flutter/material.dart';
import '../content.dart';
import '../models.dart';
import '../services/progress_service.dart';
import '../theme.dart';
import 'puzzle_screen.dart';
import 'world_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final progress = ProgressService();

  Set<String> completed = {};
  int coins = 30;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final c = await progress.completed();
    final wallet = await progress.coins();

    if (mounted) {
      setState(() {
        completed = c;
        coins = wallet;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final next = nextPlayableLevel(completed);

    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: LughzTheme.mint.withOpacity(.15),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.psychology_alt_rounded,
                  color: LughzTheme.mint,
                  size: 28,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'لُغز',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                    Text(
                      'كل فكرة تفتح بابًا',
                      style: TextStyle(
                        color: LughzTheme.muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              _coinPill(coins),
              const SizedBox(width: 8),
              IconButton(
                onPressed: refresh,
                icon: const Icon(
                  Icons.sync_rounded,
                  color: LughzTheme.muted,
                ),
                tooltip: 'تحديث التقدم',
              ),
            ],
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  Color(0xFF244B4A),
                  Color(0xFF1C303C),
                  Color(0xFF20283A),
                ],
              ),
              border: Border.all(
                color: LughzTheme.mint.withOpacity(.25),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.wb_twilight_rounded,
                      color: LughzTheme.gold,
                    ),
                    SizedBox(width: 7),
                    Text(
                      'رحلتك تبدأ من هنا',
                      style: TextStyle(
                        color: LughzTheme.gold,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'عقلك يحب التحدي.',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'حل لغزًا جديدًا، اجمع النجوم، وافتح عوالم لم تكتشفها بعد.',
                  style: TextStyle(
                    color: Colors.white70,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PuzzleScreen(level: next),
                      ),
                    );
                    refresh();
                  },
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(
                    completed.isEmpty
                        ? 'ابدأ المغامرة'
                        : 'تابع من المرحلة ${next.number}',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'عوالم تنتظرك',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                '${completed.length}/${levels.length} مرحلة',
                style: const TextStyle(
                  color: LughzTheme.muted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...worlds.map(
            (w) => _worldCard(
              context,
              w,
              locked: !isWorldUnlocked(w.id, completed),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'أنماط اللعب',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 9,
            runSpacing: 9,
            children: PuzzleType.values.map((t) {
              return Chip(
                avatar: Text(t.icon),
                label: Text(t.label),
                backgroundColor: LughzTheme.panel,
                side: BorderSide(
                  color: Colors.white.withOpacity(.06),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _worldCard(
    BuildContext context,
    WorldInfo world, {
    required bool locked,
  }) {
    final done =
        levelsForWorld(world.id).where((l) => completed.contains(l.id)).length;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: locked
            ? null
            : () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => WorldDetailScreen(world: world),
                  ),
                );
                refresh();
              },
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: LughzTheme.panel,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: world.color.withOpacity(.22),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: world.color.withOpacity(.14),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Center(
                  child: Text(
                    world.emoji,
                    style: const TextStyle(fontSize: 27),
                  ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      world.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      locked ? _lockedReason(world) : world.subtitle,
                      style: TextStyle(
                        color: locked ? LughzTheme.gold : LughzTheme.muted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 9),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value:
                            world.levelCount > 0 ? done / world.levelCount : 0,
                        minHeight: 5,
                        backgroundColor: Colors.white10,
                        color: world.color,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '$done/${world.levelCount}',
                style: const TextStyle(
                  color: LughzTheme.muted,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Icon(
                locked ? Icons.lock_outline : Icons.chevron_left,
                color: LughzTheme.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _lockedReason(WorldInfo world) {
    final prerequisite = prerequisiteWorldId(world.id);
    final name = prerequisite == null ? null : worldById(prerequisite)?.name;
    return name == null ? 'عالم مقفل' : 'يُفتح بعد إكمال: $name';
  }

  Widget _coinPill(int value) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: LughzTheme.gold.withOpacity(.13),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.monetization_on_rounded,
            color: LughzTheme.gold,
            size: 18,
          ),
          const SizedBox(width: 5),
          Text(
            '$value',
            style: const TextStyle(
              color: LughzTheme.gold,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}
