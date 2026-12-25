import 'dart:async';
import 'package:flutter/material.dart';
import '../content.dart';
import '../models.dart';
import '../services/progress_service.dart';
import '../services/hint_service.dart';
import '../services/rewarded_hint_ads.dart';
import '../services/game_settings_service.dart';
import '../services/answer_normalizer.dart';
import '../services/sync_service.dart';
import '../services/level_attempt_service.dart';
import '../services/level_session_service.dart';
import '../theme.dart';
import '../widgets/puzzle_symbol.dart';
import '../widgets/player_economy_bar.dart';
import 'challenge_engine.dart';
import 'crossword_grid_engine.dart';
import 'remote_puzzle_screen.dart';
import 'relation_engine.dart';

class PuzzleScreen extends StatefulWidget {
  const PuzzleScreen({super.key, required this.level});
  final PuzzleLevel level;

  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends State<PuzzleScreen> {
  final _progress = ProgressService();
  final _attemptService = LevelAttemptService();
  Timer? _attemptTimer;
  late List<String> _letters;
  final List<int> _selected = <int>[];
  String _feedback = '';
  bool _won = false;
  bool _hintShown = false;
  bool _firstHintApplied = false;
  bool _secondHintApplied = false;
  bool _secondHintUnlocked = false;
  bool _busy = false;
  bool _draftReady = false;
  bool _advancing = false;
  bool _hintBusy = false;
  int _totalFailedAttempts = 0;
  int _cooldownSeconds = 0;
  bool _attemptLocked = false;
  final Set<int> _hintRevealedLetterIndexes = {};

  int get _starsEarned => _hintShown || _totalFailedAttempts >= 2
      ? 1
      : _totalFailedAttempts == 1 ? 2 : 3;
  String get _currentAnswer => _selected.map((index) => _letters[index]).join();

  @override
  void initState() {
    super.initState();
    _letters = [...widget.level.letters]..shuffle();
    unawaited(_restoreStartupState());
  }


  Future<void> _restoreDraft() async {
    final draft = await LevelSessionService.instance.loadDraft(widget.level.id);
    if (!mounted) return;
    final savedLetters = (draft['letters'] as List?)?.whereType<String>().toList();
    _firstHintApplied = draft['firstHintApplied'] == true || _firstHintApplied;
    _secondHintApplied = _secondHintApplied || draft['secondHintApplied'] == true;
    _hintRevealedLetterIndexes
      ..clear()
      ..addAll((draft['hintRevealedLetterIndexes'] as List? ?? const [])
          .whereType<num>()
          .map((value) => value.toInt())
          .where((index) => index >= 0 && index < _letters.length));
    final savedSelected = (draft['selected'] as List?)
        ?.whereType<num>()
        .map((value) => value.toInt())
        .where((index) => index >= 0 && index < _letters.length)
        .toList();
    if (savedLetters != null && savedLetters.length == widget.level.letters.length &&
        savedLetters.toSet().length == widget.level.letters.toSet().length) {
      _letters = savedLetters;
    }
    if (savedSelected != null) {
      _selected
        ..clear()
        ..addAll(savedSelected.take(widget.level.answer.runes.length));
    }
  }

  Future<void> _restoreStartupState() async {
    // Restore each subsystem independently. A damaged draft must not prevent
    // the wallet entitlement or attempt lock from being restored.
    try {
      await _restoreDraft();
    } catch (error, stack) {
      debugPrint('PUZZLE DRAFT RESTORE ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;
    try {
      await _restoreHints();
    } catch (error, stack) {
      debugPrint('PUZZLE HINT RESTORE ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;
    try {
      await _restoreAttemptState();
    } catch (error, stack) {
      debugPrint('PUZZLE ATTEMPT RESTORE ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;

    // A legacy draft may contain the used flag without the revealed-letter
    // indexes. Keep the entitlement, but allow the player to restore its UI
    // effect without consuming another heart.
    if (_firstHintApplied && _hintRevealedLetterIndexes.isEmpty) {
      _firstHintApplied = false;
    }
    if (_secondHintApplied && _hintRevealedLetterIndexes.isEmpty) {
      _secondHintApplied = false;
    }
    _draftReady = true;
    setState(() {});
    _saveDraft();
    unawaited(LevelSessionService.instance.activate(widget.level.id));
  }

  void _saveDraft() {
    if (!_draftReady || _won) return;
    unawaited(LevelSessionService.instance.saveDraft(widget.level.id, {
      'letters': _letters,
      'selected': _selected.toList(),
      'firstHintApplied': _firstHintApplied,
      'secondHintApplied': _secondHintApplied,
      'hintRevealedLetterIndexes': _hintRevealedLetterIndexes.toList(),
    }));
  }

  Future<void> _restoreHints() async {
    final first = await HintService.instance.hasFirstHint(widget.level.id);
    final second = await HintService.instance.hasSecondHint(widget.level.id);
    if (!mounted) return;
    _secondHintUnlocked = second;
    // A guest draft can be imported into an account namespace. Preserve the
    // already-applied visual hint even when the new account has no separate
    // entitlement row for that same device-local action.
    _hintShown = first || second || _firstHintApplied || _secondHintApplied ||
        _hintRevealedLetterIndexes.isNotEmpty;
    // Entitlement and visual application are deliberately separate. The
    // draft flags are trusted only when their corresponding revealed letters
    // were restored above.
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

  Future<void> _restoreAttemptState() async {
    final state = await _attemptService.state(widget.level.id);
    if (!mounted) return;
    setState(() {
      _totalFailedAttempts = (state['totalWrongAttempts'] as num?)?.toInt() ?? 0;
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

  Future<void> _check() async {
    if (_busy || _won || _attemptLocked || _selected.isEmpty) return;
    setState(() => _busy = true);
    final correct = AnswerNormalizer.equals(_currentAnswer, widget.level.answer);
    if (correct) {
      await _attemptService.clear(widget.level.id);
      await _progress.complete(
        widget.level.id,
        difficulty: widget.level.difficulty,
        starsEarned: _starsEarned,
        usedHint: _hintShown,
        answer: _currentAnswer,
        xpEarned: 10 + widget.level.difficulty * 2 + _starsEarned * 2,
      );
      await LevelSessionService.instance.clearDraft(widget.level.id);
      try {
        unawaited(SyncService().syncPending().then<void>((_) {}).catchError((_) {}));
      } catch (_) {
        // Local progress remains saved when the player is offline.
      }
      if (mounted) {
        setState(() { _won = true; _feedback = 'أحسنت! فتحت بوابة جديدة.'; _busy = false; });
        unawaited(_advanceToNextLevel());
      }
      unawaited(GameSettingsService.successFeedback());
    } else {
      final attemptState = await _attemptService.recordWrong(widget.level.id);
      if (!mounted) return;
      final locked = attemptState['locked'] == true;
      final seconds = (attemptState['remainingSeconds'] as num?)?.toInt() ?? 0;
      setState(() {
        _totalFailedAttempts = (attemptState['totalWrongAttempts'] as num?)?.toInt() ?? (_totalFailedAttempts + 1);
        _attemptLocked = locked;
        _cooldownSeconds = seconds;
        _feedback = locked
            ? 'انتهت المحاولتان. انتظر $seconds ثانية ثم حاول مجددًا.'
            : 'ليست الإجابة الصحيحة. تبقّت ${attemptState['attemptsRemaining']} محاولة.';
        _busy = false;
      });
      if (locked) _startAttemptCooldown();
      unawaited(GameSettingsService.wrongFeedback());
    }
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('رائع! أكملت جميع مراحل لُغز.')),
        );
      }
      return;
    }
    await RewardedHintAds.showMilestoneInterstitial(
      completedLevels: done.length,
    );
    await LevelSessionService.instance.clearDraft(widget.level.id);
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

  Future<void> _showHint() async {
    if (_busy || _hintBusy || _won || !_draftReady) return;
    if (_firstHintApplied && _hintRevealedLetterIndexes.isNotEmpty) {
      setState(() => _feedback = 'استخدمت التلميح الأول في هذه المرحلة بالفعل.');
      return;
    }

    setState(() => _hintBusy = true);
    var unlocked = false;
    try {
      // Idempotent: an already-owned entitlement is restored for free.
      unlocked = await HintService.instance.unlockFirstHint(widget.level.id);
    } catch (error, stack) {
      debugPrint('PUZZLE FIRST HINT ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;

    var remaining = HintService.maxHearts;
    if (!unlocked) {
      try {
        remaining = await HintService.instance.hearts();
      } catch (_) {
        // Keep the UI responsive when the wallet cannot be refreshed.
      }
      if (!mounted) return;
    }

    setState(() {
      _hintBusy = false;
      if (unlocked) {
          _firstHintApplied = true;
        _hintShown = true;
        final revealed = _revealAnswerLetters(1);
        _feedback = revealed == 1
            ? 'كشفنا لك حرفاً صحيحاً في موضعه.'
            : 'إجابتك مكتملة الأحرف؛ راجع ترتيبها ثم تحقق من الحل.';
      } else {
        _feedback = remaining == 0
            ? 'نفدت قلوب التلميح. يعود قلب جديد كل 30 دقيقة.'
            : 'تعذر فتح التلميح الآن. حاول مرة أخرى.';
      }
    });
    _saveDraft();
  }

  int _revealAnswerLetters(int count) {
    final answer = widget.level.answer.runes.toList();
    var correctPrefix = 0;
    while (correctPrefix < _selected.length &&
        correctPrefix < answer.length &&
        _letters[_selected[correctPrefix]] ==
            String.fromCharCode(answer[correctPrefix])) {
      correctPrefix++;
    }
    if (correctPrefix < _selected.length) {
      _hintRevealedLetterIndexes
          .removeAll(_selected.skip(correctPrefix).toSet());
      _selected.removeRange(correctPrefix, _selected.length);
    }

    var revealed = 0;
    while (revealed < count && _selected.length < answer.length) {
      final expected = String.fromCharCode(answer[_selected.length]);
      final match = _letters.asMap().entries.firstWhere(
        (entry) => entry.value == expected && !_selected.contains(entry.key),
        orElse: () => const MapEntry<int, String>(-1, ''),
      );
      if (match.key < 0) break;
      _selected.add(match.key);
      _hintRevealedLetterIndexes.add(match.key);
      revealed++;
    }
    return revealed;
  }

  Future<void> _showSecondHint() async {
    if (_busy || _hintBusy || _won || !_draftReady) return;
    if (_secondHintApplied && _hintRevealedLetterIndexes.length >= 2) {
      setState(() => _feedback = 'استخدمت التلميح الإضافي في هذه المرحلة بالفعل.');
      return;
    }

    setState(() => _hintBusy = true);
    bool? alreadyUnlocked;
    try {
      alreadyUnlocked = await HintService.instance.hasSecondHint(widget.level.id);
    } catch (error, stack) {
      debugPrint('PUZZLE SECOND HINT CHECK ERROR: $error');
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
        earned = await RewardedHintAds.showSecondHintReward(levelId: widget.level.id);
        if (earned) {
          earned = await HintService.instance.grantRewardedSecondHint(widget.level.id);
        }
      } catch (error, stack) {
        debugPrint('PUZZLE SECOND HINT ERROR: $error');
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
        final revealed = _revealAnswerLetters(2);
        _feedback = revealed > 0
            ? 'كشفنا لك $revealed ${revealed == 1 ? 'حرفاً' : 'حرفين'} إضافيين في موضعهما الصحيح.'
            : 'الإجابة مكتملة؛ راجع ترتيب الحروف ثم تحقق من الحل.';
      } else {
        _feedback = RewardedHintAds.canRequestAds
            ? 'لم تكتمل مشاهدة الإعلان؛ لم يُفتح التلميح.'
            : 'الإعلان غير متاح حالياً. يمكنك متابعة اللعب دون انتظار.';
      }
    });
    _saveDraft();
  }

  void _addLetter(int index) {
    if (_won || _busy || _selected.contains(index) || _selected.length >= widget.level.answer.runes.length) return;
    setState(() { _selected.add(index); _feedback = ''; });
    _saveDraft();
    unawaited(GameSettingsService.selectionFeedback());
  }

  void _removeLetter(int selectedIndex) {
    if (_won || _busy) return;
    setState(() {
      final removed = _selected.removeAt(selectedIndex);
      _hintRevealedLetterIndexes.remove(removed);
      _feedback = '';
    });
    _saveDraft();
  }

  @override
  void dispose() {
    _attemptTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final level = widget.level;
    final engineTypes = <PuzzleType>{
      PuzzleType.numberPattern,
      PuzzleType.mathChallenge,
      PuzzleType.memoryMatch,
      PuzzleType.visualPattern,
      PuzzleType.quickChoice,
      PuzzleType.logicRiddle,
      PuzzleType.mazePath,
      PuzzleType.oddOneOut,
      PuzzleType.sequenceChallenge,
      PuzzleType.pictureLogic,
    };
    final useEngine = engineTypes.contains(level.type);
    final useRelationEngine = RelationEngine.handledTypes.contains(level.type);
    final useCrosswordGrid = level.crosswordLayout != null;
    final levelPosition = levels.indexOf(level) + 1;
    final overallProgress = levelPosition <= 0 ? 0.0 : levelPosition / levels.length;

    final scaffold = Scaffold(
      appBar: AppBar(
        title: Text('المرحلة ${level.number} • العالم ${level.world}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        actions: const [PlayerEconomyBar()],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 7, 18, 18),
          child: useEngine
              ? ChallengeEngine(level: level)
              : useRelationEngine
                  ? RelationEngine(level: level)
                  : useCrosswordGrid
                      ? CrosswordGridEngine(level: level)
                      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Row(children: [
                      Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), decoration: BoxDecoration(color: LughzTheme.violet.withOpacity(.16), borderRadius: BorderRadius.circular(14)), child: Text('${level.type.icon} ${level.type.label}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900))),
                      const SizedBox(width: 8),
                      Text('صعوبة ${level.difficulty}/5', style: const TextStyle(color: LughzTheme.muted, fontSize: 11, fontWeight: FontWeight.w800)),
                    ])),
                    Text('$levelPosition/${levels.length}', style: const TextStyle(color: LughzTheme.gold, fontSize: 11, fontWeight: FontWeight.w900)),
                  ]),
                  const SizedBox(height: 8),
                  ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(value: overallProgress.clamp(0.0, 1.0).toDouble(), minHeight: 5, color: LughzTheme.gold, backgroundColor: Colors.white10)),
                  const SizedBox(height: 14),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(children: [
                        _clueCard(level),
                        const SizedBox(height: 16),
                        _answerSlots(level),
                        const SizedBox(height: 15),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 9,
                          runSpacing: 9,
                          children: List.generate(_letters.length, (index) {
                            final used = _selected.contains(index);
                            return AnimatedScale(
                              scale: used ? .94 : 1,
                              duration: const Duration(milliseconds: 120),
                              child: SizedBox(
                                width: 54,
                                height: 54,
                                child: FilledButton(
                                  onPressed: used || _won || _busy ? null : () => _addLetter(index),
                                  style: FilledButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    backgroundColor: used ? LughzTheme.panel2 : const Color(0xFF493343),
                                    disabledBackgroundColor: LughzTheme.panel,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: used ? Colors.transparent : LughzTheme.coral.withOpacity(.18))),
                                  ),
                                  child: Text(_letters[index], style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
                                ),
                              ),
                            );
                          }),
                        ),
                      ]),
                    ),
                  ),
                  if (_feedback.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 7, bottom: 10),
                      child: Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(color: (_won ? LughzTheme.mint : LughzTheme.gold).withOpacity(.10), borderRadius: BorderRadius.circular(14)),
                        child: Text(_feedback, textAlign: TextAlign.center, style: TextStyle(color: _won ? LughzTheme.mint : LughzTheme.gold, fontWeight: FontWeight.w800, fontSize: 12, height: 1.4)),
                      ),
                    ),
                  if (_won)
                    _winPanel()
                  else ...[
                    _hintButtons(),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: OutlinedButton.icon(onPressed: _selected.isEmpty || _busy ? null : () { setState(() { _selected.clear(); _hintRevealedLetterIndexes.clear(); _feedback = ''; }); _saveDraft(); }, icon: const Icon(Icons.backspace_outlined), label: const Text('مسح'))),
                      const SizedBox(width: 10),
                      Expanded(flex: 2, child: FilledButton.icon(
                        onPressed: _busy || _attemptLocked ? null : _check,
                        icon: _busy ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check_circle_rounded),
                        label: Text(_busy ? 'جارٍ التحقق...' : _attemptLocked ? 'انتظر ${_cooldownSeconds} ثانية' : 'تحقق من الحل'),
                      )),
                    ]),
                  ],
                ]),
        ),
      ),
    );
    return useEngine || useRelationEngine || useCrosswordGrid
        ? scaffold
        : WillPopScope(onWillPop: _confirmExit, child: scaffold);
  }

  Widget _hintButtons() => Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          OutlinedButton.icon(
            onPressed: _busy || _hintBusy || _firstHintApplied ? null : _showHint,
            icon: const Icon(Icons.lightbulb_outline),
            label: Text(_firstHintApplied ? 'تم استخدام التلميح الأول' : 'التلميح الأول • قلب'),
          ),
          OutlinedButton.icon(
            onPressed: _busy || _hintBusy || _secondHintApplied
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

  ImageProvider _stageImageProvider(String path) =>
      path.startsWith('assets/') ? AssetImage(path) : NetworkImage(path);

  Widget _clueCard(PuzzleLevel level) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(19, 20, 19, 22),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(26),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF543342), Color(0xFF312231)]),
      border: Border.all(color: LughzTheme.coral.withOpacity(.25)),
      boxShadow: [BoxShadow(color: LughzTheme.coral.withOpacity(.07), blurRadius: 18, offset: const Offset(0, 7))],
    ),
    child: Column(children: [
      if ((level.type == PuzzleType.pictureWord || level.type == PuzzleType.crossword) && level.imageUrl.trim().isNotEmpty)
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            width: double.infinity,
            height: 200,
            child: Image(
              image: _stageImageProvider(level.imageUrl),
              fit: level.type == PuzzleType.crossword ? BoxFit.cover : BoxFit.contain,
              loadingBuilder: (context, child, progress) => progress == null
                  ? child
                  : const Center(child: CircularProgressIndicator()),
              errorBuilder: (_, __, ___) => Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  PuzzleSymbol(symbol: level.emoji, size: 54),
                  const SizedBox(height: 6),
                  const Text('تعذر تحميل الصورة؛ استخدم الرمز البديل.',
                      style: TextStyle(color: Colors.white70, fontSize: 11)),
                ],
              ),
            ),
          ),
        ),
      if ((level.type == PuzzleType.pictureWord || level.type == PuzzleType.crossword) && level.imageUrl.trim().isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PuzzleSymbol(symbol: level.emoji, size: 64),
        ),
      Text(level.clue, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 15, height: 1.65)),
      const SizedBox(height: 8),
    ]),
  );

  Widget _answerSlots(PuzzleLevel level) {
    final slotCount = level.solutionLength;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(color: LughzTheme.panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: LughzTheme.gold.withOpacity(.22))),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        runSpacing: 7,
        children: List.generate(slotCount, (index) {
          final hasLetter = index < _selected.length;
          return InkWell(
            onTap: hasLetter && !_busy ? () => _removeLetter(index) : null,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 39,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: hasLetter ? LughzTheme.violet.withOpacity(.22) : Colors.white.withOpacity(.035),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: hasLetter ? LughzTheme.violet.withOpacity(.6) : Colors.white12),
              ),
              child: Text(
                hasLetter ? _letters[_selected[index]] : ' ',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  color: hasLetter &&
                          _hintRevealedLetterIndexes.contains(_selected[index])
                      ? LughzTheme.lime
                      : Colors.white,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _winPanel() => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: LughzTheme.mint.withOpacity(.10), borderRadius: BorderRadius.circular(19), border: Border.all(color: LughzTheme.mint.withOpacity(.28))),
    child: Column(children: [
      const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text('🎉', style: TextStyle(fontSize: 24)), SizedBox(width: 8), Text('حل عبقري!', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900))]),
      const SizedBox(height: 7),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(3, (index) => Icon(Icons.star_rounded, color: index < _starsEarned ? LughzTheme.gold : Colors.white12, size: 27))),
      const SizedBox(height: 7),
      Text('+${(5 + widget.level.difficulty) * 2 + widget.level.difficulty * 2 + _starsEarned * 2} XP', style: const TextStyle(color: LughzTheme.gold, fontSize: 11, fontWeight: FontWeight.w900)),
      const SizedBox(height: 12),
      SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _advancing ? null : _advanceToNextLevel, icon: const Icon(Icons.arrow_forward_rounded), label: const Text('انتقل للمرحلة التالية'))),
    ]),
  );
}
