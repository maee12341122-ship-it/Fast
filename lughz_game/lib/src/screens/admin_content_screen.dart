import 'dart:convert';
import 'package:flutter/material.dart';
import '../models.dart';
import '../services/cloud_service.dart';
import '../theme.dart';

/// Live content manager. All writes go through SECURITY DEFINER RPCs that
/// verify the admin role; client-side visibility is never an authorization.
class AdminContentScreen extends StatefulWidget {
  const AdminContentScreen({super.key});
  @override
  State<AdminContentScreen> createState() => _AdminContentScreenState();
}

class _AdminContentScreenState extends State<AdminContentScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<Map<String, dynamic>> _worlds = [];
  List<Map<String, dynamic>> _levels = [];
  bool _loading = true;
  bool _authorized = false;
  String _message = '';
  int? _worldFilter;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this)..addListener(_tabChanged);
    load();
  }

  void _tabChanged() { if (mounted) setState(() {}); }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final client = CloudService.client;
    if (client == null || CloudService.currentUser == null) {
      if (mounted) setState(() {
        _loading = false;
        _authorized = false;
        _message = client == null
            ? 'الاتصال السحابي غير مهيأ. تحقق من إعدادات Supabase.'
            : 'سجّل الدخول بالبريد الإلكتروني المعتمد للمشرف.';
      });
      return;
    }
    setState(() { _loading = true; _message = ''; });
    try {
      final allowed = await CloudService.refreshAdminStatus();
      if (!allowed) {
        if (mounted) setState(() { _loading = false; _authorized = false; _message = 'هذا القسم مخصص لحسابات المشرفين المعتمدة فقط.'; });
        return;
      }
      if (mounted) setState(() { _authorized = true; });
      final results = await Future.wait([
        client.from('worlds').select('id,title,subtitle,country_code,country_name,emoji,theme_color,sort_order,unlock_after,title_en,subtitle_en,description,is_published').order('sort_order'),
        client.from('levels').select('id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,hint_first,hint_second,title_en,clue_en,is_published').order('world_id').order('level_number'),
      ]);
      if (!mounted) return;
      setState(() {
        _authorized = true;
        _worlds = (results[0] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _levels = (results[1] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _loading = false;
        if (_worldFilter != null && !_worlds.any((w) => (w['id'] as num).toInt() == _worldFilter)) _worldFilter = null;
      });
    } catch (error) {
      debugPrint('ADMIN CONTENT LOAD ERROR: $error');
      if (mounted) setState(() {
        _loading = false;
        // Keep an authenticated admin inside a recoverable error screen.
        _message = 'تعذر تحميل العوالم والمراحل. تحقق من اتصال Supabase وصلاحيات قراءة الجداول، ثم أعد المحاولة.';
      });
    }
  }

  void _notice(String value) {
    if (!mounted) return;
    setState(() => _message = value);
  }

  String _friendlyError(Object error) {
    final value = error.toString();
    if (value.contains('admin_required')) return 'انتهت صلاحية الإدارة. سجّل الدخول مجدداً بالحساب المعتمد.';
    if (value.contains('invalid_color')) return 'صيغة اللون غير صحيحة. استخدم #RRGGBB.';
    if (value.contains('invalid_title') || value.contains('invalid_content')) return 'العنوان أو نص المرحلة أقصر من الحد المطلوب.';
    if (value.contains('world_not_found')) return 'العالم المحدد غير موجود أو تم إخفاؤه.';
    if (value.contains('invalid_game_type')) return 'نمط اللغز غير مدعوم.';
    if (value.contains('missing_answer')) return 'أضف إجابة صحيحة واحدة على الأقل.';
    if (value.contains('invalid_hints')) return 'أدخل تلميحين واضحين؛ لا تترك أحدهما فارغاً.';
    if (value.contains('invalid_level_number') || value.contains('23505')) return 'رقم المرحلة مستخدم مسبقاً أو خارج النطاق.';
    if (value.contains('invalid_unlock_dependency')) return 'مسار فتح العوالم سيصنع حلقة مغلقة؛ اختر عالماً سابقاً لا يعتمد على هذا العالم.';
    return 'تعذر تنفيذ العملية. تحقق من الاتصال وبيانات المحتوى ثم حاول مجدداً.';
  }

  String _payloadTemplate(PuzzleType type) {
    final base = <String, dynamic>{'emoji': '🧩'};
    switch (type) {
      case PuzzleType.memoryMatch:
        base['memoryCards'] = ['🧭', '🔑', '🌙', '🧭', '🌙', '🔑'];
        break;
      case PuzzleType.mazePath:
        base.addAll({'mazeRows': 4, 'mazeCols': 4, 'mazeBlocked': [1, 5, 6, 9], 'mazeStart': 0, 'mazeEnd': 15});
        break;
      case PuzzleType.sequenceOrder:
        base['items'] = ['المرحلة الأولى', 'المرحلة الثانية', 'المرحلة الثالثة', 'المرحلة الرابعة'];
        break;
      case PuzzleType.multiSelect:
        base['items'] = ['عنصر صحيح', 'عنصر خاطئ', 'عنصر صحيح آخر'];
        break;
      case PuzzleType.connectPairs:
        base['leftItems'] = ['العنصر الأول', 'العنصر الثاني'];
        base['rightItems'] = ['المقابل الأول', 'المقابل الثاني'];
        break;
      case PuzzleType.pictureWord:
        base['imageUrl'] = '';
        base['letters'] = ['ك', 'ت', 'ا', 'ب'];
        break;
      case PuzzleType.letterGrid:
      case PuzzleType.proverb:
      case PuzzleType.crossword:
      case PuzzleType.treasure:
      case PuzzleType.password:
        base['letters'] = ['ك', 'ت', 'ا', 'ب'];
        break;
      default:
        base['options'] = ['الخيار الأول', 'الخيار الثاني', 'الخيار الثالث', 'الخيار الرابع'];
    }
    return const JsonEncoder.withIndent('  ').convert(base);
  }

  List<String>? _payloadStrings(dynamic value) {
    if (value is! List) return null;
    final items = value.map((item) => item.toString().trim()).toList();
    if (items.any((item) => item.isEmpty)) return null;
    return items;
  }

  String? _validatePuzzlePayload(PuzzleType type, Map<String, dynamic> payload, List<String> accepted) {
    bool inRange(List<String>? values, int min, int max) =>
        values != null && values.length >= min && values.length <= max && values.toSet().length == values.length;

    switch (type) {
      case PuzzleType.memoryMatch:
        final cards = _payloadStrings(payload['memoryCards']);
        if (cards == null || cards.length < 4 || cards.length > 16 || cards.length.isOdd) {
          return 'الذاكرة تحتاج من 4 إلى 16 بطاقة، بعدد زوجي.';
        }
        final counts = <String, int>{};
        for (final card in cards) { counts[card] = (counts[card] ?? 0) + 1; }
        if (counts.values.any((count) => count != 2)) return 'يجب أن يظهر كل رمز في بطاقتين فقط.';
        final proof = counts.keys.map((symbol) {
          final indexes = <int>[];
          for (var i = 0; i < cards.length; i++) { if (cards[i] == symbol) indexes.add(i); }
          return '$symbol=${indexes[0]},${indexes[1]}';
        }).join('|');
        if (!accepted.contains(proof)) return 'الإجابة لا تطابق ترتيب بطاقات الذاكرة. استخدم: $proof';
        break;
      case PuzzleType.mazePath:
        final rows = payload['mazeRows'];
        final cols = payload['mazeCols'];
        final start = payload['mazeStart'];
        final end = payload['mazeEnd'];
        final blocked = payload['mazeBlocked'];
        if (rows is! num || cols is! num || start is! num || end is! num || blocked is! List) {
          return 'المتاهة تحتاج mazeRows وmazeCols وmazeStart وmazeEnd وmazeBlocked.';
        }
        final r = rows.toInt(), c = cols.toInt(), s = start.toInt(), e = end.toInt();
        if (r < 2 || r > 8 || c < 2 || c > 8 || s < 0 || e < 0 || s >= r*c || e >= r*c) {
          return 'أبعاد المتاهة من 2 إلى 8، والبداية والنهاية داخل اللوحة.';
        }
        final walls = blocked.whereType<num>().map((n) => n.toInt()).toSet();
        if (walls.length != blocked.length || walls.any((n) => n < 0 || n >= r*c) || walls.contains(s) || walls.contains(e)) {
          return 'قائمة العوائق غير صحيحة أو تتضمن نقطة البداية/النهاية.';
        }
        final seen = <int>{s};
        final queue = <int>[s];
        while (queue.isNotEmpty) {
          final current = queue.removeAt(0);
          final rowIndex = current ~/ c, colIndex = current % c;
          final neighbours = <int>[
            if (rowIndex > 0) current-c,
            if (rowIndex+1 < r) current+c,
            if (colIndex > 0) current-1,
            if (colIndex+1 < c) current+1,
          ];
          for (final next in neighbours) {
            if (!walls.contains(next) && seen.add(next)) queue.add(next);
          }
        }
        if (!seen.contains(e)) return 'المتاهة غير قابلة للحل؛ افتح ممراً متصلاً بين البداية والنهاية.';
        if (accepted.length != 1) return 'أدخل مساراً صحيحاً واحداً للمتاهة.';
        final path = accepted.first.split(',').map((part) => int.tryParse(part.trim())).toList();
        if (path.any((part) => part == null) || path.first != s || path.last != e) return 'مسار الإجابة يجب أن يبدأ من $s وينتهي عند $e.';
        final route = path.cast<int>();
        for (var i = 0; i < route.length; i++) {
          if (walls.contains(route[i]) || route[i] < 0 || route[i] >= r*c) return 'مسار الإجابة يمر بعائق أو خارج اللوحة.';
          if (i > 0) {
            final a = route[i-1], b = route[i];
            if ((a ~/ c - b ~/ c).abs() + (a % c - b % c).abs() != 1) return 'كل خطوة في مسار المتاهة يجب أن تنتقل إلى خانة مجاورة.';
          }
        }
        break;
      case PuzzleType.sequenceOrder:
        final items = _payloadStrings(payload['items']);
        if (!inRange(items, 3, 12)) return 'التسلسل يحتاج من 3 إلى 12 عنصراً مختلفاً.';
        for (final answer in accepted) {
          final order = answer.split('|').map((item) => item.trim()).toList();
          if (order.length != items!.length || order.toSet().length != order.length ||
              !order.toSet().containsAll(items) || !items.toSet().containsAll(order)) {
            return 'يجب أن تحتوي الإجابة على جميع العناصر مرة واحدة، مفصولة بعلامة | وبترتيب الحل الصحيح.';
          }
        }
        break;
      case PuzzleType.multiSelect:
        final items = _payloadStrings(payload['items']);
        if (!inRange(items, 3, 12)) return 'الاختيار المتعدد يحتاج من 3 إلى 12 عنصراً مختلفاً.';
        for (final answer in accepted) {
          final selected = answer.split('|');
          if (selected.toSet().length != selected.length || selected.any((item) => !items!.contains(item))) return 'كل إجابة يجب أن تضم عناصر من القائمة دون تكرار.';
        }
        break;
      case PuzzleType.connectPairs:
        final left = _payloadStrings(payload['leftItems']);
        final right = _payloadStrings(payload['rightItems'] ?? payload['options']);
        if (!inRange(left, 2, 8) || !inRange(right, 2, 8) || left!.length != right!.length) {
          return 'التوصيل يحتاج قائمتين متساويتين، من عنصرين إلى 8 عناصر، دون تكرار.';
        }
        final leftItems = left;
        final rightItems = right;
        for (final answer in accepted) {
          final pairs = answer.split('|');
          if (pairs.length != leftItems.length || pairs.toSet().length != pairs.length) return 'يجب أن تتضمن الإجابة علاقة واحدة لكل عنصر في القائمة اليسرى.';
          final usedRights = <String>[];
          for (var i = 0; i < pairs.length; i++) {
            final parts = pairs[i].split('=');
            if (parts.length != 2 || parts[0].trim() != leftItems[i] || !rightItems.contains(parts[1].trim())) return 'اكتب العلاقات بالترتيب: عنصر=مقابل، وكل طرف من القائمة المعروضة.';
            usedRights.add(parts[1].trim());
          }
          if (usedRights.toSet().length != rightItems.length || !usedRights.toSet().containsAll(rightItems)) return 'يجب استخدام كل عنصر مقابل مرة واحدة فقط.';
        }
        break;
      case PuzzleType.pictureWord:
        final letters = _payloadStrings(payload['letters']);
        if (letters == null || letters.length < 2 || letters.length > 30) {
          return 'الصورة تحتاج بنك حروف من 2 إلى 30 حرفاً.';
        }
        final available = <String, int>{};
        for (final letter in letters) {
          available[letter] = (available[letter] ?? 0) + 1;
        }
        for (final answer in accepted) {
          final required = <String, int>{};
          for (final rune in answer.replaceAll(RegExp(r'\s+'), '').runes) {
            final letter = String.fromCharCode(rune);
            required[letter] = (required[letter] ?? 0) + 1;
          }
          if (required.entries.any((entry) => (available[entry.key] ?? 0) < entry.value)) {
            return 'بنك الحروف لا يحتوي جميع حروف الإجابة: $answer';
          }
        }
        break;
      case PuzzleType.letterGrid:
      case PuzzleType.proverb:
      case PuzzleType.crossword:
      case PuzzleType.treasure:
      case PuzzleType.password:
        if (!inRange(_payloadStrings(payload['letters']), 2, 30)) return 'هذا النمط يحتاج قائمة حروف من 2 إلى 30 عنصراً.';
        break;
      default:
        final options = _payloadStrings(payload['options']);
        if (!inRange(options, 2, 8)) return 'هذا النمط يحتاج من خيارين إلى 8 خيارات مختلفة.';
        if (accepted.any((answer) => !options!.contains(answer))) return 'كل إجابة مقبولة يجب أن تطابق أحد الخيارات المعروضة.';
    }
    return null;
  }

  List<String> _pictureLetterBank(List<String> answers) {
    // Build enough copies of repeated letters for every accepted answer.
    // Aliases may use different letters, so keep the maximum count per glyph.
    final maximumCounts = <String, int>{};
    for (final answer in answers) {
      final counts = <String, int>{};
      for (final rune in answer.replaceAll(RegExp(r'\s+'), '').runes) {
        final letter = String.fromCharCode(rune);
        counts[letter] = (counts[letter] ?? 0) + 1;
      }
      for (final entry in counts.entries) {
        final previous = maximumCounts[entry.key] ?? 0;
        if (entry.value > previous) maximumCounts[entry.key] = entry.value;
      }
    }

    final answerLetters = maximumCounts.entries
        .expand((entry) => List<String>.filled(entry.value, entry.key))
        .toList();
    const distractors = 'ابتثجحخدذرزسشصضطظعغفقكلمنهوي';
    final extras = distractors
        .split('')
        .where((letter) => !maximumCounts.containsKey(letter))
        .take((30 - answerLetters.length).clamp(0, 5).toInt())
        .toList();
    return [...answerLetters, ...extras];
  }

  String _answerFormatHelp(PuzzleType type) => switch (type) {
    PuzzleType.memoryMatch => 'اكتب كل رمز مع موضعي بطاقتيه: رمز=موضع1,موضع2 وافصل الأزواج بـ | حسب ترتيب ظهور الرموز. مثال: 🧭=0,3|🔑=1,5|🌙=2,4',
    PuzzleType.mazePath => 'اكتب مسار الخانات من البداية إلى النهاية مفصولاً بفواصل، مثل: 0,4,8,12,13,14,15. الخانات مفهرسة من الصفر ويجب ألا يمر المسار بعائق.',
    PuzzleType.multiSelect => 'اكتب العناصر الصحيحة مفصولة بعلامة | وبنفس ترتيب قائمة العناصر.',
    PuzzleType.sequenceOrder => 'اكتب التسلسل الصحيح مفصولاً بعلامة |.',
    PuzzleType.connectPairs => 'اكتب كل علاقة بصيغة عنصر=مقابل، وافصل العلاقات بعلامة |.',
    _ => 'اكتب الإجابة أو كل البدائل المقبولة، إجابة واحدة في كل سطر.',
  };

  Future<void> _editWorld([Map<String, dynamic>? row]) async {
    final title = TextEditingController(text: row?['title']?.toString() ?? '');
    final subtitle = TextEditingController(text: row?['subtitle']?.toString() ?? '');
    final countryCode = TextEditingController(text: row?['country_code']?.toString() ?? '');
    final countryName = TextEditingController(text: row?['country_name']?.toString() ?? '');
    final emoji = TextEditingController(text: row?['emoji']?.toString() ?? '🌍');
    final color = TextEditingController(text: row?['theme_color']?.toString() ?? '#20D6C2');
    final sort = TextEditingController(text: row?['sort_order']?.toString() ?? '${_worlds.length + 1}');
    final unlock = TextEditingController(text: row?['unlock_after']?.toString() ?? '');
    final titleEn = TextEditingController(text: row?['title_en']?.toString() ?? '');
    final subtitleEn = TextEditingController(text: row?['subtitle_en']?.toString() ?? '');
    final description = TextEditingController(text: row?['description']?.toString() ?? '');
    var published = row?['is_published'] == true;
    var saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialog) => AlertDialog(
        title: Text(row == null ? 'إضافة عالم' : 'تعديل العالم'),
        content: SizedBox(width: 520, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          _field(title, 'اسم العالم *'),
          _field(subtitle, 'وصف قصير *'),
          Row(children: [Expanded(child: _field(countryCode, 'رمز الدولة')), const SizedBox(width: 8), Expanded(child: _field(countryName, 'اسم الدولة'))]),
          Row(children: [SizedBox(width: 88, child: _field(emoji, 'الرمز')), const SizedBox(width: 8), Expanded(child: _field(color, 'اللون #RRGGBB'))]),
          Row(children: [Expanded(child: _field(sort, 'ترتيب العرض', keyboard: TextInputType.number)), const SizedBox(width: 8), Expanded(child: _field(unlock, 'يفتح بعد عالم (اختياري)', keyboard: TextInputType.number))]),
          _field(titleEn, 'English title'),
          _field(subtitleEn, 'English subtitle'),
          _field(description, 'وصف موسّع', maxLines: 2),
          SwitchListTile(value: published, onChanged: (v) => setDialog(() => published = v), title: const Text('نشر العالم'), contentPadding: EdgeInsets.zero),
        ]))),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(onPressed: saving ? null : () async {
            if (title.text.trim().length < 2 || subtitle.text.trim().length < 2) { _notice('اكتب اسم العالم ووصفاً قصيراً.'); return; }
            setDialog(() => saving = true);
            try {
              final result = await CloudService.client!.rpc('admin_upsert_world', params: {
                'p_world_id': row?['id'],
                'p_title': title.text.trim(),
                'p_subtitle': subtitle.text.trim(),
                'p_country_code': countryCode.text.trim(),
                'p_country_name': countryName.text.trim(),
                'p_emoji': emoji.text.trim(),
                'p_theme_color': color.text.trim(),
                'p_sort_order': int.tryParse(sort.text.trim()) ?? _worlds.length + 1,
                'p_unlock_after': int.tryParse(unlock.text.trim()),
                'p_title_en': titleEn.text.trim(),
                'p_subtitle_en': subtitleEn.text.trim(),
                'p_description': description.text.trim(),
                'p_is_published': published,
              });
              final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
              if (data['ok'] != true) throw StateError('${data['code'] ?? 'رفض العملية'}');
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              _notice('تم حفظ العالم في قاعدة البيانات.');
              await load();
            } catch (e) { _notice('لم يتم الحفظ: ${_friendlyError(e)}'); setDialog(() => saving = false); }
          }, child: Text(saving ? 'جارٍ الحفظ...' : 'حفظ العالم')),
        ],
      )),
    );
    for (final c in [title,subtitle,countryCode,countryName,emoji,color,sort,unlock,titleEn,subtitleEn,description]) { c.dispose(); }
  }

  Future<void> _editLevel([Map<String, dynamic>? row]) async {
    if (_worlds.isEmpty) { _notice('أضف عالماً أولاً.'); return; }
    final storedType = PuzzleType.values.firstWhere(
      (t) => t.dbName == row?['game_type'],
      orElse: () => PuzzleType.quickChoice,
    );
    // New CMS stages return to the requested image + question format. Existing
    // stages keep their original engine so editing them cannot change gameplay.
    final PuzzleType selectedType = row == null
        ? PuzzleType.pictureWord
        : (storedType == PuzzleType.mathChallenge ? PuzzleType.logicRiddle : storedType);
    final payload = row?['public_payload'] is Map
        ? Map<String, dynamic>.from(row!['public_payload'] as Map)
        : Map<String, dynamic>.from(jsonDecode(_payloadTemplate(selectedType)) as Map);
    final id = TextEditingController(text: row?['id']?.toString() ?? '');
    final number = TextEditingController(text: row?['level_number']?.toString() ?? '1');
    final title = TextEditingController(text: row?['title']?.toString() ?? '');
    final clue = TextEditingController(text: row?['clue']?.toString() ?? '');
    final imageUrl = TextEditingController(text: payload['imageUrl']?.toString() ?? payload['image_url']?.toString() ?? '');
    final hint1 = TextEditingController(text: row?['hint_first']?.toString() ?? '');
    final hint2 = TextEditingController(text: row?['hint_second']?.toString() ?? '');
    final answers = TextEditingController();
    final titleEn = TextEditingController(text: row?['title_en']?.toString() ?? '');
    final clueEn = TextEditingController(text: row?['clue_en']?.toString() ?? '');
    final reward = TextEditingController(text: row?['reward_coins']?.toString() ?? '7');
    final payloadJson = TextEditingController(text: const JsonEncoder.withIndent('  ').convert(payload));
    var worldId = (row?['world_id'] as num?)?.toInt() ?? (_worldFilter ?? (_worlds.first['id'] as num).toInt());
    var difficulty = (row?['difficulty'] as num?)?.toInt() ?? 2;
    var published = row?['is_published'] == true;
    var saving = false;

    if (row != null) {
      try {
        final raw = await CloudService.client!.rpc('admin_get_level_answers', params: {'p_level_id': row['id']});
        final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
        final values = data['answers'];
        if (values is List) answers.text = values.map((e) => e.toString()).join('\n');
      } catch (_) { _notice('تعذر قراءة الإجابات الخاصة. تحقق من ترحيل قاعدة البيانات.'); }
    }
    if (id.text.isEmpty) id.text = 'CMS_${worldId}_${number.text}_${DateTime.now().microsecondsSinceEpoch}';

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialog) => AlertDialog(
        title: Text(row == null ? 'إضافة مرحلة' : 'تعديل المرحلة'),
        content: SizedBox(width: 560, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<int>(value: worldId, decoration: const InputDecoration(labelText: 'العالم'), items: _worlds.map((w) => DropdownMenuItem(value: (w['id'] as num).toInt(), child: Text('${w['emoji'] ?? '🌍'} ${w['title']}'))).toList(), onChanged: (v) { if (v != null) setDialog(() { worldId = v; }); }),
          _field(id, 'معرّف ثابت للمرحلة', readOnly: row != null),
          _field(number, 'رقم المرحلة داخل العالم', keyboard: TextInputType.number),
          _field(title, 'عنوان المرحلة *'),
          _field(clue, 'السؤال الذي سيظهر للاعب *', maxLines: 3),
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: LughzTheme.panel2.withValues(alpha: .55),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(children: [
              const Icon(Icons.image_outlined, color: LughzTheme.mint),
              const SizedBox(width: 9),
              Expanded(child: Text(
                row == null ? 'النمط المعتمد للمراحل الجديدة: صورة وسؤال فقط' : 'نمط هذه المرحلة: ${selectedType.label}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              )),
            ]),
          ),
          if (selectedType == PuzzleType.pictureWord) ...[
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: TextField(
                controller: imageUrl,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.url,
                onChanged: (_) => setDialog(() {}),
                decoration: const InputDecoration(
                  labelText: 'رابط الصورة المباشر (HTTPS) *',
                  hintText: 'https://example.com/image.jpg',
                  alignLabelWithHint: true,
                ),
              ),
            ),
            if (imageUrl.text.trim().startsWith('https://'))
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: double.infinity,
                    height: 150,
                    child: Image.network(
                      imageUrl.text.trim(),
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Container(
                        color: LughzTheme.panel2,
                        alignment: Alignment.center,
                        child: const Text('تعذر تحميل معاينة الصورة. تحقق من الرابط.', textAlign: TextAlign.center),
                      ),
                    ),
                  ),
                ),
              ),
          ],
          Row(children: [Expanded(child: DropdownButtonFormField<int>(value: difficulty, decoration: const InputDecoration(labelText: 'الصعوبة'), items: [1,2,3,4,5].map((v) => DropdownMenuItem(value: v, child: Text('$v / 5'))).toList(), onChanged: (v) { if (v != null) setDialog(() => difficulty = v); })), const SizedBox(width: 8), Expanded(child: _field(reward, 'وزن الخبرة', keyboard: TextInputType.number))]),
          _field(hint1, 'التلميح الأول'),
          _field(hint2, 'التلميح الثاني'),
          _field(answers, 'الإجابات المقبولة (كل إجابة في سطر) *', maxLines: 3),
          Align(alignment: Alignment.centerRight, child: Padding(padding: const EdgeInsets.only(top: 5), child: Text(_answerFormatHelp(selectedType), style: const TextStyle(color: LughzTheme.gold, fontSize: 11, height: 1.4)))),
          if (selectedType != PuzzleType.pictureWord) ...[
            _field(payloadJson, 'بيانات واجهة اللغز JSON', maxLines: 8),
            const Align(alignment: Alignment.centerRight, child: Padding(padding: EdgeInsets.only(top: 4), child: Text('بيانات الأنماط القديمة أو التفاعلية المتقدمة.', style: TextStyle(color: LughzTheme.muted, fontSize: 11)))),
          ] else
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('يتم تجهيز حروف الإجابة تلقائياً، ولا يظهر للاعب سوى الصورة والسؤال.', style: TextStyle(color: LughzTheme.muted, fontSize: 11)),
            ),
          _field(titleEn, 'English title'),
          _field(clueEn, 'English clue', maxLines: 2),
          SwitchListTile(value: published, onChanged: (v) => setDialog(() => published = v), title: const Text('نشر المرحلة'), contentPadding: EdgeInsets.zero),
        ]))),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(onPressed: saving ? null : () async {
            final accepted = answers.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().toList();
            Map<String, dynamic> parsed;
            try { final raw = jsonDecode(payloadJson.text); if (raw is! Map) throw const FormatException(); parsed = Map<String, dynamic>.from(raw); }
            catch (_) { _notice('بيانات JSON غير صحيحة.'); return; }
            if (title.text.trim().length < 2 || clue.text.trim().length < 3 || hint1.text.trim().length < 3 || hint2.text.trim().length < 3 || accepted.isEmpty || int.tryParse(number.text) == null) { _notice('أكمل العنوان ونص اللغز والتلميحين ورقم المرحلة والإجابة.'); return; }
            if (selectedType == PuzzleType.pictureWord) {
              final imageUri = Uri.tryParse(imageUrl.text.trim());
              if (imageUrl.text.trim().isNotEmpty &&
                  (imageUri == null || imageUri.scheme != 'https' || imageUri.host.isEmpty)) {
                _notice('رابط الصورة يجب أن يكون رابط HTTPS مباشراً.');
                return;
              }
              if (row == null && imageUrl.text.trim().isEmpty) {
                _notice('أضف رابط الصورة قبل حفظ المرحلة.');
                return;
              }
              if (imageUrl.text.trim().isNotEmpty) {
                parsed['imageUrl'] = imageUrl.text.trim();
              }
              parsed['letters'] = _pictureLetterBank(accepted);
            }
            final validation = _validatePuzzlePayload(selectedType, parsed, accepted);
            if (validation != null) { _notice(validation); return; }
            setDialog(() => saving = true);
            try {
              final result = await CloudService.client!.rpc('admin_upsert_level', params: {
                'p_level_id': id.text.trim(),
                'p_world_id': worldId,
                'p_level_number': int.parse(number.text.trim()),
                'p_game_type': selectedType.dbName,
                'p_difficulty': difficulty,
                'p_title': title.text.trim(),
                'p_clue': clue.text.trim(),
                'p_public_payload': parsed,
                'p_hint_first': hint1.text.trim(),
                'p_hint_second': hint2.text.trim(),
                'p_reward_coins': int.tryParse(reward.text.trim()) ?? 7,
                'p_accepted_answers': accepted,
                'p_title_en': titleEn.text.trim(),
                'p_clue_en': clueEn.text.trim(),
                'p_is_published': published,
              });
              final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
              if (data['ok'] != true) throw StateError('${data['code'] ?? 'رفض العملية'}');
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              _notice('تم حفظ المرحلة والإجابة الخاصة بأمان.');
              await load();
            } catch (e) { _notice('لم يتم الحفظ: ${_friendlyError(e)}'); setDialog(() => saving = false); }
          }, child: Text(saving ? 'جارٍ الحفظ...' : 'حفظ المرحلة')),
        ],
      )),
    );
    for (final c in [id,number,title,clue,imageUrl,hint1,hint2,answers,titleEn,clueEn,reward,payloadJson]) { c.dispose(); }
  }

  Future<void> _setPublished(String kind, String id, bool value) async {
    try {
      final result = kind == 'world'
          ? await CloudService.client!.rpc('admin_set_world_published', params: {'p_world_id': int.parse(id), 'p_published': value})
          : await CloudService.client!.rpc('admin_set_level_published', params: {'p_level_id': id, 'p_published': value});
      final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      if (data['ok'] != true) throw StateError('${data['code'] ?? 'رفض العملية'}');
      await load();
    } catch (e) { _notice('تعذر تغيير النشر: ${_friendlyError(e)}'); }
  }

  Future<void> _archive(String kind, String id) async {
    final accepted = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('إخفاء المحتوى؟'),
      content: const Text('سيختفي من اللاعبين، مع الاحتفاظ بسجل التقدم والنتائج القديمة.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('إخفاء'))],
    ));
    if (accepted != true) return;
    try {
      final result = kind == 'world'
          ? await CloudService.client!.rpc('admin_archive_world', params: {'p_world_id': int.parse(id)})
          : await CloudService.client!.rpc('admin_archive_level', params: {'p_level_id': id});
      final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      if (data['ok'] != true) throw StateError('${data['code'] ?? 'رفض العملية'}');
      _notice('تم إخفاء المحتوى مع الحفاظ على بيانات اللاعبين.');
      await load();
    } catch (e) { _notice('تعذر إخفاء المحتوى: ${_friendlyError(e)}'); }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('مركز إدارة المحتوى')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (!_authorized) {
      return Scaffold(
        appBar: AppBar(title: const Text('مركز إدارة المحتوى')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.admin_panel_settings_outlined, size: 44),
                const SizedBox(height: 12),
                Text(
                  _message.isEmpty ? 'هذه الصفحة للمشرفين المعتمدين فقط.' : _message,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('مركز إدارة المحتوى'),
        bottom: TabBar(controller: _tabs, tabs: const [Tab(icon: Icon(Icons.public), text: 'العوالم'), Tab(icon: Icon(Icons.extension), text: 'المراحل')]),
        actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh), tooltip: 'تحديث')],
      ),
      body: Column(children: [
        if (_message.isNotEmpty) Container(width: double.infinity, padding: const EdgeInsets.all(10), color: LughzTheme.gold.withValues(alpha: .10), child: Text(_message, style: const TextStyle(color: LughzTheme.gold))),
        Expanded(child: TabBarView(controller: _tabs, children: [
          _worldTab(),
          _levelTab(),
        ])),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _tabs.index == 0 ? _editWorld() : _editLevel(),
        icon: const Icon(Icons.add),
        label: Text(_tabs.index == 0 ? 'عالم جديد' : 'مرحلة جديدة'),
      ),
    );
  }

  Widget _worldTab() => RefreshIndicator(onRefresh: load, child: ListView(padding: const EdgeInsets.all(15), children: [
    _summaryCard('العوالم', _worlds.length, 'من قاعدة البيانات', Icons.public),
    Card(color: LughzTheme.panel2.withValues(alpha: .55), child: const Padding(padding: EdgeInsets.all(13), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('ماذا تدير هنا؟', style: TextStyle(fontWeight: FontWeight.w900)),
      SizedBox(height: 5),
      Text('أنشئ عالماً أو افتح بطاقة عالم لتعديل الاسم والوصف والرمز واللون والترتيب وشرط الفتح. مفتاح النشر يحدد ظهوره للاعبين. استخدم الإخفاء للأرشفة دون حذف تقدم اللاعبين.'),
    ]))),
    const SizedBox(height: 10),
    ..._worlds.map((w) {
      final id = (w['id'] as num).toInt();
      final count = _levels.where((l) => (l['world_id'] as num).toInt() == id).length;
      return Card(child: ListTile(
        leading: CircleAvatar(backgroundColor: LughzTheme.violet.withValues(alpha: .18), child: Text('${w['emoji'] ?? '🌍'}')),
        title: Text('${w['country_name'] ?? w['title']}', style: const TextStyle(fontWeight: FontWeight.w900)),
        subtitle: Text('ID $id • $count مرحلة • ${w['country_code'] ?? 'بدون رمز دولة'}'),
        isThreeLine: false,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [Switch(value: w['is_published'] == true, onChanged: (v) => _setPublished('world', '$id', v)), PopupMenuButton<String>(onSelected: (v) { if (v == 'edit') _editWorld(w); if (v == 'archive') _archive('world', '$id'); }, itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('تعديل')), PopupMenuItem(value: 'archive', child: Text('إخفاء العالم'))])]),
        onTap: () => _editWorld(w),
      ));
    }),
  ]));

  Widget _levelTab() {
    final visible = _worldFilter == null ? _levels : _levels.where((l) => (l['world_id'] as num).toInt() == _worldFilter).toList();
    return RefreshIndicator(onRefresh: load, child: ListView(padding: const EdgeInsets.fromLTRB(15, 8, 15, 85), children: [
      DropdownButtonFormField<int?>(value: _worldFilter, decoration: const InputDecoration(labelText: 'تصفية حسب العالم'), items: [const DropdownMenuItem<int?>(value: null, child: Text('كل العوالم')), ..._worlds.map((w) => DropdownMenuItem<int?>(value: (w['id'] as num).toInt(), child: Text('${w['emoji'] ?? '🌍'} ${w['title']}')))], onChanged: (v) => setState(() => _worldFilter = v)),
      const SizedBox(height: 10),
      _summaryCard('المراحل', visible.length, 'مرحلة ضمن التصفية', Icons.extension),
      Card(color: LughzTheme.panel2.withValues(alpha: .55), child: const Padding(padding: EdgeInsets.all(13), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('إدارة اللغز خطوة بخطوة', style: TextStyle(fontWeight: FontWeight.w900)),
        SizedBox(height: 5),
        Text('اختر العالم ثم أضف مرحلة. حدّد نمط اللعب، واستخدم قالب النمط، واكتب نص السؤال والإجابات المقبولة والتلميحين والمكافأة. راجع تنسيق الإجابة الموضح أسفل الحقول، ثم احفظ واختبر المرحلة قبل نشرها.'),
        SizedBox(height: 5),
        Text('تنبيه: إجابات الحل تحفظ في مساحة خاصة ولا تظهر للاعبين. لا تكتب الحل داخل نص السؤال أو البيانات العامة.'),
      ]))),
      const SizedBox(height: 9),
      ...visible.map((l) {
        final id = l['id'].toString();
        final type = PuzzleType.values.firstWhere((t) => t.dbName == l['game_type'], orElse: () => PuzzleType.quickChoice);
        final worldRows = _worlds.where((w) => (w['id'] as num).toInt() == (l['world_id'] as num).toInt());
        final world = worldRows.isEmpty ? null : worldRows.first;
        return Card(child: ListTile(
          leading: CircleAvatar(child: Text(type.icon)),
          title: Text('${l['title']}', style: const TextStyle(fontWeight: FontWeight.w900)),
          subtitle: Text('${world?['title'] ?? 'عالم'} • ${l['level_number']} • ${type.label} • ${'★' * ((l['difficulty'] as num).toInt())}'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [Switch(value: l['is_published'] == true, onChanged: (v) => _setPublished('level', id, v)), PopupMenuButton<String>(onSelected: (v) { if (v == 'edit') _editLevel(l); if (v == 'archive') _archive('level', id); }, itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('تعديل')), PopupMenuItem(value: 'archive', child: Text('إخفاء المرحلة'))])]),
          onTap: () => _editLevel(l),
        ));
      }),
    ]));
  }

  Widget _summaryCard(String title, int value, String subtitle, IconData icon) => Card(color: LughzTheme.panel2.withValues(alpha: .6), child: Padding(padding: const EdgeInsets.all(15), child: Row(children: [Icon(icon, color: LughzTheme.mint, size: 28), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w900)), Text(subtitle, style: const TextStyle(color: LughzTheme.muted, fontSize: 11))])), Text('$value', style: const TextStyle(color: LughzTheme.gold, fontSize: 26, fontWeight: FontWeight.w900))])));

  Widget _field(TextEditingController controller, String label, {int maxLines = 1, TextInputType? keyboard, bool readOnly = false}) => Padding(padding: const EdgeInsets.only(top: 9), child: TextField(controller: controller, maxLines: maxLines, keyboardType: keyboard, readOnly: readOnly, textDirection: TextDirection.rtl, decoration: InputDecoration(labelText: label, alignLabelWithHint: maxLines > 1)));
}
