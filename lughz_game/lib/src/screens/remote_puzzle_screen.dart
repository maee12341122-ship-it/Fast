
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
  final List<int> _revealedCards = [];
  final Set<int> _matchedCards = {};
  final List<int> _mazePath = [];
  final List<String> _wordLetters = [];
  late final List<String> _orderedItems;

  PuzzleLevel get level => widget.level;

  @override
  void initState() {
    super.initState();
    _orderedItems = [...level.groupItems]..shuffle(math.Random());
    unawaited(LevelSessionService.instance.activate(level.id));
    _mazePath.add(level.mazeStart);
    if (level.type == PuzzleType.memoryMatch) {
      _memoryPreview = true;
      _revealedCards.addAll(List<int>.generate(level.memoryCards.length, (i) => i));
      _memoryPreviewTimer = Timer(const Duration(milliseconds: 2600), () {
        if (mounted) setState(() { _memoryPreview = false; _revealedCards.clear(); _feedback = 'انتهت المعاينة؛ ابحث عن الأزواج المتطابقة.'; });
      });
    }
    _restoreDraft();
    _restoreHints();
    _restoreAttempts();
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
    _draftReady = true;
    if (mounted) setState(() {});
  }

  void _saveDraft() {
    if (!_draftReady || _won) return;
    unawaited(LevelSessionService.instance.saveDraft(level.id, {
      'answer': _answer.text,
      'selected': _selected,
      'multiSelected': _multiSelected.toList(),
      'pairSelections': _pairSelections,
      'revealedCards': _revealedCards,
      'matchedCards': _matchedCards.toList(),
      'mazePath': _mazePath,
      'wordLetters': _wordLetters,
      'orderedItems': _orderedItems,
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
    if (mounted) setState(() { _hintShown = first || second; _secondHintUnlocked = second; });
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
    if (_hintBusy || _won || _memoryPreview) return;
    setState(() => _hintBusy = true);
    var unlocked = false;
    try {
      unlocked = await HintService.instance.unlockFirstHint(level.id);
    } catch (_) {
      unlocked = false;
    }
    if (!mounted) return;
    final remaining = await HintService.instance.hearts();
    if (!mounted) return;
    setState(() {
      _hintBusy = false;
      _hintShown = _hintShown || unlocked;
      _feedback = unlocked
          ? _contextualHint(second: false)
          : remaining == 0
              ? 'نفدت قلوب التلميح. يعود قلب جديد كل 30 دقيقة.'
              : 'تعذر فتح التلميح الآن. حاول مرة أخرى.';
    });
  }

  Future<void> _secondHint() async {
    if (_hintBusy || _won) return;
    setState(() => _hintBusy = true);
    var earned = await HintService.instance.hasSecondHint(level.id);
    if (!earned && RewardedHintAds.canRequestAds) {
      try {
        earned = await RewardedHintAds.showSecondHintReward(levelId: widget.level.id);
        if (earned) {
          earned = await HintService.instance.grantRewardedSecondHint(level.id);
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
        _secondHintUnlocked = true;
        _feedback = _contextualHint(second: true);
      } else {
        _feedback = RewardedHintAds.canRequestAds
            ? 'لم تكتمل مشاهدة الإعلان؛ لم يُفتح التلميح.'
            : 'الإعلان غير متاح حالياً. يمكنك متابعة اللعب دون انتظار.';
      }
    });
  }

  String _contextualHint({required bool second}) {
    switch (level.type) {
      case PuzzleType.memoryMatch:
        final remaining = List<int>.generate(level.memoryCards.length, (i) => i).where((i) => !_matchedCards.contains(i)).toList();
        if (remaining.length >= 2) {
          final symbol = level.memoryCards[remaining.first];
          final pair = remaining.where((i) => level.memoryCards[i] == symbol).take(2).toList();
          if (pair.length == 2) {
            _memoryHintRevealTimer?.cancel();
            _revealedCards
              ..clear()
              ..addAll(pair);
            _memoryResolving = true;
            _memoryHintRevealTimer = Timer(const Duration(milliseconds: 1300), () {
              if (mounted) setState(() { _revealedCards.clear(); _memoryResolving = false; });
            });
            return 'كشفنا لك زوجاً متطابقاً؛ لاحظ موضعي البطاقتين.';
          }
        }
        return 'طابق كل رمز مع البطاقة التي تحمل الرمز نفسه.';
      case PuzzleType.connectPairs:
        return second ? level.secondHint : 'ابدأ بالعلاقة الأكثر وضوحاً، ثم صِل كل عنصر بمقابله.';
      case PuzzleType.sequenceOrder:
        return second ? level.secondHint : 'حدد نقطة البداية في التسلسل قبل ترتيب بقية العناصر.';
      case PuzzleType.multiSelect:
        return second ? level.secondHint : 'اختر العناصر التي تحقق الشرط نفسه فقط.';
      case PuzzleType.mazePath:
        return second ? level.secondHint : 'تحرك بين الخانات المتجاورة وتجنب الحواجز.';
      default:
        return second ? level.secondHint : level.hint;
    }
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
    setState(() => _mazePath.add(index));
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
          IconButton(
            tooltip: 'شرح هذا النمط',
            onPressed: () => PuzzleGuide.show(context, level.type),
            icon: const Icon(Icons.help_outline_rounded),
          ),
          IconButton(
            tooltip: 'التلميح الأول • قلب واحد',
            onPressed: _hintBusy ? null : _firstHint,
            icon: const Icon(
              Icons.lightbulb_rounded,
              color: LughzTheme.gold,
            ),
          ),
          IconButton(
            tooltip: 'التلميح الثاني بإعلان مكافأة',
            onPressed: _hintBusy || _memoryPreview || (!RewardedHintAds.canRequestAds && !_secondHintUnlocked) ? null : _secondHint,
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
                        if (level.type == PuzzleType.pictureWord && level.imageUrl.trim().isNotEmpty)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: SizedBox(
                              width: double.infinity,
                              height: 210,
                              child: Image.network(
                                level.imageUrl,
                                fit: BoxFit.contain,
                                loadingBuilder: (context, child, progress) => progress == null
                                    ? child
                                    : const Center(child: CircularProgressIndicator()),
                                errorBuilder: (_, __, ___) => Container(
                                  color: LughzTheme.panel2,
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.all(16),
                                  child: const Text('تعذر تحميل الصورة. تحقق من اتصال الإنترنت.'),
                                ),
                              ),
                            ),
                          )
                        else if (level.type != PuzzleType.memoryMatch)
                          Text(level.emoji, style: const TextStyle(fontSize: 64)),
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
                    color: _selected == option
                        ? LughzTheme.mint
                        : Colors.white12,
                  ),
                  boxShadow: _selected == option
                      ? [
                          BoxShadow(
                            color: LughzTheme.mint.withOpacity(.12),
                            blurRadius: 12,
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
          const Text(
            'كوّن الحل من الحروف المتاحة',
            style: TextStyle(fontWeight: FontWeight.w800),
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
            child: Wrap(
              spacing: 7,
              runSpacing: 7,
              alignment: WrapAlignment.center,
              children: [
                for (var i = 0; i < _wordLetters.length; i++)
                  InputChip(
                    label: Text(
                      _wordLetters[i],
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    onDeleted: _busy || _won
                        ? null
                        : () { setState(() => _wordLetters.removeAt(i)); _saveDraft(); },
                  ),
                if (_wordLetters.isEmpty)
                  const Text(
                    'اضغط الحروف بالترتيب الصحيح',
                    style: TextStyle(color: LughzTheme.muted),
                  ),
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
                    onTap: _busy || _won
                        ? null
                        : () { setState(() => _wordLetters.add(level.letters[i])); _saveDraft(); },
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
                  : () { setState(_wordLetters.clear); _saveDraft(); },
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
          for (final item in level.groupItems)
            CheckboxListTile(
              value: _multiSelected.contains(item),
              onChanged: _busy || _won
                  ? null
                  : (value) { _toggleMulti(item, value == true); _saveDraft(); },
              title: Text(item),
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
                child: Text(
                  shown ? cards[index] : '؟',
                  style: TextStyle(
                    fontSize: shown ? 28 : 23,
                    fontWeight: FontWeight.w900,
                  ),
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
                      : onPath
                          ? LughzTheme.mint.withValues(alpha: .3)
                          : LughzTheme.panel,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: index == level.mazeEnd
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
  }) =>
      Material(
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
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF102A31),
                    ),
                  )
                else
                  Icon(
                    icon,
                    color: const Color(0xFF102A31),
                    size: 20,
                  ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF102A31),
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
