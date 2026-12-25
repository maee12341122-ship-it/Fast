
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../models.dart';
import '../content.dart';
import '../services/cloud_service.dart';
import '../services/progress_service.dart';
import '../services/hint_service.dart';
import '../services/rewarded_hint_ads.dart';
import '../services/sync_service.dart';
import '../services/level_attempt_service.dart';
import '../services/level_session_service.dart';
import '../services/answer_normalizer.dart';
import '../services/game_settings_service.dart';
import '../theme.dart';
import '../widgets/puzzle_symbol.dart';
import '../widgets/player_economy_bar.dart';
import 'hard_mode_clock.dart';
import 'puzzle_guide.dart';
import 'puzzle_screen.dart';

/// Player for live CMS stages. Accepted answers never leave the private schema.
/// The widget chooses a suitable interaction from the stage type and public
/// payload; the server remains the final authority for answer verification.
class RemotePuzzleScreen extends StatefulWidget {
  const RemotePuzzleScreen({super.key, required this.level});
  final PuzzleLevel level;

  @override
  State<RemotePuzzleScreen> createState() => _RemotePuzzleScreenState();
}

class _RemotePuzzleScreenState extends State<RemotePuzzleScreen> {
  final _answer = TextEditingController();
  final _progress = ProgressService();
  final _attemptService = LevelAttemptService();
  Timer? _attemptTimer;
  String _feedback = '';
  String? _selected;
  bool _busy = false;
  bool _won = false;
  bool _hintShown = false;
  bool _firstHintApplied = false;
  bool _secondHintApplied = false;
  bool _hintBusy = false;
  bool _secondHintUnlocked = false;
  bool _memoryResolving = false;
  bool _memoryPreview = false;
  Timer? _memoryPreviewTimer;
  Timer? _memoryHintRevealTimer;
  int _attempts = 0;
  int _totalWrongAttempts = 0;
  int _cooldownSeconds = 0;
  bool _attemptLocked = false;
  bool _draftReady = false;
  bool _advancing = false;
  bool _hardTimeExpired = false;
  final Set<String> _multiSelected = {};
  final Map<String, String> _pairSelections = {};
  final Set<String> _hintedPairKeys = {};
  final List<int> _revealedCards = [];
  final Set<int> _matchedCards = {};
  final Set<int> _hintMatchedCards = {};
  final List<int> _mazePath = [];
  final Set<int> _hintEliminatedMultiItems = {};
  final Set<int> _hintedMazeCells = {};
  // Historical markers keep a consumed hint from becoming reusable merely
  // because the player later edits or walks past its visual cue.
  final Set<int> _hintedMazeCellsEver = {};
  final Set<int> _hintedWordLetterPositions = {};
  final List<String> _wordLetters = [];
  final List<int> _wordLetterTileIndexes = [];
  late final List<String> _orderedItems;

  PuzzleLevel get level => widget.level;

  @override
  void initState() {
    super.initState();
    _orderedItems = [...level.groupItems]..shuffle(math.Random());
    _mazePath.add(level.mazeStart);
    if (level.type == PuzzleType.memoryMatch) {
      _memoryPreview = true;
      _revealedCards.addAll(List<int>.generate(level.memoryCards.length, (i) => i));
      _memoryPreviewTimer = Timer(const Duration(milliseconds: 2600), () {
        if (mounted) setState(() { _memoryPreview = false; _revealedCards.clear(); _feedback = 'انتهت المعاينة؛ ابحث عن الأزواج المتطابقة.'; });
      });
    }
    unawaited(_restoreStartupState());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      PuzzleGuide.showFirstVisit(context, level.type);
    });
  }

  @override
  void dispose() {
    _attemptTimer?.cancel();
    _memoryPreviewTimer?.cancel();
    _memoryHintRevealTimer?.cancel();
    _answer.dispose();
    super.dispose();
  }


  Future<void> _restoreDraft() async {
    final draft = await LevelSessionService.instance.loadDraft(level.id);
    if (!mounted) return;
    if (draft.isNotEmpty) {
      _answer.text = draft['answer'] as String? ?? '';
      _selected = draft['selected'] as String?;
      _multiSelected
        ..clear()
        ..addAll((draft['multiSelected'] as List? ?? const []).whereType<String>());
      final pairs = draft['pairSelections'];
      if (pairs is Map) {
        _pairSelections
          ..clear()
          ..addAll(pairs.map((key, value) => MapEntry(key.toString(), value.toString())));
      }
      _hintedPairKeys
        ..clear()
        ..addAll((draft['hintedPairKeys'] as List? ?? const [])
            .whereType<String>()
            .where((key) => level.pairs.any((pair) => pair.left == key)));
      _hintEliminatedMultiItems
        ..clear()
        ..addAll((draft['hintEliminatedMultiItems'] as List? ?? const [])
            .whereType<num>().map((value) => value.toInt())
            .where((value) => value >= 0 && value < level.groupItems.length));
      _hintedMazeCells
        ..clear()
        ..addAll((draft['hintedMazeCells'] as List? ?? const [])
            .whereType<num>().map((value) => value.toInt())
            .where((value) => value >= 0 && value < level.mazeRows * level.mazeCols));
      _hintedMazeCellsEver
        ..clear()
        ..addAll((draft['hintedMazeCellsEver'] as List? ?? const [])
            .whereType<num>().map((value) => value.toInt())
            .where((value) => value >= 0 && value < level.mazeRows * level.mazeCols));
      _hintedWordLetterPositions
        ..clear()
        ..addAll((draft['hintedWordLetterPositions'] as List? ?? const [])
            .whereType<num>().map((value) => value.toInt())
            .where((value) => value >= 0 && value < level.solutionLength));
      _firstHintApplied = _firstHintApplied || draft['firstHintApplied'] == true;
      _secondHintApplied = _secondHintApplied || draft['secondHintApplied'] == true;
      _revealedCards
        ..clear()
        ..addAll((draft['revealedCards'] as List? ?? const [])
            .whereType<num>().map((value) => value.toInt())
            .where((value) => value >= 0 && value < level.memoryCards.length).take(2));
      _matchedCards
        ..clear()
        ..addAll((draft['matchedCards'] as List? ?? const [])
            .whereType<num>().map((value) => value.toInt())
            .where((value) => value >= 0 && value < level.memoryCards.length));
      _hintMatchedCards
        ..clear()
        ..addAll((draft['hintMatchedCards'] as List? ?? const [])
            .whereType<num>().map((value) => value.toInt())
            .where((value) => value >= 0 && value < level.memoryCards.length &&
                _matchedCards.contains(value)));
      final savedPath = (draft['mazePath'] as List? ?? const [])
          .whereType<num>().map((value) => value.toInt()).toList();
      if (savedPath.isNotEmpty && savedPath.first == level.mazeStart &&
          savedPath.every((value) => value >= 0 && value < level.mazeRows * level.mazeCols)) {
        _mazePath
          ..clear()
          ..addAll(savedPath);
      }
      _wordLetters
        ..clear()
        ..addAll((draft['wordLetters'] as List? ?? const []).whereType<String>());
      _wordLetterTileIndexes
        ..clear()
        ..addAll((draft['wordLetterTileIndexes'] as List? ?? const [])
            .whereType<num>()
            .map((value) => value.toInt())
            .where((value) => value >= 0 && value < level.letters.length)
            .toSet());
      // Older drafts stored only the selected glyphs. Reconstruct unique tile
      // indexes in order so repeated letters remain selectable only once.
      if (_wordLetterTileIndexes.length != _wordLetters.length) {
        _wordLetterTileIndexes.clear();
        for (final letter in _wordLetters) {
          var index = -1;
          for (var candidate = 0; candidate < level.letters.length; candidate++) {
            if (level.letters[candidate] == letter &&
                !_wordLetterTileIndexes.contains(candidate)) {
              index = candidate;
              break;
            }
          }
          if (index >= 0) _wordLetterTileIndexes.add(index);
        }
        while (_wordLetters.length > _wordLetterTileIndexes.length) {
          _wordLetters.removeLast();
        }
      }
      final savedOrder = (draft['orderedItems'] as List?)?.whereType<String>().toList();
      if (savedOrder != null && savedOrder.length == level.groupItems.length &&
          savedOrder.toSet().length == level.groupItems.toSet().length) {
        _orderedItems
          ..clear()
          ..addAll(savedOrder);
      }
      if (level.type == PuzzleType.memoryMatch) {
        _memoryPreviewTimer?.cancel();
        if (_revealedCards.length >= 2) _revealedCards.clear();
        _memoryPreview = false;
        if (_matchedCards.isEmpty && _revealedCards.isEmpty) {
          _revealedCards.addAll(List<int>.generate(level.memoryCards.length, (i) => i));
          _memoryPreview = true;
          _memoryPreviewTimer = Timer(const Duration(milliseconds: 2600), () {
            if (mounted) setState(() { _memoryPreview = false; _revealedCards.clear(); _saveDraft(); });
          });
        }
      }
    }
  }

  Future<void> _restoreStartupState() async {
    // Keep the restore chain resilient: a malformed draft should not block
    // entitlement recovery or the anti-abuse attempt state.
    try {
      await _restoreDraft();
    } catch (error, stack) {
      debugPrint('REMOTE DRAFT RESTORE ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;
    try {
      await _restoreHints();
    } catch (error, stack) {
      debugPrint('REMOTE HINT RESTORE ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;
    try {
      await _restoreAttempts();
    } catch (error, stack) {
      debugPrint('REMOTE ATTEMPT RESTORE ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;

    // Recover only a missing board effect; do not infer use from entitlement.
    if (_firstHintApplied && _firstHintEffectNeedsRecovery) {
      _firstHintApplied = false;
    }
    if (_secondHintApplied && _secondHintEffectNeedsRecovery) {
      _secondHintApplied = false;
    }
    if (level.type == PuzzleType.crossword) {
      // Picture-crossword hints are authored text (the answer remains private),
      // so restore the visible clue after returning to the saved draft.
      if (_secondHintApplied) {
        _feedback = level.secondHintText ?? level.hint;
      } else if (_firstHintApplied) {
        _feedback = level.hint;
      }
    }
    _draftReady = true;
    setState(() {});
    _saveDraft();
    unawaited(LevelSessionService.instance.activate(level.id));
  }

  void _saveDraft() {
    if (!_draftReady || _won) return;
    unawaited(LevelSessionService.instance.saveDraft(level.id, {
      'answer': _answer.text,
      'selected': _selected,
      'multiSelected': _multiSelected.toList(),
      'pairSelections': _pairSelections,
      'hintedPairKeys': _hintedPairKeys.toList(),
      'revealedCards': _revealedCards,
      'matchedCards': _matchedCards.toList(),
      'hintMatchedCards': _hintMatchedCards.toList(),
      'mazePath': _mazePath,
      'wordLetters': _wordLetters,
      'wordLetterTileIndexes': _wordLetterTileIndexes,
      'orderedItems': _orderedItems,
      'hintEliminatedMultiItems': _hintEliminatedMultiItems.toList(),
      'hintedMazeCells': _hintedMazeCells.toList(),
      'hintedMazeCellsEver': _hintedMazeCellsEver.toList(),
      'hintedWordLetterPositions': _hintedWordLetterPositions.toList(),
      'firstHintApplied': _firstHintApplied,
      'secondHintApplied': _secondHintApplied,
    }));
  }

  bool _canVerifyOffline(String value, Map<String, dynamic>? proof) {
    if (level.type == PuzzleType.memoryMatch &&
        proof?['kind'] == 'memory_match') {
      return level.memoryCards.isNotEmpty &&
          _matchedCards.length == level.memoryCards.length;
    }
    if (level.type == PuzzleType.mazePath && proof?['kind'] == 'maze_path') {
      final path = (proof?['path'] as List? ?? const [])
          .whereType<num>()
          .map((item) => item.toInt())
          .toList();
      if (path.length < 2 || path.first != level.mazeStart ||
          path.last != level.mazeEnd) return false;
      final seen = <int>{};
      for (var i = 0; i < path.length; i++) {
        final cell = path[i];
        if (cell < 0 || cell >= level.mazeRows * level.mazeCols ||
            level.mazeBlocked.contains(cell) || !seen.add(cell)) return false;
        if (i > 0) {
          final previous = path[i - 1];
          final distance = (previous ~/ level.mazeCols - cell ~/ level.mazeCols).abs() +
              (previous % level.mazeCols - cell % level.mazeCols).abs();
          if (distance != 1) return false;
        }
      }
      return true;
    }
    return level.answer.trim().isNotEmpty &&
        AnswerNormalizer.equals(value, level.answer);
  }

  Future<void> _completeOffline({
    required String value,
    required int stars,
    Map<String, dynamic>? proof,
  }) async {
    await _attemptService.clear(level.id);
    await _progress.complete(
      level.id,
      difficulty: level.difficulty,
      starsEarned: stars,
      usedHint: _hintShown,
      answer: proof == null ? value : '',
      proof: proof,
      xpEarned: 10 + level.difficulty * 2 + stars * 2,
    );
    await LevelSessionService.instance.clearDraft(level.id);
    if (CloudService.currentUser != null) {
      unawaited(SyncService().syncPending().then<void>((_) {}).catchError((_) {}));
    }
    if (!mounted) return;
    setState(() {
      _won = true;
      _busy = false;
      _feedback = 'إجابة صحيحة! حُفظ تقدمك على الجهاز، وستتم مزامنته عند عودة الإنترنت.';
    });
    unawaited(GameSettingsService.successFeedback());
    unawaited(_advanceToNextLevel());
  }

  Future<void> _restoreHints() async {
    final first = await _progress.hasFirstHint(level.id);
    final second = await _progress.hasSecondHint(level.id);
    if (!mounted) return;
    _secondHintUnlocked = second;
    // Keep the local draft's already-applied hint after guest-to-account
    // recovery, even if the entitlement was originally stored in guest scope.
    _hintShown = first || second || _firstHintApplied || _secondHintApplied;
    // The draft, not the entitlement, decides whether the board action was
    // actually restored. This prevents a consumed hint from becoming a
    // disabled button while its visual effect is missing.
  }

  bool get _firstHintEffectNeedsRecovery {
    switch (level.type) {
      case PuzzleType.memoryMatch:
        // The first memory hint is intentionally temporary; expiry is normal.
        return false;
      case PuzzleType.crossword:
        // Server-validated picture crosswords deliberately keep the answer
        // private. Their first hint is an authored clue, not a revealed letter.
        return false;
      case PuzzleType.pictureWord:
      case PuzzleType.letterGrid:
      case PuzzleType.proverb:
      case PuzzleType.treasure:
      case PuzzleType.password:
        return _hintedWordLetterPositions.isEmpty &&
            _wordLetters.length < level.solutionLength;
      case PuzzleType.connectPairs:
        return level.pairs.isNotEmpty && _hintedPairKeys.isEmpty &&
            _pairSelections.length < level.pairs.length;
      case PuzzleType.multiSelect:
        if (level.correctIndexes.isEmpty) return false;
        final possible = (level.groupItems.length - level.correctIndexes.toSet().length)
            .clamp(0, 1000000).toInt();
        return _hintEliminatedMultiItems.length < (possible == 0 ? 0 : 1);
      case PuzzleType.mazePath:
        return _hintedMazeCellsEver.length <
            math.min(1, _mazeHintTargetCount);
      default:
        // CMS choice/sequence hints are authored clues; they do not expose
        // private answer indexes to the client.
        return false;
    }
  }

  bool get _secondHintEffectNeedsRecovery {
    if (!_secondHintApplied) return false;
    switch (level.type) {
      case PuzzleType.memoryMatch:
        return _hintMatchedCards.isEmpty && _matchedCards.length < level.memoryCards.length;
      case PuzzleType.crossword:
        return false;
      case PuzzleType.pictureWord:
      case PuzzleType.letterGrid:
      case PuzzleType.proverb:
      case PuzzleType.treasure:
      case PuzzleType.password:
        if (_wordLetters.length >= level.solutionLength) return false;
        final expected = (_firstHintApplied ? 3 : 2).clamp(0, level.solutionLength).toInt();
        return _hintedWordLetterPositions.length < expected;
      case PuzzleType.multiSelect:
        if (level.correctIndexes.isEmpty) return false;
        final possible = (level.groupItems.length - level.correctIndexes.toSet().length)
            .clamp(0, 1000000).toInt();
        final expected = (_firstHintApplied ? 3 : 2).clamp(0, possible).toInt();
        return _hintEliminatedMultiItems.length < expected;
      case PuzzleType.mazePath:
        return _hintedMazeCellsEver.length < _mazeHintTargetCount;
      case PuzzleType.connectPairs:
        final expected = (_firstHintApplied ? 3 : 2).clamp(0, level.pairs.length).toInt();
        return _hintedPairKeys.length < expected && _pairSelections.length < level.pairs.length;
      default:
        return false;
    }
  }

  int get _mazeHintTargetCount {
    final route = _shortestMazePath(level.mazeStart, level.mazeEnd);
    return math.min(3, math.max(0, route.length - 1)).toInt();
  }

  Future<void> _restoreAttempts() async {
    // LevelAttemptService applies one short server timeout and then falls back
    // to the saved local attempt state. Avoid a second duplicate RPC here.
    final state = await _attemptService.state(level.id);
    if (!mounted) return;
    final isLocked = state['locked'] == true;
    final seconds = (state['remaining_seconds'] as num?)?.toInt() ??
        (state['remainingSeconds'] as num?)?.toInt() ?? 0;
    setState(() {
      _attempts = (state['wrong_attempts'] as num?)?.toInt() ??
          (state['wrongAttempts'] as num?)?.toInt() ?? 0;
      _totalWrongAttempts = (state['total_wrong_attempts'] as num?)?.toInt() ??
          (state['totalWrongAttempts'] as num?)?.toInt() ?? _attempts;
      _attemptLocked = isLocked;
      _cooldownSeconds = seconds;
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
        _restoreAttempts();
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
    if (leave == true) _saveDraft();
    return leave == true;
  }

  Future<void> _submit({String? overrideAnswer}) async {
    final client = CloudService.client;
    final value = (overrideAnswer ?? _selected ?? _answer.text).trim();
    final proof = _interactiveProof();
    if ((value.isEmpty && proof == null) || _busy || _won || _attemptLocked) return;
    final stars = _hardTimeExpired || _hintShown || _totalWrongAttempts >= 2
        ? 1
        : (_totalWrongAttempts == 1 ? 2 : 3);

    var hasNetwork = false;
    try {
      final connectivity = await Connectivity().checkConnectivity();
      hasNetwork = connectivity.any((item) => item != ConnectivityResult.none);
    } catch (_) {
      hasNetwork = client != null;
    }
    if (client == null || !hasNetwork) {
      if (_canVerifyOffline(value, proof)) {
        setState(() { _busy = true; _feedback = 'تم التحقق محلياً...'; });
        await _completeOffline(value: value, stars: stars, proof: proof);
      } else if (mounted) {
        setState(() => _feedback =
            'هذه المرحلة تحتاج اتصالاً للتحقق؛ تابع المراحل المحفوظة على جهازك حتى يعود الإنترنت.');
      }
      return;
    }

    setState(() { _busy = true; _feedback = ''; });
    final signedIn = CloudService.currentUser != null;
    try {
      final Future<dynamic> verification = signedIn
          ? proof != null
              ? client.rpc('complete_interactive_level_secure', params: {
                  'p_level_id': level.id,
                  'p_proof': proof,
                  'p_used_hint': _hintShown,
                  'p_stars': stars,
                })
              : client.rpc('complete_level_secure', params: {
                  'p_level_id': level.id,
                  'p_answer': value,
                  'p_used_hint': _hintShown,
                  'p_stars': stars,
                })
          : proof != null
              ? client.rpc('validate_published_level_interaction', params: {
                  'p_level_id': level.id,
                  'p_proof': proof,
                })
              : client.rpc('validate_published_level_answer', params: {
                  'p_level_id': level.id,
                  'p_answer': value,
                });
      final raw = await verification.timeout(const Duration(seconds: 2));
      final result = raw is Map
          ? Map<String, dynamic>.from(raw)
          : <String, dynamic>{};
      if (result['ok'] == true) {
        if (!signedIn) await _attemptService.clear(level.id);
        await _progress.complete(
          level.id,
          difficulty: level.difficulty,
          starsEarned: stars,
          usedHint: _hintShown,
          answer: proof == null ? value : '',
          proof: proof,
          xpEarned: signedIn ? 0 : (10 + level.difficulty * 2 + stars * 2),
        );
        await LevelSessionService.instance.clearDraft(level.id);
        if (signedIn) {
          unawaited(SyncService().syncPending().then<void>((_) {}).catchError((_) {}));
        }
        if (!mounted) return;
        setState(() {
          _won = true;
          _busy = false;
          _feedback = signedIn
              ? 'إجابة صحيحة! تم اعتماد تقدمك في حسابك.'
              : 'إجابة صحيحة! تم حفظ تقدمك على هذا الجهاز. سجّل لاحقاً لمزامنته والمنافسة.';
        });
        unawaited(GameSettingsService.successFeedback());
        unawaited(_advanceToNextLevel());
      } else {
        if (!mounted) return;
        final code = result['code']?.toString();
        final isWrong = code == 'wrong_answer' || code == 'attempts_locked' ||
            code == 'invalid_memory_board' || code == 'invalid_memory_pair' ||
            code == 'incomplete_memory_pairs' || code == 'invalid_maze_path' ||
            code == 'invalid_interaction_proof';
        Map<String, dynamic> attemptState = result;
        if (isWrong && !signedIn) {
          attemptState = await _attemptService.recordWrong(level.id);
        }
        if (!mounted) return;
        final serverWrong = (attemptState['wrong_attempts'] as num?)?.toInt();
        final localWrong = (attemptState['wrongAttempts'] as num?)?.toInt();
        final serverTotal = (attemptState['total_wrong_attempts'] as num?)?.toInt();
        final localTotal = (attemptState['totalWrongAttempts'] as num?)?.toInt();
        final locked = attemptState['locked'] == true;
        final seconds = (attemptState['remaining_seconds'] as num?)?.toInt() ??
            (attemptState['remainingSeconds'] as num?)?.toInt() ?? 0;
        setState(() {
          if (isWrong) {
            _attempts = serverWrong ?? localWrong ?? (_attempts + 1);
            _totalWrongAttempts = serverTotal ?? localTotal ?? (_totalWrongAttempts + 1);
            _attemptLocked = locked;
            _cooldownSeconds = seconds;
          }
          _busy = false;
          _feedback = locked
              ? 'انتهت المحاولتان. انتظر $_cooldownSeconds ثانية ثم حاول مجددًا.'
              : isWrong
                  ? 'ليست الإجابة الصحيحة. تبقّت ${attemptState['attempts_remaining'] ?? attemptState['attemptsRemaining'] ?? 1} محاولة.'
                  : 'لم نتمكن من التحقق من الإجابة الآن. حاول مجددًا بعد قليل.';
        });
        if (locked) _startAttemptCooldown();
        if (isWrong) unawaited(GameSettingsService.wrongFeedback());
      }
    } catch (_) {
      if (_canVerifyOffline(value, proof)) {
        await _completeOffline(value: value, stars: stars, proof: proof);
      } else if (mounted) {
        setState(() {
          _busy = false;
          _feedback =
              'تعذر الاتصال للتحقق من هذه المرحلة. إجاباتك وتقدمك السابق محفوظان؛ حاول عند عودة الإنترنت.';
        });
      }
    }
  }

  Future<void> _advanceToNextLevel() async {
    if (_advancing) return;
    _advancing = true;
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    final done = await _progress.completed();
    final next = nextPlayableLevelAfter(level.id, done);
    if (!mounted) return;
    if (next == null) {
      await LevelSessionService.instance.clearActive(expectedLevelId: level.id);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('رائع! أكملت جميع مراحل لُغز.')),
      );
      return;
    }
    await RewardedHintAds.showMilestoneInterstitial(
      completedLevels: done.length,
    );
    await LevelSessionService.instance.clearDraft(level.id);
    await LevelSessionService.instance.activate(next.id);
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => next.isRemote
            ? RemotePuzzleScreen(level: next)
            : PuzzleScreen(level: next),
      ),
    );
  }

  Future<void> _firstHint() async {
    if (_hintBusy || _won || _busy || _memoryPreview || !_draftReady) return;
    if (_firstHintApplied && !_firstHintEffectNeedsRecovery) {
      setState(() => _feedback = 'استخدمت التلميح الأول في هذه المرحلة بالفعل.');
      return;
    }

    setState(() => _hintBusy = true);
    var unlocked = false;
    try {
      // One idempotent operation both reserves a heart and restores an
      // existing entitlement. It never charges twice for the same level.
      unlocked = await HintService.instance.unlockFirstHint(level.id);
    } catch (error, stack) {
      debugPrint('REMOTE FIRST HINT ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;

    var remaining = HintService.maxHearts;
    if (!unlocked) {
      try {
        remaining = await HintService.instance.hearts();
      } catch (_) {
        // Keep the interface responsive if wallet refresh fails.
      }
      if (!mounted) return;
    }

    setState(() {
      _hintBusy = false;
      if (unlocked) {
          _firstHintApplied = true;
        _hintShown = true;
        _feedback = _contextualHint(second: false);
      } else {
        _feedback = remaining == 0
            ? 'نفدت قلوب التلميح. يعود قلب جديد كل 30 دقيقة.'
            : 'تعذر فتح التلميح الآن. حاول مرة أخرى.';
      }
    });
    _saveDraft();
  }

  Future<void> _secondHint() async {
    if (_hintBusy || _won || _busy || !_draftReady) return;
    if (_secondHintApplied && !_secondHintEffectNeedsRecovery) {
      setState(() => _feedback = 'استخدمت التلميح الإضافي في هذه المرحلة بالفعل.');
      return;
    }

    setState(() => _hintBusy = true);
    bool? alreadyUnlocked;
    try {
      alreadyUnlocked = await HintService.instance.hasSecondHint(level.id);
    } catch (error, stack) {
      debugPrint('REMOTE SECOND HINT CHECK ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;

    if (alreadyUnlocked == null) {
      setState(() {
        _hintBusy = false;
        _feedback = 'تعذر التحقق من حالة التلميح الإضافي. حاول مرة أخرى.';
      });
      return;
    }

    var earned = alreadyUnlocked;
    if (!alreadyUnlocked && RewardedHintAds.canRequestAds) {
      try {
        earned = await RewardedHintAds.showSecondHintReward(levelId: level.id);
        if (earned) {
          earned = await HintService.instance.grantRewardedSecondHint(level.id);
        }
      } catch (error, stack) {
        debugPrint('REMOTE SECOND HINT ERROR: $error');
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
        _feedback = _contextualHint(second: true);
      } else {
        _feedback = RewardedHintAds.canRequestAds
            ? 'لم تكتمل مشاهدة الإعلان؛ لم يُفتح التلميح.'
            : 'الإعلان غير متاح حالياً. يمكنك متابعة اللعب دون انتظار.';
      }
    });
    _saveDraft();
    if (level.type == PuzzleType.memoryMatch &&
        _matchedCards.length == level.memoryCards.length && level.memoryCards.isNotEmpty) {
      unawaited(_submit(overrideAnswer: _memoryProof()));
    }
  }

  String _contextualHint({required bool second}) {
    switch (level.type) {
      case PuzzleType.memoryMatch:
        final remaining = List<int>.generate(level.memoryCards.length, (i) => i)
            .where((i) => !_matchedCards.contains(i)).toList();
        if (remaining.isNotEmpty) {
          final symbol = level.memoryCards[remaining.first];
          final pair = remaining.where((i) => level.memoryCards[i] == symbol).take(2).toList();
          if (pair.length == 2) {
            _memoryHintRevealTimer?.cancel();
            if (second) {
              _revealedCards.clear();
              _matchedCards.addAll(pair);
              _hintMatchedCards.addAll(pair);
              _memoryResolving = false;
              return 'المساعدة الإضافية أكملت لك هذا الزوج؛ واصل بقية الأزواج.';
            }
            _revealedCards..clear()..addAll(pair);
            _memoryResolving = true;
            _memoryHintRevealTimer = Timer(const Duration(milliseconds: 1500), () {
              if (mounted) setState(() { _revealedCards.clear(); _memoryResolving = false; _saveDraft(); });
            });
            return 'كشفنا لك موضعي زوج متطابق؛ احفظ موضعيهما.';
          }
        }
        return 'لا توجد أزواج مخفية متبقية.';
      case PuzzleType.pictureWord:
      case PuzzleType.letterGrid:
      case PuzzleType.proverb:
      case PuzzleType.crossword:
      case PuzzleType.treasure:
      case PuzzleType.password:
        final answer = level.answer.runes.toList();
        final addCount = second ? 2 : 1;
        var added = 0;
        while (_wordLetters.length < answer.length && added < addCount && level.letters.isNotEmpty) {
          final expected = String.fromCharCode(answer[_wordLetters.length]);
          final match = level.letters.where((letter) => letter == expected).toList();
          if (match.isEmpty) break;
          _wordLetters.add(match.first);
          _hintedWordLetterPositions.add(_wordLetters.length - 1);
          added++;
        }
        return added > 0
            ? 'كشفنا لك $added ${added == 1 ? 'حرفاً' : 'حرفين'} صحيحين في بداية الإجابة.'
            : (second ? level.secondHint : level.hint);
      case PuzzleType.commonLink:
      case PuzzleType.quickChoice:
      case PuzzleType.oddOneOut:
      case PuzzleType.logicRiddle:
      case PuzzleType.visualPattern:
      case PuzzleType.pictureLogic:
        // The public CMS payload deliberately omits the correct option. The
        // private answer is verified by the server, so the client must not
        // guess which option is wrong from PuzzleLevel's default index.
        return second ? level.secondHint : level.hint;
      case PuzzleType.connectPairs:
        final candidates = level.pairs.where((pair) => _pairSelections[pair.left] != pair.right).take(second ? 2 : 1).toList();
        for (final pair in candidates) {
          _pairSelections[pair.left] = pair.right;
          _hintedPairKeys.add(pair.left);
        }
        return candidates.isEmpty
            ? 'لا توجد علاقة أخرى متاحة للتلميح.'
            : 'وصلنا لك ${candidates.length} من العلاقات الصحيحة.';
      case PuzzleType.sequenceOrder:
        // The CMS publishes the available items, but the accepted sequence
        // remains private. Do not assume their source-array order is correct.
        return second ? level.secondHint : level.hint;
      case PuzzleType.multiSelect:
        // Some public stages may explicitly include correctIndexes. When they
        // are present, eliminate only indexes proven wrong by that payload.
        // Secure CMS stages intentionally leave the list empty and keep their
        // answer private, so those continue to use authored text clues.
        if (level.correctIndexes.isNotEmpty) {
          final wrong = List<int>.generate(level.groupItems.length, (i) => i)
              .where((i) => !level.correctIndexes.contains(i) &&
                  !_hintEliminatedMultiItems.contains(i))
              .take(second ? 2 : 1)
              .toList();
          _hintEliminatedMultiItems.addAll(wrong);
          for (final index in wrong) {
            _multiSelected.remove(level.groupItems[index]);
          }
          return wrong.isEmpty
              ? 'تم استبعاد العناصر غير المناسبة بالفعل.'
              : 'استبعدنا ${wrong.length} من العناصر غير المطابقة.';
        }
        return second ? level.secondHint : level.hint;
      case PuzzleType.mazePath:
        final current = _mazePath.isEmpty ? level.mazeStart : _mazePath.last;
        final route = _shortestMazePath(current, level.mazeEnd);
        _hintedMazeCells..clear()..addAll(route.skip(1).take(second ? 3 : 1));
        _hintedMazeCellsEver.addAll(_hintedMazeCells);
        return _hintedMazeCells.isEmpty
            ? 'أنت قريب من المخرج؛ تابع المسار الذي بدأته.'
            : second ? 'أضأنا لك الخطوات التالية من المسار الصحيح.' : 'أضأنا الخانة التالية الصحيحة في المتاهة.';
      default:
        // CMS stages keep accepted answers and correct-choice indexes private.
        // Unknown remote types therefore use authored clues, never guessed
        // eliminations based on PuzzleLevel's default correctChoice (0).
        return second ? level.secondHint : level.hint;
    }
  }

  List<int> _shortestMazePath(int start, int end) {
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
    while (node != null) { path.add(node); node = previous[node]; }
    return path.reversed.toList();
  }

  Map<String, dynamic>? _interactiveProof() {
    if (level.type == PuzzleType.memoryMatch) {
      final positions = <String, List<int>>{};
      for (var i = 0; i < level.memoryCards.length; i++) {
        (positions[level.memoryCards[i]] ??= <int>[]).add(i);
      }
      return {
        'kind': 'memory_match',
        'cards': level.memoryCards,
        'pairs': positions.values.map((pair) => pair).toList(),
      };
    }
    if (level.type == PuzzleType.mazePath) {
      return {'kind': 'maze_path', 'path': _mazePath};
    }
    return null;
  }

  void _toggleMulti(String item, bool selected) {
    setState(() {
      if (selected) {
        _multiSelected.add(item);
      } else {
        _multiSelected.remove(item);
      }
    });
    _saveDraft();
  }

  Future<void> _tapMemoryCard(int index) async {
    final cards = level.memoryCards;
    if (_memoryPreview ||
        _won ||
        _busy ||
        _memoryResolving ||
        _matchedCards.contains(index) ||
        _revealedCards.contains(index)) {
      return;
    }
    setState(() => _revealedCards.add(index));
    _saveDraft();
    if (_revealedCards.length < 2) return;
    _memoryResolving = true;
    final first = _revealedCards[0];
    final second = _revealedCards[1];
    await Future.delayed(const Duration(milliseconds: 650));
    if (!mounted) return;
    setState(() {
      if (cards[first] == cards[second]) {
        _matchedCards
          ..add(first)
          ..add(second);
      }
      _revealedCards.clear();
      _memoryResolving = false;
    });
    _saveDraft();
    if (cards.isNotEmpty && _matchedCards.length == cards.length) {
      await _submit(overrideAnswer: _memoryProof());
    }
  }

  String _memoryProof() {
    final positions = <String, List<int>>{};
    for (var i = 0; i < level.memoryCards.length; i++) {
      (positions[level.memoryCards[i]] ??= <int>[]).add(i);
    }
    return positions.entries
        .map((entry) => '${entry.key}=${entry.value.join(',')}')
        .join('|');
  }

  void _tapMazeCell(int index) {
    if (_won || _busy || level.mazeBlocked.contains(index)) return;
    final current = _mazePath.last;
    if (_mazePath.length > 1 &&
        index == _mazePath[_mazePath.length - 2]) {
      setState(() => _mazePath.removeLast());
      _saveDraft();
      return;
    }
    final rows = level.mazeRows;
    final cols = level.mazeCols;
    final rowDelta = (index ~/ cols - current ~/ cols).abs();
    final colDelta = (index % cols - current % cols).abs();
    if (rowDelta + colDelta != 1 || index < 0 || index >= rows * cols) {
      return;
    }
    if (_mazePath.contains(index)) return;
    setState(() {
      _mazePath.add(index);
      _hintedMazeCells.remove(index);
    });
    _saveDraft();
    if (index == level.mazeEnd) {
      _submit(overrideAnswer: _mazePath.join(','));
    }
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: _confirmExit,
      child: Scaffold(
      appBar: AppBar(
        title: Text('العالم ${level.world} • المرحلة ${level.number}'),
        actions: [
          const PlayerEconomyBar(),
          IconButton(
            tooltip: 'شرح هذا النمط',
            onPressed: () => PuzzleGuide.show(context, level.type),
            icon: const Icon(Icons.help_outline_rounded),
          ),
          IconButton(
            tooltip: _firstHintApplied && !_firstHintEffectNeedsRecovery ? 'تم استخدام التلميح الأول' : 'التلميح الأول • قلب واحد',
            onPressed: !_draftReady || _hintBusy || (_firstHintApplied && !_firstHintEffectNeedsRecovery) ? null : _firstHint,
            icon: const Icon(
              Icons.lightbulb_rounded,
              color: LughzTheme.gold,
            ),
          ),
          IconButton(
            tooltip: _secondHintApplied && !_secondHintEffectNeedsRecovery ? 'تم استخدام التلميح الإضافي' : 'التلميح الثاني بإعلان مكافأة',
            onPressed: !_draftReady || _hintBusy || _memoryPreview || (_secondHintApplied && !_secondHintEffectNeedsRecovery) || (!RewardedHintAds.canRequestAds && !_secondHintUnlocked) ? null : _secondHint,
            icon: const Icon(
              Icons.ondemand_video_rounded,
              color: LughzTheme.mint,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            HardModeClock(
              level: level,
              running: !_won,
              onExpired: () {
                if (mounted) {
                  setState(() {
                    _hardTimeExpired = true;
                    _feedback =
                        'انتهى وقت التحدي؛ أكمل الحل دون نجمة السرعة.';
                  });
                }
              },
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: LughzTheme.violet.withOpacity(.18),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: LughzTheme.violet.withOpacity(.35),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(level.type.icon),
                            const SizedBox(width: 7),
                            Text(
                              level.type.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: LughzTheme.coral.withOpacity(.12),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Text(
                          'الصعوبة ${level.difficulty}/5',
                          style: const TextStyle(
                            color: LughzTheme.coral,
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(27),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFF344A78),
                          Color(0xFF222B4B),
                          Color(0xFF17434B),
                        ],
                      ),
                      border: Border.all(
                        color: LughzTheme.mint.withOpacity(.32),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: LughzTheme.violet.withOpacity(.14),
                          blurRadius: 22,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        if ((level.type == PuzzleType.pictureWord || level.type == PuzzleType.crossword) && level.imageUrl.trim().isNotEmpty)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: SizedBox(
                              width: double.infinity,
                              height: 210,
                              child: Image(
                                image: _stageImageProvider(level.imageUrl),
                                fit: level.type == PuzzleType.crossword ? BoxFit.cover : BoxFit.contain,
                                loadingBuilder: (context, child, progress) => progress == null
                                    ? child
                                    : const Center(child: CircularProgressIndicator()),
                                errorBuilder: (_, __, ___) => Container(
                                  color: LughzTheme.panel2,
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      PuzzleSymbol(symbol: level.emoji, size: 52),
                                      const SizedBox(height: 6),
                                      const Text('تعذر تحميل الصورة؛ استخدم الرمز البديل.'),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          )
                        else if (level.type != PuzzleType.memoryMatch)
                          PuzzleSymbol(symbol: level.emoji, size: 64),
                        const SizedBox(height: 12),
                        Text(
                          level.clue,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16,
                            color: Colors.white70,
                            height: 1.65,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  _buildInteraction(),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(begin: .96, end: 1)
                            .animate(animation),
                        child: child,
                      ),
                    ),
                    child: _won
                        ? Container(
                            key: const ValueKey('remote-won'),
                            width: double.infinity,
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(23),
                              gradient: const LinearGradient(
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                                colors: [
                                  Color(0xFF145A56),
                                  Color(0xFF273D65),
                                ],
                              ),
                              border: Border.all(
                                color: LughzTheme.mint.withOpacity(.5),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: LughzTheme.mint.withOpacity(.12),
                                  blurRadius: 20,
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                const Text(
                                  '🏆',
                                  style: TextStyle(fontSize: 36),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'أبدعت! إجابة صحيحة',
                                  style: TextStyle(
                                    color: LughzTheme.mint,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 7),
                                Text(
                                  _feedback,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    height: 1.45,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                _remoteAction(
                                  label: 'المرحلة التالية تلقائيًا…',
                                  icon: Icons.rocket_launch_rounded,
                                  onTap: _advanceToNextLevel,
                                ),
                              ],
                            ),
                          )
                        : _feedback.isEmpty
                            ? const SizedBox.shrink(
                                key: ValueKey('remote-empty'),
                              )
                            : Container(
                                key: const ValueKey('remote-feedback'),
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: LughzTheme.gold.withOpacity(.09),
                                  borderRadius: BorderRadius.circular(15),
                                  border: Border.all(
                                    color: LughzTheme.gold.withOpacity(.2),
                                  ),
                                ),
                                child: Text(
                                  _feedback,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: LughzTheme.gold,
                                    fontWeight: FontWeight.w800,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                  ),
                  const SizedBox(height: 12),
                  if (!_won &&
                      level.type != PuzzleType.memoryMatch &&
                      level.type != PuzzleType.mazePath)
                    _remoteAction(
                      label: _busy ? 'جارٍ التحقق...' : _attemptLocked ? 'انتظر $_cooldownSeconds ثانية' : 'تأكيد الإجابة',
                      icon: Icons.bolt_rounded,
                      loading: _busy,
                      onTap: _busy || _attemptLocked ? null : _submitCurrentInteraction,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ));
  }

  ImageProvider _stageImageProvider(String path) =>
      path.startsWith('assets/') ? AssetImage(path) : NetworkImage(path);

  Widget _buildInteraction() {
    switch (level.type) {
      case PuzzleType.memoryMatch:
        return _buildMemoryBoard();
      case PuzzleType.mazePath:
        return _buildMazeBoard();
      case PuzzleType.multiSelect:
        return _buildMultiSelect();
      case PuzzleType.sequenceOrder:
        return _buildSequenceOrder();
      case PuzzleType.connectPairs:
        return _buildPairMatching();
      case PuzzleType.pictureWord:
      case PuzzleType.letterGrid:
      case PuzzleType.proverb:
      case PuzzleType.crossword:
      case PuzzleType.treasure:
      case PuzzleType.password:
        if (level.letters.isNotEmpty) return _buildLetterBoard();
        if (level.options.isNotEmpty) return _buildChoices();
        return _buildTextAnswer();
      default:
        if (level.options.isNotEmpty) return _buildChoices();
        return _buildTextAnswer();
    }
  }

  Widget _buildChoices() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'اختر الإجابة',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          for (final option in level.options)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                decoration: BoxDecoration(
                  gradient: _selected == option
                      ? const LinearGradient(
                          colors: [Color(0xFF305F68), Color(0xFF34456F)],
                        )
                      : const LinearGradient(
                          colors: [LughzTheme.panel, Color(0xFF252C4B)],
                        ),
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(
                    color: _selected == option ? LughzTheme.mint : Colors.white12,
                  ),
                  boxShadow: _selected == option
                      ? [
                          BoxShadow(
                            color: LughzTheme.mint.withOpacity(.12),
                            blurRadius: 14,
                            offset: const Offset(0, 5),
                          ),
                        ]
                      : const [],
                ),
                child: ListTile(
                  title: Text(
                    option,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onTap: _won || _busy
                      ? null
                      : () { setState(() => _selected = option); _saveDraft(); },
                ),
              ),
            ),
        ],
      );

  Widget _buildLetterBoard() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('كوّن الحل من الحروف المتاحة',
                    style: TextStyle(fontWeight: FontWeight.w800)),
              ),
              if (level.solutionLength > 0)
                Text('${_wordLetters.length}/${level.solutionLength}',
                    style: const TextStyle(color: LughzTheme.gold, fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: LughzTheme.panel,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: LughzTheme.mint.withValues(alpha: .25),
              ),
            ),
            child: level.solutionLength > 0
                ? Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    alignment: WrapAlignment.center,
                    children: List.generate(level.solutionLength, (index) {
                      final filled = index < _wordLetters.length;
                      return InkWell(
                        onTap: filled && !_busy && !_won
                            ? () {
                                setState(() {
                                  _wordLetters.removeAt(index);
                                  _wordLetterTileIndexes.removeAt(index);
                                });
                                _saveDraft();
                              }
                            : null,
                        borderRadius: BorderRadius.circular(8),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          width: 42,
                          height: 45,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: filled ? LughzTheme.violet.withOpacity(.32) : Colors.white.withOpacity(.045),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: filled ? LughzTheme.mint : Colors.white24),
                          ),
                          child: Text(
                            filled ? _wordLetters[index] : '',
                            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
                          ),
                        ),
                      );
                    }),
                  )
                : Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    alignment: WrapAlignment.center,
                    children: [
                      for (var i = 0; i < _wordLetters.length; i++)
                        InputChip(
                          label: Text(_wordLetters[i], style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                          onDeleted: _busy || _won ? null : () {
                            setState(() {
                              _wordLetters.removeAt(i);
                              if (i < _wordLetterTileIndexes.length) _wordLetterTileIndexes.removeAt(i);
                            });
                            _saveDraft();
                          },
                        ),
                      if (_wordLetters.isEmpty)
                        const Text('اضغط الحروف بالترتيب الصحيح', style: TextStyle(color: LughzTheme.muted)),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 9,
            runSpacing: 9,
            children: [
              for (var i = 0; i < level.letters.length; i++)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: _busy || _won || _wordLetterTileIndexes.contains(i) ||
                            (level.solutionLength > 0 && _wordLetters.length >= level.solutionLength)
                        ? null
                        : () {
                            setState(() {
                              _wordLetters.add(level.letters[i]);
                              _wordLetterTileIndexes.add(i);
                            });
                            _saveDraft();
                          },
                    child: Ink(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFF5366A6),
                            Color(0xFF303B67),
                            Color(0xFF254A55),
                          ],
                        ),
                        border: Border.all(
                          color: Colors.white.withOpacity(.16),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: LughzTheme.violet.withOpacity(.14),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          level.letters[i],
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy || _won
                  ? null
                  : () { setState(() { _wordLetters.clear(); _wordLetterTileIndexes.clear(); }); _saveDraft(); },
              icon: const Icon(Icons.backspace_outlined),
              label: const Text('مسح الإجابة'),
            ),
          ),
        ],
      );

  Widget _buildTextAnswer() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'اكتب إجابتك',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 9),
          TextField(
            controller: _answer,
            textAlign: TextAlign.center,
            textInputAction: TextInputAction.done,
            onChanged: (_) => _saveDraft(),
            onSubmitted: (_) => _submitCurrentInteraction(),
            decoration: const InputDecoration(hintText: 'إجابتك هنا'),
          ),
        ],
      );

  Widget _buildMultiSelect() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'اختر كل العناصر الصحيحة',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 7),
          for (var itemIndex = 0; itemIndex < level.groupItems.length; itemIndex++)
            CheckboxListTile(
              value: _multiSelected.contains(level.groupItems[itemIndex]),
              onChanged: _busy || _won || _hintEliminatedMultiItems.contains(itemIndex)
                  ? null
                  : (value) { _toggleMulti(level.groupItems[itemIndex], value == true); _saveDraft(); },
              title: Text(level.groupItems[itemIndex], style: TextStyle(
                color: _hintEliminatedMultiItems.contains(itemIndex) ? Colors.white38 : Colors.white,
                decoration: _hintEliminatedMultiItems.contains(itemIndex) ? TextDecoration.lineThrough : TextDecoration.none,
              )),
              activeColor: LughzTheme.mint,
              tileColor: LughzTheme.panel,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
        ],
      );

  Widget _buildSequenceOrder() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'اسحب العناصر لترتيبها من البداية إلى النهاية',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: true,
            itemCount: _orderedItems.length,
            onReorder: (oldIndex, newIndex) {
              setState(() {
                if (newIndex > oldIndex) newIndex--;
                final value = _orderedItems.removeAt(oldIndex);
                _orderedItems.insert(newIndex, value);
              });
              _saveDraft();
            },
            itemBuilder: (context, index) => Card(
              key: ValueKey('${level.id}-$index-${_orderedItems[index]}'),
              color: LughzTheme.panel,
              child: ListTile(
                leading: const Icon(Icons.drag_handle),
                title: Text(_orderedItems[index]),
                trailing: Text('${index + 1}'),
              ),
            ),
          ),
        ],
      );

  Widget _buildPairMatching() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'صل كل عنصر بما يرتبط به',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          for (final left in level.groupItems)
            Card(
              color: LughzTheme.panel,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 3,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        left,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Icon(
                      Icons.link,
                      color: LughzTheme.mint,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: level.options.contains(_pairSelections[left])
                            ? _pairSelections[left]
                            : null,
                        hint: const Text('اختر المقابل'),
                        items: level.options
                            .map(
                              (value) => DropdownMenuItem(
                                value: value,
                                child: Text(
                                  value,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: _busy || _won
                            ? null
                            : (value) {
                                setState(() {
                                  if (value == null) {
                                    _pairSelections.remove(left);
                                  } else {
                                    _pairSelections[left] = value;
                                  }
                                });
                                _saveDraft();
                              },
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );

  Widget _buildMemoryBoard() {
    final cards = level.memoryCards;
    if (cards.isEmpty || cards.length.isOdd) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'بيانات لوحة الذاكرة غير مكتملة. أضف أزواجاً متطابقة في بيانات المرحلة.',
          ),
        ),
      );
    }
    return Column(
      children: [
        Text(
          _memoryPreview ? 'احفظ أماكن البطاقات المتطابقة' : 'اختر بطاقتين متطابقتين',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cards.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemBuilder: (context, index) {
            final shown = _matchedCards.contains(index) ||
                _revealedCards.contains(index);
            return InkWell(
              onTap: _memoryPreview || shown || _memoryResolving || _busy || _won
                  ? null
                  : () => _tapMemoryCard(index),
              borderRadius: BorderRadius.circular(16),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  color: _matchedCards.contains(index)
                      ? LughzTheme.mint.withValues(alpha: .22)
                      : shown
                          ? LughzTheme.violet.withValues(alpha: .3)
                          : LughzTheme.panel,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _matchedCards.contains(index)
                        ? LughzTheme.mint
                        : Colors.white12,
                  ),
                ),
                alignment: Alignment.center,
                child: shown
                    ? PuzzleSymbol(symbol: cards[index], size: 28)
                    : const Icon(
                        Icons.help_outline_rounded,
                        color: LughzTheme.mint,
                        size: 30,
                      ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        Text(
          'الأزواج المكتملة ${_matchedCards.length ~/ 2} / ${cards.length ~/ 2}',
          style: const TextStyle(color: LughzTheme.muted),
        ),
      ],
    );
  }

  Widget _buildMazeBoard() {
    final total = level.mazeRows * level.mazeCols;
    if (level.mazeRows < 2 ||
        level.mazeCols < 2 ||
        total > 100 ||
        level.mazeStart < 0 ||
        level.mazeStart >= total ||
        level.mazeEnd < 0 ||
        level.mazeEnd >= total) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'بيانات المتاهة غير صالحة. راجع الصفوف والأعمدة ونقطة البداية والنهاية.',
          ),
        ),
      );
    }
    return Column(
      children: [
        const Text(
          'تحرّك خطوة واحدة في كل مرة حتى تصل إلى المخرج',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: total,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: level.mazeCols,
            crossAxisSpacing: 5,
            mainAxisSpacing: 5,
          ),
          itemBuilder: (context, index) {
            final blocked = level.mazeBlocked.contains(index);
            final onPath = _mazePath.contains(index);
            final hinted = _hintedMazeCells.contains(index);
            final label = index == level.mazeStart
                ? 'بداية'
                : index == level.mazeEnd
                    ? 'نهاية'
                    : blocked
                        ? '×'
                        : onPath
                            ? '${_mazePath.indexOf(index) + 1}'
                            : '';
            return InkWell(
              onTap: blocked || _busy || _won
                  ? null
                  : () => _tapMazeCell(index),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                decoration: BoxDecoration(
                  color: blocked
                      ? Colors.black45
                      : hinted
                          ? LughzTheme.gold.withValues(alpha: .32)
                          : onPath
                              ? LughzTheme.mint.withValues(alpha: .3)
                              : LughzTheme.panel,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: hinted || index == level.mazeEnd
                        ? LughzTheme.gold
                        : onPath
                            ? LughzTheme.mint
                            : Colors.white12,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: label.length > 2 ? 10 : 18,
                    fontWeight: FontWeight.w900,
                    color: blocked ? Colors.white24 : Colors.white,
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        Text(
          'الخانات التي قطعتها: ${_mazePath.length}',
          style: const TextStyle(color: LughzTheme.muted),
        ),
        TextButton.icon(
          onPressed: _busy || _won
              ? null
              : () => setState(
                    () => _mazePath
                      ..clear()
                      ..add(level.mazeStart),
                  ),
          icon: const Icon(Icons.restart_alt),
          label: const Text('إعادة المسار'),
        ),
      ],
    );
  }

  void _submitCurrentInteraction() {
    String value;
    switch (level.type) {
      case PuzzleType.multiSelect:
        value = level.groupItems.where(_multiSelected.contains).join('|');
        break;
      case PuzzleType.sequenceOrder:
        value = _orderedItems.join('|');
        break;
      case PuzzleType.pictureWord:
      case PuzzleType.letterGrid:
      case PuzzleType.proverb:
      case PuzzleType.crossword:
      case PuzzleType.treasure:
      case PuzzleType.password:
        value = level.letters.isNotEmpty
            ? _wordLetters.join()
            : (_selected ?? _answer.text).trim();
        break;
      case PuzzleType.connectPairs:
        if (_pairSelections.length != level.groupItems.length) {
          setState(() => _feedback = 'أكمل جميع العلاقات أولاً.');
          return;
        }
        value = level.groupItems
            .map((left) => '$left=${_pairSelections[left]}')
            .join('|');
        break;
      default:
        value = (_selected ?? _answer.text).trim();
    }
    _submit(overrideAnswer: value);
  }

  Widget _remoteAction({
    required String label,
    required IconData icon,
    required VoidCallback? onTap,
    bool loading = false,
  }) {
    final foreground = onTap == null ? Colors.white70 : const Color(0xFF102A31);
    return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Ink(
            width: double.infinity,
            height: 54,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: onTap == null
                  ? const LinearGradient(
                      colors: [LughzTheme.panel2, LughzTheme.panel2],
                    )
                  : const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        LughzTheme.mint,
                        Color(0xFF63B7E7),
                        LughzTheme.violet,
                      ],
                    ),
              boxShadow: onTap == null
                  ? const []
                  : [
                      BoxShadow(
                        color: LughzTheme.mint.withOpacity(.2),
                        blurRadius: 15,
                        offset: const Offset(0, 6),
                      ),
                    ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (loading)
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: foreground,
                    ),
                  )
                else
                  Icon(
                    icon,
                    color: foreground,
                    size: 20,
                  ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }
}
