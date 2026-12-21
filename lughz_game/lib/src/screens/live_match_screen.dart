import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/cloud_service.dart';
import '../theme.dart';

class LiveMatchScreen extends StatefulWidget {
  const LiveMatchScreen({super.key, required this.matchData});
  final Map<String, dynamic> matchData;

  @override
  State<LiveMatchScreen> createState() => _LiveMatchScreenState();
}

class _LiveMatchScreenState extends State<LiveMatchScreen> {
  final _answer = TextEditingController();
  RealtimeChannel? _channel;
  late final List<Map<String, dynamic>> _items;
  late final String _matchId;
  int _index = 0;
  int _oneScore = 0;
  int _twoScore = 0;
  bool _busy = false;
  bool _finished = false;
  bool _mineDone = false;
  String _notice = 'أجب عن الأسئلة الخمسة بأسرع ما تستطيع.';

  @override
  void initState() {
    super.initState();
    _matchId = widget.matchData['match_id'].toString();
    _items = (widget.matchData['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    _oneScore = (widget.matchData['player_one_score'] as num?)?.toInt() ?? 0;
    _twoScore = (widget.matchData['player_two_score'] as num?)?.toInt() ?? 0;
    if (_items.isNotEmpty) _beginCurrentItem();
    _channel = CloudService.client!
        .channel('live-match-$_matchId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'live_matches',
          filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq, column: 'id', value: _matchId),
          callback: (payload) {
            final row = payload.newRecord;
            if (!mounted || row.isEmpty) return;
            setState(() {
              _oneScore = (row['player_one_score'] as num?)?.toInt() ?? _oneScore;
              _twoScore = (row['player_two_score'] as num?)?.toInt() ?? _twoScore;
              _finished = row['status'] != 'active';
            });
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    _answer.dispose();
    if (_channel != null) CloudService.client?.removeChannel(_channel!);
    super.dispose();
  }

  Future<void> _beginCurrentItem() async {
    if (_items.isEmpty || _mineDone || _finished) return;
    try {
      await CloudService.client!.rpc('begin_live_match_item', params: {
        'p_match_id': _matchId,
        'p_level_id': _items[_index]['level_id'],
      });
    } catch (_) {
      if (mounted) setState(() => _notice = 'تعذر بدء توقيت السؤال. تحقق من الاتصال.');
    }
  }

  Future<void> _submit([String? selected]) async {
    if (_busy || _finished || _items.isEmpty) return;
    final answer = (selected ?? _answer.text).trim();
    if (answer.isEmpty) return;
    setState(() => _busy = true);
    try {
      final item = _items[_index];
      final result = await CloudService.client!.rpc('submit_live_match_answer', params: {
        'p_match_id': _matchId,
        'p_level_id': item['level_id'],
        'p_answer': answer,
        'p_elapsed_ms': 0,
      });
      final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      if (data['ok'] == true && data['correct'] == true) {
        setState(() {
          _notice = 'إجابة صحيحة! أضيفت ${data['score_added']} نقطة.';
          if (_index + 1 >= _items.length) {
            _mineDone = true;
            _notice = 'أنهيت أسئلتك الخمسة. انتظر اكتمال منافسك.';
          } else {
            _index += 1;
          }
          _answer.clear();
          _finished = data['status'] == 'completed';
        });
        if (!_mineDone && !_finished) _beginCurrentItem();
      } else if (data['code'] == 'incorrect') {
        setState(() => _notice = 'ليست الإجابة الصحيحة، حاول مرة أخرى.');
      } else {
        setState(() {
          _notice = data['code'] == 'already_scored'
              ? 'تم احتساب هذه المرحلة مسبقاً.'
              : 'انتهت المباراة أو تعذر احتساب الإجابة (${data['code'] ?? 'unknown'}).';
          _finished = data['code'] == 'match_finished';
        });
      }
    } catch (_) {
      setState(() => _notice = 'تعذر إرسال الإجابة. تحقق من الاتصال وحاول مجدداً.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = _items.isEmpty ? null : _items[_index];
    final userId = CloudService.currentUser?.id;
    final isOne = userId == widget.matchData['player_one'];
    return Scaffold(
      appBar: AppBar(title: const Text('مباراة مباشرة')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _score('أنت', isOne ? _oneScore : _twoScore),
            const Text('VS', style: TextStyle(fontWeight: FontWeight.w900, color: LughzTheme.gold)),
            _score('الصديق', isOne ? _twoScore : _oneScore),
          ],
        ))),
        const SizedBox(height: 16),
        if (_finished)
          Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
            const Icon(Icons.emoji_events_rounded, color: LughzTheme.gold, size: 48),
            const Text('انتهت المباراة', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            Text(isOne ? 'نتيجتك $_oneScore مقابل $_twoScore' : 'نتيجتك $_twoScore مقابل $_oneScore'),
          ])))
        else if (_mineDone)
          const Card(child: Padding(padding: EdgeInsets.all(20), child: Column(children: [
            Icon(Icons.hourglass_top_rounded, color: LughzTheme.gold, size: 42),
            SizedBox(height: 8),
            Text('أكملت أسئلتك', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            Text('انتظر حتى ينهي صديقك الأسئلة الخمسة.'),
          ])))
        else if (current != null) ...[
          Text('السؤال ${_index + 1} من ${_items.length}', style: const TextStyle(color: LughzTheme.muted)),
          const SizedBox(height: 8),
          Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${current['title'] ?? 'تحدي لغز'}', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            Text('${current['clue'] ?? ''}', style: const TextStyle(fontSize: 17, height: 1.5)),
            const SizedBox(height: 16),
            ..._optionsFor(current).map((option) => Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _submit(option),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    side: const BorderSide(color: Colors.white24),
                  ),
                  child: Text(option, textAlign: TextAlign.center),
                ),
              ),
            )),
            if (_optionsFor(current).isEmpty) ...[
              TextField(controller: _answer, textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(), decoration: const InputDecoration(labelText: 'إجابتك', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _busy ? null : _submit,
                icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send),
                label: const Text('إرسال الإجابة'))),
            ],
          ]))),
        ],
        const SizedBox(height: 10),
        Text(_notice, textAlign: TextAlign.center, style: const TextStyle(color: LughzTheme.muted)),
        const SizedBox(height: 8),
        const Text('تُحتسب النقاط تلقائيًا، وستظهر نتيجتك فور تحديث المباراة.', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: LughzTheme.muted)),
      ]),
    );
  }

  List<String> _optionsFor(Map<String, dynamic> item) {
    final payload = item['public_payload'];
    if (payload is! Map) return const [];
    final options = payload['options'];
    if (options is! List) return const [];
    return options.map((value) => value.toString()).where((value) => value.isNotEmpty).toList();
  }

  Widget _score(String label, int score) => Column(children: [
    Text(label, style: const TextStyle(color: LughzTheme.muted)),
    Text('$score', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: LughzTheme.gold)),
  ]);
}
