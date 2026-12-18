import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../models.dart';
import '../services/progress_service.dart';
import '../services/sync_service.dart';
import '../theme.dart';

class ChallengeEngine extends StatefulWidget {
  const ChallengeEngine({super.key, required this.level});
  final PuzzleLevel level;
  @override
  State<ChallengeEngine> createState() => _ChallengeEngineState();
}

class _ChallengeEngineState extends State<ChallengeEngine> {
  final _progress = ProgressService();
  final Set<int> _matched = {};
  int? _selectedPairLeft;
  final Set<int> _matchedPairs = {};
  final List<int> _flipped = [];
  final List<int> _mazePath = [];
  late List<String> _deck;
  String _message = '';
  bool _busy = false;
  bool _won = false;
  bool _hintShown = false;
  int _mistakes = 0;

  int get _starsEarned => _hintShown || _mistakes >= 3 ? 1 : _mistakes > 0 ? 2 : 3;

  @override
  void initState() {
    super.initState();
    _deck = [...widget.level.memoryCards]..shuffle(Random());
    if (widget.level.type == PuzzleType.mazePath) {
      _mazePath.add(widget.level.mazeStart);
    }
  }

  Future<void> _finish() async {
    if (_busy || _won) return;
    setState(() => _busy = true);
    await _progress.complete(
      widget.level.id,
      reward: 5 + widget.level.difficulty,
      difficulty: widget.level.difficulty,
      starsEarned: _starsEarned,
      usedHint: _hintShown,
      answer: (widget.level.type == PuzzleType.memoryMatch || widget.level.type == PuzzleType.mazePath) ? null : widget.level.answer,
      xpEarned: (5 + widget.level.difficulty) * 2 + widget.level.difficulty * 2 + _starsEarned * 2,
    );
    try { await SyncService().syncPending(); } catch (_) { /* Local progress remains saved. */ }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _won = true;
      _message = 'ممتاز! حللت التحدي بنجاح.';
    });
  }

  Future<void> _choose(int index) async {
    if (_busy || _won) return;
    if (index == widget.level.correctChoice) {
      await _finish();
    } else {
      setState(() { _mistakes++; _message = 'ليست هذه الإجابة. حلّل اللغز وحاول مجدداً.'; });
    }
  }

  Future<void> _showHint() async {
    if (_hintShown) {
      setState(() => _message = widget.level.hint);
      return;
    }
    final paid = await _progress.spendCoins(5);
    if (!mounted) return;
    setState(() {
      _hintShown = paid;
      _message = paid ? widget.level.hint : 'لا تملك عملات كافية للحصول على تلميح.';
    });
  }

  void _flip(int index) {
    if (_won || _matched.contains(index) || _flipped.contains(index) || _flipped.length == 2) return;
    var completed = false;
    setState(() {
      _flipped.add(index);
      _message = '';
      if (_flipped.length == 2 && _deck[_flipped[0]] == _deck[_flipped[1]]) {
        _matched.addAll(_flipped);
        _flipped.clear();
        completed = _matched.length == _deck.length;
      } else if (_flipped.length == 2) {
        _mistakes++;
        _message = 'تذكر موضعي البطاقتين ثم أخفهما.';
      }
    });
    if (completed) unawaited(_finish());
  }

  void _hideMismatch() {
    if (_flipped.length == 2 && !_matched.contains(_flipped.first)) {
      setState(() => _flipped.clear());
    }
  }

  void _tapMazeCell(int index) {
    if (_won || _busy) return;
    final level = widget.level;
    if (level.mazeBlocked.contains(index)) {
      setState(() { _mistakes++; _message = 'هذا الطريق مغلق. ارجع خطوة أو أعد المحاولة.'; });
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
    final adjacent = (currentRow - nextRow).abs() + (currentCol - nextCol).abs() == 1;
    if (!adjacent) {
      setState(() { _mistakes++; _message = 'تحرك إلى خانة مجاورة فقط.'; });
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
    final pairs = widget.level.type == PuzzleType.connectPairs;
    final maze = widget.level.type == PuzzleType.mazePath;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: Center(child: SingleChildScrollView(child: Column(children: [
        Text(widget.level.emoji, style: const TextStyle(fontSize: 76)),
        const SizedBox(height: 16),
        Text(widget.level.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        Text(widget.level.clue, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 16, height: 1.6)),
        const SizedBox(height: 24),
        if (memory) _memoryBoard() else if (maze) _mazeBoard() else if (pairs) _pairsBoard() else _choiceBoard(),
      ])))),
      if (_message.isNotEmpty)
        Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_message, textAlign: TextAlign.center, style: TextStyle(color: _won ? LughzTheme.mint : LughzTheme.gold, fontWeight: FontWeight.bold))),
      if (_won)
        FilledButton.icon(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.celebration), label: const Text('متابعة الرحلة'))
      else if (memory) ...[
        OutlinedButton(onPressed: _flipped.length == 2 ? _hideMismatch : null, child: const Text('إخفاء البطاقات غير المتطابقة')),
        TextButton.icon(onPressed: _showHint, icon: const Icon(Icons.lightbulb_outline), label: const Text('استخدم تلميحاً')),
      ]
      else ...[
        if (maze) OutlinedButton(onPressed: _resetMaze, child: const Text('إعادة المسار')),
        TextButton.icon(onPressed: _showHint, icon: const Icon(Icons.lightbulb_outline), label: const Text('استخدم تلميحاً')),
      ],
    ]);
  }

  void _selectPairLeft(int index) {
    if (_won || _matchedPairs.contains(index)) return;
    setState(() { _selectedPairLeft = index; _message = 'اختر العنصر المرتبط به من العمود الآخر.'; });
  }

  void _selectPairRight(int index) {
    if (_won || _selectedPairLeft == null || _matchedPairs.contains(index)) return;
    final pairs = widget.level.options.map((entry) => entry.split('::')).toList();
    final left = _selectedPairLeft!;
    final correct = left < pairs.length && pairs[left].length == 2 &&
        pairs[left][1] == pairs[index][1] && left == index;
    if (correct) {
      final next = {..._matchedPairs, left};
      setState(() { _matchedPairs.add(left); _selectedPairLeft = null; _message = 'رائع! تطابق صحيح.'; });
      if (next.length == pairs.length) unawaited(_finish());
    } else {
      setState(() { _mistakes++; _selectedPairLeft = null; _message = 'ليست العلاقة الصحيحة، حاول من جديد.'; });
    }
  }

  Widget _pairsBoard() {
    final pairs = widget.level.options.map((entry) => entry.split('::')).where((p) => p.length == 2).toList();
    if (pairs.isEmpty) return const Text('بيانات التوصيل غير مكتملة.');
    final rightOrder = List<int>.generate(pairs.length, (i) => i)
      ..sort((a, b) => pairs[b][1].hashCode.compareTo(pairs[a][1].hashCode));
    return Column(children: [
      const Text('اختر عنصراً من اليمين ثم صِلْه بما يناسبه من اليسار.', textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white70)),
      const SizedBox(height: 14),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(children: List.generate(pairs.length, (i) => Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: SizedBox(width: double.infinity, child: OutlinedButton(
            onPressed: _matchedPairs.contains(i) ? null : () => _selectPairLeft(i),
            style: OutlinedButton.styleFrom(
              backgroundColor: _matchedPairs.contains(i) ? LughzTheme.mint.withOpacity(.16) :
                _selectedPairLeft == i ? LughzTheme.mint.withOpacity(.25) : const Color(0xFF2B4350),
              foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
            child: Text(_matchedPairs.contains(i) ? '✓ ${pairs[i][0]}' : pairs[i][0],
              textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
          )),
        )))),
        const SizedBox(width: 10),
        Expanded(child: Column(children: List.generate(rightOrder.length, (position) {
          final index = rightOrder[position];
          return Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: SizedBox(width: double.infinity, child: OutlinedButton(
              onPressed: _matchedPairs.contains(index) ? null : () => _selectPairRight(index),
              style: OutlinedButton.styleFrom(
                backgroundColor: _matchedPairs.contains(index) ? LughzTheme.mint.withOpacity(.16) : const Color(0xFF34435B),
                foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
              child: Text(_matchedPairs.contains(index) ? '✓ ${pairs[index][1]}' : pairs[index][1],
                textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
            )),
          );
        }))),
      ]),
      Text('العلاقات المكتملة: ${_matchedPairs.length}/${pairs.length}',
        style: const TextStyle(color: LughzTheme.muted)),
    ]);
  }

  Widget _choiceBoard() {
    final options = widget.level.options;
    if (options.isEmpty) return const Text('بيانات هذا التحدي غير مكتملة.', textAlign: TextAlign.center);
    return Column(children: List.generate(options.length, (i) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SizedBox(width: double.infinity, child: FilledButton.tonal(
        onPressed: _busy || _won ? null : () => _choose(i),
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), backgroundColor: const Color(0xFF2B4350), foregroundColor: Colors.white),
        child: Text(options[i], style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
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
        final visible = _matched.contains(i) || _flipped.contains(i);
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _flip(i),
          child: Container(
            decoration: BoxDecoration(color: visible ? LughzTheme.mint.withOpacity(.2) : const Color(0xFF2B4350), borderRadius: BorderRadius.circular(14), border: Border.all(color: LughzTheme.mint.withOpacity(.35))),
            alignment: Alignment.center,
            child: Text(visible ? _deck[i] : '؟', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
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
            final start = index == level.mazeStart;
            final end = index == level.mazeEnd;
            final color = blocked ? const Color(0xFF101820) : visited ? LughzTheme.mint.withOpacity(.35) : const Color(0xFF2B4350);
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: blocked ? null : () => _tapMazeCell(index),
              child: Container(
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14), border: Border.all(color: start ? LughzTheme.mint : end ? LughzTheme.gold : Colors.white12, width: start || end ? 2 : 1)),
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
