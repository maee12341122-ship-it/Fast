import 'dart:async';
import 'package:flutter/material.dart';
import '../models.dart';
import '../services/progress_service.dart';
import '../services/level_rules.dart';
import '../services/answer_normalizer.dart';
import '../services/sync_service.dart';
import '../services/rewarded_hint_ads.dart';
import '../services/first_run_service.dart';
import '../services/game_settings_service.dart';
import '../theme.dart';
import 'challenge_engine.dart';
import 'relation_engine.dart';
import 'hard_mode_clock.dart';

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
  bool hintBusy = false;
  bool busy = false;
  int failedAttempts = 0;
  bool hardTimeExpired = false;

  int get _starsEarned => hardTimeExpired || hintShown || failedAttempts >= LevelRules.maxMistakes
      ? 1
      : failedAttempts > 0
          ? 2
          : 3;

  @override
  void initState() {
    super.initState();
    letters = [...widget.level.letters]..shuffle();
    _restoreHintState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showGuidedTutorial());
  }

  Future<void> _showGuidedTutorial() async {
    final l = widget.level;
    if (l.world != 1 || (l.number != 1 && l.number != 2)) return;
    if (await FirstRunService.tutorialWasSeen(l.world, l.number) || !mounted) return;

    final steps = l.number == 1
        ? <({String title, String body, IconData icon})>[
            (title: 'الخطوة 1: اقرأ اللغز', body: 'شاهد الرمز أو الصورة، ثم اقرأ الوصف. أحياناً تكون الصورة دليلاً وأحياناً تكملها الكلمات.', icon: Icons.visibility_rounded),
            (title: 'الخطوة 2: كوّن الإجابة', body: 'اضغط الحروف بالترتيب لتكوين الكلمة. ستظهر الحروف التي اخترتها في خانات الإجابة.', icon: Icons.touch_app_rounded),
            (title: 'الخطوة 3: تحقق وتعلّم', body: 'اضغط «تحقق من الإجابة». إذا أخطأت يمكنك إزالة حرف بلمسه أو استخدام زر «مسح» للبدء من جديد.', icon: Icons.check_circle_outline_rounded),
          ]
        : <({String title, String body, IconData icon})>[
            (title: 'أصبحت تعرف اللوحة!', body: 'كل مرحلة قد تستخدم نمطاً مختلفاً، لكن اقرأ المطلوب أولاً ولا تتسرع في اختيار الإجابة.', icon: Icons.extension_rounded),
            (title: 'تحكّم في اختياراتك', body: 'المس الحرف الذي وضعته في خانة الإجابة لإزالته، أو استخدم «مسح» لإعادة المحاولة.', icon: Icons.backspace_outlined),
            (title: 'استخدم المساعدة بحكمة', body: 'التلميح الأول يفتح بالعملات، والتلميح الثاني يتاح بعد اكتمال إعلان المكافأة عندما يكون متوفراً. يمكنك دائماً متابعة اللعب دون تلميحات.', icon: Icons.lightbulb_outline_rounded),
          ];

    for (var index = 0; index < steps.length; index++) {
      if (!mounted) return;
      final step = steps[index];
      final next = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(steps.length, (i) => Container(
                    width: 28, height: 5, margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: i <= index ? LughzTheme.mint : Colors.white24,
                      borderRadius: BorderRadius.circular(9),
                    ),
                  )),
                ),
                const SizedBox(height: 18),
                CircleAvatar(
                  radius: 34,
                  backgroundColor: LughzTheme.mint.withOpacity(.14),
                  child: Icon(step.icon, size: 34, color: LughzTheme.mint),
                ),
                const SizedBox(height: 15),
                Text(step.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                const SizedBox(height: 10),
                Text(step.body, textAlign: TextAlign.center, style: const TextStyle(color: LughzTheme.muted, height: 1.65)),
                const SizedBox(height: 20),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('تخطي الشرح'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: Text(index == steps.length - 1 ? 'ابدأ اللعب' : 'التالي'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      if (next != true) break;
    }
    await FirstRunService.markTutorialSeen(l.world, l.number);
  }

  Future<bool> _confirmExit() async {
    if (won || !GameSettingsService.confirmExitEnabled.value) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('مغادرة المرحلة؟'),
        content: const Text('لم تُكمل هذا اللغز بعد. هل تريد الخروج والعودة إلى الخريطة؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('متابعة اللعب')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('مغادرة')),
        ],
      ),
    );
    return leave ?? false;
  }

  Future<void> _restoreHintState() async {
    final first = await service.hasFirstHint(widget.level.id);
    final second = await service.hasSecondHint(widget.level.id);
    if (!mounted) return;
    setState(() {
      hintShown = first || second;
    });
  }

  String get currentAnswer => selected.map((i) => letters[i]).join();

  Future<void> check() async {
    if (busy || selected.isEmpty) return;
    await GameSettingsService.feedback();
    setState(() => busy = true);
    final correct = AnswerNormalizer.equals(currentAnswer, widget.level.answer);
    if (correct) {
      await service.complete(widget.level.id,
          reward: 3 + widget.level.difficulty,
          difficulty: widget.level.difficulty,
          starsEarned: _starsEarned,
          usedHint: hintShown,
          answer: currentAnswer,
          xpEarned: (3 + widget.level.difficulty) * 2 +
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
      if (mounted) {
        setState(() {
          failedAttempts++;
          feedback = 'إجابة غير صحيحة. تبقّى ${LevelRules.remainingAttempts(failedAttempts)} من ${LevelRules.maxMistakes} محاولات.';
          busy = false;
        });
        if (failedAttempts >= LevelRules.maxMistakes) {
          await _showAttemptsEnded();
        }
      }
    }
  }

  Future<void> _showAttemptsEnded() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('انتهت المحاولات'),
        content: const Text('استخدمت 3 محاولات. أعد المرحلة وحاول من جديد.'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('العودة للمراحل'),
          ),
        ],
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> showHint() async {
    if (hintBusy || won) return;
    await GameSettingsService.feedback();
    setState(() => hintBusy = true);
    final ok = await service.unlockFirstHint(widget.level.id, cost: 12);
    if (!mounted) return;
    setState(() {
      hintBusy = false;
      hintShown = hintShown || ok;
      feedback = ok ? widget.level.hint : 'تعذر فتح التلميح. تأكد من وجود 12 عملة ومن اتصالك بالإنترنت.';
    });
  }

  Future<void> showSecondHint() async {
    if (hintBusy || won) return;
    await GameSettingsService.feedback();
    // Lock immediately so rapid taps cannot start duplicate ad requests.
    setState(() => hintBusy = true);
    var earned = false;
    try {
      final alreadyUnlocked = await service.hasSecondHint(widget.level.id);
      if (alreadyUnlocked) {
        if (!mounted) return;
        setState(() {
          hintBusy = false;
          hintShown = true;
          feedback = widget.level.secondHint;
        });
        return;
      }
      earned = await RewardedHintAds.showSecondHintReward();
      if (earned) await service.grantRewardedSecondHint(widget.level.id);
    } catch (_) {
      earned = false;
    }
    if (!mounted) return;
    setState(() {
      hintBusy = false;
      if (earned) {
        hintShown = true;
        feedback = widget.level.secondHint;
      } else {
        feedback = 'لم تكتمل مشاهدة الإعلان أو لم يتوفر إعلان. لم يُفتح التلميح.';
      }
    });
  }

  void addLetter(int index) {
    if (won || selected.contains(index)) return;
    unawaited(GameSettingsService.feedback());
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
    return WillPopScope(
      onWillPop: _confirmExit,
      child: Scaffold(
        appBar: AppBar(
        title: Text('العالم ${l.world}  •  المرحلة ${l.number}'),
        actions: isEngineChallenge
            ? const []
            : [
                IconButton(
                    onPressed: hintBusy ? null : showHint,
                    icon: const Icon(Icons.lightbulb_outline),
                    tooltip: 'التلميح الأول • 12 عملة مرة واحدة'),
                IconButton(
                    onPressed: hintBusy ? null : showSecondHint,
                    icon: const Icon(Icons.ondemand_video_outlined),
                    tooltip: 'التلميح الثاني • إعلان مكافأة'),
                const SizedBox(width: 4),
              ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            HardModeClock(
              level: l,
              running: !won,
              onExpired: () {
                if (!mounted || won) return;
                setState(() {
                  hardTimeExpired = true;
                  feedback = 'انتهى وقت المرحلة.';
                });
                WidgetsBinding.instance.addPostFrameCallback((_) async {
                  if (!mounted || won) return;
                  await showDialog<void>(
                    context: context,
                    barrierDismissible: false,
                    builder: (dialogContext) => AlertDialog(
                      title: const Text('انتهى الوقت'),
                      content: const Text('انتهى وقت المرحلة. أعد المحاولة وكن أسرع.'),
                      actions: [FilledButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('العودة للمراحل'))],
                    ),
                  );
                  if (mounted) Navigator.pop(context);
                });
              },
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: isRelationChallenge
                    ? RelationEngine(level: l, hardTimeExpired: hardTimeExpired)
                    : isEngineChallenge
                        ? ChallengeEngine(level: l, hardTimeExpired: hardTimeExpired)
                        : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Chip(
                              label: Text(l.type.label),
                              avatar: Text(l.type.icon)),
                          const Spacer(),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text('الصعوبة ${l.difficulty}/5',
                                style: const TextStyle(color: LughzTheme.muted)),
                            if (!isEngineChallenge && !isRelationChallenge)
                              Text('المحاولات ${LevelRules.remainingAttempts(failedAttempts)}/3',
                                  style: const TextStyle(color: LughzTheme.gold, fontSize: 11, fontWeight: FontWeight.w800)),
                          ]),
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
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          constraints: const BoxConstraints(minHeight: 68),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(21),
                            gradient: LinearGradient(
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                              colors: selected.isEmpty
                                  ? [LughzTheme.panel, const Color(0xFF222B4B)]
                                  : [const Color(0xFF1D4C55), const Color(0xFF26385A)],
                            ),
                            border: Border.all(
                              color: selected.isEmpty
                                  ? Colors.white.withOpacity(.08)
                                  : LughzTheme.mint.withOpacity(.55),
                            ),
                            boxShadow: selected.isEmpty
                                ? const []
                                : [BoxShadow(color: LughzTheme.mint.withOpacity(.10), blurRadius: 18)],
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              if (selected.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.all(7),
                                  child: Text('اختر الحروف لتكوين الإجابة',
                                      style: TextStyle(color: LughzTheme.muted, fontSize: 12)),
                                )
                              else
                                ...selected.asMap().entries.map((entry) => InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: won
                                          ? null
                                          : () => setState(() {
                                                selected.removeAt(entry.key);
                                                feedback = '';
                                              }),
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 160),
                                        width: 40,
                                        height: 44,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(12),
                                          gradient: const LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [LughzTheme.mint, Color(0xFF62B9E6)],
                                          ),
                                          boxShadow: [BoxShadow(color: LughzTheme.mint.withOpacity(.18), blurRadius: 9, offset: const Offset(0, 3))],
                                        ),
                                        child: Text(letters[entry.value],
                                            style: const TextStyle(color: Color(0xFF102A31), fontSize: 21, fontWeight: FontWeight.w900)),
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
                              width: 56,
                              height: 56,
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(18),
                                  onTap: used || won ? null : () => addLetter(i),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(18),
                                      gradient: used
                                          ? const LinearGradient(colors: [LughzTheme.panel2, LughzTheme.panel])
                                          : const LinearGradient(
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                              colors: [Color(0xFF5366A6), Color(0xFF303B67), Color(0xFF254A55)],
                                            ),
                                      border: Border.all(
                                        color: used ? Colors.white10 : Colors.white.withOpacity(.18),
                                      ),
                                      boxShadow: used
                                          ? const []
                                          : [BoxShadow(color: LughzTheme.violet.withOpacity(.16), blurRadius: 12, offset: const Offset(0, 5))],
                                    ),
                                    child: Text(
                                      letters[i],
                                      style: TextStyle(
                                        fontSize: 23,
                                        fontWeight: FontWeight.w900,
                                        color: used ? LughzTheme.muted : Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 14),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 260),
                          transitionBuilder: (child, animation) => FadeTransition(
                            opacity: animation,
                            child: ScaleTransition(scale: Tween<double>(begin: .96, end: 1).animate(animation), child: child),
                          ),
                          child: won
                              ? Container(
                                  key: const ValueKey('won'),
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(22),
                                    gradient: const LinearGradient(
                                      begin: Alignment.topRight,
                                      end: Alignment.bottomLeft,
                                      colors: [Color(0xFF145A56), Color(0xFF273D65)],
                                    ),
                                    border: Border.all(color: LughzTheme.mint.withOpacity(.52)),
                                    boxShadow: [BoxShadow(color: LughzTheme.mint.withOpacity(.12), blurRadius: 20)],
                                  ),
                                  child: Column(
                                    children: [
                                      const Text('🎉', style: TextStyle(fontSize: 34)),
                                      const SizedBox(height: 4),
                                      const Text('إجابة صحيحة!', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: LughzTheme.mint)),
                                      const SizedBox(height: 5),
                                      Text(feedback, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                      const SizedBox(height: 12),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: List.generate(3, (index) => Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 4),
                                          child: Icon(Icons.star_rounded, size: 25, color: index < _starsEarned ? LughzTheme.gold : Colors.white24),
                                        )),
                                      ),
                                      const SizedBox(height: 13),
                                      _gradientAction(
                                        label: 'متابعة الرحلة',
                                        icon: Icons.rocket_launch_rounded,
                                        onTap: () => Navigator.pop(context),
                                      ),
                                    ],
                                  ),
                                )
                              : feedback.isEmpty
                                  ? const SizedBox.shrink(key: ValueKey('empty'))
                                  : Container(
                                      key: const ValueKey('feedback'),
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                                      decoration: BoxDecoration(
                                        color: LughzTheme.gold.withOpacity(.09),
                                        borderRadius: BorderRadius.circular(15),
                                        border: Border.all(color: LughzTheme.gold.withOpacity(.22)),
                                      ),
                                      child: Text(feedback, textAlign: TextAlign.center,
                                          style: const TextStyle(color: LughzTheme.gold, fontWeight: FontWeight.w800, fontSize: 12)),
                                    ),
                        ),
                        const SizedBox(height: 12),
                        if (!won)
                          Row(children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: selected.isEmpty || busy
                                    ? null
                                    : () => setState(() {
                                          selected.clear();
                                          feedback = '';
                                        }),
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                label: const Text('إعادة'),
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(color: LughzTheme.violet.withOpacity(.65)),
                                  foregroundColor: LughzTheme.muted,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: _gradientAction(
                                label: busy ? 'جارٍ التحقق...' : 'تأكيد الإجابة',
                                icon: Icons.bolt_rounded,
                                loading: busy,
                                onTap: busy || selected.isEmpty ? null : check,
                              ),
                            ),
                          ]),

                      ],
                    ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _gradientAction({
    required String label,
    required IconData icon,
    required VoidCallback? onTap,
    bool loading = false,
  }) => Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Ink(
            height: 54,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: onTap == null
                  ? const LinearGradient(colors: [LughzTheme.panel2, LughzTheme.panel2])
                  : const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [LughzTheme.mint, Color(0xFF63B7E7), LughzTheme.violet],
                    ),
              boxShadow: onTap == null
                  ? const []
                  : [BoxShadow(color: LughzTheme.mint.withOpacity(.22), blurRadius: 16, offset: const Offset(0, 6))],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (loading)
                  const SizedBox(width: 19, height: 19, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF102A31)))
                else
                  Icon(icon, color: const Color(0xFF102A31), size: 20),
                const SizedBox(width: 8),
                Text(label, style: const TextStyle(color: Color(0xFF102A31), fontWeight: FontWeight.w900, fontSize: 14)),
              ],
            ),
          ),
        ),
      );

}
