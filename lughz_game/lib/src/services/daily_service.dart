import 'package:flutter/material.dart';

class DailyService {
  static DateTime nextReset([DateTime? now]) {
    final current = now ?? DateTime.now();
    return DateTime(current.year, current.month, current.day + 1);
  }

  static Duration remaining([DateTime? now]) {
    final current = now ?? DateTime.now();
    return nextReset(current).difference(current);
  }

  static String format(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}
