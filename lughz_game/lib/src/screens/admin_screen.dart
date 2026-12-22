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
      const Text('إدارة LUGHZ', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
      const Text('إدارة محتوى اللعبة والمواسم والفعاليات.', style: TextStyle(color: LughzTheme.muted)),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
        Text('دليل لوحة المشرف', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
        SizedBox(height: 10),
        _AdminGuideLine(icon: Icons.public, title: 'العوالم والمراحل', description: 'إضافة العوالم وتعديل بياناتها، ثم إنشاء المراحل واختيار نمط اللغز والسؤال والإجابات والتلميحات. النشر يجعل المحتوى متاحاً للاعبين بحسب شروط الفتح.'),
        _AdminGuideLine(icon: Icons.event, title: 'المواسم والفعاليات', description: 'إنشاء موسم أو فعالية برمز فريد وتحديد تاريخ البداية والنهاية، ثم نشرها لتظهر ضمن محتوى اللعبة خلال المدة المحددة.'),
        _AdminGuideLine(icon: Icons.admin_panel_settings, title: 'صلاحيات المشرفين', description: 'هذا القسم للمالك فقط. اعتماد بريد يضيف صلاحية إدارية، وإلغاؤها يمنع الحساب من استخدام أدوات الإدارة.'),
        _AdminGuideLine(icon: Icons.sync, title: 'التحديث', description: 'اسحب الصفحة للأسفل أو استخدم إعادة المحاولة لجلب أحدث البيانات من قاعدة البيانات. ظهور رسالة خطأ يعني أن العملية لم تكتمل.'),
      ]))),
      const SizedBox(height: 12),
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
      ...seasons.map((s) => Card(child: ListTile(leading: const Icon(Icons.workspace_premium, color: LughzTheme.gold), title: Text('${s['title']}'), subtitle: Text('${s['code']} • ${s['starts_at']}')))),
      const SizedBox(height: 10),
      const Text('الفعاليات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      ...events.map((e) => Card(child: ListTile(leading: const Icon(Icons.event, color: LughzTheme.violet), title: Text('${e['title']}'), subtitle: Text('${e['code']} • ${e['starts_at']}')))),
    ]));
  }
}

class _AdminGuideLine extends StatelessWidget {
  const _AdminGuideLine({required this.icon, required this.title, required this.description});
  final IconData icon;
  final String title;
  final String description;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(top: 10), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, color: LughzTheme.mint, size: 21), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 3), Text(description, style: const TextStyle(color: LughzTheme.muted, height: 1.45, fontSize: 12))]))]));
}
