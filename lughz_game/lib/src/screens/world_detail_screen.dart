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
  final service = ProgressService();
  Set<String> completed = {};
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final c = await service.completed();
    if (mounted) setState(() => completed = c);
  }

  @override
  Widget build(BuildContext context) {
    final items = levelsForWorld(widget.world.id);
    return Scaffold(
      appBar: AppBar(title: Text(widget.world.name)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(colors: [
                widget.world.color.withOpacity(.28),
                LughzTheme.panel
              ]),
            ),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.world.emoji, style: const TextStyle(fontSize: 42)),
              const SizedBox(height: 8),
              Text(widget.world.name,
                  style: const TextStyle(
                      fontSize: 23, fontWeight: FontWeight.w900)),
              Text(widget.world.subtitle,
                  style: const TextStyle(color: LughzTheme.muted)),
            ]),
          ),
          const SizedBox(height: 20),
          ...items.map((level) {
            final done = completed.contains(level.id);
            final unlocked = isLevelUnlocked(level, completed);
            return Card(
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                leading: CircleAvatar(
                  backgroundColor: done
                      ? LughzTheme.mint.withOpacity(.17)
                      : unlocked
                          ? widget.world.color.withOpacity(.14)
                          : LughzTheme.panel2,
                  child: Text(
                      done
                          ? '★'
                          : unlocked
                              ? '${level.number}'
                              : '🔒',
                      style: TextStyle(
                          color: done ? LughzTheme.mint : widget.world.color,
                          fontWeight: FontWeight.bold)),
                ),
                title: Text(level.title,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                    '${level.type.label} • ${'★' * level.difficulty}',
                    style:
                        const TextStyle(color: LughzTheme.muted, fontSize: 12)),
                trailing: Icon(
                    done
                        ? Icons.check_circle
                        : unlocked
                            ? Icons.play_circle_outline
                            : Icons.lock_outline,
                    color: done
                        ? LughzTheme.mint
                        : unlocked
                            ? widget.world.color
                            : LughzTheme.muted),
                enabled: unlocked,
                onTap: !unlocked
                    ? null
                    : () async {
                        await Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => PuzzleScreen(level: level)));
                        load();
                      },
              ),
            );
          }),
        ],
      ),
    );
  }
}
