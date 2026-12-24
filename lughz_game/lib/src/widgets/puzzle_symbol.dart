import 'package:flutter/material.dart';

/// Renders puzzle symbols with a Material fallback for emoji missing from
/// older Android system fonts. The underlying answer/card value is unchanged.
class PuzzleSymbol extends StatelessWidget {
  const PuzzleSymbol({
    super.key,
    required this.symbol,
    this.size = 32,
    this.color,
  });

  final String symbol;
  final double size;
  final Color? color;

  static const Map<String, IconData> _fallbacks = {
    '🛞': Icons.settings,
    '🪷': Icons.local_florist,
    '🪁': Icons.air,
    '🪄': Icons.auto_awesome,
    '🪙': Icons.monetization_on,
    '🪴': Icons.eco,
    '🪶': Icons.edit,
    '🧱': Icons.grid_on,
    '🧲': Icons.push_pin,
    '🧵': Icons.linear_scale,
    '🧸': Icons.toys,
    '🧪': Icons.science,
    '🧿': Icons.visibility,
    '🪸': Icons.water,
    '🪼': Icons.waves,
  };

  @override
  Widget build(BuildContext context) {
    final normalized = symbol.trim().replaceAll('\uFE0F', '');
    final icon = _fallbacks[normalized];
    if (icon != null) {
      return Icon(icon, size: size, color: color, semanticLabel: symbol);
    }
    return Text(
      symbol,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w900,
        color: color,
      ),
    );
  }
}
