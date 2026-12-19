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
  Map<String, dynamic> overview = {};
  final code = TextEditingController();
  final title = TextEditingController();
  final description = TextEditingController();
  DateTime starts = DateTime.now();
  DateTime ends = DateTime.now().add(const Duration(days: 30));
  String contentType = 'season';

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    code.dispose();
    title.dispose();
    description.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final client = CloudService.client;
    final user = CloudService.currentUser;
    if (client == null || user == null) {
      if (mounted)
        setState(() {
          loading = false;
          message =
              'سجّل الدخول أولاً باستخدام البريد المعتمد لدى إدارة اللعبة.';
        });
      return;
    }
    setState(() {
      loading = true;
      message = '';
    });
    try {
      final admin = await CloudService.refreshAdminStatus();
      if (!admin) {
        if (mounted)
          setState(() {
            isAdmin = false;
            loading = false;
          });
        return;
      }
      final values = await Future.wait([
        client
            .from('seasons')
            .select('id,code,title,starts_at,ends_at,is_published')
            .order('starts_at', ascending: false),
        client
            .from('game_events')
            .select(
                'id,code,title,description,starts_at,ends_at,event_type,is_published')
            .order('starts_at', ascending: false),
      ]);
      Map<String, dynamic> stats = {};
      try {
        final raw = await client.rpc('admin_overview');
        if (raw is Map) stats = Map<String, dynamic>.from(raw);
      } catch (_) {
        // Older databases may not have admin_overview yet; the rest still works.
      }
      if (!mounted) return;
      setState(() {
        overview = stats;
        isAdmin = true;
        seasons = (values[0] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        events = (values[1] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      });
    } catch (e) {
      if (mounted)
        setState(() => message =
            'تعذر تحميل لوحة الإدارة. تأكد من تنفيذ ترحيل قاعدة البيانات.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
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
    if (code.text.trim().length < 2 ||
        title.text.trim().length < 3 ||
        !ends.isAfter(starts)) {
      setState(
          () => message = 'أكمل الرمز والعنوان واختر تاريخ نهاية بعد البداية.');
      return;
    }
    setState(() {
      saving = true;
      message = '';
    });
    try {
      final result = contentType == 'season'
          ? await client.rpc('admin_create_season', params: {
              'p_code': code.text.trim(),
              'p_title': title.text.trim(),
              'p_starts_at': starts.toUtc().toIso8601String(),
              'p_ends_at': ends.toUtc().toIso8601String(),
            })
          : await client.rpc('admin_create_event', params: {
              'p_code': code.text.trim(),
              'p_title': title.text.trim(),
              'p_description': description.text.trim(),
              'p_starts_at': starts.toUtc().toIso8601String(),
              'p_ends_at': ends.toUtc().toIso8601String(),
              'p_event_type': 'challenge',
            });
      if (!mounted) return;
      final data = result is Map
          ? Map<String, dynamic>.from(result)
          : <String, dynamic>{};
      if (data['ok'] != true) {
        setState(() => message = data['code'] == 'duplicate_code'
            ? 'هذا الرمز مستخدم من قبل.'
            : 'رفض الخادم العملية: ${data['code'] ?? 'unknown'}');
      } else {
        code.clear();
        title.clear();
        description.clear();
        setState(() => message =
            contentType == 'season' ? 'تم نشر الموسم.' : 'تم نشر الفعالية.');
        await load();
      }
    } catch (e) {
      if (mounted) setState(() => message = 'تعذر نشر المحتوى. راجع البيانات والاتصال وحاول مجدداً.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> setPublished(String kind, dynamic id, bool value) async {
    final client = CloudService.client;
    if (client == null || !isAdmin) return;
    try {
      final result = await client.rpc('admin_set_published', params: {
        'p_kind': kind,
        'p_id': id,
        'p_published': value,
      });
      final data = result is Map
          ? Map<String, dynamic>.from(result)
          : <String, dynamic>{};
      if (!mounted) return;
      if (data['ok'] != true) {
        setState(
            () => message = 'رفض الخادم العملية: ${data['code'] ?? 'unknown'}');
      } else {
        await load();
      }
    } catch (e) {
      if (mounted) setState(() => message = 'تعذر تحديث حالة النشر. حاول مجدداً.');
    }
  }

  Widget statTile(String label, String key, IconData icon) {
    return SizedBox(
      width: 150,
      child: Card(
          child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Icon(icon, color: LughzTheme.mint),
          const SizedBox(height: 6),
          Text('${overview[key] ?? '-'}',
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          Text(label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: LughzTheme.muted, fontSize: 12)),
        ]),
      )),
    );
  }

  String dateLabel(DateTime value) =>
      '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (!isAdmin)
      return ListView(padding: const EdgeInsets.all(22), children: [
        const Icon(Icons.admin_panel_settings_outlined,
            size: 64, color: LughzTheme.gold),
        const SizedBox(height: 12),
        const Text('لوحة إدارة LUGHZ',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Text(
            message.isEmpty
                ? 'هذا الحساب غير مخوّل. يجب أن يكون بريده مضافاً إلى قائمة المشرفين في قاعدة البيانات ومؤكداً عبر رمز الدخول.'
                : message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: LughzTheme.muted, height: 1.6)),
        const SizedBox(height: 16),
        OutlinedButton.icon(
            onPressed: load,
            icon: const Icon(Icons.refresh),
            label: const Text('إعادة التحقق')),
      ]);

    return RefreshIndicator(
        onRefresh: load,
        child: ListView(padding: const EdgeInsets.all(18), children: [
          const Text('إدارة LUGHZ',
              style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
          Text('مسجل كمشرف: ${CloudService.currentUser?.email ?? ''}',
              style: const TextStyle(color: LughzTheme.muted)),
          const SizedBox(height: 14),
          Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                statTile('إجمالي اللاعبين', 'players', Icons.groups),
                statTile('نشطون اليوم', 'active_today', Icons.today),
                statTile('نشطون آخر 7 أيام', 'active_7d', Icons.date_range),
                statTile('مراحل مكتملة', 'completions', Icons.flag),
              ]),
          const SizedBox(height: 16),
          Card(
            child: Column(children: [
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0x223DD9C5), child: Icon(Icons.public, color: LughzTheme.mint)),
                title: const Text('إدارة العوالم والمراحل', style: TextStyle(fontWeight: FontWeight.w900)),
                subtitle: const Text('إضافة وتعديل ونشر المحتوى مباشرة دون تحديث التطبيق.'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminContentScreen())),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('إنشاء محتوى موسمي',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 10),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(value: 'season', label: Text('موسم')),
                            ButtonSegment(value: 'event', label: Text('فعالية'))
                          ],
                          selected: {contentType},
                          onSelectionChanged: (v) =>
                              setState(() => contentType = v.first),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                            controller: code,
                            decoration: const InputDecoration(
                                labelText: 'رمز فريد بالإنجليزية',
                                hintText: 'season_2027_01')),
                        TextField(
                            controller: title,
                            decoration: const InputDecoration(
                                labelText: 'عنوان الموسم أو الفعالية')),
                        if (contentType == 'event')
                          TextField(
                              controller: description,
                              decoration: const InputDecoration(
                                  labelText: 'وصف الفعالية')),
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, children: [
                          OutlinedButton.icon(
                              onPressed: () => chooseDate(isStart: true),
                              icon: const Icon(Icons.calendar_today),
                              label: Text('البداية: ${dateLabel(starts)}')),
                          OutlinedButton.icon(
                              onPressed: () => chooseDate(isStart: false),
                              icon: const Icon(Icons.event),
                              label: Text('النهاية: ${dateLabel(ends)}')),
                        ]),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                            onPressed: saving ? null : publish,
                            icon: const Icon(Icons.publish),
                            label:
                                Text(saving ? 'جارٍ النشر...' : 'نشر المحتوى')),
                        if (message.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(message,
                                  style:
                                      const TextStyle(color: LughzTheme.gold))),
                      ]))),
          const SizedBox(height: 14),
          const Text('المواسم',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          ...seasons.map((s) => Card(
              child: ListTile(
                  leading: const Icon(Icons.workspace_premium,
                      color: LughzTheme.gold),
                  title: Text('${s['title']}'),
                  subtitle: Text('${s['code']} • ${s['starts_at']}'),
                  trailing: Switch(
                      value: s['is_published'] == true,
                      onChanged: (v) => setPublished('season', s['id'], v))))),
          const SizedBox(height: 10),
          const Text('الفعاليات',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          ...events.map((e) => Card(
              child: ListTile(
                  leading: const Icon(Icons.event, color: LughzTheme.violet),
                  title: Text('${e['title']}'),
                  subtitle: Text('${e['code']} • ${e['starts_at']}'),
                  trailing: Switch(
                      value: e['is_published'] == true,
                      onChanged: (v) => setPublished('event', e['id'], v))))),
        ]));
  }
}
