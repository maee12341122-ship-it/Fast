import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../models.dart';
import '../services/progress_service.dart';
import '../services/level_rules.dart';
import '../services/sync_service.dart';
import '../services/rewarded_hint_ads.dart';
import '../services/game_settings_service.dart';
import '../theme.dart';

class ChallengeEngine extends StatefulWidget {
  const ChallengeEngine({super.key, required this.level, this.hardTimeExpired = false});
  final PuzzleLevel level;
  final bool hardTimeExpired;
  @override
  State<ChallengeEngine> createState() => _ChallengeEngineState();
}

class _ChallengeEngineState extends State<ChallengeEngine> {
  final _progress = ProgressService();
  final Set<int> _matched = {};
  final List<int> _flipped = [];
  final List<int> _mazePath = [];
  late List<String> _deck;
  String _message = '';
  bool _busy = false;
  bool _won = false;
  bool _hintShown = false;
  bool _hintBusy = false;
  int _mistakes = 0;
  bool get _attemptsExhausted => _mistakes >= LevelRules.maxMistakes;

  int get _starsEarned => widget.hardTimeExpired || _hintShown || _mistakes >= LevelRules.maxMistakes
      ? 1
      : _mistakes > 0
          ? 2
          : 3;

  @override
  void initState() {
    super.initState();
    _deck = [...widget.level.memoryCards]..shuffle(Random());
    if (widget.level.type == PuzzleType.mazePath) {
      _mazePath.add(widget.level.mazeStart);
    }
    _restoreHintState();
  }

  Future<void> _restoreHintState() async {
    final first = await _progress.hasFirstHint(widget.level.id);
    final second = await _progress.hasSecondHint(widget.level.id);
    if (!mounted) return;
    setState(() {
      _hintShown = first || second;
    });
  }

  Future<void> _registerMistake(String message) async {
    if (_attemptsExhausted || _won || _busy) return;
    setState(() {
      _mistakes++;
      _message = _mistakes >= LevelRules.maxMistakes
          ? 'انتهت المحاولات.'
          : '$message تبقّى ${LevelRules.remainingAttempts(_mistakes)} من ${LevelRules.maxMistakes} محاولات.';
    });
    if (_attemptsExhausted && mounted) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('انتهت المحاولات'),
          content: const Text('استخدمت 3 محاولات. أعد المرحلة وحاول من جديد.'),
          actions: [FilledButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('العودة للمراحل'))],
        ),
      );
      if (mounted) Navigator.pop(context);
    }
  }

  Future<void> _finish() async {
    if (_busy || _won) return;
    setState(() => _busy = true);
    await _progress.complete(
      widget.level.id,
      reward: 3 + widget.level.difficulty,
      difficulty: widget.level.difficulty,
      starsEarned: _starsEarned,
      usedHint: _hintShown,
      answer: (widget.level.type == PuzzleType.memoryMatch ||
              widget.level.type == PuzzleType.mazePath)
          ? null
          : widget.level.answer,
      xpEarned: (3 + widget.level.difficulty) * 2 +
          widget.level.difficulty * 2 +
          _starsEarned * 2,
    );
    try {
      await SyncService().syncPending();
    } catch (_) {/* Local progress remains saved. */}
    if (!mounted) return;
    setState(() {
      _busy = false;
      _won = true;
      _message = 'ممتاز! حللت التحدي بنجاح.';
    });
  }

  Future<void> _choose(int index) async {
    if (_busy || _won || _attemptsExhausted) return;
    unawaited(GameSettingsService.feedback());
    if (index == widget.level.correctChoice) {
      await _finish();
    } else {
      await _registerMistake('إجابة غير صحيحة.');
    }
  }

  Future<void> _showHint() async {
    if (_hintBusy || _won) return;
    unawaited(GameSettingsService.feedback());
    setState(() => _hintBusy = true);
    final paid = await _progress.unlockFirstHint(widget.level.id, cost: 12);
    if (!mounted) return;
    setState(() {
      _hintBusy = false;
      _hintShown = _hintShown || paid;
      _message = paid
          ? widget.level.hint
          : 'تعذر فتح التلميح. تأكد من وجود 12 عملة ومن اتصالك بالإنترنت.';
    });
  }

  Future<void> _showSecondHint() async {
    if (_hintBusy || _won) return;
    unawaited(GameSettingsService.feedback());
    setState(() => _hintBusy = true);
    var earned = false;
    try {
      final alreadyUnlocked = await _progress.hasSecondHint(widget.level.id);
      if (alreadyUnlocked) {
        if (!mounted) return;
        setState(() {
          _hintBusy = false;
          _hintShown = true;
          _message = widget.level.secondHint;
        });
        return;
      }
      earned = await RewardedHintAds.showSecondHintReward();
      if (earned) await _progress.grantRewardedSecondHint(widget.level.id);
    } catch (_) {
      earned = false;
    }
    if (!mounted) return;
    setState(() {
      _hintBusy = false;
      if (earned) {
        _hintShown = true;
        _message = widget.level.secondHint;
      } else {
        _message = 'لم تكتمل مشاهدة الإعلان أو لم يتوفر إعلان. لم يُفتح التلميح.';
      }
    });
  }

  void _flip(int index) {
    if (_won || _attemptsExhausted ||
        _matched.contains(index) ||
        _flipped.contains(index) ||
        _flipped.length == 2) return;
    unawaited(GameSettingsService.feedback());
    var completed = false;
    setState(() {
      _flipped.add(index);
      _message = '';
      if (_flipped.length == 2 && _deck[_flipped[0]] == _deck[_flipped[1]]) {
        _matched.addAll(_flipped);
        _flipped.clear();
        completed = _matched.length == _deck.length;
      }
    });
    if (_flipped.length == 2 && !completed && !_matched.contains(_flipped.first)) {
      unawaited(_registerMistake('حاول تذكّر موضعي البطاقتين.'));
    }
    if (completed) unawaited(_finish());
  }

  void _hideMismatch() {
    if (_flipped.length == 2 && !_matched.contains(_flipped.first)) {
      setState(() => _flipped.clear());
    }
  }

  void _tapMazeCell(int index) {
    if (_won || _busy || _attemptsExhausted) return;
    unawaited(GameSettingsService.feedback());
    final level = widget.level;
    if (level.mazeBlocked.contains(index)) {
      unawaited(_registerMistake('هذا الطريق مغلق.'));
      return;
    }
    if (_mazePath.length > 1 && index == _mazePath[_mazePath.length - 2]) {
      setState(() {
        _mazePath.removeLast();
        _message = '';
      });
      return;
    }
    if (_mazePath.contains(index)) return;
    final current = _mazePath.last;
    final currentRow = current ~/ level.mazeCols;
    final currentCol = current % level.mazeCols;
    final nextRow = index ~/ level.mazeCols;
    final nextCol = index % level.mazeCols;
    final adjacent =
        (currentRow - nextRow).abs() + (currentCol - nextCol).abs() == 1;
    if (!adjacent) {
      unawaited(_registerMistake('تحرك إلى خانة مجاورة فقط.'));
      return;
    }
    setState(() {
      _mazePath.add(index);
      _message = '';
    });
    if (index == level.mazeEnd) {
      unawaited(_finish());
    }
  }

  void _resetMaze() {
    setState(() {
      _mazePath
        ..clear()
        ..add(widget.level.mazeStart);
      _message = 'بدأت مساراً جديداً.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final memory = widget.level.type == PuzzleType.memoryMatch;
    final maze = widget.level.type == PuzzleType.mazePath;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
          child: Center(
              child: SingleChildScrollView(
                  child: Column(children: [
        Text(widget.level.emoji, style: const TextStyle(fontSize: 76)),
        const SizedBox(height: 16),
        Text(widget.level.title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        Text(widget.level.clue,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.white70, fontSize: 16, height: 1.6)),
        const SizedBox(height: 8),
        Text('المحاولات المتبقية: ${LevelRules.remainingAttempts(_mistakes)}',
            style: const TextStyle(color: LughzTheme.gold, fontSize: 12, fontWeight: FontWeight.w800)),
        const SizedBox(height: 20),
        if (memory)
          _memoryBoard()
        else if (maze)
          _mazeBoard()
        else
          _choiceBoard(),
      ])))),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: .96, end: 1).animate(animation),
            child: child,
          ),
        ),
        child: _won
            ? _successPanel()
            : _message.isEmpty
                ? const SizedBox.shrink(key: ValueKey('challenge-empty'))
                : Container(
                    key: const ValueKey('challenge-message'),
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: LughzTheme.gold.withOpacity(.09),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: LughzTheme.gold.withOpacity(.22)),
                    ),
                    child: Text(_message, textAlign: TextAlign.center,
                        style: const TextStyle(color: LughzTheme.gold, fontWeight: FontWeight.w800)),
                  ),
      ),
      if (!_won && memory) ...[
        OutlinedButton(
            onPressed: _flipped.length == 2 ? _hideMismatch : null,
            child: const Text('إخفاء البطاقات غير المتطابقة')),
        _hintButtons(),
      ] else if (!_won) ...[
        if (maze)
          OutlinedButton(
              onPressed: _resetMaze, child: const Text('إعادة المسار')),
        _hintButtons(),
      ],
    ]);
  }

  Widget _successPanel() => Container(
        key: const ValueKey('challenge-success'),
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF145A56), Color(0xFF273D65), Color(0xFF292448)],
          ),
          border: Border.all(color: LughzTheme.mint.withOpacity(.48)),
          boxShadow: [BoxShadow(color: LughzTheme.mint.withOpacity(.13), blurRadius: 22, offset: const Offset(0, 7))],
        ),
        child: Column(children: [
          const Text('🏆', style: TextStyle(fontSize: 38)),
          const SizedBox(height: 5),
          const Text('أبدعت! أنهيت التحدي', style: TextStyle(color: LughzTheme.mint, fontSize: 19, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(3, (i) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Icon(Icons.star_rounded, size: 25, color: i < _starsEarned ? LughzTheme.gold : Colors.white24),
          ))),
          const SizedBox(height: 13),
          _engineAction(
            label: 'متابعة الرحلة',
            icon: Icons.rocket_launch_rounded,
            onTap: () => Navigator.pop(context),
            prominent: true,
          ),
        ]),
      );

  Widget _engineAction({
    required String label,
    required IconData icon,
    required VoidCallback? onTap,
    bool prominent = false,
  }) => Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            height: prominent ? 52 : 44,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: onTap == null
                  ? const LinearGradient(colors: [LughzTheme.panel2, LughzTheme.panel2])
                  : const LinearGradient(colors: [LughzTheme.mint, Color(0xFF62B9E6)]),
              boxShadow: onTap == null ? const [] : [BoxShadow(color: LughzTheme.mint.withOpacity(.16), blurRadius: 12, offset: const Offset(0, 4))],
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: const Color(0xFF102A31), size: 19),
              const SizedBox(width: 7),
              Text(label, style: const TextStyle(color: Color(0xFF102A31), fontWeight: FontWeight.w900)),
            ]),
          ),
        ),
      );

  Widget _hintButtons() => Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          _engineAction(
            label: 'التلميح الأول • 12 عملة',
            icon: Icons.lightbulb_rounded,
            onTap: _hintBusy ? null : _showHint,
          ),
          _engineAction(
            label: 'التلميح الثاني • إعلان',
            icon: Icons.ondemand_video_rounded,
            onTap: _hintBusy ? null : _showSecondHint,
          ),
        ],
      );

  Widget _choiceBoard() {
    final options = widget.level.options;
    if (options.isEmpty)
      return const Text('بيانات هذا التحدي غير مكتملة.',
          textAlign: TextAlign.center);
    return Column(
      children: List.generate(options.length, (i) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _busy || _won ? null : () => _choose(i),
            borderRadius: BorderRadius.circular(18),
            child: Ink(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: const LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [Color(0xFF34466F), Color(0xFF23364B)],
                ),
                border: Border.all(color: Colors.white.withOpacity(.12)),
                boxShadow: [BoxShadow(color: LughzTheme.violet.withOpacity(.10), blurRadius: 12, offset: const Offset(0, 4))],
              ),
              child: Row(children: [
                Container(
                  width: 30, height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: LughzTheme.mint.withOpacity(.15), borderRadius: BorderRadius.circular(10)),
                  child: Text('${i + 1}', style: const TextStyle(color: LughzTheme.mint, fontWeight: FontWeight.w900)),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(options[i], textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                const Icon(Icons.arrow_back_ios_new_rounded, size: 13, color: Colors.white54),
              ]),
            ),
          ),
        ),
      )),
    );
  }

  Widget _memoryBoard() {
    if (_deck.isEmpty) return const Text('بيانات بطاقات الذاكرة غير متوفرة.');
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _deck.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 9,
          mainAxisSpacing: 9,
          childAspectRatio: 1.1),
      itemBuilder: (context, i) {
        final visible = _matched.contains(i) || _flipped.contains(i);
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _flip(i),
          child: Container(
            decoration: BoxDecoration(
                color: visible
                    ? LughzTheme.mint.withOpacity(.2)
                    : const Color(0xFF2B4350),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: LughzTheme.mint.withOpacity(.35))),
            alignment: Alignment.center,
            child: Text(visible ? _deck[i] : '؟',
                style:
                    const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
          ),
        );
      },
    );
  }

  Widget _mazeBoard() {
    final level = widget.level;
    final count = level.mazeRows * level.mazeCols;
    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: const [
        Icon(Icons.flag_circle, color: LughzTheme.mint),
        SizedBox(width: 5),
        Text('البداية'),
        SizedBox(width: 22),
        Icon(Icons.outlined_flag, color: LughzTheme.gold),
        SizedBox(width: 5),
        Text('النهاية'),
      ]),
      const SizedBox(height: 12),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 330),
        child: GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: count,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: level.mazeCols,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8),
          itemBuilder: (context, index) {
            final blocked = level.mazeBlocked.contains(index);
            final visited = _mazePath.contains(index);
            final start = index == level.mazeStart;
            final end = index == level.mazeEnd;
            final color = blocked
                ? const Color(0xFF101820)
                : visited
                    ? LughzTheme.mint.withOpacity(.35)
                    : const Color(0xFF2B4350);
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: blocked ? null : () => _tapMazeCell(index),
              child: Container(
                decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: start
                            ? LughzTheme.mint
                            : end
                                ? LughzTheme.gold
                                : Colors.white12,
                        width: start || end ? 2 : 1)),
                alignment: Alignment.center,
                child: Text(
                    blocked
                        ? '×'
                        : start
                            ? 'بداية'
                            : end
                                ? 'خروج'
                                : visited
                                    ? '${_mazePath.indexOf(index) + 1}'
                                    : '',
                    style: TextStyle(
                        color: blocked ? Colors.white24 : Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: start || end ? 13 : 20)),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 10),
      Text('عدد خطواتك: ${_mazePath.length - 1}',
          style: const TextStyle(color: LughzTheme.muted)),
    ]);
  }
}
