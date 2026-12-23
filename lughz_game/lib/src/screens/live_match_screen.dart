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

class _LiveMatchScreenState extends State<LiveMatchScreen>
    with WidgetsBindingObserver {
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
  bool _recovering = true;
  bool _recoveryError = false;
  bool _restoring = false;
  String _matchStatus = 'active';
  String _notice = 'جارٍ استعادة حالة المباراة من الخادم...';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _matchId = widget.matchData['match_id']?.toString() ?? '';
    _items = (widget.matchData['items'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList()
      ..sort((a, b) =>
          ((a['position'] as num?)?.toInt() ?? 0).compareTo(
              (b['position'] as num?)?.toInt() ?? 0));
    _oneScore = (widget.matchData['player_one_score'] as num?)?.toInt() ?? 0;
    _twoScore = (widget.matchData['player_two_score'] as num?)?.toInt() ?? 0;
    unawaited(_restoreMatchProgress());
    _subscribeToMatch();
  }

  void _subscribeToMatch() {
    final client = CloudService.client;
    if (client == null || _matchId.isEmpty) return;
    _channel = client
        .channel('live-match-$_matchId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'live_matches',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: _matchId,
          ),
          callback: (payload) {
            final row = payload.newRecord;
            if (!mounted || row.isEmpty) return;
            setState(() {
              _oneScore = (row['player_one_score'] as num?)?.toInt() ?? _oneScore;
              _twoScore = (row['player_two_score'] as num?)?.toInt() ?? _twoScore;
              _matchStatus = row['status']?.toString() ?? _matchStatus;
              _finished = _matchStatus != 'active';
              if (_finished) {
                _notice = _matchStatus == 'expired'
                    ? 'انتهى وقت المباراة.'
                    : 'اكتملت المباراة.';
              }
            });
          },
        )
        .subscribe();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Reconcile submissions and deadline after returning from background.
      unawaited(_restoreMatchProgress());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _answer.dispose();
    final client = CloudService.client;
    if (_channel != null && client != null) {
      unawaited(client.removeChannel(_channel!));
    }
    super.dispose();
  }

  Future<void> _restoreMatchProgress() async {
    if (_restoring || !mounted) return;
    final client = CloudService.client;
    final user = CloudService.currentUser;
    if (client == null || user == null || _matchId.isEmpty || _items.isEmpty) {
      setState(() {
        _recovering = false;
        _recoveryError = true;
        _notice = _items.isEmpty
            ? 'لم تصل أسئلة المباراة من الخادم. ارجع إلى ساحة التنافس وافتح المباراة مجددًا.'
            : 'يلزم اتصال صالح وحساب مسجل لاستعادة المباراة.';
      });
      return;
    }

    _restoring = true;
    if (mounted) {
      setState(() {
        _recovering = true;
        _recoveryError = false;
      });
    }

    try {
      var match = await _readMatch(client);
      if (match == null) throw StateError('match_not_found');

      if (match['status'] == 'active') {
        // Ask the server on every recovery instead of trusting the device
        // clock. The RPC safely returns match_still_active when the deadline
        // has not passed and finalizes only after its own database clock says so.
        await client.rpc('finalize_expired_live_match', params: {
          'p_match_id': _matchId,
        });
        match = await _readMatch(client);
        if (match == null) throw StateError('match_not_found_after_finalize');
      }

      final currentMatch = match;
      if (currentMatch == null) throw StateError('match_not_found');
      final isParticipant =
          currentMatch['player_one'] == user.id || currentMatch['player_two'] == user.id;
      if (!isParticipant) throw StateError('not_a_match_participant');

      final submittedRows = await client
          .from('live_match_submissions')
          .select('level_id')
          .eq('match_id', _matchId)
          .eq('player_id', user.id);
      final submittedIds = submittedRows
          .map((row) => (row['level_id'] ?? '').toString())
          .where((id) => id.isNotEmpty)
          .toSet();
      final nextIndex = _items.indexWhere(
        (item) => !submittedIds.contains(item['level_id']?.toString()),
      );

      if (!mounted) return;
      setState(() {
        _oneScore = (currentMatch['player_one_score'] as num?)?.toInt() ?? 0;
        _twoScore = (currentMatch['player_two_score'] as num?)?.toInt() ?? 0;
        _matchStatus = currentMatch['status']?.toString() ?? 'active';
        _finished = _matchStatus != 'active';
        _mineDone = !_finished && nextIndex == -1;
        _index = nextIndex == -1 ? _items.length - 1 : nextIndex;
        _recovering = false;
        _recoveryError = false;
        _notice = _finished
            ? (_matchStatus == 'expired'
                ? 'انتهى وقت المباراة.'
                : 'انتهت المباراة وتم حفظ النتيجة.')
            : _mineDone
                ? 'أنهيت أسئلتك الخمسة. انتظر اكتمال منافسك.'
                : submittedIds.isNotEmpty
                    ? 'تمت استعادة تقدمك. أكمل من السؤال التالي.'
                    : 'أجب عن الأسئلة الخمسة بأسرع ما تستطيع.';
      });

      if (!_finished && !_mineDone) {
        await _beginCurrentItem();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _recovering = false;
          _recoveryError = true;
          _notice = 'تعذر استعادة المباراة. افحص الاتصال ثم اضغط إعادة المحاولة. ($error)';
        });
      }
    } finally {
      _restoring = false;
    }
  }

  Future<Map<String, dynamic>?> _readMatch(SupabaseClient client) async {
    final row = await client
        .from('live_matches')
        .select(
            'id,player_one,player_two,status,player_one_score,player_two_score,ends_at')
        .eq('id', _matchId)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<void> _beginCurrentItem() async {
    if (_items.isEmpty || _mineDone || _finished || _index < 0 || _index >= _items.length) {
      return;
    }
    final client = CloudService.client;
    if (client == null) return;
    try {
      await client.rpc('begin_live_match_item', params: {
        'p_match_id': _matchId,
        'p_level_id': _items[_index]['level_id'],
      });
    } catch (_) {
      if (mounted) {
        setState(() => _notice = 'تعذر استئناف توقيت السؤال. افحص الاتصال ثم حاول مجددًا.');
      }
    }
  }

  Future<void> _submit([String? selected]) async {
    if (_busy || _recovering || _recoveryError || _finished || _mineDone || _items.isEmpty) {
      return;
    }
    final answer = (selected ?? _answer.text).trim();
    if (answer.isEmpty) return;
    final client = CloudService.client;
    if (client == null) return;

    setState(() => _busy = true);
    try {
      final item = _items[_index];
      final result = await client.rpc('submit_live_match_answer', params: {
        'p_match_id': _matchId,
        'p_level_id': item['level_id'],
        'p_answer': answer,
        'p_elapsed_ms': 0,
      });
      final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      if (data['ok'] == true && data['correct'] == true) {
        if (!mounted) return;
        setState(() {
          _oneScore = (data['player_one_score'] as num?)?.toInt() ?? _oneScore;
          _twoScore = (data['player_two_score'] as num?)?.toInt() ?? _twoScore;
          _matchStatus = data['status']?.toString() ?? _matchStatus;
          _finished = _matchStatus != 'active';
          _notice = 'إجابة صحيحة! أضيفت ${data['score_added'] ?? 0} نقطة.';
          _answer.clear();
        });
        await _restoreMatchProgress();
      } else if (data['code'] == 'incorrect') {
        if (mounted) setState(() => _notice = 'ليست الإجابة الصحيحة، حاول مرة أخرى.');
      } else if (data['code'] == 'already_scored') {
        if (mounted) setState(() => _notice = 'تم احتساب هذا السؤال؛ جارٍ تحديث تقدمك.');
        await _restoreMatchProgress();
      } else {
        if (mounted) {
          setState(() {
            _notice = data['code'] == 'match_finished'
                ? 'انتهى وقت المباراة.'
                : 'تعذر احتساب الإجابة (${data['code'] ?? 'unknown'}).';
          });
        }
        await _restoreMatchProgress();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _notice = 'تعذر إرسال الإجابة. لم يتغير تقدمك؛ افحص الاتصال ثم أعد المحاولة.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = _items.isEmpty || _index < 0 || _index >= _items.length
        ? null
        : _items[_index];
    final userId = CloudService.currentUser?.id;
    final isOne = userId == widget.matchData['player_one'];
    final myScore = isOne ? _oneScore : _twoScore;
    final otherScore = isOne ? _twoScore : _oneScore;

    return Scaffold(
      appBar: AppBar(
        title: const Text('مباراة مباشرة'),
        actions: [
          IconButton(
            tooltip: 'تحديث حالة المباراة',
            onPressed: _restoring ? null : () => _restoreMatchProgress(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _score('أنت', myScore),
                  const Text('VS', style: TextStyle(fontWeight: FontWeight.w900, color: LughzTheme.gold)),
                  _score('الصديق', otherScore),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_recovering)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  children: [CircularProgressIndicator(), SizedBox(height: 12), Text('جارٍ استعادة تقدم المباراة...')],
                ),
              ),
            )
          else if (_recoveryError)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const Icon(Icons.cloud_sync_outlined, color: LughzTheme.gold, size: 42),
                    const SizedBox(height: 8),
                    const Text('تعذر تحميل المباراة', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                    Text(_notice, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _restoring ? null : () => _restoreMatchProgress(),
                      icon: const Icon(Icons.refresh),
                      label: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              ),
            )
          else if (_finished)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const Icon(Icons.emoji_events_rounded, color: LughzTheme.gold, size: 48),
                    const Text('انتهت المباراة', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                    Text('نتيجتك $myScore مقابل $otherScore'),
                    const SizedBox(height: 6),
                    Text(_matchStatus == 'expired' ? 'انتهى الوقت قبل اكتمال جميع الإجابات.' : 'تم حفظ النتيجة والمكافآت من الخادم.'),
                  ],
                ),
              ),
            )
          else if (_mineDone)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(Icons.hourglass_top_rounded, color: LughzTheme.gold, size: 42),
                    SizedBox(height: 8),
                    Text('أكملت أسئلتك', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                    Text('انتظر حتى ينهي صديقك الأسئلة الخمسة.'),
                  ],
                ),
              ),
            )
          else if (current != null) ...[
            Text('السؤال ${_index + 1} من ${_items.length}', style: const TextStyle(color: LughzTheme.muted)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
                      TextField(
                        controller: _answer,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        decoration: const InputDecoration(labelText: 'إجابتك', border: OutlineInputBorder()),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _busy ? null : _submit,
                          icon: _busy
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.send),
                          label: const Text('إرسال الإجابة'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(_notice, textAlign: TextAlign.center, style: const TextStyle(color: LughzTheme.muted)),
          const SizedBox(height: 8),
          const Text(
            'تُحتسب النقاط تلقائيًا من الخادم، ويُستعاد السؤال التالي عند الرجوع إلى المباراة.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: LughzTheme.muted),
          ),
        ],
      ),
    );
  }

  List<String> _optionsFor(Map<String, dynamic> item) {
    final payload = item['public_payload'];
    if (payload is! Map) return const [];
    final options = payload['options'];
    if (options is! List) return const [];
    return options
        .map((value) => value.toString())
        .where((value) => value.isNotEmpty)
        .toList();
  }

  Widget _score(String label, int score) => Column(
        children: [
          Text(label, style: const TextStyle(color: LughzTheme.muted)),
          Text('$score', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: LughzTheme.gold)),
        ],
      );
}
