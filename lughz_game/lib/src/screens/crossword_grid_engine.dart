import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../content.dart' show nextPlayableLevelAfter;
import '../models.dart';
import '../services/answer_normalizer.dart';
import '../services/cloud_service.dart';
import '../services/game_settings_service.dart';
import '../services/hint_service.dart';
import '../services/level_session_service.dart';
import '../services/progress_service.dart';
import '../services/rewarded_hint_ads.dart';
import '../services/sync_service.dart';
import '../theme.dart';
import 'puzzle_screen.dart';
import 'remote_puzzle_screen.dart';

/// Full picture-crossword gameplay: multiple intersecting words, an Arabic
/// letter bank, persistent per-entry drafts and the regular LUGHZ hint wallet.
class CrosswordGridEngine extends StatefulWidget {
  const CrosswordGridEngine({super.key, required this.level});

  final PuzzleLevel level;

  @override
  State<CrosswordGridEngine> createState() => _CrosswordGridEngineState();
}

class _CrosswordGridEngineState extends State<CrosswordGridEngine> {
  final ProgressService _progress = ProgressService();
  final Set<String> _solvedEntries = <String>{};
  final Map<String, Map<int, int>> _entrySelections =
      <String, Map<int, int>>{};
  final Map<String, Set<int>> _hintedPositions = <String, Set<int>>{};

  String? _activeEntryId;
  String _message = '';
  bool _draftReady = false;
  bool _busy = false;
  bool _hintBusy = false;
  bool _won = false;
  bool _firstHintApplied = false;
  bool _secondHintApplied = false;
  bool _secondHintUnlocked = false;
  bool _hintShown = false;
  bool _invalidLayout = false;
  int _mistakes = 0;
  int _hearts = HintService.maxHearts;

  CrosswordLayout get _layout => widget.level.crosswordLayout!;

  CrosswordEntry? get _activeEntry {
    final id = _activeEntryId;
    if (id != null && !_solvedEntries.contains(id)) {
      for (final entry in _layout.entries) {
        if (entry.id == id) return entry;
      }
    }
    for (final entry in _layout.entries) {
      if (!_solvedEntries.contains(entry.id)) return entry;
    }
    return null;
  }

  int get _starsEarned => _hintShown || _mistakes >= 2
      ? 1
      : _mistakes == 1
          ? 2
          : 3;

  @override
  void initState() {
    super.initState();
    _invalidLayout = !_layout.hasValidDimensions;
    _activeEntryId = _layout.entries.isEmpty ? null : _layout.entries.first.id;
    if (_invalidLayout) {
      _draftReady = true;
      _message = 'تعذر تحميل شبكة هذه المرحلة. تقدمك السابق محفوظ.';
      return;
    }
    unawaited(_restoreStartupState());
  }

  Future<void> _restoreStartupState() async {
    try {
      final draft = await LevelSessionService.instance.loadDraft(widget.level.id);
      if (!mounted) return;
      _solvedEntries
        ..clear()
        ..addAll((draft['crosswordSolved'] as List? ?? const [])
            .whereType<String>()
            .where((id) => _layout.entries.any((entry) => entry.id == id)));

      final rawSelections = draft['crosswordSelections'];
      if (rawSelections is Map) {
        for (final rawEntry in rawSelections.entries) {
          final entryId = rawEntry.key.toString();
          if (!_layout.entries.any((entry) => entry.id == entryId) ||
              rawEntry.value is! Map) continue;
          final selection = <int, int>{};
          for (final item in (rawEntry.value as Map).entries) {
            final position = int.tryParse(item.key.toString());
            final bankIndex = (item.value as num?)?.toInt();
            if (position != null && bankIndex != null &&
                position >= 0 && bankIndex >= 0 &&
                bankIndex < _layout.letterBank.length) {
              selection[position] = bankIndex;
            }
          }
          _entrySelections[entryId] = selection;
        }
      }

      final rawHints = draft['crosswordHints'];
      if (rawHints is Map) {
        for (final rawEntry in rawHints.entries) {
          final entryId = rawEntry.key.toString();
          if (!_layout.entries.any((entry) => entry.id == entryId)) continue;
          _hintedPositions[entryId] = (rawEntry.value as List? ?? const [])
              .whereType<num>()
              .map((value) => value.toInt())
              .where((index) => index >= 0 &&
                  index < _layout.entries
                      .firstWhere((entry) => entry.id == entryId).length)
              .toSet();
        }
      }

      _activeEntryId = draft['crosswordActiveEntry']?.toString() ??
          _activeEntryId;
      _mistakes = (draft['crosswordMistakes'] as num?)?.toInt() ?? 0;
      _firstHintApplied = draft['firstHintApplied'] == true;
      _secondHintApplied = draft['secondHintApplied'] == true;
    } catch (error, stack) {
      debugPrint('CROSSWORD DRAFT RESTORE ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }

    if (!mounted) return;
    try {
      final results = await Future.wait<bool>([
        HintService.instance.hasFirstHint(widget.level.id),
        HintService.instance.hasSecondHint(widget.level.id),
      ]);
      if (!mounted) return;
      _secondHintUnlocked = results[1];
      _firstHintApplied = _firstHintApplied || results[0];
      _secondHintApplied = _secondHintApplied || results[1];
      _hintShown = results[0] || results[1] || _firstHintApplied ||
          _secondHintApplied;
      // If an entitlement exists but a legacy/incomplete draft omitted its
      // visible letters, restore the effect once without spending another heart
      // or showing another ad. An applied flag alone is not enough evidence
      // that the board letters were actually persisted.
      var savedHintLetterCount = _hintedPositions.values
          .fold<int>(0, (total, positions) => total + positions.length);
      final firstHintOwned = results[0] || _firstHintApplied;
      final secondHintOwned = results[1] || _secondHintApplied;
      if (firstHintOwned && savedHintLetterCount < 1) {
        _firstHintApplied = true;
        _applyHintLetters(1);
        savedHintLetterCount = _hintedPositions.values
            .fold<int>(0, (total, positions) => total + positions.length);
      }
      final expectedHintLetters = firstHintOwned ? 3 : 2;
      if (secondHintOwned && savedHintLetterCount < expectedHintLetters) {
        _secondHintApplied = true;
        _applyHintLetters(expectedHintLetters - savedHintLetterCount);
      }
    } catch (error, stack) {
      debugPrint('CROSSWORD HINT RESTORE ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }

    try {
      _hearts = await HintService.instance.hearts();
    } catch (_) {
      // The cached wallet remains usable while the device is offline.
    }
    if (!mounted) return;
    _draftReady = true;
    _moveToNextUnsolved(keepCurrent: true);
    setState(() {});
    unawaited(LevelSessionService.instance.activate(widget.level.id));
    if (_solvedEntries.length == _layout.entries.length) {
      // Recover a crash that occurred after the final word was solved but
      // before the stage completion was committed to local progress.
      unawaited(_finishBoard());
    } else {
      _saveDraft();
    }
  }

  void _moveToNextUnsolved({bool keepCurrent = false}) {
    if (keepCurrent) {
      final current = _activeEntry;
      if (current != null) {
        _activeEntryId = current.id;
        return;
      }
    }
    for (final entry in _layout.entries) {
      if (!_solvedEntries.contains(entry.id)) {
        _activeEntryId = entry.id;
        return;
      }
    }
    _activeEntryId = null;
  }

  void _saveDraft() {
    if (!_draftReady || _won) return;
    final selections = <String, Map<String, int>>{};
    for (final entry in _entrySelections.entries) {
      selections[entry.key] = {
        for (final value in entry.value.entries)
          value.key.toString(): value.value,
      };
    }
    final hints = <String, List<int>>{
      for (final entry in _hintedPositions.entries)
        entry.key: entry.value.toList()..sort(),
    };
    unawaited(() async {
      try {
        await LevelSessionService.instance.saveDraft(widget.level.id, {
          'crosswordSolved': _solvedEntries.toList()..sort(),
          'crosswordSelections': selections,
          'crosswordHints': hints,
          'crosswordActiveEntry': _activeEntryId,
          'crosswordMistakes': _mistakes,
          'firstHintApplied': _firstHintApplied,
          'secondHintApplied': _secondHintApplied,
        });
      } catch (error, stack) {
        debugPrint('CROSSWORD DRAFT SAVE ERROR: $error');
        debugPrintStack(stackTrace: stack);
      }
    }());
  }

  String? _solvedLetterAt(CrosswordCellPosition position) {
    for (final entry in _layout.entries) {
      if (!_solvedEntries.contains(entry.id)) continue;
      final runes = entry.answer.runes.toList();
      for (var index = 0; index < runes.length; index++) {
        if (entry.cellAt(index) == position) {
          return String.fromCharCode(runes[index]);
        }
      }
    }
    return null;
  }

  String? _hintedLetterAt(CrosswordCellPosition position) {
    for (final entry in _layout.entries) {
      final hinted = _hintedPositions[entry.id];
      if (hinted == null || hinted.isEmpty) continue;
      for (final index in hinted) {
        if (index >= 0 && index < entry.length && entry.cellAt(index) == position) {
          return String.fromCharCode(entry.answer.runes.elementAt(index));
        }
      }
    }
    return null;
  }

  String? _letterForPosition(CrosswordEntry entry, int index) {
    final position = entry.cellAt(index);
    final crossing = _solvedLetterAt(position);
    if (crossing != null) return crossing;
    final sharedHint = _hintedLetterAt(position);
    if (sharedHint != null) return sharedHint;
    final bankIndex = _entrySelections[entry.id]?[index];
    if (bankIndex != null && bankIndex >= 0 &&
        bankIndex < _layout.letterBank.length) {
      return _layout.letterBank[bankIndex];
    }
    return null;
  }

  Set<int> _lockedPositions(CrosswordEntry entry) {
    final locked = <int>{...?_hintedPositions[entry.id]};
    for (var index = 0; index < entry.length; index++) {
      final position = entry.cellAt(index);
      if (_solvedLetterAt(position) != null || _hintedLetterAt(position) != null) {
        locked.add(index);
      }
    }
    return locked;
  }

  bool _wordIsComplete(CrosswordEntry entry) {
    for (var index = 0; index < entry.length; index++) {
      if (_letterForPosition(entry, index) == null) return false;
    }
    return true;
  }

  String _wordValue(CrosswordEntry entry) => String.fromCharCodes(
        List<int>.generate(
          entry.length,
          (index) => _letterForPosition(entry, index)!.runes.first,
        ),
      );

  void _selectEntry(CrosswordEntry entry) {
    if (!_draftReady || _won || _solvedEntries.contains(entry.id)) return;
    setState(() {
      _activeEntryId = entry.id;
      _message = entry.clue;
    });
    _saveDraft();
    if (_wordIsComplete(entry)) unawaited(_checkActiveEntry(entry));
  }

  void _selectCell(CrosswordCellPosition position) {
    if (!_draftReady || _won || _busy || _hintBusy) return;
    final candidates = _layout.entries.where((entry) {
      if (_solvedEntries.contains(entry.id)) return false;
      for (var index = 0; index < entry.length; index++) {
        if (entry.cellAt(index) == position) return true;
      }
      return false;
    }).toList();
    if (candidates.isEmpty) return;
    final currentId = _activeEntry?.id;
    final next = candidates.firstWhere(
      (entry) => entry.id != currentId,
      orElse: () => candidates.first,
    );
    _selectEntry(next);
  }

  Future<void> _tapLetter(int bankIndex) async {
    final entry = _activeEntry;
    if (!_draftReady || entry == null || _busy || _hintBusy || _won) return;
    final locked = _lockedPositions(entry);
    final selected = _entrySelections.putIfAbsent(entry.id, () => <int, int>{});
    int? existingPosition;
    for (final item in selected.entries) {
      if (item.value == bankIndex) {
        existingPosition = item.key;
        break;
      }
    }
    if (existingPosition != null) {
      setState(() {
        selected.remove(existingPosition);
        _message = entry.clue;
      });
      _saveDraft();
      return;
    }

    int? nextPosition;
    for (var index = 0; index < entry.length; index++) {
      if (!locked.contains(index) && !selected.containsKey(index)) {
        nextPosition = index;
        break;
      }
    }
    if (nextPosition == null) return;
    setState(() {
      selected[nextPosition!] = bankIndex;
      _message = entry.clue;
    });
    _saveDraft();
    if (_wordIsComplete(entry)) await _checkActiveEntry(entry);
  }

  Future<void> _checkActiveEntry(CrosswordEntry entry) async {
    if (_busy || _won || _solvedEntries.contains(entry.id)) return;
    final value = _wordValue(entry);
    if (AnswerNormalizer.equals(value, entry.answer)) {
      setState(() {
        _solvedEntries.add(entry.id);
        _entrySelections.remove(entry.id);
        _message = 'أحسنت! اكتملت كلمة ${entry.answer.length} أحرف.';
        _moveToNextUnsolved();
      });
      _saveDraft();
      if (_solvedEntries.length == _layout.entries.length) {
        await _finishBoard();
      }
      return;
    }

    // A wrong word costs no hint heart and does not lock the entire multi-word
    // board. It counts toward the stage's star rating and lets the player keep
    // solving the remaining intersecting entries.
    setState(() {
      _mistakes++;
      _entrySelections[entry.id]?.clear();
      _message = 'ليست الكلمة الصحيحة. راجع الحروف المتقاطعة وحاول مجدداً.';
    });
    _saveDraft();
    unawaited(GameSettingsService.wrongFeedback());
  }

  Future<void> _showFirstHint() async {
    if (!_draftReady || _busy || _hintBusy || _won || _firstHintApplied) return;
    setState(() => _hintBusy = true);
    var unlocked = false;
    try {
      unlocked = await HintService.instance.unlockFirstHint(widget.level.id);
    } catch (error, stack) {
      debugPrint('CROSSWORD FIRST HINT ERROR: $error');
      debugPrintStack(stackTrace: stack);
    }
    if (!mounted) return;
    if (unlocked) {
      setState(() {
        _firstHintApplied = true;
        _hintShown = true;
        _hintBusy = false;
        _applyHintLetters(1);
        _message = 'كشفنا لك حرفاً صحيحاً في الكلمة المحددة.';
      });
      final hintedEntry = _activeEntry;
      if (hintedEntry != null && _wordIsComplete(hintedEntry)) {
        await _checkActiveEntry(hintedEntry);
      }
      if (!mounted || _won) return;
      try {
        final refreshedHearts = await HintService.instance.hearts();
        if (mounted) setState(() => _hearts = refreshedHearts);
      } catch (_) {}
    } else {
      var hearts = _hearts;
      try {
        hearts = await HintService.instance.hearts();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _hearts = hearts;
        _hintBusy = false;
        _message = hearts <= 0
            ? 'نفدت قلوب التلميح. يعود قلب جديد كل 30 دقيقة.'
            : 'تعذر فتح التلميح الآن. حاول مرة أخرى.';
      });
    }
    _saveDraft();
  }

  Future<void> _showSecondHint() async {
    if (!_draftReady || _busy || _hintBusy || _won || _secondHintApplied) return;
    setState(() => _hintBusy = true);
    var unlocked = _secondHintUnlocked;
    if (!unlocked && RewardedHintAds.canRequestAds) {
      try {
        unlocked = await RewardedHintAds.showSecondHintReward(
          levelId: widget.level.id,
        );
        if (unlocked) {
          unlocked = await HintService.instance.grantRewardedSecondHint(
            widget.level.id,
          );
        }
      } catch (error, stack) {
        debugPrint('CROSSWORD SECOND HINT ERROR: $error');
        debugPrintStack(stackTrace: stack);
        unlocked = false;
      }
    }
    if (!mounted) return;
    if (unlocked) {
      setState(() {
        _secondHintUnlocked = true;
        _secondHintApplied = true;
        _hintShown = true;
        _hintBusy = false;
        _applyHintLetters(2);
        _message = 'فتحت لك المساعدة الإضافية حرفين صحيحين.';
      });
      final hintedEntry = _activeEntry;
      if (hintedEntry != null && _wordIsComplete(hintedEntry)) {
        await _checkActiveEntry(hintedEntry);
      }
      if (!mounted || _won) return;
    } else {
      setState(() {
        _hintBusy = false;
        _message = RewardedHintAds.canRequestAds
            ? 'لم تكتمل مشاهدة الإعلان؛ لم يُفتح التلميح.'
            : 'الإعلانات مغلقة حالياً. يمكنك إكمال الشبكة دونها.';
      });
    }
    _saveDraft();
  }

  void _applyHintLetters(int count) {
    final entry = _activeEntry;
    if (entry == null || count <= 0) return;
    final hinted = _hintedPositions.putIfAbsent(entry.id, () => <int>{});
    final locked = _lockedPositions(entry);
    final positions = List<int>.generate(entry.length, (index) => index)
      ..sort((a, b) {
        bool isCrossing(int index) {
          final cell = entry.cellAt(index);
          return _layout.entries.any((other) => other.id != entry.id &&
              List<int>.generate(other.length, (i) => i)
                  .any((i) => other.cellAt(i) == cell));
        }
        final aCrosses = isCrossing(a);
        final bCrosses = isCrossing(b);
        if (aCrosses != bCrosses) return aCrosses ? -1 : 1;
        return a.compareTo(b);
      });
    var added = 0;
    for (final index in positions) {
      if (added >= count) break;
      if (locked.contains(index)) continue;
      _entrySelections[entry.id]?.remove(index);
      hinted.add(index);
      added++;
    }
  }

  void _clearActiveSelection() {
    final entry = _activeEntry;
    if (entry == null) return;
    setState(() {
      _entrySelections[entry.id]?.clear();
      _message = entry.clue;
    });
    _saveDraft();
  }

  Future<void> _finishBoard() async {
    if (_busy || _won) return;
    setState(() {
      _busy = true;
      _message = 'اكتملت جميع الكلمات! نحفظ إنجازك...';
    });
    try {
      await _progress.complete(
        widget.level.id,
        difficulty: widget.level.difficulty,
        starsEarned: _starsEarned,
        usedHint: _hintShown,
        answer: _layout.canonicalAnswer,
        xpEarned: 10 + widget.level.difficulty * 2 + _starsEarned * 2,
      );
      await LevelSessionService.instance.clearDraft(widget.level.id);
      if (CloudService.currentUser != null) {
        unawaited(SyncService().syncPending().then<void>((_) {}).catchError((error) {
          debugPrint('CROSSWORD BACKGROUND SYNC ERROR: $error');
        }));
      }
      if (!mounted) return;
      setState(() {
        _won = true;
        _busy = false;
        _message = 'رائع! حللت الشبكة كاملة وحصلت على مكافأة المرحلة.';
      });
      unawaited(GameSettingsService.successFeedback());
      unawaited(_advanceToNextLevel());
    } catch (error, stack) {
      debugPrint('CROSSWORD COMPLETE ERROR: $error');
      debugPrintStack(stackTrace: stack);
      if (mounted) {
        setState(() {
          _busy = false;
          _message = 'تعذر حفظ الإنجاز الآن. بقيت إجاباتك محفوظة؛ حاول مجدداً.';
        });
      }
    }
  }

  Future<void> _advanceToNextLevel() async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    final completed = await _progress.completed();
    final next = nextPlayableLevelAfter(widget.level.id, completed);
    if (!mounted) return;
    if (next == null) {
      await LevelSessionService.instance.clearActive(
        expectedLevelId: widget.level.id,
      );
      return;
    }
    try {
      await RewardedHintAds.showMilestoneInterstitial(
        completedLevels: completed.length,
      );
    } catch (error, stack) {
      debugPrint('CROSSWORD MILESTONE AD ERROR: $error');
      debugPrintStack(stackTrace: stack);
      // An optional interstitial must never block the next stage.
    }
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

  Widget _picture() {
    final path = widget.level.imageUrl.trim();
    if (path.isEmpty) {
      return Container(
        height: 156,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: LughzTheme.panel,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(widget.level.emoji, style: const TextStyle(fontSize: 66)),
      );
    }
    final isAsset = path.startsWith('assets/');
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        width: double.infinity,
        height: 176,
        child: Image(
          image: isAsset ? AssetImage(path) : NetworkImage(path),
          fit: BoxFit.contain,
          errorBuilder: (context, error, stack) => Container(
            color: LughzTheme.panel,
            alignment: Alignment.center,
            child: Text(widget.level.emoji,
                style: const TextStyle(fontSize: 62)),
          ),
        ),
      ),
    );
  }

  Widget _entrySelector() {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 7,
      runSpacing: 7,
      children: _layout.entries.map((entry) {
        final solved = _solvedEntries.contains(entry.id);
        final active = _activeEntry?.id == entry.id;
        final label = '${entry.direction == CrosswordDirection.across ? 'أفقي' : 'عمودي'} ${entry.length}';
        return ChoiceChip(
          selected: active,
          onSelected: solved || _busy ? null : (_) => _selectEntry(entry),
          avatar: Icon(
            solved ? Icons.check_circle_rounded : Icons.extension_rounded,
            size: 15,
            color: solved ? LughzTheme.mint : LughzTheme.gold,
          ),
          label: Text(label),
          selectedColor: LughzTheme.mint.withOpacity(.22),
          backgroundColor: LughzTheme.panel,
          labelStyle: TextStyle(
            color: solved ? LughzTheme.mint : Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 11,
          ),
          side: BorderSide(
            color: active
                ? LughzTheme.mint
                : Colors.white.withOpacity(.10),
          ),
        );
      }).toList(),
    );
  }

  Widget _board() {
    final entry = _activeEntry;
    // Build the answer map once per board frame instead of once per cell.
    final answerGrid = _layout.answerGrid;
    final activeCells = <CrosswordCellPosition>{};
    if (entry != null) {
      for (var i = 0; i < entry.length; i++) {
        activeCells.add(entry.cellAt(i));
      }
    }
    final cellSize = math.min(54.0, 300.0 / _layout.columns).toDouble();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF08758A),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: LughzTheme.mint.withOpacity(.22)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: List<Widget>.generate(_layout.rows, (row) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              textDirection: TextDirection.rtl,
              children: List<Widget>.generate(_layout.columns, (column) {
                final position = CrosswordCellPosition(row, column);
                final inBoard = answerGrid.containsKey(position);
                if (!inBoard) return SizedBox(width: cellSize, height: cellSize);
                final solvedLetter = _solvedLetterAt(position);
                final activeIndex = entry == null
                    ? -1
                    : _entryIndexAt(entry, position);
                final typedLetter = activeIndex < 0
                    ? null
                    : _letterForPosition(entry!, activeIndex);
                final hintedLetter = _hintedLetterAt(position);
                final letter = solvedLetter ?? hintedLetter ?? typedLetter;
                final selectedCell = activeCells.contains(position);
                final isHinted = hintedLetter != null;
                final isSolved = solvedLetter != null;
                return Padding(
                  padding: const EdgeInsets.all(2),
                  child: InkWell(
                    key: ValueKey('crossword-cell-${position.row}-${position.column}'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: !_draftReady || _busy || _hintBusy
                        ? null
                        : () => _selectCell(position),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 130),
                      width: cellSize - 4,
                      height: cellSize - 4,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSolved
                            ? const Color(0xFFB7F2EA)
                            : isHinted
                                ? const Color(0xFF9FEFFF)
                                : selectedCell
                                    ? const Color(0xFF56C9D9)
                                    : const Color(0xFF073B4C),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selectedCell || isHinted
                              ? Colors.white.withOpacity(.9)
                              : Colors.white.withOpacity(.12),
                          width: selectedCell ? 2 : 1,
                        ),
                        boxShadow: selectedCell || isHinted
                            ? [
                                BoxShadow(
                                  color: LughzTheme.mint.withOpacity(.30),
                                  blurRadius: 9,
                                ),
                              ]
                            : const [],
                      ),
                      child: Text(
                        letter ?? '',
                        style: TextStyle(
                          color: isSolved || isHinted
                              ? const Color(0xFF124E59)
                              : Colors.white,
                          fontSize: cellSize * .43,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          );
        }),
      ),
    );
  }

  int _entryIndexAt(CrosswordEntry entry, CrosswordCellPosition position) {
    for (var index = 0; index < entry.length; index++) {
      if (entry.cellAt(index) == position) return index;
    }
    return -1;
  }

  Widget _letterBank() {
    final entry = _activeEntry;
    final selected = entry == null
        ? const <int>{}
        : (_entrySelections[entry.id]?.values.toSet() ?? <int>{});
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF064957),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 7,
        runSpacing: 7,
        children: List<Widget>.generate(_layout.letterBank.length, (index) {
          final used = selected.contains(index);
          return SizedBox(
            width: 54,
            height: 54,
            child: FilledButton(
              onPressed: !_draftReady || entry == null || _busy || _hintBusy
                  ? null
                  : () => _tapLetter(index),
              style: FilledButton.styleFrom(
                padding: EdgeInsets.zero,
                backgroundColor: used
                    ? const Color(0xFF286A76)
                    : const Color(0xFFE7F8FC),
                disabledBackgroundColor: used
                    ? const Color(0xFF286A76)
                    : const Color(0xFFD8E8EA),
                foregroundColor: used
                    ? Colors.white54
                    : const Color(0xFF315F69),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                  side: BorderSide(
                    color: used ? Colors.white24 : Colors.white,
                    width: 2,
                  ),
                ),
              ),
              child: Text(
                _layout.letterBank[index],
                style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _hintControls() {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 7,
      children: [
        OutlinedButton.icon(
          onPressed: !_draftReady || _busy || _hintBusy || _firstHintApplied || _hearts <= 0
              ? null
              : _showFirstHint,
          icon: const Icon(Icons.lightbulb_outline_rounded),
          label: Text(_firstHintApplied
              ? 'استُخدم التلميح الأول'
              : 'تلميح • قلب ($_hearts)'),
        ),
        OutlinedButton.icon(
          onPressed: !_draftReady || _busy || _hintBusy || _secondHintApplied
              ? null
              : (RewardedHintAds.canRequestAds || _secondHintUnlocked)
                  ? _showSecondHint
                  : null,
          icon: const Icon(Icons.ondemand_video_rounded),
          label: Text(_secondHintApplied
              ? 'استُخدم التلميح الإضافي'
              : RewardedHintAds.canRequestAds || _secondHintUnlocked
                  ? 'مساعدة إضافية • إعلان'
                  : 'الإعلانات مغلقة حالياً'),
        ),
      ],
    );
  }

  Widget _activeClue() {
    final entry = _activeEntry;
    if (entry == null) {
      return const SizedBox.shrink();
    }
    final value = List<int>.generate(entry.length, (i) => i)
        .where((index) => _letterForPosition(entry, index) != null)
        .length;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: LughzTheme.panel,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: LughzTheme.mint.withOpacity(.26)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                entry.direction == CrosswordDirection.across
                    ? Icons.swap_horiz_rounded
                    : Icons.swap_vert_rounded,
                color: LughzTheme.mint,
              ),
              const SizedBox(width: 7),
              Text(
                entry.direction == CrosswordDirection.across ? 'كلمة أفقية' : 'كلمة عمودية',
                style: const TextStyle(
                  color: LughzTheme.mint,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              Text('$value/${entry.length}',
                  style: const TextStyle(color: LughzTheme.gold, fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 5),
          Text(entry.clue,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_invalidLayout) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.warning_amber_rounded,
                  color: LughzTheme.gold, size: 42),
              const SizedBox(height: 10),
              Text(_message, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }
    final active = _activeEntry;
    final progress = _layout.entries.isEmpty
        ? 0.0
        : _solvedEntries.length / _layout.entries.length;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(1, 4, 1, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _picture(),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.grid_4x4_rounded, color: LughzTheme.mint),
                    const SizedBox(width: 7),
                    const Expanded(
                      child: Text('الكلمات المتقاطعة',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                    ),
                    Text('${_solvedEntries.length}/${_layout.entries.length}',
                        style: const TextStyle(color: LughzTheme.gold, fontWeight: FontWeight.w900)),
                  ],
                ),
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0).toDouble(),
                    minHeight: 6,
                    color: LughzTheme.mint,
                    backgroundColor: Colors.white12,
                  ),
                ),
                const SizedBox(height: 12),
                _activeClue(),
                const SizedBox(height: 10),
                _board(),
                const SizedBox(height: 10),
                _entrySelector(),
                const SizedBox(height: 12),
                if (active != null) ...[
                  const Text('اختر الحروف لتكوين الكلمة',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: LughzTheme.muted, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  _letterBank(),
                ],
                if (_message.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: (_won ? LughzTheme.mint : LughzTheme.gold).withOpacity(.10),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(_message,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _won ? LughzTheme.mint : LughzTheme.gold,
                          fontWeight: FontWeight.w800,
                        )),
                  ),
                ],
                if (_won)
                  Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: LughzTheme.mint.withOpacity(.13),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.emoji_events_rounded, color: LughzTheme.gold),
                        SizedBox(width: 8),
                        Text('تم حل الشبكة بنجاح!',
                            style: TextStyle(fontWeight: FontWeight.w900)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (!_won) ...[
          _hintControls(),
          const SizedBox(height: 7),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: !_draftReady || _busy || active == null ? null : _clearActiveSelection,
                  icon: const Icon(Icons.backspace_outlined),
                  label: const Text('مسح الكلمة'),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: FilledButton.icon(
                  onPressed: !_draftReady || _busy ? null : () async {
                    final entry = _activeEntry;
                    if (entry != null && _wordIsComplete(entry)) {
                      await _checkActiveEntry(entry);
                    } else {
                      setState(() => _message = 'أكمل حروف الكلمة المحددة أولاً.');
                    }
                  },
                  icon: _busy
                      ? const SizedBox(width: 16, height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.check_circle_rounded),
                  label: Text(_busy ? 'جارٍ الحفظ...' : 'تحقق من الكلمة'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
