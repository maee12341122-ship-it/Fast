import 'package:flutter/material.dart';

import '../content.dart';
import '../models.dart';
import '../theme.dart';

/// Shared interactive world atlas used on both the home screen and journey tab.
/// Pins are positioned from approximate country-centre coordinates. The
/// continent silhouettes are decorative and are not political borders.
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
  final double height;
  final bool compact;
  final bool interactive;

  static const Map<int, Offset> _countryCoordinates = {
    // Approximate longitude / latitude, adjusted slightly for clustered pins.
    1: Offset(45, 24), // Saudi Arabia
    2: Offset(30, 26), // Egypt
    3: Offset(-7, 32), // Morocco
    4: Offset(138, 36), // Japan
    5: Offset(13, 42), // Italy
    6: Offset(2, 46), // France
    7: Offset(10, 51), // Germany
    8: Offset(35, 39), // Türkiye
    9: Offset(134, -25), // Australia
    10: Offset(-98, 39), // USA
    11: Offset(78, 22), // India
    12: Offset(-51, -10), // Brazil
    13: Offset(22, 39), // Greece
    14: Offset(-106, 56), // Canada
    15: Offset(-3, 55), // United Kingdom
    16: Offset(54, 24), // UAE
    17: Offset(-4, 40), // Spain
    18: Offset(-102, 23), // Mexico
    19: Offset(24, -29), // South Africa
    20: Offset(118, -2), // Indonesia
  };

  static const Map<int, Offset> _pinNudges = {
    1: Offset(-.008, -.045),
    2: Offset(-.020, .035),
    5: Offset(-.035, -.060),
    6: Offset(-.060, -.015),
    7: Offset(.025, -.055),
    8: Offset(.055, .010),
    13: Offset(.075, .060),
    15: Offset(-.065, -.075),
    16: Offset(.035, .060),
    17: Offset(-.075, .055),
  };

  Offset _normalizedPosition(WorldInfo world) {
    final coordinate = _countryCoordinates[world.id] ?? Offset(0, 0);
    final base = Offset((coordinate.dx + 180) / 360, (90 - coordinate.dy) / 180);
    final nudge = _pinNudges[world.id] ?? Offset.zero;
    return Offset(
      (base.dx + nudge.dx).clamp(.055, .945).toDouble(),
      (base.dy + nudge.dy).clamp(.10, .90).toDouble(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth.isFinite
          ? constraints.maxWidth
          : MediaQuery.sizeOf(context).width - 36;
      final mapHeight = height;
      final markerSize = compact ? 32.0 : 38.0;
      return Container(
        height: mapHeight,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: const Color(0xFF447786).withOpacity(.8)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(.22),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: InteractiveViewer(
          minScale: compact ? 1 : .85,
          maxScale: compact ? 1.8 : 2.25,
          boundaryMargin: const EdgeInsets.all(32),
          constrained: true,
          child: SizedBox(
            width: width,
            height: mapHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(child: CustomPaint(painter: _WorldMapPainter())),
                Positioned(
                  top: 12,
                  right: 12,
                  child: _mapTag('أطلس العالم', Icons.public_rounded),
                ),
                Positioned(
                  bottom: 12,
                  left: 12,
                  child: _mapTag(
                    compact ? 'المس الدول لفتحها' : 'اسحب للتنقل • كبّر لاستكشاف الوجهات',
                    Icons.touch_app_rounded,
                  ),
                ),
                for (final world in worlds)
                  Builder(builder: (context) {
                    final point = _normalizedPosition(world);
                    final done = levelsForWorld(world.id)
                        .where((level) => completedIds.contains(level.id))
                        .length;
                    final unlocked = isWorldUnlocked(world.id, completedIds);
                    final completed = done >= world.levelCount;
                    final visited = done > 0;
                    final color = !unlocked
                        ? Colors.white54
                        : completed
                            ? LughzTheme.gold
                            : visited
                                ? LughzTheme.violet
                                : LughzTheme.mint;
                    return Positioned(
                      left: point.dx * width - markerSize / 2,
                      top: point.dy * mapHeight - markerSize / 2,
                      width: markerSize,
                      height: markerSize,
                      child: Tooltip(
                        message:
                            '${countryFlagForWorld(world)} ${countryNameForWorld(world)} • $done/${world.levelCount}',
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: interactive ? () => onWorldTap(world) : null,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFF142A39),
                                border: Border.all(color: color, width: 2.2),
                                boxShadow: [
                                  BoxShadow(
                                    color: color.withOpacity(.42),
                                    blurRadius: 11,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: unlocked
                                  ? Text(countryFlagForWorld(world),
                                      style: TextStyle(fontSize: compact ? 17 : 20))
                                  : Icon(Icons.lock_rounded,
                                      color: Colors.white70,
                                      size: compact ? 14 : 17),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _mapTag(String label, IconData icon) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xE6122735),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: Colors.white.withOpacity(.12)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: LughzTheme.gold),
          const SizedBox(width: 6),
          Text(label,
              style: TextStyle(fontSize: compact ? 9 : 10, color: Colors.white70)),
        ]),
      );
}

class _WorldMapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final background = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF102D40), Color(0xFF0C1F31), Color(0xFF17243D)],
      ).createShader(bounds);
    canvas.drawRect(bounds, background);

    final grid = Paint()
      ..color = const Color(0xFF83C7D2).withOpacity(.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 1; i < 6; i++) {
      final y = size.height * i / 6;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    for (var i = 1; i < 8; i++) {
      final x = size.width * i / 8;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }

    final land = Paint()
      ..color = const Color(0xFF28566A).withOpacity(.78)
      ..style = PaintingStyle.fill;
    final edge = Paint()
      ..color = const Color(0xFF6DA8A8).withOpacity(.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    // Stylised continent silhouettes, intentionally without country borders.
    final continents = <List<Offset>>[
      [Offset(.055,.22),Offset(.12,.12),Offset(.22,.10),Offset(.28,.17),Offset(.25,.24),Offset(.31,.29),Offset(.28,.39),Offset(.23,.45),Offset(.22,.56),Offset(.17,.61),Offset(.13,.51),Offset(.12,.40),Offset(.07,.34)],
      [Offset(.23,.55),Offset(.29,.58),Offset(.32,.68),Offset(.30,.79),Offset(.27,.91),Offset(.23,.86),Offset(.21,.75),Offset(.19,.65)],
      [Offset(.43,.18),Offset(.49,.13),Offset(.56,.15),Offset(.59,.22),Offset(.55,.28),Offset(.59,.35),Offset(.55,.42),Offset(.51,.38),Offset(.49,.31),Offset(.44,.29)],
      [Offset(.49,.39),Offset(.55,.38),Offset(.58,.46),Offset(.56,.58),Offset(.53,.69),Offset(.48,.72),Offset(.45,.61),Offset(.46,.49)],
      [Offset(.56,.16),Offset(.64,.10),Offset(.76,.11),Offset(.85,.18),Offset(.91,.27),Offset(.87,.38),Offset(.80,.40),Offset(.75,.33),Offset(.68,.36),Offset(.62,.29),Offset(.58,.24)],
      [Offset(.76,.55),Offset(.84,.55),Offset(.90,.63),Offset(.87,.75),Offset(.82,.80),Offset(.77,.72)],
      [Offset(.86,.15),Offset(.91,.12),Offset(.96,.17),Offset(.94,.23),Offset(.89,.22)],
    ];

    for (final points in continents) {
      final path = _pathFromNormalized(points, size);
      canvas.drawPath(path, land);
      canvas.drawPath(path, edge);
    }

    // Soft route arcs between the featured destinations.
    final route = Paint()
      ..color = LughzTheme.mint.withOpacity(.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final routePath = Path()
      ..moveTo(size.width * .18, size.height * .26)
      ..quadraticBezierTo(size.width * .42, size.height * .08,
          size.width * .58, size.height * .26)
      ..quadraticBezierTo(size.width * .72, size.height * .42,
          size.width * .82, size.height * .26)
      ..quadraticBezierTo(size.width * .65, size.height * .64,
          size.width * .72, size.height * .78);
    canvas.drawPath(routePath, route);

    final stars = Paint()..color = Colors.white.withOpacity(.24);
    for (var i = 0; i < 38; i++) {
      final x = ((i * 73 + 19) % 997) / 997 * size.width;
      final y = ((i * 137 + 11) % 991) / 991 * size.height;
      canvas.drawCircle(Offset(x, y), (i % 3 + 1) * .55, stars);
    }

    final compassCenter = Offset(size.width * .91, size.height * .86);
    final compassPaint = Paint()
      ..color = LughzTheme.gold.withOpacity(.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(compassCenter, 15, compassPaint);
    final compass = Path()
      ..moveTo(compassCenter.dx, compassCenter.dy - 11)
      ..lineTo(compassCenter.dx + 4, compassCenter.dy + 7)
      ..lineTo(compassCenter.dx, compassCenter.dy + 3)
      ..lineTo(compassCenter.dx - 4, compassCenter.dy + 7)
      ..close();
    canvas.drawPath(compass, Paint()..color = LughzTheme.gold.withOpacity(.7));
  }

  Path _pathFromNormalized(List<Offset> points, Size size) {
    final path = Path();
    if (points.isEmpty) return path;
    path.moveTo(points.first.dx * size.width, points.first.dy * size.height);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx * size.width, point.dy * size.height);
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant _WorldMapPainter oldDelegate) => false;
}
