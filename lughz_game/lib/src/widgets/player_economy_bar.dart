import 'package:flutter/material.dart';

import '../services/cloud_service.dart';
import '../services/progress_service.dart';
import '../theme.dart';

/// Compact live wallet/XP display used on both bundled and CMS stages.
class PlayerEconomyBar extends StatefulWidget {
  const PlayerEconomyBar({super.key});

  @override
  State<PlayerEconomyBar> createState() => _PlayerEconomyBarState();
}

class _PlayerEconomyBarState extends State<PlayerEconomyBar> {
  final ProgressService _progress = ProgressService();
  int _coins = 0;
  int _xp = 0;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    CloudService.progressRevisionNotifier.addListener(_refresh);
    _load();
  }

  @override
  void dispose() {
    CloudService.progressRevisionNotifier.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) _load();
  }

  Future<void> _load() async {
    try {
      final values = await Future.wait<int>([
        _progress.coins(),
        _progress.xp(),
      ]);
      if (!mounted) return;
      setState(() {
        _coins = values[0];
        _xp = values[1];
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textStyle = const TextStyle(
      fontSize: 10,
      fontWeight: FontWeight.w900,
      color: Colors.white,
    );
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _value(Icons.monetization_on_rounded, _loaded ? '$_coins' : '…',
              LughzTheme.gold, textStyle),
          const SizedBox(width: 5),
          _value(Icons.bolt_rounded, _loaded ? '$_xp' : '…',
              LughzTheme.blue, textStyle),
        ],
      ),
    );
  }

  Widget _value(IconData icon, String value, Color color, TextStyle style) =>
      Container(
        constraints: const BoxConstraints(minWidth: 46),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(.10),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: color.withOpacity(.24)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 3),
            Text(value, style: style, maxLines: 1),
          ],
        ),
      );
}
