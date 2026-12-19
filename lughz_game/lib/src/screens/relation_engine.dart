import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models.dart';
import '../services/progress_service.dart';
import '../services/relation_logic.dart';
import '../services/sync_service.dart';
import '../theme.dart';

/// Interactive engine for the relation-style puzzle types:
/// connectPairs, commonLink, multiSelect and sequenceOrder.
class RelationEngine extends StatefulWidget {
  const RelationEngine({super.key, required this.level});
  final PuzzleLevel level;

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

  // Shared state.
  String _message = '';
  bool _busy = false;
  bool _won = false;
  bool _hintShown = false;
  int _mistakes = 0;

  // connectPairs.
  late final List<int> _rightOrder;
  final Set<int> _matched = {};
  int? _selectedLeft;
  int? _selectedRight;

  // multiSelect and sequenceOrder.
  late final List<int> _displayOrder;
  final Set<int> _selected = {};
  final List<int> _placed = [];

  PuzzleLevel get _level => widget.level;
  int get _starsEarned => _hintShown || _mistakes >= 3
      ? 1
      : _mistakes > 0
          ? 2
          : 3;

  @override
  void initState() {
    super.initState();
    _rightOrder = deterministicOrder(_level.pairs.length, '${_level.id}:right');
    _displayOrder =
        deterministicOrder(_level.groupItems.length, '${_level.id}:items');
  }

  Future<void> _finish() async {
    if (_busy || _won) return;
    setState(() => _busy = true);
    final level = _level;
    await _progress.complete(
      level.id,
      reward: 5 + level.difficulty,
      difficulty: level.difficulty,
      starsEarned: _starsEarned,
      usedHint: _hintShown,
      answer: serverAnswerFor(level),
      xpEarned:
          (5 + level.difficulty) * 2 + level.difficulty * 2 + _starsEarned * 2,
    );
    try {
      await SyncService().syncPending();
    } catch (_) {
      // Local progress stays saved when the cloud is unreachable.
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _won = true;
      _message = 'ممتاز! حللت التحدي بنجاح.';
    });
    unawaited(HapticFeedback.mediumImpact());
  }

  void _mistake(String message) {
    setState(() {
      _mistakes++;
      _message = message;
    });
    unawaited(HapticFeedback.lightImpact());
  }

  Future<void> _showHint() async {
    if (_hintShown) {
      setState(() => _message = _level.hint);
      return;
    }
    final paid = await _progress.spendCoins(5);
    if (!mounted) return;
    setState(() {
      _hintShown = paid;
      _message = paid ? _level.hint : 'لا تملك عملات كافية للحصول على تلميح.';
    });
  }

  // ---------------------------------------------------------------- pairs

  void _tapPair(int pairIndex, bool isLeft) {
    if (_busy || _won || _matched.contains(pairIndex)) return;
    setState(() {
      _message = '';
      if (isLeft) {
        _selectedLeft = _selectedLeft == pairIndex ? null : pairIndex;
      } else {
        _selectedRight = _selectedRight == pairIndex ? null : pairIndex;
      }
    });
    final left = _selectedLeft;
    final right = _selectedRight;
    if (left == null || right == null) return;
    if (pairMatches(left, right)) {
      setState(() {
        _matched.add(left);
        _selectedLeft = null;
        _selectedRight = null;
      });
      unawaited(HapticFeedback.selectionClick());
      if (_matched.length == _level.pairs.length) unawaited(_finish());
    } else {
      setState(() {
        _selectedLeft = null;
        _selectedRight = null;
      });
      _mistake('هذه العلاقة غير صحيحة. فكّر في الرابط بين العنصرين.');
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
    if (_busy || _won) return;
    if (index == _level.correctChoice) {
      await _finish();
    } else {
      _mistake('ليس هذا هو الرابط. تأمّل العناصر مرة أخرى.');
    }
  }

  Widget _itemChip(String text,
      {bool selected = false, VoidCallback? onTap, String? badge}) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? LughzTheme.mint.withValues(alpha: .22)
              : const Color(0xFF2B4350),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: selected ? LughzTheme.mint : Colors.white12,
              width: selected ? 2 : 1),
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
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800))),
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
              onPressed: _busy || _won ? null : () => _chooseOption(i),
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                backgroundColor: const Color(0xFF2B4350),
                foregroundColor: Colors.white,
              ),
              child: Text(options[i],
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.bold)),
            ),
          ),
        ),
    ]);
  }

  // ---------------------------------------------------------- multi select

  void _toggleItem(int index) {
    if (_busy || _won) return;
    setState(() {
      _message = '';
      if (!_selected.remove(index)) _selected.add(index);
    });
  }

  void _checkSelection() {
    if (_busy || _won || _selected.isEmpty) return;
    if (selectionIsCorrect(_selected, _level.correctIndexes)) {
      unawaited(_finish());
      return;
    }
    final diagnosis = selectionDiagnosis(_selected, _level.correctIndexes);
    _mistake(diagnosis == 'extra'
        ? 'بين اختياراتك عنصر أو أكثر لا ينتمي إلى المجموعة.'
        : 'اختياراتك صحيحة حتى الآن، لكن ما زالت هناك عناصر ناقصة.');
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
                onTap: () => _toggleItem(index)),
        ],
      ),
      const SizedBox(height: 10),
      Text('اخترت ${_selected.length} عناصر',
          style: const TextStyle(color: LughzTheme.muted)),
    ]);
  }

  // -------------------------------------------------------- sequence order

  void _placeItem(int index) {
    if (_busy || _won || _placed.contains(index)) return;
    setState(() {
      _message = '';
      _placed.add(index);
    });
    if (_placed.length != _level.groupItems.length) return;
    if (orderIsCorrect(_placed, _level.groupItems.length)) {
      unawaited(_finish());
    } else {
      _mistake('الترتيب غير صحيح. أزل العناصر الخاطئة وأعد المحاولة.');
    }
  }

  void _removePlaced(int position) {
    if (_busy || _won) return;
    setState(() {
      _message = '';
      _placed.removeAt(position);
    });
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

  @override
  Widget build(BuildContext context) {
    final type = _level.type;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Chip(label: Text(type.label), avatar: Text(type.icon)),
        const Spacer(),
        Text('الصعوبة ${_level.difficulty}/5',
            style: const TextStyle(color: LughzTheme.muted)),
      ]),
      Expanded(
        child: Center(
          child: SingleChildScrollView(
            child: Column(children: [
              Text(_level.emoji, style: const TextStyle(fontSize: 60)),
              const SizedBox(height: 10),
              Text(_level.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text(_level.clue,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 16, height: 1.6)),
              const SizedBox(height: 20),
              _board(),
            ]),
          ),
        ),
      ),
      if (_message.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 12, top: 6),
          child: Text(
            _message,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: _won ? LughzTheme.mint : LughzTheme.gold,
                fontWeight: FontWeight.bold),
          ),
        ),
      if (_won)
        FilledButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.celebration),
          label: const Text('متابعة الرحلة'),
        )
      else ...[
        if (type == PuzzleType.multiSelect)
          FilledButton(
            onPressed: _busy || _selected.isEmpty ? null : _checkSelection,
            child: const Text('تحقق من اختياراتك'),
          ),
        if (type == PuzzleType.sequenceOrder)
          OutlinedButton(
            onPressed: _placed.isEmpty || _busy
                ? null
                : () => setState(() {
                      _placed.clear();
                      _message = '';
                    }),
            child: const Text('مسح الترتيب'),
          ),
        TextButton.icon(
          onPressed: _showHint,
          icon: const Icon(Icons.lightbulb_outline),
          label: const Text('استخدم تلميحاً'),
        ),
      ],
    ]);
  }
}
