import 'package:flutter/material.dart';

import '../content.dart';
import '../models.dart';
import '../services/progress_service.dart';
import '../services/remote_content_service.dart';
import '../theme.dart';
import 'world_atlas_widget.dart';
import 'world_detail_screen.dart';

/// Full atlas view. The home screen uses the same interactive map in compact
/// form so players can reach any unlocked destination without changing tabs.
class JourneyScreen extends StatefulWidget {
  const JourneyScreen({super.key});

  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen> {
  final ProgressService service = ProgressService();
  Set<String> completed = {};
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load(force: true);
  }

  Future<void> load({bool force = false}) async {
    if (mounted) setState(() => loading = true);
    try {
      // Content is refreshed at most every few minutes unless the player pulls
      // to refresh; returning from a level no longer re-downloads everything.
      await RemoteContentService.refresh(force: force);
      final value = await service.completed();
      if (!mounted) return;
      setState(() => completed = value);
    } catch (error, stack) {
      debugPrint('JOURNEY LOAD ERROR: $error');
      debugPrintStack(stackTrace: stack);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _openWorld(WorldInfo world) async {
    if (!isWorldUnlocked(world.id, completed)) {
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
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final doneWorlds = worlds.where((world) => levelsForWorld(world.id)
        .any((level) => completed.contains(level.id))).length;
    final openWorlds = worlds
        .where((world) => isWorldUnlocked(world.id, completed))
        .length;
    final percent = levels.isEmpty ? 0.0 : completed.length / levels.length;

    return RefreshIndicator(
      onRefresh: () => load(force: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(15, 16, 15, 28),
        children: [
          Row(children: [
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('أطلس لُغز', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
              SizedBox(height: 4),
              Text('افتح الوجهات واكتشف عوالم الألغاز', style: TextStyle(color: LughzTheme.muted, fontSize: 12)),
            ])),
            if (loading)
              const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
            else
              IconButton(onPressed: () => load(force: true), icon: const Icon(Icons.refresh_rounded, color: LughzTheme.mint), tooltip: 'تحديث التقدم'),
          ]),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: LughzTheme.panel,
              borderRadius: BorderRadius.circular(19),
              border: Border.all(color: Colors.white.withOpacity(.07)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(child: Text('تقدم رحلتك', style: TextStyle(fontWeight: FontWeight.w900))),
                Text('${(percent * 100).round()}%', style: const TextStyle(color: LughzTheme.mint, fontWeight: FontWeight.w900)),
              ]),
              const SizedBox(height: 9),
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: LinearProgressIndicator(value: percent.clamp(0.0, 1.0), minHeight: 8, backgroundColor: Colors.white10, color: LughzTheme.mint),
              ),
              const SizedBox(height: 10),
              Row(children: [
                _summary('${completed.length}/${levels.length}', 'مراحل'),
                const SizedBox(width: 14),
                _summary('$doneWorlds/${worlds.length}', 'دول زرتها'),
                const SizedBox(width: 14),
                _summary('$openWorlds/${worlds.length}', 'وجهات مفتوحة'),
              ]),
            ]),
          ),
          const SizedBox(height: 16),
          WorldAtlasWidget(
            completedIds: completed,
            onWorldTap: _openWorld,
            height: 620,
          ),
          const SizedBox(height: 14),
          const Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            runSpacing: 8,
            children: [
              _LegendDot(color: LughzTheme.mint, label: 'متاح'),
              _LegendDot(color: LughzTheme.violet, label: 'بدأتها'),
              _LegendDot(color: LughzTheme.gold, label: 'مكتمل'),
              _LegendDot(color: Colors.white54, label: 'مقفل'),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'الدول مجمّعة حسب القارات. المس أي دولة لفتحها، والدائرة حولها تُظهر تقدّمك فيها.',
            textAlign: TextAlign.center,
            style: TextStyle(color: LughzTheme.muted, fontSize: 11, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _summary(String value, String label) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: const TextStyle(color: LughzTheme.gold, fontWeight: FontWeight.w900, fontSize: 14)),
          Text(label, style: const TextStyle(color: LughzTheme.muted, fontSize: 10)),
        ]),
      );
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(color: LughzTheme.muted, fontSize: 11)),
      ]);
}
