import 'package:flutter/material.dart';
import '../services/cloud_service.dart';
import '../theme.dart';
import 'admin_content_screen.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  bool loading = true;
  bool isAdmin = false;
  bool saving = false;
  String message = '';
  List<Map<String, dynamic>> seasons = [];
  List<Map<String, dynamic>> events = [];
  final code = TextEditingController();
  final title = TextEditingController();
  final description = TextEditingController();
  DateTime starts = DateTime.now();
  DateTime ends = DateTime.now().add(const Duration(days: 30));
  String contentType = 'season';
  final adminEmail = TextEditingController();
  String adminRole = 'moderator';
  List<Map<String, dynamic>> adminEmails = [];
  Map<String, dynamic> overview = {};
  bool overviewAvailable = false;
  bool get isOwner => CloudService.isOwner;

  @override
  void initState() { super.initState(); load(); }

  @override
  void dispose() {
    code.dispose(); title.dispose(); description.dispose(); adminEmail.dispose(); super.dispose();
  }

  Future<void> load() async {
    final client = CloudService.client;
    if (!mounted) return;
    if (client == null || CloudService.currentUser == null) {
      setState(() {
        loading = false;
        isAdmin = false;
        message = client == null
            ? 'الاتصال السحابي غير مهيأ. تحقق من إعدادات Supabase.'
            : 'سجّل الدخول بالبريد الإلكتروني المعتمد للمشرف.';
      });
      return;
    }

    setState(() { loading = true; message = ''; });
    final allowed = await CloudService.refreshAdminStatus();
    if (!mounted) return;
    if (!allowed) {
      setState(() {
        isAdmin = false;
        loading = false;
        message = CloudService.adminStatusMessage;
      });
      return;
    }

    // Authorization is confirmed by the server. Keep the dashboard visible even
    // if one optional data table is blocked by RLS or a migration is missing.
    setState(() { isAdmin = true; loading = false; });
    final warnings = <String>[];
    List<Map<String, dynamic>> loadedSeasons = seasons;
    List<Map<String, dynamic>> loadedEvents = events;
    List<Map<String, dynamic>> owners = adminEmails;
    Map<String, dynamic> stats = overview;
    var statsAvailable = overviewAvailable;

    try {
      final raw = await client.rpc('admin_overview');
      final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      if (data['ok'] == true) { stats = data; statsAvailable = true; }
      else { warnings.add('تعذر تحميل إحصائيات لوحة الإدارة.'); }
    } catch (error) {
      warnings.add(_loadError('الإحصائيات', error));
    }

    try {
      final rows = await client
          .from('seasons')
          .select('id,code,title,starts_at,ends_at,is_published,finalized_at')
          .order('starts_at', ascending: false);
      loadedSeasons = rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (error) {
      warnings.add(_loadError('المواسم', error));
    }

    try {
      final rows = await client
          .from('game_events')
          .select('id,code,title,description,starts_at,ends_at,event_type,is_published')
          .order('starts_at', ascending: false);
      loadedEvents = rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (error) {
      warnings.add(_loadError('الفعاليات', error));
    }

    if (CloudService.isOwner) {
      try {
        final rows = await client.rpc('admin_list_admin_emails_secure');
        owners = (rows as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } catch (error) {
        warnings.add(_loadError('قائمة المشرفين', error));
      }
    }

    if (!mounted) return;
    setState(() {
      seasons = loadedSeasons;
      events = loadedEvents;
      adminEmails = owners;
      overview = stats;
      overviewAvailable = statsAvailable;
      message = warnings.join('\n');
    });
  }

  String _loadError(String section, Object error) {
    final detail = error.toString().toLowerCase();
    if (detail.contains('permission denied') || detail.contains('42501') ||
        detail.contains('row-level security')) {
      return 'تم التحقق من المشرف، لكن قراءة $section مرفوضة بسياسات RLS. راجع صلاحيات القراءة للمشرف.';
    }
    if (detail.contains('does not exist') || detail.contains('42p01') ||
        detail.contains('pgrst205')) {
      return 'تعذر تحميل $section لأن الجدول غير موجود أو أن ترحيله غير مطبق.';
    }
    return 'تم التحقق من المشرف، لكن تعذر تحميل $section. تحقق من الاتصال وترحيلات قاعدة البيانات.';
  }

  Future<void> chooseDate({required bool isStart}) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: isStart ? starts : ends,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (isStart) {
        starts = DateTime(selected.year, selected.month, selected.day, 0);
        if (!ends.isAfter(starts)) ends = starts.add(const Duration(days: 30));
      } else {
        ends = DateTime(selected.year, selected.month, selected.day, 23, 59);
      }
    });
  }

  Future<void> publish() async {
    final client = CloudService.client;
    if (client == null || !isAdmin) return;
    if (code.text.trim().length < 2 || title.text.trim().length < 3 || !ends.isAfter(starts)) {
      setState(() => message = 'أكمل الرمز والعنوان واختر تاريخ نهاية بعد البداية.');
      return;
    }
    setState(() { saving = true; message = ''; });
    try {
      final result = contentType == 'season'
          ? await client.rpc('admin_create_season', params: {
              'p_code': code.text.trim(), 'p_title': title.text.trim(),
              'p_starts_at': starts.toUtc().toIso8601String(), 'p_ends_at': ends.toUtc().toIso8601String(),
            })
          : await client.rpc('admin_create_event', params: {
              'p_code': code.text.trim(), 'p_title': title.text.trim(),
              'p_description': description.text.trim(),
              'p_starts_at': starts.toUtc().toIso8601String(), 'p_ends_at': ends.toUtc().toIso8601String(),
              'p_event_type': 'challenge',
            });
      if (!mounted) return;
      final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      if (data['ok'] != true) {
        setState(() => message = data['code'] == 'duplicate_code' ? 'هذا الرمز مستخدم من قبل.' : 'رفض الخادم العملية: ${data['code'] ?? 'unknown'}');
      } else {
        code.clear(); title.clear(); description.clear();
        setState(() => message = contentType == 'season'
            ? 'تم إنشاء الموسم كمسودة. اضبط مكافآت المراكز أولًا ثم انشره.'
            : 'تم نشر الفعالية.');
        await load();
      }
    } catch (e) {
      if (mounted) setState(() => message = 'تعذر النشر: $e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> manageAdmin({required bool enabled, required String email, required String role}) async {
    final client = CloudService.client;
    if (client == null || !CloudService.isOwner) return;
    final normalized = email.trim().toLowerCase();
    if (!CloudService.isValidEmail(normalized)) {
      setState(() => message = 'أدخل بريدًا إلكترونيًا صحيحًا.');
      return;
    }
    setState(() { saving = true; message = ''; });
    try {
      final result = await client.rpc('admin_manage_admin_email', params: {
        'p_email': normalized,
        'p_role': role,
        'p_enabled': enabled,
      });
      final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      if (data['ok'] != true) {
        setState(() => message = data['code'] == 'last_owner' ? 'لا يمكن إزالة آخر مالك.' : 'تعذر تحديث صلاحية هذا البريد.');
      } else {
        adminEmail.clear();
        setState(() => message = enabled ? 'تم اعتماد البريد.' : 'تم إلغاء الصلاحية.');
        await load();
      }
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر تحديث قائمة المشرفين.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> setSeasonEventPublished(String kind, Map<String, dynamic> row, bool published) async {
    final client = CloudService.client;
    if (client == null || !isAdmin) return;
    try {
      final result = await client.rpc('admin_set_published', params: {
        'p_kind': kind,
        'p_id': row['id'].toString(),
        'p_published': published,
      });
      final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      if (data['ok'] != true) throw StateError('${data['code'] ?? 'رفض العملية'}');
      if (mounted) setState(() => message = published ? 'تم نشر المحتوى.' : 'تم إيقاف نشر المحتوى.');
      await load();
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر تغيير حالة النشر. تحقق من صلاحيات قاعدة البيانات.');
    }
  }

  Future<void> configureSeasonRewards(Map<String, dynamic> season) async {
    final seasonId = season['id']?.toString();
    if (seasonId == null || seasonId.isEmpty) return;
    if (season['is_published'] == true || season['finalized_at'] != null) {
      setState(() => message = 'أوقف نشر الموسم أولًا قبل تعديل مكافآته.');
      return;
    }

    const bands = <(String, String, int, int)>[
      ('rank_1', 'المركز الأول', 1, 1),
      ('rank_2_3', 'المركزان الثاني والثالث', 2, 3),
      ('rank_4_10', 'المراكز من 4 إلى 10', 4, 10),
      ('rank_11_50', 'المراكز من 11 إلى 50', 11, 50),
      ('rank_51_100', 'المراكز من 51 إلى 100', 51, 100),
    ];
    final coins = [500, 300, 150, 50, 20]
        .map((value) => TextEditingController(text: '$value')).toList();
    final xp = [1000, 650, 300, 120, 50]
        .map((value) => TextEditingController(text: '$value')).toList();
    var dialogBusy = false;
    String dialogError = '';
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text('مكافآت ${season['title'] ?? 'الموسم'}'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('اضبط العملات وXP لكل شريحة. يمكنك تعديلها ما دام الموسم مسودة.'),
                    const SizedBox(height: 12),
                    for (var i = 0; i < bands.length; i++) ...[
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(bands[i].$2, style: const TextStyle(fontWeight: FontWeight.w900)),
                      ),
                      Row(
                        children: [
                          Expanded(child: TextField(
                            controller: coins[i],
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'العملات'),
                          )),
                          const SizedBox(width: 8),
                          Expanded(child: TextField(
                            controller: xp[i],
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'XP'),
                          )),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (dialogError.isNotEmpty)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(dialogError, style: const TextStyle(color: LughzTheme.coral)),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: dialogBusy ? null : () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: dialogBusy ? null : () async {
                  final coinValues = coins.map((c) => int.tryParse(c.text.trim())).toList();
                  final xpValues = xp.map((c) => int.tryParse(c.text.trim())).toList();
                  final valid = coinValues.every((v) => v != null && v >= 0 && v <= 10000) &&
                      xpValues.every((v) => v != null && v >= 0 && v <= 100000);
                  if (!valid) {
                    setDialogState(() => dialogError = 'أدخل أرقامًا صحيحة غير سالبة ضمن الحدود الموضحة.');
                    return;
                  }
                  setDialogState(() { dialogBusy = true; dialogError = ''; });
                  final client = CloudService.client;
                  if (client == null) {
                    setDialogState(() { dialogBusy = false; dialogError = 'الاتصال بقاعدة البيانات غير متاح.'; });
                    return;
                  }
                  try {
                    for (var i = 0; i < bands.length; i++) {
                      final band = bands[i];
                      final raw = await client.rpc('admin_set_season_reward', params: {
                        'p_season_id': seasonId,
                        'p_reward_code': band.$1,
                        'p_title': band.$2,
                        'p_rank_from': band.$3,
                        'p_rank_to': band.$4,
                        'p_reward_coins': coinValues[i]!,
                        'p_reward_xp': xpValues[i]!,
                      });
                      final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
                      if (data['ok'] != true) {
                        throw StateError(data['code']?.toString() ?? 'reward_save_failed');
                      }
                    }
                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                    if (mounted) setState(() => message = 'تم حفظ شرائح مكافآت الموسم الخمس. يمكنك الآن نشر الموسم.');
                  } catch (error) {
                    setDialogState(() {
                      dialogBusy = false;
                      dialogError = 'تعذر حفظ المكافآت: $error. أعد المحاولة؛ الحفظ آمن عند التكرار.';
                    });
                  }
                },
                child: Text(dialogBusy ? 'جارٍ الحفظ...' : 'حفظ المكافآت'),
              ),
            ],
          ),
        ),
      );
    } finally {
      for (final controller in [...coins, ...xp]) {
        controller.dispose();
      }
    }
  }

  Future<void> finalizeSeason(Map<String, dynamic> season) async {
    final seasonId = season['id']?.toString();
    if (seasonId == null || seasonId.isEmpty) return;
    final endsAt = DateTime.tryParse(season['ends_at']?.toString() ?? '');
    if (endsAt == null || endsAt.isAfter(DateTime.now().toUtc())) {
      setState(() => message = 'لا يمكن إقفال الموسم قبل تاريخ نهايته.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('إقفال الموسم وإعلان النتائج؟'),
        content: const Text('سيحسب الخادم المراكز النهائية ومكافآت اللاعبين مرة واحدة. لا يمكن تعديل الموسم بعد الإقفال.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('إقفال وإعلان')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final client = CloudService.client;
    if (client == null) return;
    setState(() { saving = true; message = ''; });
    try {
      final raw = await client.rpc('admin_finalize_season', params: {'p_season_id': seasonId});
      final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      if (data['ok'] != true) {
        final code = data['code']?.toString();
        setState(() => message = switch (code) {
          'season_not_ended' => 'لم ينته الموسم بعد.',
          'season_rewards_missing' => 'اضبط مكافآت المراكز قبل إقفال الموسم.',
          'admin_required' => 'انتهت صلاحية المشرف.',
          _ => 'تعذر إقفال الموسم (${code ?? 'unknown'}).',
        });
      } else {
        final players = (data['players_added'] ?? data['players'] ?? 0).toString();
        setState(() => message = data['already_finalized'] == true
            ? 'سبق إقفال هذا الموسم. عدد النتائج: $players.'
            : 'تم إقفال الموسم وإعلان النتائج. عدد النتائج المضافة: $players.');
        await load();
      }
    } catch (error) {
      if (mounted) setState(() => message = 'تعذر إقفال الموسم: $error');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _statCard(String title, dynamic value, String caption, IconData icon) => Expanded(
    child: Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Icon(icon, color: LughzTheme.mint), const SizedBox(height: 7),
        Text(value?.toString() ?? '—', style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
        Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        Text(caption, style: const TextStyle(fontSize: 10, color: LughzTheme.muted)),
      ],
    ))),
  );

  Widget _adminSection(String title, String description, IconData icon) => Card(
    child: ListTile(leading: Icon(icon, color: LughzTheme.mint), title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
      subtitle: Text(description), isThreeLine: true),
  );

  String dateLabel(DateTime value) => '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (!isAdmin) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.admin_panel_settings_outlined, size: 44),
              const SizedBox(height: 12),
              const Text('لوحة الإدارة غير متاحة', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(message.isEmpty ? CloudService.adminStatusMessage : message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: loading ? null : load, icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة')),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(onRefresh: load, child: ListView(padding: const EdgeInsets.all(18), children: [
      const Text('مركز تحكم LUGHZ', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
      const Text('من هنا تدير محتوى اللعبة وتراقب نشاطها. اختر القسم، نفّذ التعديل، ثم راجع حالة النشر.', style: TextStyle(color: LughzTheme.muted)),
      const SizedBox(height: 12),
      if (overviewAvailable) ...[
        const Text('ملخص أداء اللعبة', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Row(children: [
          _statCard('اللاعبون المسجلون', overview['players'], 'إجمالي الحسابات', Icons.people_alt_outlined),
          _statCard('نشطون اليوم', overview['active_today'], 'حسب النشاط اليومي', Icons.bolt),
        ]),
        Row(children: [
          _statCard('نشطون آخر 7 أيام', overview['active_7d'], 'لاعبون مميزون', Icons.calendar_month),
          _statCard('المراحل المكتملة', overview['completions'], 'إجمالي الإنجازات', Icons.emoji_events_outlined),
        ]),
        const SizedBox(height: 8),
      ] else
        Card(child: ListTile(leading: const Icon(Icons.analytics_outlined), title: const Text('الإحصائيات غير متاحة حالياً'), subtitle: const Text('تأكد من تطبيق ترحيل قاعدة البيانات 012 وأن دالة admin_overview موجودة.'))),
      const Text('أقسام الإدارة', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
      _adminSection('العوالم والمراحل', 'إنشاء العوالم، ترتيبها، تعديل بياناتها، إضافة الألغاز وتحديد النمط والصعوبة والتلميحات والإجابات، ثم نشرها أو إخفاؤها.', Icons.public),
      if (message.isNotEmpty) Card(
        color: Theme.of(context).colorScheme.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.info_outline),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
            IconButton(tooltip: 'إعادة تحميل البيانات', onPressed: load, icon: const Icon(Icons.refresh)),
          ]),
        ),
      ),
      Card(child: ListTile(
        leading: const Icon(Icons.library_books_rounded, color: LughzTheme.mint),
        title: const Text('إدارة العوالم والمراحل'),
        subtitle: const Text('تحرير محتوى الألغاز ونشره.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminContentScreen())),
      )),
      _adminSection('المواسم والفعاليات', 'أنشئ الموسم كمسودة، اضبط مكافآت المراكز، انشره، وبعد تاريخ النهاية أقفله لإعلان النتائج وتمكين اللاعبين من استلام مكافآتهم.', Icons.event_available),
      if (isOwner) ...[
        const SizedBox(height: 12),
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('إدارة صلاحيات المشرفين', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          TextField(controller: adminEmail, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'البريد الإلكتروني المعتمد')),
          const SizedBox(height: 8),
          SegmentedButton<String>(segments: const [ButtonSegment(value: 'moderator', label: Text('مشرف')), ButtonSegment(value: 'owner', label: Text('مالك'))], selected: {adminRole}, onSelectionChanged: (value) => setState(() => adminRole = value.first)),
          const SizedBox(height: 8),
          FilledButton(onPressed: saving ? null : () => manageAdmin(enabled: true, email: adminEmail.text, role: adminRole), child: const Text('اعتماد البريد')),
          const SizedBox(height: 8),
          ...adminEmails.map((row) => ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(row['email']?.toString() ?? ''),
            subtitle: Text(row['role'] == 'owner' ? 'مالك' : 'مشرف'),
            trailing: IconButton(tooltip: 'إلغاء الصلاحية', onPressed: saving ? null : () => manageAdmin(enabled: false, email: row['email'].toString(), role: row['role'].toString()), icon: const Icon(Icons.person_remove_alt_1, color: LughzTheme.coral)),
          )),
        ]))),
      ],
      const SizedBox(height: 16),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('إنشاء محتوى موسمي', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'season', label: Text('موسم')), ButtonSegment(value: 'event', label: Text('فعالية'))],
          selected: {contentType}, onSelectionChanged: (v) => setState(() => contentType = v.first),
        ),
        const SizedBox(height: 10),
        TextField(controller: code, decoration: const InputDecoration(labelText: 'رمز فريد بالإنجليزية', hintText: 'season_2027_01')),
        TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان الموسم أو الفعالية')),
        if (contentType == 'event') TextField(controller: description, decoration: const InputDecoration(labelText: 'وصف الفعالية')),
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(onPressed: () => chooseDate(isStart: true), icon: const Icon(Icons.calendar_today), label: Text('البداية: ${dateLabel(starts)}')),
          OutlinedButton.icon(onPressed: () => chooseDate(isStart: false), icon: const Icon(Icons.event), label: Text('النهاية: ${dateLabel(ends)}')),
        ]),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: saving ? null : publish, icon: const Icon(Icons.publish), label: Text(saving ? 'جارٍ النشر...' : 'نشر المحتوى')),
      ]))),
      const SizedBox(height: 14),
      const Text('المواسم', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      ...seasons.map((s) {
        final finalized = s['finalized_at'] != null;
        final endsAt = DateTime.tryParse(s['ends_at']?.toString() ?? '');
        final canFinalize = !finalized && endsAt != null &&
            !endsAt.isAfter(DateTime.now().toUtc());
        return Card(child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            SwitchListTile(
              value: s['is_published'] == true,
              onChanged: saving || finalized ? null : (v) => setSeasonEventPublished('season', s, v),
              secondary: const Icon(Icons.workspace_premium, color: LughzTheme.gold),
              title: Text('${s['title']}'),
              subtitle: Text('${s['code']} • ${finalized ? 'مقفل ومعلن' : s['starts_at']}'),
            ),
            if (!finalized)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Wrap(spacing: 8, runSpacing: 6, children: [
                  OutlinedButton.icon(
                    onPressed: saving || s['is_published'] == true
                        ? null : () => configureSeasonRewards(s),
                    icon: const Icon(Icons.card_giftcard),
                    label: const Text('ضبط مكافآت المراكز'),
                  ),
                  if (canFinalize)
                    FilledButton.icon(
                      onPressed: saving ? null : () => finalizeSeason(s),
                      icon: const Icon(Icons.flag_circle),
                      label: const Text('إقفال وإعلان النتائج'),
                    ),
                ]),
              ),
          ]),
        ));
      }),
      const SizedBox(height: 10),
      const Text('الفعاليات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      ...events.map((e) => Card(child: SwitchListTile(value: e['is_published'] == true, onChanged: saving ? null : (v) => setSeasonEventPublished('event', e, v), secondary: const Icon(Icons.event, color: LughzTheme.violet), title: Text('${e['title']}'), subtitle: Text('${e['code']} • ${e['starts_at']}')))),
    ]));
  }
}
