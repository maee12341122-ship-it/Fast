import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../models.dart';
import '../content.dart';
import '../services/progress_service.dart';
import '../services/hint_service.dart';
import '../services/rewarded_hint_ads.dart';
import '../services/sync_service.dart';
import '../services/level_attempt_service.dart';
import '../services/level_session_service.dart';
import '../services/game_settings_service.dart';
import '../theme.dart';
import '../widgets/puzzle_symbol.dart';
import 'puzzle_screen.dart';
import 'remote_puzzle_screen.dart';

class ChallengeEngine extends StatefulWidget {
  const ChallengeEngine({super.key, required this.level});
  final PuzzleLevel level;
  @override
  State<ChallengeEngine> createState() => _ChallengeEngineState();
}

class _ChallengeEngineState extends State<ChallengeEngine> {
  final _progress = ProgressService();
  final _attemptService = LevelAttemptService();
  final Set<int> _matched = {};
  final List<int> _flipped = [];
  final List<int> _mazePath = [];
  late List<String> _deck;
  String _message = '';
  bool _busy = false;
  bool _hintBusy = false;
  bool _won = false;
  bool _hintShown = false;
  bool _firstHintApplied = false;
  bool _secondHintApplied = false;
  bool _mismatchPending = false;
  bool _memoryPreview = false;
  Timer? _memoryPreviewTimer;
  Timer? _hintRevealTimer;
  final Set<int> _hintEliminatedChoices = {};
  final Set<int> _hintedMazeCells = {};
  Timer? _mismatchTimer;
  Timer? _attemptTimer;
  int _mistakes = 0; // Total mistakes for star calculation.
  int _wrongAttempts = 0;
  int _cooldownSeconds = 0;
  bool _attemptLocked = false;
  bool _draftReady = false;
  bool _advancing = false;

  bool get _secondHintUnlocked => _hasSecondHintCached;
  bool _hasSecondHintCached = false;

  int get _starsEarned => _hintShown || _mistakes >= 2 ? 1 : _mistakes == 1 ? 2 : 3;

  @override
  void initState() {
    super.initState();
    _deck = [...widget.level.memoryCards]..shuffle(Random());
    unawaited(LevelSessionService.instance.activate(widget.level.id));
    if (widget.level.type == PuzzleType.memoryMatch) {
      _memoryPreview = true;
      _memoryPreviewTimer = Timer(const Duration(milliseconds: 2600), () {
        if (mounted) setState(() { _memoryPreview = false; _message = 'انتهت المعاينة؛ ابحث عن الأزواج المتطابقة.'; });
      });
    }
    if (widget.level.type == PuzzleType.mazePath) {
      _mazePath.add(widget.level.mazeStart);
    }
    _restoreDraft();
    _restoreHints();
    _restoreAttemptState();
  }


  Future<void> _restoreDraft() async {
    final draft = await LevelSessionService.instance.loadDraft(widget.level.id);
    if (!mounted) return;
    final savedDeck = (draft['deck'] as List?)?.whereType<String>().toList();
    final savedMatched = (draft['matched'] as List?)
        ?.whereType<num>().map((value) => value.toInt()).toList();
    final savedFlipped = (draft['flipped'] as List?)
        ?.whereType<num>().map((value) => value.toInt()).toList();
    final savedPath = (draft['mazePath'] as List?)
        ?.whereType<num>().map((value) => value.toInt()).toList();
    final savedEliminated = (draft['eliminated'] as List?)
        ?.whereType<num>().map((value) => value.toInt()).toList();
    final hasDraft = draft.isNotEmpty;
    if (savedDeck != null && savedDeck.length == widget.level.memoryCards.length) {
      _deck = savedDeck;
    }
    if (savedMatched != null) {
      _matched
        ..clear()
        ..addAll(savedMatched.where((i) => i >= 0 && i < _deck.length));
    }
    if (savedFlipped != null) {
      _flipped
        ..clear()
        ..addAll(savedFlipped.where((i) => i >= 0 && i < _deck.length).take(2));
      // A two-card mismatch timer cannot survive process death. Turn unmatched
      // cards face down so the player can continue instead of getting stuck.
      if (_flipped.length >= 2) _flipped.clear();
    }
    if (savedPath != null && savedPath.isNotEmpty) {
      _mazePath
        ..clear()
        ..addAll(savedPath);
    }
    if (savedEliminated != null) {
      _hintEliminatedChoices
        ..clear()
        ..addAll(savedEliminated.where((i) => i >= 0 && i < widget.level.options.length));
    }
    _firstHintApplied = _firstHintApplied || draft['firstHintApplied'] == true;
    _secondHintApplied = _secondHintApplied || draft['secondHintApplied'] == true;
    _hintedMazeCells
      ..clear()
      ..addAll((draft['hintedMazeCells'] as List? ?? const [])
          .whereType<num>()
          .map((value) => value.toInt())
          .where((i) => i >= 0 && i < widget.level.mazeRows * widget.level.mazeCols));
    _mistakes = (draft['mistakes'] as num?)?.toInt() ?? _mistakes;
    _wrongAttempts = (draft['wrongAttempts'] as num?)?.toInt() ?? _wrongAttempts;
    if (hasDraft && widget.level.type == PuzzleType.memoryMatch) {
      _memoryPreviewTimer?.cancel();
      _memoryPreview = false;
    }
    _draftReady = true;
    if (mounted) setState(() {});
  }

  void _saveDraft() {
    if (!_draftReady || _won) return;
    unawaited(LevelSessionService.instance.saveDraft(widget.level.id, {
      'deck': _deck,
      'matched': _matched.toList(),
      'flipped': _flipped,
      'mazePath': _mazePath,
      'eliminated': _hintEliminatedChoices.toList(),
      'hintedMazeCells': _hintedMazeCells.toList(),
      'firstHintApplied': _firstHintApplied,
      'secondHintApplied': _secondHintApplied,
      'mistakes': _mistakes,
      'wrongAttempts': _wrongAttempts,
    }));
  }

  Future<void> _restoreHints() async {
    final first = await HintService.instance.hasFirstHint(widget.level.id);
    final second = await HintService.instance.hasSecondHint(widget.level.id);
    if (mounted) setState(() {
      _hintShown = first || second;
      _firstHintApplied = _firstHintApplied || first;
      _hasSecondHintCached = second;
      _secondHintApplied = _secondHintApplied || second;
    });
  }

  Future<void> _restoreAttemptState() async {
    final state = await _attemptService.state(widget.level.id);
    if (!mounted) return;
    setState(() {
      _mistakes = (state['totalWrongAttempts'] as num?)?.toInt() ?? 0;
      _wrongAttempts = (state['wrongAttempts'] as num?)?.toInt() ?? 0;
      _cooldownSeconds = (state['remainingSeconds'] as num?)?.toInt() ?? 0;
      _attemptLocked = state['locked'] == true;
    });
    if (_attemptLocked) _startAttemptCooldown();
  }

  void _startAttemptCooldown() {
    _attemptTimer?.cancel();
    _attemptTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        timer.cancel();
        _restoreAttemptState();
      } else {
        setState(() => _cooldownSeconds--);
      }
    });
  }

  Future<void> _registerMistake(String message) async {
    if (_attemptLocked || _won || _busy) return;
    final state = await _attemptService.recordWrong(widget.level.id);
    if (!mounted) return;
    final locked = state['locked'] == true;
    final seconds = (state['remainingSeconds'] as num?)?.toInt() ?? 0;
    setState(() {
      _mistakes = (state['totalWrongAttempts'] as num?)?.toInt() ?? (_mistakes + 1);
      _wrongAttempts = (state['wrongAttempts'] as num?)?.toInt() ?? (_wrongAttempts + 1);
      _attemptLocked = locked;
      _cooldownSeconds = seconds;
      _message = locked
          ? 'استخدمت المحاولتين. انتظر $seconds ثانية ثم واصل اللعب.'
          : '$message تبقّت ${state['attemptsRemaining']} محاولة.';
    });
    _saveDraft();
    if (locked) _startAttemptCooldown();
    unawaited(GameSettingsService.wrongFeedback());
  }

  Future<bool> _confirmExit() async {
    await GameSettingsService.load();
    if (_won || !GameSettingsService.confirmExitEnabled.value) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('مغادرة المرحلة؟'),
        content: const Text('هل تريد مغادرة المرحلة؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('الاستمرار في اللعب')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('مغادرة المرحلة')),
        ],
      ),
    );
    return leave == true;
  }

  Future<void> _finish() async {
    if (_busy || _won || _attemptLocked) return;
    setState(() => _busy = true);
    await _progress.complete(
      widget.level.id,
      difficulty: widget.level.difficulty,
      starsEarned: _starsEarned,
      usedHint: _hintShown,
      answer: (widget.level.type == PuzzleType.memoryMatch || widget.level.type == PuzzleType.mazePath) ? null : widget.level.answer,
      proof: widget.level.type == PuzzleType.memoryMatch
          ? {
              'kind': 'memory_match',
              'cards': _deck,
              'pairs': _memoryPairs(),
            }
          : widget.level.type == PuzzleType.mazePath
              ? {'kind': 'maze_path', 'path': _mazePath}
              : null,
      xpEarned: 10 + widget.level.difficulty * 2 + _starsEarned * 2,
    );
    try { unawaited(SyncService().syncPending().then<void>((_) {}).catchError((_) {})); } catch (_) { /* Local progress remains saved. */ }
    await _attemptService.clear(widget.level.id);
    await LevelSessionService.instance.clearDraft(widget.level.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _won = true;
      _message = 'ممتاز! حللت التحدي بنجاح.';
    });
    unawaited(GameSettingsService.successFeedback());
    unawaited(_advanceToNextLevel());
  }

  Future<void> _advanceToNextLevel() async {
    if (_advancing) return;
    _advancing = true;
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    final done = await _progress.completed();
    final next = nextPlayableLevelAfter(widget.level.id, done);
    if (!mounted) return;
    if (next == null) {
      await LevelSessionService.instance.clearActive(expectedLevelId: widget.level.id);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('رائع! أكملت جميع مراحل لُغز.')),
      );
      return;
    }
    // Ads are optional: any SDK/storage failure must never stop progression.
    try {
      await RewardedHintAds.showMilestoneInterstitial(
        completedLevels: done.length,
      );
    } catch (error, stack) {
      debugPrint('CHALLENGE MILESTONE AD ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;
    await LevelSessionService.instance.clearDraft(widget.level.id);
    await LevelSessionService.instance.activate(next.id);
    if (!mounted) return;
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => next.isRemote
            ? RemotePuzzleScreen(level: next)
            : PuzzleScreen(level: next),
      ),
    );
  }

  Future<void> _choose(int index) async {
    if (_busy || _won || _attemptLocked) return;
    if (index == widget.level.correctChoice) {
      await _finish();
    } else {
      await _registerMistake('ليست هذه الإجابة. حلّل اللغز وحاول مجدداً.');
    }
  }

  Future<void> _showHint() async {
    if (_busy || _hintBusy || _won) return;
    if (_firstHintApplied) {
      setState(() => _message = 'استخدمت التلميح الأول في هذه المرحلة بالفعل.');
      return;
    }
    setState(() => _hintBusy = true);
    bool? alreadyUsed;
    try {
      alreadyUsed = await HintService.instance.hasFirstHint(widget.level.id);
    } catch (_) {
      alreadyUsed = null;
    }
    if (!mounted) return;
    if (alreadyUsed == null || alreadyUsed) {
      setState(() {
        _hintBusy = false;
        if (alreadyUsed == true) {
          _firstHintApplied = true;
          _hintShown = true;
          _message = 'استخدمت التلميح الأول في هذه المرحلة بالفعل.';
        } else {
          _message = 'تعذر التحقق من حالة التلميح. حاول مرة أخرى.';
        }
      });
      _saveDraft();
      return;
    }
    var unlocked = false;
    try {
      unlocked = await HintService.instance.unlockFirstHint(widget.level.id);
    } catch (_) {
      unlocked = false;
    }
    if (!mounted) return;
    var remaining = HintService.maxHearts;
    try {
      remaining = await HintService.instance.hearts();
    } catch (_) {
      // Keep the applied local action responsive if refreshing the counter fails.
    }
    if (!mounted) return;
    setState(() {
      _hintBusy = false;
      if (unlocked) {
        _firstHintApplied = true;
        _hintShown = true;
        _message = _contextualHint(second: false);
      } else {
        _message = remaining == 0
            ? 'نفدت قلوب التلميح. يعود قلب جديد كل 30 دقيقة.'
            : 'تعذر فتح التلميح الآن. حاول مرة أخرى.';
      }
    });
    _saveDraft();
  }

  Future<void> _showSecondHint() async {
    if (_busy || _hintBusy || _won) return;
    if (_secondHintApplied) {
      setState(() => _message = 'استخدمت التلميح الإضافي في هذه المرحلة بالفعل.');
      return;
    }
    setState(() => _hintBusy = true);
    bool? alreadyUsed;
    try {
      alreadyUsed = await HintService.instance.hasSecondHint(widget.level.id);
    } catch (_) {
      alreadyUsed = null;
    }
    if (!mounted) return;
    if (alreadyUsed == null || alreadyUsed) {
      setState(() {
        _hintBusy = false;
        if (alreadyUsed == true) {
          _hasSecondHintCached = true;
          _secondHintApplied = true;
          _hintShown = true;
          _message = 'استخدمت التلميح الإضافي في هذه المرحلة بالفعل.';
        } else {
          _message = 'تعذر التحقق من حالة التلميح الإضافي. حاول مرة أخرى.';
        }
      });
      _saveDraft();
      return;
    }
    var earned = false;
    if (RewardedHintAds.canRequestAds) {
      try {
        earned = await RewardedHintAds.showSecondHintReward(levelId: widget.level.id);
        if (earned) {
          earned = await HintService.instance.grantRewardedSecondHint(widget.level.id);
        }
      } catch (_) {
        earned = false;
      }
    }
    if (!mounted) return;
    setState(() {
      _hintBusy = false;
      if (earned) {
        _hintShown = true;
        _hasSecondHintCached = true;
        _secondHintApplied = true;
        _message = _contextualHint(second: true);
      } else {
        _message = RewardedHintAds.canRequestAds
            ? 'لم تكتمل مشاهدة الإعلان؛ لم يُفتح التلميح.'
            : 'الإعلان غير متاح حالياً. يمكنك متابعة اللعب دون انتظار.';
      }
    });
    _saveDraft();
    if (widget.level.type == PuzzleType.memoryMatch &&
        _matched.length == _deck.length && _deck.isNotEmpty) {
      unawaited(_finish());
    }
  }

  String _contextualHint({required bool second}) {
    final level = widget.level;
    switch (level.type) {
      case PuzzleType.memoryMatch:
        final remaining = List<int>.generate(_deck.length, (i) => i)
            .where((i) => !_matched.contains(i))
            .toList();
        if (remaining.isNotEmpty) {
          final target = _deck[remaining.first];
          final pair = remaining.where((i) => _deck[i] == target).take(2).toList();
          if (pair.length == 2) {
            _hintRevealTimer?.cancel();
            _mismatchTimer?.cancel();
            if (second) {
              _flipped.clear();
              _mismatchPending = false;
              _matched.addAll(pair);
              return 'مساعدة إضافية: أكملنا لك هذا الزوج. تابع مطابقة البطاقات المتبقية.';
            }
            _flipped
              ..clear()
              ..addAll(pair);
            _mismatchPending = true;
            _hintRevealTimer = Timer(const Duration(milliseconds: 1500), () {
              if (mounted) {
                setState(() { _flipped.clear(); _mismatchPending = false; });
                _saveDraft();
              }
            });
            return 'كشفنا لك موضعي زوج متطابق. احفظ المكانين ثم طابقهما.';
          }
        }
        return 'لا توجد أزواج غير مكتشفة متبقية؛ أكمل البطاقات المفتوحة.';
      case PuzzleType.mazePath:
        final current = _mazePath.isEmpty ? level.mazeStart : _mazePath.last;
        final route = _shortestMazePath(current, level.mazeEnd);
        _hintedMazeCells
          ..clear()
          ..addAll(route.skip(1).take(second ? 3 : 1));
        return _hintedMazeCells.isEmpty
            ? 'أنت قريب من المخرج؛ راجع المسار الذي سلكته.'
            : second
                ? 'أضأنا لك الخطوات التالية من المسار الصحيح.'
                : 'أضأنا لك الخانة التالية الصحيحة؛ اضغطها لمتابعة الطريق.';
      case PuzzleType.quickChoice:
      case PuzzleType.oddOneOut:
      case PuzzleType.logicRiddle:
      case PuzzleType.visualPattern:
      case PuzzleType.pictureLogic:
        final wrong = List<int>.generate(level.options.length, (i) => i)
            .where((i) => i != level.correctChoice && !_hintEliminatedChoices.contains(i))
            .toList();
        _hintEliminatedChoices.addAll(wrong.take(second ? 2 : 1));
        return _hintEliminatedChoices.isEmpty
            ? 'راجع الخيارات وقارنها بشروط السؤال.'
            : second
                ? 'استبعدنا خيارين غير صحيحين. ركّز على الخيارات المتبقية.'
                : 'شطبنا خياراً غير صحيح. قارن الخيارات الباقية بالسؤال.';
      default:
        if (level.options.length > 1 &&
            level.correctChoice >= 0 &&
            level.correctChoice < level.options.length) {
          final wrong = List<int>.generate(level.options.length, (i) => i)
              .where((i) => i != level.correctChoice &&
                  !_hintEliminatedChoices.contains(i));
          final removed = wrong.take(second ? 2 : 1).toList();
          _hintEliminatedChoices.addAll(removed);
          if (removed.isNotEmpty) {
            return 'شطبنا ${removed.length} من الخيارات غير الصحيحة.';
          }
        }
        return second ? level.secondHint : level.hint;
    }
  }

  List<int> _shortestMazePath(int start, int end) {
    final level = widget.level;
    final total = level.mazeRows * level.mazeCols;
    if (level.mazeRows < 1 || level.mazeCols < 1 || total > 100 ||
        start < 0 || end < 0 || start >= total || end >= total ||
        level.mazeBlocked.contains(start) || level.mazeBlocked.contains(end)) {
      return const [];
    }
    final queue = <int>[start];
    final previous = <int, int?>{start: null};
    for (var cursor = 0; cursor < queue.length; cursor++) {
      final current = queue[cursor];
      if (current == end) break;
      final row = current ~/ level.mazeCols;
      final col = current % level.mazeCols;
      final neighbors = <int>[
        if (row > 0) current - level.mazeCols,
        if (row + 1 < level.mazeRows) current + level.mazeCols,
        if (col > 0) current - 1,
        if (col + 1 < level.mazeCols) current + 1,
      ];
      for (final next in neighbors) {
        if (level.mazeBlocked.contains(next) || previous.containsKey(next)) continue;
        previous[next] = current;
        queue.add(next);
      }
    }
    if (!previous.containsKey(end)) return const [];
    final path = <int>[];
    int? node = end;
    while (node != null) {
      path.add(node);
      node = previous[node];
    }
    return path.reversed.toList();
  }

  List<List<int>> _memoryPairs() {
    final positions = <String, List<int>>{};
    for (var i = 0; i < _deck.length; i++) {
      (positions[_deck[i]] ??= <int>[]).add(i);
    }
    return positions.values.map((pair) => pair).toList();
  }

  void _flip(int index) {
    if (_memoryPreview || _won || _attemptLocked || _mismatchPending || _matched.contains(index) || _flipped.contains(index) || _flipped.length == 2) return;
    unawaited(GameSettingsService.selectionFeedback());
    var completed = false;
    var mismatch = false;
    setState(() {
      _flipped.add(index);
      _message = '';
      if (_flipped.length == 2 && _deck[_flipped[0]] == _deck[_flipped[1]]) {
        _matched.addAll(_flipped);
        _flipped.clear();
        completed = _matched.length == _deck.length;
      } else if (_flipped.length == 2) {
        _mismatchPending = true;
        mismatch = true;
        _message = 'ركز في موضعي البطاقتين؛ ستختفيان تلقائياً.';
      }
    });
    _saveDraft();
    if (completed) unawaited(_finish());
    if (mismatch) {
      unawaited(_registerMistake('ركز في موضعي البطاقتين؛ ستختفيان تلقائياً.'));
      _mismatchTimer?.cancel();
      _mismatchTimer = Timer(const Duration(milliseconds: 900), () {
        if (mounted) _hideMismatch(clearMessage: true);
      });
    }
  }

  void _hideMismatch({bool clearMessage = false}) {
    if (_flipped.length == 2 && !_matched.contains(_flipped.first)) {
      _mismatchTimer?.cancel();
      setState(() {
        _flipped.clear();
        _mismatchPending = false;
        if (clearMessage) _message = '';
      });
      _saveDraft();
    }
  }

  @override
  void dispose() {
    _mismatchTimer?.cancel();
    _memoryPreviewTimer?.cancel();
    _hintRevealTimer?.cancel();
    _attemptTimer?.cancel();
    super.dispose();
  }

  void _tapMazeCell(int index) {
    if (_won || _busy || _attemptLocked) return;
    final level = widget.level;
    if (level.mazeBlocked.contains(index)) {
      unawaited(_registerMistake('هذا الطريق مغلق. ارجع خطوة أو أعد المحاولة.'));
      return;
    }
    if (_mazePath.length > 1 && index == _mazePath[_mazePath.length - 2]) {
      setState(() {
        _mazePath.removeLast();
        _message = '';
      });
      _saveDraft();
      return;
    }
    if (_mazePath.contains(index)) return;
    final current = _mazePath.last;
    final currentRow = current ~/ level.mazeCols;
    final currentCol = current % level.mazeCols;
    final nextRow = index ~/ level.mazeCols;
    final nextCol = index % level.mazeCols;
    final adjacent = (currentRow - nextRow).abs() + (currentCol - nextCol).abs() == 1;
    if (!adjacent) {
      unawaited(_registerMistake('تحرك إلى خانة مجاورة فقط.'));
      return;
    }
    setState(() {
      _mazePath.add(index);
      _hintedMazeCells.remove(index);
      _message = '';
    });
    _saveDraft();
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
    _saveDraft();
  }

  @override
  Widget build(BuildContext context) {
    final memory = widget.level.type == PuzzleType.memoryMatch;
    final maze = widget.level.type == PuzzleType.mazePath;
    return WillPopScope(
      onWillPop: _confirmExit,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: Center(child: SingleChildScrollView(child: Column(children: [
        if (!memory) PuzzleSymbol(symbol: widget.level.emoji, size: 76),
        if (!memory) const SizedBox(height: 16),
        Text(widget.level.clue, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 16, height: 1.6)),
        const SizedBox(height: 24),
        if (memory) _memoryBoard() else if (maze) _mazeBoard() else _choiceBoard(),
      ])))),
      if (_attemptLocked)
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('انتظر $_cooldownSeconds ثانية قبل المحاولة التالية.', textAlign: TextAlign.center, style: const TextStyle(color: LughzTheme.gold, fontWeight: FontWeight.w800))),
      if (_message.isNotEmpty)
        Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_message, textAlign: TextAlign.center, style: TextStyle(color: _won ? LughzTheme.mint : LughzTheme.gold, fontWeight: FontWeight.bold))),
      if (_won)
        FilledButton.icon(onPressed: _advancing ? null : _advanceToNextLevel, icon: const Icon(Icons.arrow_forward_rounded), label: const Text('انتقل للمرحلة التالية'))
      else if (memory) ...[
        if (_memoryPreview) const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('احفظ أماكن البطاقات المتطابقة', style: TextStyle(color: LughzTheme.gold, fontWeight: FontWeight.w800))),
        OutlinedButton(onPressed: !_busy && !_attemptLocked && _flipped.length == 2 ? _hideMismatch : null, child: const Text('إخفاء الآن')),
        if (maze == false) const SizedBox.shrink(),
        _hintButtons(),
      ]
      else ...[
        if (maze) OutlinedButton(onPressed: _busy || _attemptLocked ? null : _resetMaze, child: const Text('إعادة المسار')),
        _hintButtons(),
      ],
    ]));
  }

  Widget _hintButtons() => Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          OutlinedButton.icon(
            onPressed: _busy || _hintBusy || _memoryPreview || _firstHintApplied ? null : _showHint,
            icon: const Icon(Icons.lightbulb_outline),
            label: Text(_firstHintApplied ? 'تم استخدام التلميح الأول' : 'التلميح الأول • قلب'),
          ),
          OutlinedButton.icon(
            onPressed: _busy || _hintBusy || _memoryPreview || _secondHintApplied
                ? null
                : RewardedHintAds.canRequestAds || _secondHintUnlocked
                    ? _showSecondHint
                    : null,
            icon: const Icon(Icons.ondemand_video_outlined),
            label: Text(RewardedHintAds.canRequestAds
                ? (_secondHintApplied ? 'تم استخدام التلميح الإضافي' : 'التلميح الثاني • إعلان')
                : 'الإعلان غير متاح'),
          ),
        ],
      );

  Widget _choiceBoard() {
    final options = widget.level.options;
    if (options.isEmpty) return const Text('بيانات هذا التحدي غير مكتملة.', textAlign: TextAlign.center);
    return Column(children: List.generate(options.length, (i) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SizedBox(width: double.infinity, child: FilledButton.tonal(
        onPressed: _busy || _won || _attemptLocked || _hintEliminatedChoices.contains(i) ? null : () => _choose(i),
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), backgroundColor: const Color(0xFF493343), foregroundColor: Colors.white),
        child: Text(_hintEliminatedChoices.contains(i) ? 'تم استبعاد هذا الخيار' : options[i], style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _hintEliminatedChoices.contains(i) ? Colors.white38 : Colors.white, decoration: _hintEliminatedChoices.contains(i) ? TextDecoration.lineThrough : null)),
      )),
    )));
  }

  Widget _memoryBoard() {
    if (_deck.isEmpty) return const Text('بيانات بطاقات الذاكرة غير متوفرة.');
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _deck.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 9, mainAxisSpacing: 9, childAspectRatio: 1.1),
      itemBuilder: (context, i) {
        final visible = _memoryPreview || _matched.contains(i) || _flipped.contains(i);
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _memoryPreview || _attemptLocked ? null : () => _flip(i),
          child: Container(
            decoration: BoxDecoration(color: visible ? LughzTheme.mint.withOpacity(.2) : const Color(0xFF493343), borderRadius: BorderRadius.circular(14), border: Border.all(color: LughzTheme.mint.withOpacity(.35))),
            alignment: Alignment.center,
            child: visible
                ? PuzzleSymbol(symbol: _deck[i], size: 30)
                : const Icon(Icons.help_outline_rounded, color: LughzTheme.mint, size: 31),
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
        Icon(Icons.flag_circle, color: LughzTheme.mint), SizedBox(width: 5), Text('البداية'),
        SizedBox(width: 22), Icon(Icons.outlined_flag, color: LughzTheme.gold), SizedBox(width: 5), Text('النهاية'),
      ]),
      const SizedBox(height: 12),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 330),
        child: GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: count,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: level.mazeCols, crossAxisSpacing: 8, mainAxisSpacing: 8),
          itemBuilder: (context, index) {
            final blocked = level.mazeBlocked.contains(index);
            final visited = _mazePath.contains(index);
            final hinted = _hintedMazeCells.contains(index);
            final start = index == level.mazeStart;
            final end = index == level.mazeEnd;
            final color = blocked
                ? const Color(0xFF17121B)
                : hinted
                    ? LughzTheme.gold.withOpacity(.38)
                    : visited
                        ? LughzTheme.mint.withOpacity(.35)
                        : const Color(0xFF493343);
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: blocked || _attemptLocked ? null : () => _tapMazeCell(index),
              child: Container(
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14), border: Border.all(color: hinted ? LughzTheme.gold : start ? LughzTheme.mint : end ? LughzTheme.gold : Colors.white12, width: hinted || start || end ? 2 : 1)),
                alignment: Alignment.center,
                child: Text(blocked ? '×' : start ? 'بداية' : end ? 'خروج' : visited ? '${_mazePath.indexOf(index) + 1}' : '', style: TextStyle(color: blocked ? Colors.white24 : Colors.white, fontWeight: FontWeight.w900, fontSize: start || end ? 13 : 20)),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 10),
      Text('عدد خطواتك: ${_mazePath.length - 1}', style: const TextStyle(color: LughzTheme.muted)),
    ]);
  }
}
