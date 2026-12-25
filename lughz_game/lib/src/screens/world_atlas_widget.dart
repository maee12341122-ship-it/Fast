import 'package:flutter/material.dart';

import '../content.dart';
import '../models.dart';
import '../theme.dart';

/// Shared world atlas used on the home screen (compact strip) and the journey
/// tab (full view). Countries are grouped by continent in clear cards instead
/// of being pinned on a drawn map, so no two destinations ever overlap and
/// every one is easy to tap on a phone.
class WorldAtlasWidget extends StatelessWidget {
  const WorldAtlasWidget({
    super.key,
    required this.completedIds,
    required this.onWorldTap,
    this.height = 420,
    this.compact = false,
    this.interactive = true,
  });

  final Set<String> completedIds;
  final ValueChanged<WorldInfo> onWorldTap;

  /// Kept for compatibility. The full view now sizes itself to its content.
  final double height;
  final bool compact;
  final bool interactive;

  static const List<({String title, String emoji, Color color, List<int> ids})>
      _regions = [
    (
      title: 'الشرق الأوسط وآسيا',
      emoji: '🌏',
      color: LughzTheme.gold,
      ids: [1, 16, 8, 11, 4, 20],
    ),
    (
      title: 'أفريقيا',
      emoji: '🌍',
      color: LughzTheme.coral,
      ids: [2, 3, 19],
    ),
    (
      title: 'أوروبا',
      emoji: '🏰',
      color: LughzTheme.violet,
      ids: [5, 6, 7, 13, 15, 17],
    ),
    (
      title: 'الأمريكتان',
      emoji: '🌎',
      color: LughzTheme.mint,
      ids: [10, 14, 18, 12],
    ),
    (
      title: 'أوقيانوسيا',
      emoji: '🦘',
      color: LughzTheme.lime,
      ids: [9],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    if (compact) return _compactStrip();

    final known = <int>{for (final r in _regions) ...r.ids};
    final extra = worlds.where((w) => !known.contains(w.id)).toList();

    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth.isFinite
          ? constraints.maxWidth
          : MediaQuery.sizeOf(context).width - 36;
      final sections = <Widget>[];
      for (final region in _regions) {
        final items =
            worlds.where((w) => region.ids.contains(w.id)).toList();
        if (items.isEmpty) continue;
        sections.add(_region(
            region.title, region.emoji, region.color, items, width));
      }
      if (extra.isNotEmpty) {
        sections.add(_region('وجهات إضافية', '✨', LughzTheme.gold, extra, width));
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < sections.length; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            sections[i],
          ],
        ],
      );
    });
  }

  Widget _compactStrip() => Container(
        height: 152,
        decoration: BoxDecoration(
          color: LughzTheme.panel,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: LughzTheme.violet.withOpacity(.35)),
        ),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          itemCount: worlds.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (_, i) => _node(worlds[i], 84),
        ),
      );

  Widget _region(String title, String emoji, Color color,
      List<WorldInfo> items, double width) {
    final doneCountries = items.where((w) {
      final total = levelsForWorld(w.id).length;
      return total > 0 &&
          levelsForWorld(w.id).every((l) => completedIds.contains(l.id));
    }).length;
    const padding = 14.0;
    const gap = 8.0;
    final nodeWidth = ((width - padding * 2 - gap * 2 - 2) / 3)
        .floorToDouble()
        .clamp(70.0, 140.0)
        .toDouble();
    return Container(
      padding: const EdgeInsets.all(padding),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [color.withOpacity(.16), LughzTheme.panel],
        ),
        border: Border.all(color: color.withOpacity(.38)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(emoji, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w900)),
            ),
            Text('$doneCountries/${items.length}',
                style: TextStyle(
                    color: color, fontWeight: FontWeight.w900, fontSize: 12)),
          ]),
          const SizedBox(height: 8),
          Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [for (final w in items) _node(w, nodeWidth)],
          ),
        ],
      ),
    );
  }

  Widget _node(WorldInfo world, double nodeWidth) {
    final done = levelsForWorld(world.id)
        .where((level) => completedIds.contains(level.id))
        .length;
    final unlocked = isWorldUnlocked(world.id, completedIds);
    final finished = levelsForWorld(world.id).length > 0 && done >= levelsForWorld(world.id).length;
    final color = !unlocked
        ? Colors.white54
        : finished
            ? LughzTheme.gold
            : done > 0
                ? LughzTheme.violet
                : LughzTheme.mint;
    final progress = levelsForWorld(world.id).length <= 0
        ? 0.0
        : (done / levelsForWorld(world.id).length).clamp(0.0, 1.0).toDouble();

    return SizedBox(
      width: nodeWidth,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: interactive ? () => onWorldTap(world) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Opacity(
            opacity: unlocked ? 1 : .62,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 64,
                  height: 64,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 64,
                        height: 64,
                        child: CircularProgressIndicator(
                          value: unlocked ? progress : 0,
                          strokeWidth: 3.5,
                          backgroundColor: Colors.white12,
                          color: color,
                        ),
                      ),
                      Container(
                        width: 50,
                        height: 50,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: LughzTheme.panel2,
                          boxShadow: [
                            BoxShadow(
                                color: color.withOpacity(.35), blurRadius: 10),
                          ],
                        ),
                        child: Text(countryFlagForWorld(world),
                            style: const TextStyle(fontSize: 26)),
                      ),
                      if (!unlocked)
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: LughzTheme.panel),
                            child: const Icon(Icons.lock_rounded,
                                size: 13, color: Colors.white70),
                          ),
                        ),
                      if (finished)
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: LughzTheme.gold),
                            child: const Icon(Icons.check_rounded,
                                size: 13, color: Color(0xFF111329)),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  countryNameForWorld(world),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: unlocked ? Colors.white : LughzTheme.muted,
                  ),
                ),
                const SizedBox(height: 2),
                Text('$done/${levelsForWorld(world.id).length}',
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: color)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
