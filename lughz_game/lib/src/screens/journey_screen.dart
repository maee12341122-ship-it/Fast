import 'package:flutter/material.dart';
import '../content.dart';
import '../models.dart';
import '../services/progress_service.dart';
import '../theme.dart';
import 'world_detail_screen.dart';

class JourneyScreen extends StatefulWidget {
  const JourneyScreen({super.key});
  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen> {
  final service = ProgressService();
  Set<String> completed = {};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final v = await service.completed();
    if (mounted) setState(() => completed = v);
  }

  String _lockedReason(WorldInfo world) {
    final prerequisite = prerequisiteWorldId(world.id);
    final name = prerequisite == null ? null : worldById(prerequisite)?.name;
    return name == null ? 'عالم مقفل' : 'يُفتح بعد إكمال: $name';
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('خريطة الرحلة',
            style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
        const SizedBox(height: 5),
        const Text('كل عالم يكشف طريقة جديدة للتفكير.',
            style: TextStyle(color: LughzTheme.muted)),
        const SizedBox(height: 24),
        ...worlds.map((w) {
          final done = levelsForWorld(w.id)
              .where((l) => completed.contains(l.id))
              .length;
          final locked = !isWorldUnlocked(w.id, completed);
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: InkWell(
              onTap: locked
                  ? null
                  : () async {
                      await Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => WorldDetailScreen(world: w)));
                      load();
                    },
              borderRadius: BorderRadius.circular(24),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: LughzTheme.panel,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: w.color.withOpacity(.3)),
                ),
                child: Row(children: [
                  Container(
                      width: 66,
                      height: 66,
                      decoration: BoxDecoration(
                          color: w.color.withOpacity(.15),
                          shape: BoxShape.circle),
                      child: Center(
                          child: Text(w.emoji,
                              style: const TextStyle(fontSize: 32)))),
                  const SizedBox(width: 15),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(w.name,
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w900)),
                        Text(locked ? _lockedReason(w) : w.subtitle,
                            style: TextStyle(
                                color:
                                    locked ? LughzTheme.gold : LughzTheme.muted,
                                fontSize: 12)),
                        const SizedBox(height: 10),
                        LinearProgressIndicator(
                            value: done / w.levelCount,
                            color: w.color,
                            backgroundColor: Colors.white10),
                      ])),
                  const SizedBox(width: 12),
                  Icon(
                      locked
                          ? Icons.lock_outline
                          : Icons.arrow_forward_ios_rounded,
                      size: 17,
                      color: locked ? LughzTheme.muted : w.color),
                ]),
              ),
            ),
          );
        }),
      ],
    );
  }
}
