import 'package:flutter/material.dart';
import '../content.dart';
import '../models.dart';
import '../services/progress_service.dart';
import '../services/answer_normalizer.dart';
import '../services/sync_service.dart';
import '../theme.dart';
import 'challenge_engine.dart';

class PuzzleScreen extends StatefulWidget {
  const PuzzleScreen({super.key, required this.level});
  final PuzzleLevel level;

  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends State<PuzzleScreen> {
  final _progress = ProgressService();
  late List<String> _letters;
  final List<int> _selected = <int>[];
  String _feedback = '';
  bool _won = false;
  bool _hintShown = false;
  bool _busy = false;
  bool _hintBusy = false;
  int _failedAttempts = 0;

  int get _starsEarned => _hintShown || _failedAttempts >= 3 ? 1 : _failedAttempts > 0 ? 2 : 3;
  String get _currentAnswer => _selected.map((index) => _letters[index]).join();

  @override
  void initState() {
    super.initState();
    _letters = [...widget.level.letters]..shuffle();
  }

  Future<void> _check() async {
    if (_busy || _won || _selected.isEmpty) return;
    setState(() => _busy = true);
    final correct = AnswerNormalizer.equals(_currentAnswer, widget.level.answer);
    if (correct) {
      await _progress.complete(
        widget.level.id,
        reward: 5 + widget.level.difficulty,
        difficulty: widget.level.difficulty,
        starsEarned: _starsEarned,
        usedHint: _hintShown,
        answer: _currentAnswer,
        xpEarned: (5 + widget.level.difficulty) * 2 + widget.level.difficulty * 2 + _starsEarned * 2,
      );
      try {
        await SyncService().syncPending();
      } catch (_) {
        // Local progress remains saved when the player is offline.
      }
      if (mounted) setState(() { _won = true; _feedback = 'أحسنت! فتحت بوابة جديدة.'; _busy = false; });
    } else if (mounted) {
      setState(() { _failedAttempts++; _feedback = 'ليست الإجابة الصحيحة. فكّر في وصف اللغز وأعد ترتيب الحروف.'; _busy = false; });
    }
  }

  Future<void> _showHint() async {
    if (_busy || _hintBusy || _won) return;
    if (_hintShown) {
      setState(() => _feedback = widget.level.hint);
      return;
    }
    setState(() => _hintBusy = true);
    var paid = false;
    try {
      paid = await _progress.spendCoins(5);
    } catch (_) {
      paid = false;
    }
    if (!mounted) return;
    setState(() {
      _hintBusy = false;
      _hintShown = paid;
      _feedback = paid ? widget.level.hint : 'عملاتك لا تكفي للتلميح؛ تحتاج إلى 5 عملات.';
    });
  }

  void _addLetter(int index) {
    if (_won || _busy || _selected.contains(index) || _selected.length >= widget.level.answer.runes.length) return;
    setState(() { _selected.add(index); _feedback = ''; });
  }

  void _removeLetter(int selectedIndex) {
    if (_won || _busy) return;
    setState(() { _selected.removeAt(selectedIndex); _feedback = ''; });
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
    final levelPosition = levels.indexOf(level) + 1;
    final overallProgress = levelPosition <= 0 ? 0.0 : levelPosition / levels.length;

    return Scaffold(
      appBar: AppBar(
        title: Text('المرحلة ${level.number} • العالم ${level.world}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        actions: useEngine ? null : [
          IconButton(onPressed: _won || _busy || _hintBusy ? null : _showHint, tooltip: 'تلميح مقابل 5 عملات', icon: const Icon(Icons.lightbulb_rounded, color: LughzTheme.gold)),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 7, 18, 18),
          child: useEngine
              ? ChallengeEngine(level: level)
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
                  else
                    Row(children: [
                      Expanded(child: OutlinedButton.icon(onPressed: _selected.isEmpty || _busy ? null : () => setState(() { _selected.clear(); _feedback = ''; }), icon: const Icon(Icons.backspace_outlined), label: const Text('مسح'))),
                      const SizedBox(width: 10),
                      Expanded(flex: 2, child: FilledButton.icon(
                        onPressed: _busy ? null : _check,
                        icon: _busy ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check_circle_rounded),
                        label: Text(_busy ? 'جارٍ التحقق...' : 'تحقق من الحل'),
                      )),
                    ]),
                ]),
        ),
      ),
    );
  }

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
      Container(width: 88, height: 88, decoration: BoxDecoration(color: Colors.white.withOpacity(.07), shape: BoxShape.circle, border: Border.all(color: LughzTheme.gold.withOpacity(.22))), alignment: Alignment.center, child: Text(level.emoji, style: const TextStyle(fontSize: 52))),
      const SizedBox(height: 15),
      Text(level.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
      const SizedBox(height: 8),
      Text(level.clue, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 15, height: 1.65)),
      const SizedBox(height: 13),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(5, (index) => Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: Icon(Icons.bolt_rounded, size: 15, color: index < level.difficulty ? LughzTheme.gold : Colors.white12)))),
    ]),
  );

  Widget _answerSlots(PuzzleLevel level) {
    final slotCount = level.answer.runes.length;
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
              child: Text(hasLetter ? _letters[_selected[index]] : ' ', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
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
      Text('+${5 + widget.level.difficulty} عملات  •  +${(5 + widget.level.difficulty) * 2 + widget.level.difficulty * 2 + _starsEarned * 2} XP', style: const TextStyle(color: LughzTheme.gold, fontSize: 11, fontWeight: FontWeight.w900)),
      const SizedBox(height: 12),
      SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.map_rounded), label: const Text('تابع استكشاف العالم'))),
    ]),
  );
}
