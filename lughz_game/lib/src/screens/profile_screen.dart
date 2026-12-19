import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/cloud_service.dart';
import '../services/progress_service.dart';
import '../services/sync_service.dart';
import '../theme.dart';
import 'admin_login_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _service = ProgressService();
  final _email = TextEditingController();
  final _otp = TextEditingController();
  final _displayName = TextEditingController();
  int coins = 30;
  int xp = 0;
  int stars = 0;
  int streak = 0;
  Set<String> completed = {};
  Set<String> achievementIds = {};
  int hintsUsed = 0;
  bool awaitingCode = false;
  bool busy = false;
  String status = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _email.dispose();
    _otp.dispose();
    _displayName.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final values = await Future.wait([
      _service.coins(),
      _service.completed(),
      _service.hintsUsed(),
      _service.xp(),
      _service.stars(),
      _service.streak(),
      _service.achievements(),
    ]);
    String? cloudName;
    final client = CloudService.client;
    final user = CloudService.currentUser;
    if (client != null && user != null) {
      try {
        final row = await client
            .from('profiles')
            .select('display_name')
            .eq('id', user.id)
            .maybeSingle();
        cloudName = row?['display_name'] as String?;
      } catch (_) {
        /* Local profile remains available if cloud profile is unavailable. */
      }
    }
    if (!mounted) return;
    if (user == null) {
      _displayName.clear();
    } else if (cloudName != null && cloudName.trim().isNotEmpty) {
      _displayName.text = cloudName;
    }
    setState(() {
      coins = values[0] as int;
      completed = values[1] as Set<String>;
      hintsUsed = values[2] as int;
      xp = values[3] as int;
      stars = values[4] as int;
      streak = values[5] as int;
      achievementIds = values[6] as Set<String>;
    });
  }

  Future<void> _sendCode() async {
    if (!CloudService.configured) {
      setState(() => status =
          'الاتصال السحابي غير مهيأ. اللعب الأوفلاين متاح بالكامل للمراحل الموجودة.');
      return;
    }
    if (!_email.text.contains('@')) {
      setState(() => status = 'أدخل بريداً إلكترونياً صحيحاً.');
      return;
    }
    setState(() {
      busy = true;
      status = '';
    });
    try {
      await CloudService.sendEmailCode(_email.text);
      if (!mounted) return;
      setState(() {
        awaitingCode = true;
        status =
            'أرسلنا رمز تحقق إلى بريدك. افحص صندوق الوارد والرسائل غير المرغوبة.';
      });
    } catch (e) {
      if (mounted) setState(() => status = 'تعذر إرسال الرمز: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _verifyCode() async {
    if (_otp.text.trim().length < 6) {
      setState(() => status = 'أدخل رمز التحقق المكوّن من 6 أرقام.');
      return;
    }
    setState(() {
      busy = true;
      status = '';
    });
    try {
      await CloudService.verifyEmailCode(_email.text, _otp.text);
      final sent = await SyncService().syncPending();
      if (!mounted) return;
      setState(() {
        status = 'تم تسجيل الدخول. تمت مزامنة $sent مرحلة معلقة.';
        awaitingCode = false;
      });
      await load();
    } catch (e) {
      if (mounted) setState(() => status = 'تعذر التحقق من الرمز: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _sync() async {
    if (CloudService.currentUser == null) {
      setState(() => status = 'سجل الدخول أولاً لتفعيل المزامنة.');
      return;
    }
    setState(() {
      busy = true;
      status = '';
    });
    try {
      final count = await SyncService().syncPending();
      if (mounted)
        setState(() => status =
            'اكتملت محاولة المزامنة. تم إرسال $count عملية جديدة ومعالجة العمليات المقبولة.');
    } catch (e) {
      if (mounted) setState(() => status = 'تعذرت المزامنة: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _showLeaderboard() async {
    setState(() {
      busy = true;
      status = '';
    });
    try {
      final rows = await SyncService().globalLeaderboard();
      if (!mounted) return;
      await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('الترتيب العالمي'),
                content: SizedBox(
                    width: 360,
                    child: rows.isEmpty
                        ? const Text(
                            'لا توجد بيانات ترتيب حالياً. تأكد من تنفيذ ترحيل Supabase وتسجيل الدخول.')
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: rows.length,
                            separatorBuilder: (_, __) => const Divider(),
                            itemBuilder: (context, i) {
                              final row = rows[i];
                              return ListTile(
                                  dense: true,
                                  leading:
                                      CircleAvatar(child: Text('${i + 1}')),
                                  title:
                                      Text('${row['display_name'] ?? 'لاعب'}'),
                                  trailing: Text('${row['xp'] ?? 0} XP'));
                            })),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('إغلاق'))
                ],
              ));
    } catch (e) {
      if (mounted) setState(() => status = 'الترتيب غير متاح حالياً: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _saveDisplayName() async {
    final client = CloudService.client;
    final user = CloudService.currentUser;
    final value = _displayName.text.trim();
    if (client == null || user == null) return;
    if (value.length < 2 || value.length > 30) {
      setState(() => status = 'الاسم يجب أن يكون بين حرفين و30 حرفاً.');
      return;
    }
    setState(() {
      busy = true;
      status = '';
    });
    try {
      await client
          .from('profiles')
          .update({'display_name': value}).eq('id', user.id);
      if (mounted) setState(() => status = 'تم تحديث اسم اللاعب.');
    } catch (e) {
      if (mounted) setState(() => status = 'تعذر تحديث الاسم: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _signOut() async {
    await CloudService.signOut();
    _displayName.clear();
    if (mounted)
      setState(
          () => status = 'تم تسجيل الخروج. تقدمك المحلي محفوظ على هذا الجهاز.');
  }

  @override
  Widget build(BuildContext context) {
    final user = CloudService.currentUser;
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('ملفي',
              style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
                color: LughzTheme.panel,
                borderRadius: BorderRadius.circular(25),
                border: Border.all(color: LughzTheme.mint.withOpacity(.16))),
            child: Column(children: [
              const CircleAvatar(
                  radius: 38,
                  backgroundColor: Color(0xFF315B58),
                  child: Icon(Icons.psychology_alt,
                      size: 42, color: LughzTheme.mint)),
              const SizedBox(height: 12),
              Text(
                  _displayName.text.trim().isNotEmpty
                      ? _displayName.text.trim()
                      : user?.email ?? 'مستكشف جديد',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w900)),
              const Text('رحلتك تصنع قصتك',
                  style: TextStyle(color: LughzTheme.muted)),
              const SizedBox(height: 20),
              Wrap(
                  alignment: WrapAlignment.spaceAround,
                  runSpacing: 18,
                  children: [
                    _stat('${completed.length}', 'مراحل'),
                    _stat('$coins', 'عملات'),
                    _stat('$xp', 'خبرة XP'),
                    _stat('$stars', 'نجوم'),
                    _stat('$streak', 'أيام متتالية'),
                    _stat('$hintsUsed', 'تلميحات'),
                  ]),
            ]),
          ),
          const SizedBox(height: 20),
          const Text('الحساب والمزامنة',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Card(
              child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Icon(
                        CloudService.configured
                            ? Icons.cloud_done
                            : Icons.cloud_off,
                        color: CloudService.configured
                            ? LughzTheme.mint
                            : LughzTheme.gold),
                    const SizedBox(width: 9),
                    Expanded(
                        child: Text(
                            CloudService.configured
                                ? 'Supabase مهيأ'
                                : 'وضع أوفلاين - لم يتم تمرير مفاتيح Supabase',
                            style:
                                const TextStyle(fontWeight: FontWeight.bold))),
                  ]),
                  const SizedBox(height: 12),
                  if (user != null) ...[
                    Text('متصل بالحساب: ${user.email ?? user.id}',
                        style: const TextStyle(
                            color: LughzTheme.muted, fontSize: 12)),
                    const SizedBox(height: 10),
                    TextField(
                        controller: _displayName,
                        maxLength: 30,
                        decoration: const InputDecoration(
                            labelText: 'اسم اللاعب الظاهر في الترتيب')),
                    OutlinedButton(
                        onPressed: busy ? null : _saveDisplayName,
                        child: const Text('حفظ الاسم')),
                    const SizedBox(height: 6),
                    Row(children: [
                      Expanded(
                          child: SelectableText('معرّف اللاعب: ${user.id}',
                              style: const TextStyle(
                                  color: LughzTheme.muted, fontSize: 10))),
                      IconButton(
                          tooltip: 'نسخ المعرّف',
                          onPressed: () async {
                            await Clipboard.setData(
                                ClipboardData(text: user.id));
                            if (mounted)
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('تم نسخ معرّف اللاعب.')));
                          },
                          icon: const Icon(Icons.copy, size: 18)),
                    ]),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                        onPressed: busy ? null : _sync,
                        icon: const Icon(Icons.sync),
                        label: const Text('مزامنة التقدم الآن')),
                    TextButton(
                        onPressed: _showLeaderboard,
                        child: const Text('عرض الترتيب العالمي')),
                    TextButton(
                        onPressed: _signOut, child: const Text('تسجيل الخروج')),
                  ] else ...[
                    TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                            labelText: 'البريد الإلكتروني',
                            prefixIcon: Icon(Icons.email_outlined))),
                    if (awaitingCode) ...[
                      const SizedBox(height: 10),
                      TextField(
                          controller: _otp,
                          keyboardType: TextInputType.number,
                          maxLength: 8,
                          decoration: const InputDecoration(
                              labelText: 'رمز التحقق',
                              prefixIcon: Icon(Icons.verified_user_outlined))),
                    ],
                    const SizedBox(height: 10),
                    FilledButton(
                        onPressed: busy || !CloudService.configured
                            ? null
                            : awaitingCode
                                ? _verifyCode
                                : _sendCode,
                        child: Text(busy
                            ? 'جارٍ التنفيذ...'
                            : awaitingCode
                                ? 'تأكيد الرمز ومزامنة التقدم'
                                : 'إرسال رمز الدخول')),
                  ],
                  if (status.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(status,
                        style: const TextStyle(
                            color: LughzTheme.gold, fontSize: 12, height: 1.5)),
                  ],
                  if (busy)
                    const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: LinearProgressIndicator()),
                ]),
          )),
          const SizedBox(height: 18),
          const Text('إنجازاتك',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 9),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _achievement('أول خطوة', 'حل أول مرحلة', '🚀',
                achievementIds.contains('first_step')),
            _achievement('مستكشف', 'أكمل 10 مراحل', '🧭',
                achievementIds.contains('explorer_10')),
            _achievement('جامع النجوم', 'اجمع 15 نجمة', '⭐',
                achievementIds.contains('star_collector')),
            _achievement('تركيز', 'حل مرحلة دون تلميح', '🎯',
                achievementIds.contains('no_hint')),
            _achievement('مواظب', 'حافظ على سلسلة 3 أيام', '🔥',
                achievementIds.contains('streak_3')),
            _achievement('عبقري', 'أكمل 50 مرحلة', '🧠',
                achievementIds.contains('master_50')),
          ]),
          const SizedBox(height: 18),
          const Text('إعدادات ومعلومات',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          Card(
              child: ListTile(
            leading: const Icon(Icons.admin_panel_settings_outlined,
                color: LughzTheme.gold),
            title: const Text('دخول المشرف'),
            subtitle:
                const Text('لإدارة المواسم والفعاليات. للحسابات المخولة فقط.'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const AdminLoginScreen())),
          )),
          const Card(
              child: ListTile(
                  leading: Icon(Icons.wifi_off),
                  title: Text('اللعب دون إنترنت'),
                  subtitle: Text(
                      'تُحفظ المراحل والعملات محلياً، وتُرسل نتائج الحل إلى السحابة عند عودة الاتصال وتسجيل الدخول.'))),
          const Card(
              child: ListTile(
                  leading: Icon(Icons.shield_outlined),
                  title: Text('حماية النتائج'),
                  subtitle: Text(
                      'الخادم يتحقق من الإجابات والمكافآت عند تنفيذ ترحيلات الأمان في Supabase.'))),
          const Card(
              child: ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('عن لُغز'),
                  subtitle:
                      Text('لعبة ألغاز وذكاء عربية - الإصدار التطويري 2.0'))),
        ],
      ),
    );
  }

  Widget _stat(String value, String label) => SizedBox(
      width: 95,
      child: Column(children: [
        Text(value,
            style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: LughzTheme.gold)),
        Text(label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: LughzTheme.muted, fontSize: 11)),
      ]));

  Widget _achievement(
          String title, String description, String emoji, bool unlocked) =>
      Container(
        width: 150,
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color:
              unlocked ? LughzTheme.violet.withOpacity(.16) : LughzTheme.panel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color:
                  unlocked ? LughzTheme.gold.withOpacity(.5) : Colors.white10),
        ),
        child: Row(children: [
          Text(unlocked ? emoji : '🔒', style: const TextStyle(fontSize: 24)),
          const SizedBox(width: 8),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title,
                    style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: unlocked ? Colors.white : LughzTheme.muted)),
                Text(description,
                    style:
                        const TextStyle(fontSize: 10, color: LughzTheme.muted)),
              ])),
        ]),
      );
}
