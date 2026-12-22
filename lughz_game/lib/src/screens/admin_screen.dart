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
          .select('id,code,title,starts_at,ends_at,is_published')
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
        setState(() => message = contentType == 'season' ? 'تم نشر الموسم.' : 'تم نشر الفعالية.');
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
      _adminSection('المواسم والفعاليات', 'إنشاء محتوى بوقت بداية ونهاية، ثم تشغيله أو إيقاف ظهوره للاعبين من قائمة العناصر بالأسفل.', Icons.event_available),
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
      ...seasons.map((s) => Card(child: SwitchListTile(value: s['is_published'] == true, onChanged: saving ? null : (v) => setSeasonEventPublished('season', s, v), secondary: const Icon(Icons.workspace_premium, color: LughzTheme.gold), title: Text('${s['title']}'), subtitle: Text('${s['code']} • ${s['starts_at']}')))),
      const SizedBox(height: 10),
      const Text('الفعاليات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      ...events.map((e) => Card(child: SwitchListTile(value: e['is_published'] == true, onChanged: saving ? null : (v) => setSeasonEventPublished('event', e, v), secondary: const Icon(Icons.event, color: LughzTheme.violet), title: Text('${e['title']}'), subtitle: Text('${e['code']} • ${e['starts_at']}')))),
    ]));
  }
}
