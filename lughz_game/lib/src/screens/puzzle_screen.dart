import 'package:flutter/material.dart';
import '../models.dart';
import '../services/progress_service.dart';
import '../services/answer_normalizer.dart';
import '../services/sync_service.dart';
import '../theme.dart';
import 'challenge_engine.dart';
import 'relation_engine.dart';

class PuzzleScreen extends StatefulWidget {
  const PuzzleScreen({super.key, required this.level});
  final PuzzleLevel level;
  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends State<PuzzleScreen> {
  final service = ProgressService();
  late List<String> letters;
  final selected = <int>[];
  String feedback = '';
  bool won = false;
  bool hintShown = false;
  bool busy = false;
  int failedAttempts = 0;

  int get _starsEarned => hintShown || failedAttempts >= 3
      ? 1
      : failedAttempts > 0
          ? 2
          : 3;

  @override
  void initState() {
    super.initState();
    letters = [...widget.level.letters]..shuffle();
  }

  String get currentAnswer => selected.map((i) => letters[i]).join();

  Future<void> check() async {
    if (busy || selected.isEmpty) return;
    setState(() => busy = true);
    final correct = AnswerNormalizer.equals(currentAnswer, widget.level.answer);
    if (correct) {
      await service.complete(widget.level.id,
          reward: 5 + widget.level.difficulty,
          difficulty: widget.level.difficulty,
          starsEarned: _starsEarned,
          usedHint: hintShown,
          answer: currentAnswer,
          xpEarned: (5 + widget.level.difficulty) * 2 +
              widget.level.difficulty * 2 +
              _starsEarned * 2);
      try {
        await SyncService().syncPending();
      } catch (_) {/* Keep offline completion even if cloud is unavailable. */}
      if (mounted)
        setState(() {
          won = true;
          feedback = 'أحسنت! فتحت بابًا جديدًا.';
          busy = false;
        });
    } else {
      if (mounted)
        setState(() {
          failedAttempts++;
          feedback = 'ليست الإجابة المطلوبة، جرّب ترتيبًا آخر.';
          busy = false;
        });
    }
  }

  Future<void> showHint() async {
    if (hintShown) {
      setState(() => feedback = widget.level.hint);
      return;
    }
    final ok = await service.spendCoins(5);
    if (!mounted) return;
    setState(() {
      hintShown = ok;
      feedback = ok ? widget.level.hint : 'عملاتك لا تكفي للتلميح.';
    });
  }

  void addLetter(int index) {
    if (won || selected.contains(index)) return;
    setState(() {
      selected.add(index);
      feedback = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.level;
    final isRelationChallenge = RelationEngine.handledTypes.contains(l.type);
    final isEngineChallenge = isRelationChallenge ||
        {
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
        }.contains(l.type);
    return Scaffold(
      appBar: AppBar(
        title: Text('العالم ${l.world}  •  المرحلة ${l.number}'),
        actions: isEngineChallenge
            ? const []
            : [
                IconButton(
                    onPressed: showHint,
                    icon: const Icon(Icons.lightbulb_outline),
                    tooltip: 'تلميح'),
                const SizedBox(width: 8),
              ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: isRelationChallenge
              ? RelationEngine(level: l)
              : isEngineChallenge
                  ? ChallengeEngine(level: l)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Chip(
                              label: Text(l.type.label),
                              avatar: Text(l.type.icon)),
                          const Spacer(),
                          Text('الصعوبة ${l.difficulty}/5',
                              style: const TextStyle(color: LughzTheme.muted)),
                        ]),
                        const SizedBox(height: 14),
                        Expanded(
                          child: Center(
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(22),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(28),
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0xFF263F4B),
                                    Color(0xFF1A2936)
                                  ],
                                ),
                                border: Border.all(
                                    color: LughzTheme.mint.withOpacity(.2)),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(l.emoji,
                                      style: const TextStyle(fontSize: 76)),
                                  const SizedBox(height: 18),
                                  Text(l.title,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          fontSize: 24,
                                          fontWeight: FontWeight.w900)),
                                  const SizedBox(height: 9),
                                  Text(l.clue,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 16,
                                          height: 1.6)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Container(
                          constraints: const BoxConstraints(minHeight: 58),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                              color: LughzTheme.panel,
                              borderRadius: BorderRadius.circular(17),
                              border: Border.all(
                                  color: LughzTheme.mint.withOpacity(.25))),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (selected.isEmpty)
                                const Text('اختر الحروف لتكوين الإجابة',
                                    style: TextStyle(color: LughzTheme.muted))
                              else
                                ...selected.asMap().entries.map((entry) =>
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 3),
                                      child: InkWell(
                                        onTap: won
                                            ? null
                                            : () => setState(() {
                                                  selected.removeAt(entry.key);
                                                  feedback = '';
                                                }),
                                        child: Container(
                                          width: 38,
                                          height: 40,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                              color: LughzTheme.mint
                                                  .withOpacity(.18),
                                              borderRadius:
                                                  BorderRadius.circular(10)),
                                          child: Text(letters[entry.value],
                                              style: const TextStyle(
                                                  fontSize: 21,
                                                  fontWeight: FontWeight.bold)),
                                        ),
                                      ),
                                    )),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 9,
                          runSpacing: 9,
                          children: List.generate(letters.length, (i) {
                            final used = selected.contains(i);
                            return SizedBox(
                              width: 53,
                              height: 53,
                              child: FilledButton(
                                onPressed:
                                    used || won ? null : () => addLetter(i),
                                style: FilledButton.styleFrom(
                                  backgroundColor: used
                                      ? LughzTheme.panel2
                                      : const Color(0xFF2B4350),
                                  disabledBackgroundColor: LughzTheme.panel,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(15),
                                      side: BorderSide(
                                          color: used
                                              ? Colors.transparent
                                              : Colors.white12)),
                                ),
                                child: Text(letters[i],
                                    style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w900)),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 14),
                        if (feedback.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(feedback,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color:
                                        won ? LughzTheme.mint : LughzTheme.gold,
                                    fontWeight: FontWeight.bold)),
                          ),
                        if (won)
                          FilledButton.icon(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.celebration),
                            label: const Text('متابعة الرحلة'),
                          )
                        else
                          Row(children: [
                            Expanded(
                                child: OutlinedButton(
                              onPressed: selected.isEmpty
                                  ? null
                                  : () => setState(() {
                                        selected.clear();
                                        feedback = '';
                                      }),
                              child: const Text('مسح'),
                            )),
                            const SizedBox(width: 10),
                            Expanded(
                                flex: 2,
                                child: FilledButton(
                                  onPressed: busy ? null : check,
                                  child: busy
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2))
                                      : const Text('تحقق من الإجابة'),
                                )),
                          ]),
                      ],
                    ),
        ),
      ),
    );
  }
}
