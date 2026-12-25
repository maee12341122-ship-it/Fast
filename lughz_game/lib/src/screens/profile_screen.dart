import 'package:flutter/material.dart';
import '../content.dart';
import '../services/cloud_service.dart';
import '../services/progress_service.dart';
import '../services/sync_service.dart';
import '../services/level_session_service.dart';
import '../theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.initialCreateAccount = false});
  final bool initialCreateAccount;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _progress = ProgressService();
  final _email = TextEditingController();
  final _otp = TextEditingController();
  final _name = TextEditingController();
  bool _awaitingCode = false;
  bool _createAccount = false;
  bool _busy = false;
  String _message = '';
  int _coins = 0;
  int _xp = 0;
  int _stars = 0;
  int _completed = 0;
  Set<String> _achievements = {};
  String _displayName = 'لاعب';
  int _rank = 0;
  int _competitionPoints = 0;
  String _league = 'bronze';

  @override
  void initState() {
    super.initState();
    _createAccount = widget.initialCreateAccount;
    CloudService.authRevisionNotifier.addListener(_authChanged);
    CloudService.progressRevisionNotifier.addListener(_progressChanged);
    load();
  }

  void _authChanged() {
    if (mounted) load();
  }

  void _progressChanged() {
    if (mounted) load();
  }

  @override
  void dispose() {
    CloudService.authRevisionNotifier.removeListener(_authChanged);
    CloudService.progressRevisionNotifier.removeListener(_progressChanged);
    _email.dispose();
    _otp.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final values = await Future.wait<dynamic>([
      _progress.coins(),
      _progress.xp(),
      _progress.stars(),
      _progress.completed(),
      _progress.achievements(),
    ]);
    var name = 'لاعب';
    var rank = 0;
    var points = 0;
    var league = 'bronze';
    final client = CloudService.client;
    final user = CloudService.currentUser;
    if (client != null && user != null) {
      try {
        final profile = await client
            .from('profiles')
            .select('display_name')
            .eq('id', user.id)
            .maybeSingle();
        name = (profile?['display_name'] as String?)?.trim().isNotEmpty == true
            ? profile!['display_name'] as String
            : (user.email?.split('@').first ?? 'لاعب');
      } catch (_) {}
      try {
        final row = await client
            .from('leaderboard_global')
            .select('competition_rank,competition_points,league')
            .eq('player_id', user.id)
            .maybeSingle();
        if (row != null) {
          rank = (row['competition_rank'] as num?)?.toInt() ?? 0;
          points = (row['competition_points'] as num?)?.toInt() ?? 0;
          league = row['league'] as String? ?? 'bronze';
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _coins = values[0] as int;
      _xp = values[1] as int;
      _stars = values[2] as int;
      _completed = (values[3] as Set<String>).length;
      _achievements = values[4] as Set<String>;
      _displayName = name;
      _rank = rank;
      _competitionPoints = points;
      _league = league;
      if (user != null) _name.text = name;
    });
  }

  Future<void> _sendCode() async {
    if (!CloudService.configured || !CloudService.initialized) {
      setState(() => _message = 'تسجيل الدخول غير متاح الآن. يمكنك مواصلة اللعب كضيف.');
      return;
    }
    if (!CloudService.isValidEmail(_email.text)) {
      setState(() => _message = 'أدخل بريدًا إلكترونيًا صحيحًا.');
      return;
    }
    setState(() { _busy = true; _message = ''; });
    try {
      await CloudService.sendEmailCode(
        _email.text,
        shouldCreateUser: _createAccount,
      );
      if (!mounted) return;
      setState(() { _awaitingCode = true; _message = 'أرسلنا رمز الدخول إلى بريدك.'; });
    } catch (error) {
      if (mounted) setState(() => _message = 'تعذر إكمال العملية الآن. تحقق من البريد أو الرمز وحاول مجددًا.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyCode() async {
    if (!RegExp(r'^\d{6,8}$').hasMatch(_otp.text.trim())) {
      setState(() => _message = 'أدخل الرمز المكوّن من 6 إلى 8 أرقام.');
      return;
    }
    setState(() { _busy = true; _message = ''; });
    try {
      await CloudService.verifyEmailCode(_email.text, _otp.text);
      await CloudService.refreshAdminStatus();

      // Merge this device's guest progress without deleting its backup, then
      // recover the cloud session if it is newer than the local draft.
      var recoveredStages = 0;
      try {
        recoveredStages = await _progress.restoreGuestProgressToAccount();
        await LevelSessionService.instance.mergeGuestSessionToAccount();
        await LevelSessionService.instance.restoreCloudSession();
      } catch (error, stack) {
        debugPrint('ACCOUNT RECOVERY DEFERRED: $error');
        debugPrintStack(stackTrace: stack);
      }
      try {
        await SyncService().syncPending().timeout(const Duration(seconds: 12));
      } catch (_) {
        // The local recovery batch remains queued and is retried on reconnect.
      }
      if (!mounted) return;
      setState(() {
        _awaitingCode = false;
        _otp.clear();
        _message = recoveredStages > 0
            ? 'أهلًا بك! دمجنا $recoveredStages مرحلة من هذا الجهاز. المراحل القابلة للتحقق ستُحفظ في حسابك، واحتفظنا بنسخة الجهاز الأصلية.'
            : 'أهلًا بك! حسابك جاهز، وتمت مزامنة التقدم المتاح.';
      });
      await load();
    } catch (error) {
      if (mounted) setState(() => _message = 'تعذر إكمال العملية الآن. تحقق من البريد أو الرمز وحاول مجددًا.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveName() async {
    final client = CloudService.client;
    final user = CloudService.currentUser;
    final value = _name.text.trim();
    if (client == null || user == null || value.length < 2 || value.length > 30) {
      setState(() => _message = 'اكتب اسمًا من حرفين إلى 30 حرفًا.');
      return;
    }
    setState(() { _busy = true; _message = ''; });
    try {
      await client.from('profiles').update({'display_name': value}).eq('id', user.id);
      if (mounted) setState(() { _displayName = value; _message = 'تم تحديث اسمك.'; });
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر تحديث الاسم الآن.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.logout_rounded, color: LughzTheme.gold),
        title: const Text('هل تريد تسجيل الخروج؟'),
        content: const Text(
          'سيتم إنهاء جلسة حسابك على هذا الجهاز فقط. لن يتم حذف حسابك أو تقدمك المحفوظ.',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('تسجيل الخروج'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _message = '';
    });
    try {
      await CloudService.signOut();
      if (!mounted) return;
      setState(() {
        _awaitingCode = false;
        _email.clear();
        _otp.clear();
        _message = 'تم تسجيل الخروج. تقدمك على هذا الجهاز محفوظ.';
      });
      await load();
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر تسجيل الخروج الآن. حاول مرة أخرى.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _leagueName => switch (_league) {
    'silver' => 'الفضي',
    'gold' => 'الذهبي',
    'platinum' => 'البلاتيني',
    'diamond' => 'الماسي',
    _ => 'البرونزي',
  };

  @override
  Widget build(BuildContext context) {
    final user = CloudService.currentUser;
    final progress = (_completed / (levels.isEmpty ? 1000 : levels.length)).clamp(0.0, 1.0);
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text('حسابي', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
          const SizedBox(height: 14),
          if (user == null) _accountCard(),
          if (user == null) const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                const CircleAvatar(radius: 27, backgroundColor: LughzTheme.violet, child: Icon(Icons.person_rounded, color: Colors.white, size: 30)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_displayName, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
                  Text(user?.email ?? 'تلعب كضيف', style: const TextStyle(color: LughzTheme.muted, fontSize: 12)),
                ])),
                if (user != null) IconButton(tooltip: 'تسجيل الخروج', onPressed: _busy ? null : _signOut, icon: const Icon(Icons.logout_rounded)),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [const Icon(Icons.emoji_events_rounded, color: LughzTheme.gold), const SizedBox(width: 8), Text('الدوري $_leagueName', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)), const Spacer(), if (_rank > 0) Text('المركز #$_rank', style: const TextStyle(color: LughzTheme.mint, fontWeight: FontWeight.w900))]),
            const SizedBox(height: 6),
            Text('$_competitionPoints نقطة تنافس', style: const TextStyle(color: LughzTheme.muted)),
            const SizedBox(height: 10),
            _statRow('الخبرة', '$_xp XP', Icons.bolt),
            _statRow('النجوم', '$_stars', Icons.star),
            _statRow('العملات', '$_coins', Icons.monetization_on),
          ]))),
          const SizedBox(height: 12),
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [const Text('رحلتي', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)), const Spacer(), Text('$_completed / ${levels.length}', style: const TextStyle(color: LughzTheme.gold, fontWeight: FontWeight.w900))]),
            const SizedBox(height: 10),
            ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(value: progress, minHeight: 9, backgroundColor: LughzTheme.panel2, color: LughzTheme.mint)),
            const SizedBox(height: 7),
            const Text('أكمل المراحل واجمع النجوم لفتح إنجازات جديدة.', style: TextStyle(color: LughzTheme.muted, fontSize: 12)),
          ]))),
          const SizedBox(height: 16),
          const Text('إنجازاتي', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
          const SizedBox(height: 9),
          _achievementCard('رحلة الألغاز', 'إكمال المراحل', '🧭', ['journey_bronze', 'journey_silver', 'journey_gold']),
          _achievementCard('عين الخبير', 'حل دون تلميحات', '🎯', ['skill_bronze', 'skill_silver', 'skill_gold']),
          _achievementCard('جامع النجوم', 'إتقان المراحل', '⭐', ['stars_bronze', 'stars_silver', 'stars_gold']),
          _achievementCard('بطل المنافسة', 'الفوز في المباريات', '🏆', ['competition_first_win', 'competition_wins_10']),
          const SizedBox(height: 16),
          if (user != null) _nameCard(),
          const SizedBox(height: 16),
          const Card(child: ListTile(leading: Icon(Icons.info_outline, color: LughzTheme.mint), title: Text('عن لُغز'), subtitle: Text('لعبة ألغاز وذكاء عربية. فكّر، اكتشف، وتقدّم.'))),
        ],
      ),
    );
  }

  Widget _statRow(String label, String value, IconData icon) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(children: [Icon(icon, size: 17, color: LughzTheme.muted), const SizedBox(width: 8), Text(label, style: const TextStyle(color: LughzTheme.muted)), const Spacer(), Text(value, style: const TextStyle(fontWeight: FontWeight.w900))]),
  );

  Widget _accountCard() => Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    const Text('استرجاع الحساب أو إنشاء حساب', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
    const SizedBox(height: 5),
    const Text('لاسترجاع تقدمك السابق استخدم البريد الإلكتروني نفسه الذي سجلت به من قبل.', style: TextStyle(color: LughzTheme.muted, fontSize: 12)),
    const SizedBox(height: 10),
    Wrap(spacing: 8, children: [
      ChoiceChip(
        label: const Text('لدي حساب سابق'),
        selected: !_createAccount,
        onSelected: _busy || _awaitingCode ? null : (_) => setState(() { _createAccount = false; _message = ''; }),
      ),
      ChoiceChip(
        label: const Text('إنشاء حساب جديد'),
        selected: _createAccount,
        onSelected: _busy || _awaitingCode ? null : (_) => setState(() { _createAccount = true; _message = ''; }),
      ),
    ]),
    const SizedBox(height: 8),
    TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'البريد الإلكتروني', prefixIcon: Icon(Icons.email_outlined))),
    if (_awaitingCode) ...[
      const SizedBox(height: 8),
      TextField(controller: _otp, keyboardType: TextInputType.number, maxLength: 8, decoration: const InputDecoration(labelText: 'رمز الدخول')),
    ],
    const SizedBox(height: 8),
    FilledButton(onPressed: _busy ? null : _awaitingCode ? _verifyCode : _sendCode, child: Text(_busy ? 'جارٍ التنفيذ…' : _awaitingCode ? 'تأكيد الرمز' : _createAccount ? 'إنشاء الحساب وإرسال الرمز' : 'استرجاع الحساب وإرسال الرمز')),
    if (_message.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_message, style: const TextStyle(color: LughzTheme.gold, fontSize: 12))),
  ])));

  Widget _nameCard() => Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    const Text('اسم اللاعب', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
    const SizedBox(height: 8),
    TextField(controller: _name, maxLength: 30, decoration: const InputDecoration(labelText: 'الاسم الذي يظهر للمنافسين')),
    FilledButton(onPressed: _busy ? null : _saveName, child: const Text('حفظ الاسم')),
    if (_message.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_message, style: const TextStyle(color: LughzTheme.gold, fontSize: 12))),
  ])));

  Widget _achievementCard(String title, String detail, String emoji, List<String> tiers) {
    const labels = ['برونزي', 'فضي', 'ذهبي'];
    var highest = -1;
    for (var i = 0; i < tiers.length; i++) {
      if (_achievements.contains(tiers[i])) highest = i;
    }
    if (tiers.first == 'competition_first_win' && _achievements.contains(tiers.first)) highest = 0;
    if (tiers.first == 'competition_first_win' && _achievements.contains(tiers.last)) highest = 1;
    return Card(child: ListTile(
      leading: CircleAvatar(backgroundColor: highest >= 0 ? LughzTheme.gold.withOpacity(.16) : LughzTheme.panel2, child: Text(highest >= 0 ? emoji : '🔒')),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
      subtitle: Text('$detail • ${highest >= 0 ? labels[highest.clamp(0, 2)] : 'لم يُفتح بعد'}', style: const TextStyle(color: LughzTheme.muted, fontSize: 12)),
      trailing: Icon(highest >= 0 ? Icons.check_circle : Icons.lock_outline, color: highest >= 0 ? LughzTheme.mint : LughzTheme.muted),
    ));
  }
}
