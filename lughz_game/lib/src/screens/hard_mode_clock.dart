import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';
import '../services/game_settings_service.dart';
import '../theme.dart';

/// A fair optional pressure clock for the selected Hard difficulty profile.
/// Expiry does not discard progress or block a player from solving the stage;
/// it only removes the perfect-speed star bonus.
class HardModeClock extends StatefulWidget {
  const HardModeClock({
    super.key,
    required this.level,
    required this.onExpired,
    this.running = true,
  });

  final PuzzleLevel level;
  final VoidCallback onExpired;
  final bool running;

  static int secondsForDifficulty(int difficulty) => switch (difficulty) {
        1 => 180,
        2 => 165,
        3 => 150,
        4 => 135,
        _ => 120,
      };

  @override
  State<HardModeClock> createState() => _HardModeClockState();
}

class _HardModeClockState extends State<HardModeClock>
    with WidgetsBindingObserver {
  Timer? _timer;
  late int _remaining;
  bool _settingsReady = false;
  bool _expired = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GameSettingsService.hardModeEnabled.addListener(_onHardModeChanged);
    _remaining = HardModeClock.secondsForDifficulty(widget.level.difficulty);
    _loadSettings();
  }

  void _onHardModeChanged() {
    if (!mounted) return;
    setState(() {});
    _syncTimer();
  }

  Future<void> _loadSettings() async {
    await GameSettingsService.load();
    if (!mounted) return;
    setState(() => _settingsReady = true);
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant HardModeClock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.level.id != widget.level.id) {
      _timer?.cancel();
      _remaining = HardModeClock.secondsForDifficulty(widget.level.difficulty);
      _expired = false;
    }
    _syncTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncTimer();
  }

  void _syncTimer() {
    final shouldRun = _settingsReady &&
        GameSettingsService.hardModeEnabled.value &&
        widget.running &&
        _foreground &&
        !_expired;
    if (!shouldRun) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_timer != null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remaining <= 1) {
        _timer?.cancel();
        _timer = null;
        setState(() {
          _remaining = 0;
          _expired = true;
        });
        widget.onExpired();
      } else {
        setState(() => _remaining--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    GameSettingsService.hardModeEnabled.removeListener(_onHardModeChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_settingsReady || !GameSettingsService.hardModeEnabled.value) {
      return const SizedBox.shrink();
    }
    final total = HardModeClock.secondsForDifficulty(widget.level.difficulty);
    final progress = total == 0 ? 0.0 : _remaining / total;
    final minutes = (_remaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_remaining % 60).toString().padLeft(2, '0');
    final color = _expired
        ? LughzTheme.coral
        : _remaining <= 30
            ? LughzTheme.gold
            : LughzTheme.mint;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: LughzTheme.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(.36)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(Icons.timer_outlined, size: 18, color: color),
            const SizedBox(width: 7),
            const Expanded(
              child: Text('تحدي صعب',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
            ),
            Text('$minutes:$seconds',
                style: TextStyle(
                    color: color,
                    fontSize: 16,
                    fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: Colors.white10,
              color: color,
            ),
          ),
          if (_expired)
            const Padding(
              padding: EdgeInsets.only(top: 7),
              child: Text(
                'انتهى وقت التحدي. أكمل الحل، لكن لن تحصل على نجمة السرعة.',
                style: TextStyle(color: LughzTheme.coral, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}
