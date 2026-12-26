import 'dart:async';
import 'package:flutter/material.dart';
import '../models.dart';
import '../content.dart';
import '../services/progress_service.dart';
import '../services/hint_service.dart';
import '../services/level_rules.dart';
import '../services/level_attempt_service.dart';
import '../services/level_session_service.dart';
import '../services/relation_logic.dart';
import '../services/sync_service.dart';
import '../services/rewarded_hint_ads.dart';
import '../services/game_settings_service.dart';
import '../theme.dart';
import 'puzzle_screen.dart';
import 'remote_puzzle_screen.dart';

/// Interactive engine for the relation-style puzzle types:
/// connectPairs, commonLink, multiSelect and sequenceOrder.
class RelationEngine extends StatefulWidget {
  const RelationEngine({
    super.key,
    required this.level,
    this.hardTimeExpired = false,
    this.skipAttemptRestorationForTesting = false,
  });

  final PuzzleLevel level;
  final bool hardTimeExpired;

  /// Avoids the asynchronous attempt-history read in focused widget tests.
  /// Gameplay still records attempts normally; production defaults to false.
  final bool skipAttemptRestorationForTesting;

  /// Types handled by this engine.
  static const handledTypes = <PuzzleType>{
    PuzzleType.connectPairs,
    PuzzleType.commonLink,
    PuzzleType.multiSelect,
    PuzzleType.sequenceOrder,
  };

  @override
  State<RelationEngine> createState() => _RelationEngineState();
}

class _RelationEngineState extends State<RelationEngine> {
  static const _pairPalette = <Color>[
    LughzTheme.mint,
    LughzTheme.gold,
    LughzTheme.coral,
    LughzTheme.violet,
    LughzTheme.blue,
    LughzTheme.lime,
  ];

  final _progress = ProgressService();
  final _attemptService = LevelAttemptService();
  Timer? _attemptTimer;

  // Shared state.
  String _message = '';
  bool _busy = false;
  bool _won = false;
  bool _hintShown = false;
  bool _firstHintApplied = false;
  bool _secondHintApplied = false;
  bool _secondHintUnlocked = false;
  bool _hintBusy = false;
  int _mistakes = 0; // Total mistakes for star calculation.
  int _wrongAttempts = 0;
  int _cooldownSeconds = 0;
  bool _attemptLocked = false;
  bool _draftReady = false;
  bool _advancing = false;
  bool get _attemptsExhausted => _attemptLocked;

  // connectPairs.
  late final List<int> _rightOrder;
  final Set<int> _matched = {};
  int? _selectedLeft;
  int? _selectedRight;

  // multiSelect and sequenceOrder.
  late final List<int> _displayOrder;
  final Set<int> _selected = {};
  final List<int> _placed = [];
  final Set<int> _hintEliminatedOptions = {};
  final Set<int> _hintEliminatedSelectionIndexes = {};
  // Track which board changes came from hints, separately from player progress.
  final Set<int> _hintMatchedPairIndexes = {};
  final Set<int> _hintPlacedIndexes = {};

  PuzzleLevel get _level => widget.level;
  int get _starsEarned => widget.hardTimeExpired || _hintShown || _mistakes >= 2
      ? 1
      : _mistakes == 1 ? 2 : 3;

  @override
  void initState() {
    super.initState();
    _rightOrder = deterministicOrder(_level.pairs.length, '${_level.id}:right');
    _displayOrder =
        deterministicOrder(_level.groupItems.length, '${_level.id}:items');
    unawaited(_restoreStartupState());
  }

  /// Restore persisted state in one ordered pass. The old parallel startup
  /// reads could race the first hint reservation and overwrite its entitlement
  /// before the visual hint action was applied.
  Future<void> _restoreStartupState() async {
    try {
      await _restoreDraft();
    } catch (error, stack) {
      debugPrint('RELATION DRAFT RESTORE ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;
    _reconcileRestoredHintFlags();
    try {
      await _restoreHintState();
    } catch (error, stack) {
      debugPrint('RELATION HINT RESTORE ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;
    // Draft and hint entitlements are required to render a correct hint action.
    // Attempt history is independent: waiting for its local/cloud read here
    // could leave the entire board (including both hint buttons) disabled when
    // the attempt queue or network is slow. Publish the ready state first.
    setState(() => _draftReady = true);

    // These operations are independent of hint restoration. Run them after the
    // board becomes interactive so a slow attempt lookup cannot block hints.
    unawaited(LevelSessionService.instance.activate(_level.id));
    if (!widget.skipAttemptRestorationForTesting) {
      unawaited(_restoreAttemptStateSafely());
    }
  }

  Future<void> _restoreAttemptStateSafely() async {
    try {
      await _restoreAttemptState().timeout(const Duration(seconds: 4));
    } catch (error, stack) {
      debugPrint('RELATION ATTEMPT RESTORE ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
  }

  Future<void> _restoreDraft() async {
    final draft = await LevelSessionService.instance.loadDraft(_level.id);
    if (!mounted) return;
    final matched = (draft['matched'] as List?)
        ?.whereType<num>().map((value) => value.toInt()).toList();
    final selected = (draft['selected'] as List?)
        ?.whereType<num>().map((value) => value.toInt()).toList();
    final placed = (draft['placed'] as List?)
        ?.whereType<num>().map((value) => value.toInt()).toList();
    if (matched != null) {
      _matched
        ..clear()
        ..addAll(matched.where((i) => i >= 0 && i < _level.pairs.length));
    }
    if (selected != null) {
      _selected
        ..clear()
        ..addAll(selected.where((i) => i >= 0 && i < _level.groupItems.length));
    }
    if (placed != null) {
      _placed
        ..clear()
        ..addAll(placed.where((i) => i >= 0 && i < _level.groupItems.length));
    }
    final selectedLeft = (draft['selectedLeft'] as num?)?.toInt();
    final selectedRight = (draft['selectedRight'] as num?)?.toInt();
    _selectedLeft = selectedLeft != null && selectedLeft >= 0 && selectedLeft < _level.pairs.length ? selectedLeft : null;
    _selectedRight = selectedRight != null && selectedRight >= 0 && selectedRight < _level.pairs.length ? selectedRight : null;
    _hintEliminatedOptions
      ..clear()
      ..addAll((draft['hintEliminatedOptions'] as List? ?? const [])
          .whereType<num>().map((value) => value.toInt())
          .where((i) => i >= 0 && i < _level.options.length));
    _hintEliminatedSelectionIndexes
      ..clear()
      ..addAll((draft['hintEliminatedSelectionIndexes'] as List? ?? const [])
          .whereType<num>().map((value) => value.toInt())
          .where((i) => i >= 0 && i < _level.groupItems.length));
    _hintMatchedPairIndexes
      ..clear()
      ..addAll((draft['hintMatchedPairIndexes'] as List? ?? const [])
          .whereType<num>().map((value) => value.toInt())
          .where((i) => i >= 0 && i < _level.pairs.length && _matched.contains(i)));
    _hintPlacedIndexes
      ..clear()
      ..addAll((draft['hintPlacedIndexes'] as List? ?? const [])
          .whereType<num>().map((value) => value.toInt())
          .where((i) => i >= 0 && i < _level.groupItems.length));
    _firstHintApplied = _firstHintApplied || draft['firstHintApplied'] == true;
    _secondHintApplied = _secondHintApplied || draft['secondHintApplied'] == true;
    _mistakes = (draft['mistakes'] as num?)?.toInt() ?? _mistakes;
    _wrongAttempts = (draft['wrongAttempts'] as num?)?.toInt() ?? _wrongAttempts;
  }

  void _saveDraft() {
    if (!_draftReady || _won) return;
    unawaited(LevelSessionService.instance.saveDraft(_level.id, {
      'matched': _matched.toList(),
      'selected': _selected.toList(),
      'placed': _placed,
      'selectedLeft': _selectedLeft,
      'selectedRight': _selectedRight,
      'hintEliminatedOptions': _hintEliminatedOptions.toList(),
      'hintEliminatedSelectionIndexes': _hintEliminatedSelectionIndexes.toList(),
      'hintMatchedPairIndexes': _hintMatchedPairIndexes.toList(),
      'hintPlacedIndexes': _hintPlacedIndexes.toList(),
      'firstHintApplied': _firstHintApplied,
      'secondHintApplied': _secondHintApplied,
      'mistakes': _mistakes,
      'wrongAttempts': _wrongAttempts,
    }));
  }

  Future<void> _restoreHintState() async {
    // Read entitlements from their single source of truth after the draft has
    // loaded. Avoid parallel legacy-wrapper reads during hint initialization.
    final first = await HintService.instance.hasFirstHint(_level.id);
    final second = await HintService.instance.hasSecondHint(_level.id);
    if (!mounted) return;
    setState(() {
      // An entitlement only means the heart/ad was already consumed. It does
      // not prove that its visual action was saved in the level draft. Keep
      // applied-state separate so a restored level can replay the action
      // locally without charging the player again.
      _hintShown = first || second;
      _secondHintUnlocked = second;
    });
  }

  Future<void> _restoreAttemptState() async {
    final state = await _attemptService.state(_level.id);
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
    if (_busy || _won || _attemptsExhausted) return;
    setState(() => _busy = true);
    final level = _level;
    await _progress.complete(
      level.id,
      difficulty: level.difficulty,
      starsEarned: _starsEarned,
      usedHint: _hintShown,
      answer: serverAnswerFor(level),
      xpEarned: 10 + level.difficulty * 2 + _starsEarned * 2,
    );
    unawaited(SyncService().syncPending().then<void>((_) {}).catchError((_) {}));
    await _attemptService.clear(level.id);
    await LevelSessionService.instance.clearDraft(level.id);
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
    final completed = await _progress.completed();
    final next = nextPlayableLevelAfter(_level.id, completed);
    if (!mounted) return;
    if (next == null) {
      await LevelSessionService.instance.clearActive(expectedLevelId: _level.id);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('رائع! أكملت جميع مراحل لُغز.')),
      );
      return;
    }
    // Interstitial failure is non-fatal; never trap the player on this stage.
    try {
      await RewardedHintAds.showMilestoneInterstitial(
        completedLevels: completed.length,
      );
    } catch (error, stack) {
      debugPrint('RELATION MILESTONE AD ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;
    await LevelSessionService.instance.clearDraft(_level.id);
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

  Future<void> _mistake(String message) async {
    if (_attemptsExhausted || _won || _busy) return;
    final state = await _attemptService.recordWrong(_level.id);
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

  @override
  void dispose() {
    _attemptTimer?.cancel();
    super.dispose();
  }

  bool get _firstHintEffectNeedsRecovery {
    switch (_level.type) {
      case PuzzleType.commonLink:
        final possible = (_level.options.length - 1).clamp(0, 1000000).toInt();
        return _hintEliminatedOptions.length < (possible == 0 ? 0 : 1);
      case PuzzleType.multiSelect:
        if (_level.correctIndexes.isEmpty) return false;
        final possible = (_level.groupItems.length -
                _level.correctIndexes.toSet().length)
            .clamp(0, 1000000).toInt();
        return _hintEliminatedSelectionIndexes.length < (possible == 0 ? 0 : 1);
      case PuzzleType.connectPairs:
        if (_level.pairs.isEmpty || _matched.length == _level.pairs.length) {
          return false;
        }
        return _hintMatchedPairIndexes.isEmpty;
      case PuzzleType.sequenceOrder:
        if (_level.groupItems.isEmpty || _placed.length == _level.groupItems.length) {
          return false;
        }
        return _hintPlacedIndexes.isEmpty;
      default:
        return false;
    }
  }

  bool get _secondHintEffectNeedsRecovery {
    if (_level.type == PuzzleType.commonLink) {
      final possible = (_level.options.length - 1).clamp(0, 1000000).toInt();
      final expected = (_firstHintApplied ? 3 : 2).clamp(0, possible).toInt();
      return _hintEliminatedOptions.length < expected;
    }
    if (_level.type == PuzzleType.multiSelect &&
        _level.correctIndexes.isNotEmpty) {
      final possible = (_level.groupItems.length -
              _level.correctIndexes.toSet().length)
          .clamp(0, 1000000).toInt();
      final expected = (_firstHintApplied ? 3 : 2).clamp(0, possible).toInt();
      return _hintEliminatedSelectionIndexes.length < expected;
    }
    if (_level.type == PuzzleType.connectPairs) {
      if (_level.pairs.isEmpty || _matched.length == _level.pairs.length) {
        return false;
      }
      final expected = (_firstHintApplied ? 3 : 2).clamp(0, _level.pairs.length).toInt();
      return _hintMatchedPairIndexes.length < expected;
    }
    if (_level.type == PuzzleType.sequenceOrder) {
      if (_level.groupItems.isEmpty || _placed.length == _level.groupItems.length) {
        return false;
      }
      final expected = (_firstHintApplied ? 3 : 2).clamp(0, _level.groupItems.length).toInt();
      return _hintPlacedIndexes.length < expected;
    }
    return false;
  }

  void _reconcileRestoredHintFlags() {
    if (_firstHintApplied && _firstHintEffectNeedsRecovery) {
      _firstHintApplied = false;
    }
    if (_secondHintApplied && _secondHintEffectNeedsRecovery) {
      _secondHintApplied = false;
    }
  }

  void _commitFirstHintEffect() {
    setState(() {
      _hintBusy = false;
      _firstHintApplied = true;
      _hintShown = true;
      _message = _applyInteractiveHint(second: false);
    });
    _saveDraft();
    _finishIfHintSolved();
  }

  Future<void> _showHint() async {
    if (_hintBusy || _won || _busy || !_draftReady) return;
    if (_firstHintApplied && !_firstHintEffectNeedsRecovery) {
      setState(() => _message = 'استخدمت التلميح الأول في هذه المرحلة بالفعل.');
      return;
    }

    setState(() => _hintBusy = true);
    unawaited(GameSettingsService.feedback());

    // This is the single idempotent claim operation. It returns true when the
    // hint was already unlocked, without spending a second heart. Avoid a
    // separate hasFirstHint() read followed by unlockFirstHint(): that split
    // allowed restore/sync races between the read and the reservation.
    var unlocked = false;
    try {
      unlocked = await HintService.instance.unlockFirstHint(_level.id);
    } catch (error, stack) {
      debugPrint('RELATION FIRST HINT ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;

    if (unlocked) {
      _commitFirstHintEffect();
    } else {
      setState(() {
        _hintBusy = false;
        _message = 'نفدت قلوب التلميح أو تعذر الاتصال. حاول مرة أخرى لاحقاً.';
      });
    }
  }

  Future<void> _showSecondHint() async {
    if (_hintBusy || _won || _busy || !_draftReady) return;
    if (_secondHintApplied && !_secondHintEffectNeedsRecovery) {
      setState(() => _message = 'استخدمت التلميح الإضافي في هذه المرحلة بالفعل.');
      return;
    }

    setState(() => _hintBusy = true);
    unawaited(GameSettingsService.feedback());

    bool? alreadyUnlocked;
    try {
      alreadyUnlocked = await HintService.instance.hasSecondHint(_level.id);
    } catch (error, stack) {
      debugPrint('RELATION SECOND HINT CHECK ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;

    if (alreadyUnlocked == null) {
      setState(() {
        _hintBusy = false;
        _message = 'تعذر التحقق من حالة التلميح الإضافي. حاول مرة أخرى.';
      });
      return;
    }

    var earned = alreadyUnlocked;
    if (!alreadyUnlocked && RewardedHintAds.canRequestAds) {
      try {
        earned = await RewardedHintAds.showSecondHintReward(levelId: _level.id);
        if (earned) {
          earned = await HintService.instance.grantRewardedSecondHint(_level.id);
        }
      } catch (error, stack) {
        debugPrint('RELATION SECOND HINT ERROR: $error');
        debugPrintStack(stackTrace: stack);
        earned = false;
      }
    }
    if (!mounted) return;

    setState(() {
      _hintBusy = false;
      if (earned) {
        _hintShown = true;
        _secondHintUnlocked = true;
        _secondHintApplied = true;
        // Apply once whether this is a newly earned reward or an entitlement
        // restored after its board draft was interrupted.
        _message = _applyInteractiveHint(second: true);
      } else {
        _message = RewardedHintAds.canRequestAds
            ? 'لم تكتمل مشاهدة الإعلان أو لم يتوفر إعلان. لم يُفتح التلميح.'
            : 'الإعلان غير متاح حالياً. يمكنك متابعة اللعب دون انتظار.';
      }
    });
    _saveDraft();
    if (earned) _finishIfHintSolved();
  }

  void _finishIfHintSolved() {
    if (_level.type == PuzzleType.connectPairs &&
        _matched.length == _level.pairs.length && _level.pairs.isNotEmpty) {
      unawaited(_finish());
    } else if (_level.type == PuzzleType.sequenceOrder &&
        _placed.length == _level.groupItems.length && _level.groupItems.isNotEmpty) {
      unawaited(_finish());
    }
  }

  String _applyInteractiveHint({required bool second}) {
    final count = second ? 2 : 1;
    switch (_level.type) {
      case PuzzleType.connectPairs:
        final nextPairs = List<int>.generate(_level.pairs.length, (i) => i)
            .where((i) => !_matched.contains(i))
            .take(count)
            .toList();
        _matched.addAll(nextPairs);
        _hintMatchedPairIndexes.addAll(nextPairs);
        _selectedLeft = null;
        _selectedRight = null;
        return nextPairs.isEmpty
            ? 'لا توجد توصيلات متبقية تحتاج إلى مساعدة.'
            : 'وصلنا لك ${nextPairs.length} من العلاقات الصحيحة. أكمل البقية بنفس الفكرة.';
      case PuzzleType.commonLink:
        final wrong = List<int>.generate(_level.options.length, (i) => i)
            .where((i) => i != _level.correctChoice &&
                !_hintEliminatedOptions.contains(i))
            .toList();
        final removed = wrong.take(count).toList();
        _hintEliminatedOptions.addAll(removed);
        return removed.isEmpty
            ? 'راجع الخيار المتبقي وقارنه بالعناصر الأربعة.'
            : 'شطبنا ${removed.length == 1 ? 'خياراً واحداً' : 'خيارين'} لا يطابقان العناصر كلها.';
      case PuzzleType.multiSelect:
        if (_level.correctIndexes.isEmpty) {
          return second ? _level.secondHint : _level.hint;
        }
        final wrong = List<int>.generate(_level.groupItems.length, (i) => i)
            .where((i) => !_level.correctIndexes.contains(i) &&
                !_hintEliminatedSelectionIndexes.contains(i))
            .toList();
        final removed = wrong.take(count).toList();
        _hintEliminatedSelectionIndexes.addAll(removed);
        _selected.removeAll(removed);
        return removed.isEmpty
            ? 'تم استبعاد العناصر غير المناسبة بالفعل؛ اختر العناصر المطابقة للشرط.'
            : 'استبعدنا ${removed.length} من العناصر التي لا تنتمي إلى المجموعة.';
      case PuzzleType.sequenceOrder:
        // Keep any correct prefix already placed, discard only the incorrect
        // suffix, then reveal the next one or two canonical positions.
        var correctPrefix = 0;
        while (correctPrefix < _placed.length &&
            _placed[correctPrefix] == correctPrefix) {
          correctPrefix++;
        }
        if (correctPrefix < _placed.length) {
          _placed.removeRange(correctPrefix, _placed.length);
        }
        final targetCount =
            (correctPrefix + count).clamp(0, _level.groupItems.length);
        while (_placed.length < targetCount) {
          _placed.add(_placed.length);
        }
        for (var index = correctPrefix; index < targetCount; index++) {
          _hintPlacedIndexes.add(index);
        }
        return _placed.isEmpty
            ? 'لا توجد عناصر متاحة لترتيبها.'
            : second
                ? 'ثبتنا لك العنصرين التاليين في موضعيهما الصحيحين.'
                : 'وضعنا لك العنصر التالي في موضعه الصحيح.';
      default:
        return second ? _level.secondHint : _level.hint;
    }
  }

  // ---------------------------------------------------------------- pairs

  void _tapPair(int pairIndex, bool isLeft) {
    if (_busy || _won || _attemptsExhausted || _matched.contains(pairIndex)) return;
    setState(() {
      _message = '';
      if (isLeft) {
        _selectedLeft = _selectedLeft == pairIndex ? null : pairIndex;
      } else {
        _selectedRight = _selectedRight == pairIndex ? null : pairIndex;
      }
    });
    _saveDraft();
    final left = _selectedLeft;
    final right = _selectedRight;
    if (left == null || right == null) return;
    if (pairMatches(left, right)) {
      setState(() {
        _matched.add(left);
        _selectedLeft = null;
        _selectedRight = null;
      });
      _saveDraft();
      unawaited(GameSettingsService.feedback());
      if (_matched.length == _level.pairs.length) unawaited(_finish());
    } else {
      setState(() {
        _selectedLeft = null;
        _selectedRight = null;
      });
      _saveDraft();
      unawaited(_mistake('هذه العلاقة غير صحيحة. فكّر في الرابط بين العنصرين.'));
    }
  }

  Widget _pairTile(String text, int pairIndex, {required bool isLeft}) {
    final matched = _matched.contains(pairIndex);
    final selected =
        isLeft ? _selectedLeft == pairIndex : _selectedRight == pairIndex;
    final base = _pairPalette[pairIndex % _pairPalette.length];
    final fill = matched
        ? base.withValues(alpha: .28)
        : selected
            ? LughzTheme.violet.withValues(alpha: .55)
            : const Color(0xFF2B4350);
    final border = matched
        ? base
        : selected
            ? LughzTheme.mint
            : Colors.white12;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap:
            matched || _won || _busy ? null : () => _tapPair(pairIndex, isLeft),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(14),
            border:
                Border.all(color: border, width: matched || selected ? 2 : 1),
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.w800, height: 1.35),
          ),
        ),
      ),
    );
  }

  Widget _pairsBoard() {
    final pairs = _level.pairs;
    if (pairs.isEmpty)
      return const Text('بيانات هذا التحدي غير مكتملة.',
          textAlign: TextAlign.center);
    return Column(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child: Column(children: [
          for (var i = 0; i < pairs.length; i++)
            _pairTile(pairs[i].left, i, isLeft: true),
        ])),
        const SizedBox(width: 12),
        Expanded(
            child: Column(children: [
          for (final index in _rightOrder)
            _pairTile(pairs[index].right, index, isLeft: false),
        ])),
      ]),
      Text('تم توصيل ${_matched.length} من ${pairs.length}',
          style: const TextStyle(color: LughzTheme.muted)),
    ]);
  }

  // --------------------------------------------------------- common link

  Future<void> _chooseOption(int index) async {
    if (_busy || _won || _attemptsExhausted) return;
    if (index == _level.correctChoice) {
      await _finish();
    } else {
      unawaited(_mistake('ليس هذا هو الرابط. تأمّل العناصر مرة أخرى.'));
    }
  }

  Widget _itemChip(String text,
      {bool selected = false, bool eliminated = false, VoidCallback? onTap, String? badge}) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: eliminated
              ? LughzTheme.coral.withOpacity(.10)
              : selected
                  ? LughzTheme.mint.withValues(alpha: .22)
                  : const Color(0xFF2B4350),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: eliminated ? LughzTheme.coral.withOpacity(.55) : selected ? LughzTheme.mint : Colors.white12,
              width: selected || eliminated ? 2 : 1),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (badge != null) ...[
            Text(badge,
                style: const TextStyle(
                    color: LughzTheme.gold, fontWeight: FontWeight.w900)),
            const SizedBox(width: 6),
          ],
          Flexible(
              child: Text(text,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: eliminated ? Colors.white38 : Colors.white,
                    decoration: eliminated ? TextDecoration.lineThrough : TextDecoration.none,
                  ))),
        ]),
      ),
    );
  }

  Widget _linkBoard() {
    final options = _level.options;
    if (options.isEmpty || _level.groupItems.isEmpty) {
      return const Text('بيانات هذا التحدي غير مكتملة.',
          textAlign: TextAlign.center);
    }
    return Column(children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: LughzTheme.panel,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: LughzTheme.mint.withValues(alpha: .25)),
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 9,
          runSpacing: 9,
          children: [for (final item in _level.groupItems) _itemChip(item)],
        ),
      ),
      const SizedBox(height: 16),
      for (var i = 0; i < options.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.tonal(
              key: ValueKey(_hintEliminatedOptions.contains(i)
                  ? 'relation-option-eliminated-$i'
                  : 'relation-option-$i'),
              onPressed: _busy || _won || _attemptsExhausted || _hintEliminatedOptions.contains(i) ? null : () => _chooseOption(i),
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                backgroundColor: _hintEliminatedOptions.contains(i)
                    ? LughzTheme.coral.withOpacity(.10)
                    : const Color(0xFF2B4350),
                foregroundColor: Colors.white,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_hintEliminatedOptions.contains(i)) ...[
                    const Icon(Icons.remove_circle_outline_rounded,
                        color: LughzTheme.coral, size: 19),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(options[i],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: _hintEliminatedOptions.contains(i) ? Colors.white38 : Colors.white,
                        decoration: _hintEliminatedOptions.contains(i) ? TextDecoration.lineThrough : TextDecoration.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ]);
  }

  // ---------------------------------------------------------- multi select

  void _toggleItem(int index) {
    if (_busy || _won || _attemptsExhausted || _hintEliminatedSelectionIndexes.contains(index)) return;
    setState(() {
      _message = '';
      if (!_selected.remove(index)) _selected.add(index);
    });
    _saveDraft();
  }

  void _checkSelection() {
    if (_busy || _won || _selected.isEmpty) return;
    if (selectionIsCorrect(_selected, _level.correctIndexes)) {
      unawaited(_finish());
      return;
    }
    final diagnosis = selectionDiagnosis(_selected, _level.correctIndexes);
    unawaited(_mistake(diagnosis == 'extra'
        ? 'بين اختياراتك عنصر أو أكثر لا ينتمي إلى المجموعة.'
        : 'اختياراتك صحيحة حتى الآن، لكن ما زالت هناك عناصر ناقصة.'));
  }

  Widget _selectBoard() {
    final items = _level.groupItems;
    if (items.isEmpty)
      return const Text('بيانات هذا التحدي غير مكتملة.',
          textAlign: TextAlign.center);
    return Column(children: [
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 9,
        runSpacing: 9,
        children: [
          for (final index in _displayOrder)
            _itemChip(items[index],
                selected: _selected.contains(index),
                eliminated: _hintEliminatedSelectionIndexes.contains(index),
                onTap: _hintEliminatedSelectionIndexes.contains(index) ? null : () => _toggleItem(index)),
        ],
      ),
      const SizedBox(height: 10),
      Text('اخترت ${_selected.length} عناصر',
          style: const TextStyle(color: LughzTheme.muted)),
    ]);
  }

  // -------------------------------------------------------- sequence order

  void _placeItem(int index) {
    if (_busy || _won || _attemptsExhausted || _placed.contains(index)) return;
    setState(() {
      _message = '';
      _placed.add(index);
    });
    _saveDraft();
    if (_placed.length != _level.groupItems.length) return;
    if (orderIsCorrect(_placed, _level.groupItems.length)) {
      unawaited(_finish());
    } else {
      unawaited(_mistake('الترتيب غير صحيح. أزل العناصر الخاطئة وأعد المحاولة.'));
    }
  }

  void _removePlaced(int position) {
    if (_busy || _won || _attemptsExhausted) return;
    setState(() {
      _message = '';
      _placed.removeAt(position);
    });
    _saveDraft();
  }

  Widget _orderBoard() {
    final items = _level.groupItems;
    if (items.isEmpty)
      return const Text('بيانات هذا التحدي غير مكتملة.',
          textAlign: TextAlign.center);
    final remaining = [
      for (final index in _displayOrder)
        if (!_placed.contains(index)) index
    ];
    return Column(children: [
      Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: LughzTheme.panel,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: LughzTheme.mint.withValues(alpha: .25)),
        ),
        child: _placed.isEmpty
            ? const Center(
                child: Text('اضغط على العناصر بالترتيب الصحيح',
                    style: TextStyle(color: LughzTheme.muted)))
            : Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var position = 0; position < _placed.length; position++)
                    _itemChip(
                      items[_placed[position]],
                      selected: true,
                      badge: '${position + 1}',
                      onTap: () => _removePlaced(position),
                    ),
                ],
              ),
      ),
      const SizedBox(height: 16),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 9,
        runSpacing: 9,
        children: [
          for (final index in remaining)
            _itemChip(items[index], onTap: () => _placeItem(index)),
        ],
      ),
    ]);
  }

  // ------------------------------------------------------------------ build

  Widget _board() => switch (_level.type) {
        PuzzleType.connectPairs => _pairsBoard(),
        PuzzleType.commonLink => _linkBoard(),
        PuzzleType.multiSelect => _selectBoard(),
        PuzzleType.sequenceOrder => _orderBoard(),
        _ => const Text('هذا النوع من التحديات غير مدعوم في هذا المحرك.',
            textAlign: TextAlign.center),
      };

  Widget _successPanel() => Container(
        key: const ValueKey('relation-success'),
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
          const Text('أبدعت! أنهيت اللغز', style: TextStyle(color: LughzTheme.mint, fontSize: 19, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(3, (i) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Icon(Icons.star_rounded, size: 25, color: i < _starsEarned ? LughzTheme.gold : Colors.white24),
          ))),
          const SizedBox(height: 13),
          _relationAction(
            label: 'متابعة الرحلة',
            icon: Icons.rocket_launch_rounded,
            onTap: _advancing ? null : _advanceToNextLevel,
            prominent: true,
          ),
        ]),
      );

  Widget _relationAction({
    required String label,
    required IconData icon,
    required VoidCallback? onTap,
    bool prominent = false,
  }) {
    final foreground = onTap == null ? Colors.white70 : const Color(0xFF102A31);
    return Material(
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
              Icon(icon, color: foreground, size: 19),
              const SizedBox(width: 7),
              Text(label, style: TextStyle(color: foreground, fontWeight: FontWeight.w900)),
            ]),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final type = _level.type;
    return WillPopScope(
      onWillPop: _confirmExit,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: LughzTheme.violet.withOpacity(.18),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: LughzTheme.violet.withOpacity(.35)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(type.icon), const SizedBox(width: 7),
            Text(type.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
          ]),
        ),
        const Spacer(),
        Text('الصعوبة ${_level.difficulty}/5',
            style: const TextStyle(color: LughzTheme.muted, fontWeight: FontWeight.w800)),
      ]),
      Expanded(
        child: Center(
          child: SingleChildScrollView(
            child: Column(children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(21),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(25),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF344A78), Color(0xFF222B4B), Color(0xFF17434B)],
                  ),
                  border: Border.all(color: LughzTheme.mint.withOpacity(.28)),
                  boxShadow: [BoxShadow(color: LughzTheme.violet.withOpacity(.12), blurRadius: 19, offset: const Offset(0, 7))],
                ),
                child: Column(children: [
                  Text(_level.emoji, style: const TextStyle(fontSize: 60)),
                  const SizedBox(height: 10),
                  Text(_level.title, textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  Text(_level.clue, textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70, fontSize: 15, height: 1.6)),
                  const SizedBox(height: 8),
                  Text('المحاولات المتبقية: ${LevelRules.remainingAttempts(_wrongAttempts)}',
                      style: const TextStyle(color: LughzTheme.gold, fontSize: 12, fontWeight: FontWeight.w800)),
                ]),
              ),
              const SizedBox(height: 20),
              _board(),
            ]),
          ),
        ),
      ),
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
                ? const SizedBox.shrink(key: ValueKey('relation-empty'))
                : Container(
                    key: const ValueKey('relation-message'),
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
      if (!_won) ...[
        if (type == PuzzleType.multiSelect)
          _relationAction(
            label: 'تحقق من اختياراتك',
            icon: Icons.check_circle_rounded,
            onTap: _busy || _selected.isEmpty ? null : _checkSelection,
            prominent: true,
          ),
        if (type == PuzzleType.sequenceOrder)
          OutlinedButton.icon(
            onPressed: _placed.isEmpty || _busy
                ? null
                : () {
                  setState(() {
                    _placed.clear();
                    _message = '';
                  });
                  _saveDraft();
                },
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('مسح الترتيب'),
          ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            _relationAction(
              label: _firstHintApplied && !_firstHintEffectNeedsRecovery ? 'تم استخدام التلميح الأول' : 'التلميح الأول • قلب',
              icon: Icons.lightbulb_rounded,
              onTap: !_draftReady || _hintBusy || (_firstHintApplied && !_firstHintEffectNeedsRecovery) ? null : _showHint,
            ),
            _relationAction(
              label: RewardedHintAds.canRequestAds || _secondHintUnlocked
                  ? (_secondHintApplied && !_secondHintEffectNeedsRecovery ? 'تم استخدام التلميح الإضافي' : 'التلميح الثاني • إعلان')
                  : 'الإعلان غير متاح',
              icon: Icons.ondemand_video_rounded,
              onTap: !_draftReady || _hintBusy || (_secondHintApplied && !_secondHintEffectNeedsRecovery) || (!RewardedHintAds.canRequestAds && !_secondHintUnlocked) ? null : _showSecondHint,
            ),
          ],
        ),
      ],
    ]));
  }
}
