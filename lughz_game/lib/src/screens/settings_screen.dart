import 'package:flutter/material.dart';
import '../services/first_run_service.dart';
import '../services/game_settings_service.dart';
import '../services/rewarded_hint_ads.dart';
import '../theme.dart';
import 'profile_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _resettingTutorial = false;

  @override
  void initState() {
    super.initState();
    GameSettingsService.load();
  }

  Future<void> _replayTutorials() async {
    setState(() => _resettingTutorial = true);
    await FirstRunService.replayAllTutorials();
    if (!mounted) return;
    setState(() => _resettingTutorial = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تمت إعادة تفعيل شروح أنماط الألغاز العشرين. سيظهر كل شرح عند تجربة نمطه مجدداً.'),
      ),
    );
  }

  Future<void> _openPrivacyOptions() async {
    await RewardedHintAds.showPrivacyOptions();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم فتح خيارات الخصوصية المتاحة على هذا الجهاز.')),
    );
  }

  void _showAbout() {
    showAboutDialog(
      context: context,
      applicationName: 'لُغز',
      applicationVersion: '2.8.0',
      applicationLegalese: 'لعبة ألغاز عربية للتفكير والملاحظة والمنطق.',
      children: const [
        SizedBox(height: 8),
        Text('يمكنك اللعب دون حساب. تسجيل الدخول يتيح حفظ تقدمك ومزامنته والمشاركة في التنافس والمهام المتصلة.'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          _section('تجربة اللعب'),
          Card(
            child: Column(
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: GameSettingsService.soundEnabled,
                  builder: (context, value, _) => SwitchListTile.adaptive(
                    secondary: const Icon(Icons.volume_up_outlined, color: LughzTheme.mint),
                    title: const Text('الأصوات'),
                    subtitle: const Text('أصوات النقر والتفاعل داخل اللعبة'),
                    value: value,
                    onChanged: GameSettingsService.setSound,
                  ),
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                ValueListenableBuilder<bool>(
                  valueListenable: GameSettingsService.vibrationEnabled,
                  builder: (context, value, _) => SwitchListTile.adaptive(
                    secondary: const Icon(Icons.vibration_outlined, color: LughzTheme.mint),
                    title: const Text('الاهتزاز'),
                    subtitle: const Text('اهتزاز خفيف عند اختيار الحروف والأزرار'),
                    value: value,
                    onChanged: GameSettingsService.setVibration,
                  ),
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                ValueListenableBuilder<bool>(
                  valueListenable: GameSettingsService.confirmExitEnabled,
                  builder: (context, value, _) => SwitchListTile.adaptive(
                    secondary: const Icon(Icons.exit_to_app_outlined, color: LughzTheme.gold),
                    title: const Text('تأكيد مغادرة المرحلة'),
                    subtitle: const Text('اسألني قبل الخروج من لغز لم أحله'),
                    value: value,
                    onChanged: GameSettingsService.setConfirmExit,
                  ),
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                ValueListenableBuilder<bool>(
                  valueListenable: GameSettingsService.hardModeEnabled,
                  builder: (context, value, _) => SwitchListTile.adaptive(
                    secondary: const Icon(Icons.timer_outlined, color: LughzTheme.coral),
                    title: const Text('مستوى التحدي الصعب'),
                    subtitle: const Text('مؤقت من دقيقتين إلى ثلاث دقائق حسب صعوبة المرحلة. انتهاء الوقت لا يمنعك من الحل، لكنه يلغي نجمة السرعة.'),
                    value: value,
                    onChanged: GameSettingsService.setHardMode,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _section('الحساب وحفظ التقدم'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_sync_outlined, color: LughzTheme.blue),
              title: const Text('تسجيل الدخول أو استعادة حسابي'),
              subtitle: const Text('استرجع تقدمك أو أنشئ حساباً باستخدام بريدك الإلكتروني ورمز التحقق.'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              ),
            ),
          ),
          const SizedBox(height: 18),
          _section('المساعدة والخصوصية'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.school_outlined, color: LughzTheme.gold),
                  title: const Text('إعادة جميع شروح الألغاز'),
                  subtitle: const Text('أعد تفعيل شرح أنماط الألغاز العشرين والمرحلتين التمهيديتين.'),
                  trailing: _resettingTutorial
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh),
                  onTap: _resettingTutorial ? null : _replayTutorials,
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                FutureBuilder<bool>(
                  future: RewardedHintAds.privacyOptionsRequired,
                  builder: (context, snapshot) => snapshot.data == true
                      ? ListTile(
                          leading: const Icon(Icons.privacy_tip_outlined, color: LughzTheme.mint),
                          title: const Text('خيارات خصوصية الإعلانات'),
                          subtitle: const Text('راجع موافقة الإعلانات أو غيّرها.'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: _openPrivacyOptions,
                        )
                      : const SizedBox.shrink(),
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('عن لُغز'),
                  subtitle: const Text('الإصدار ومعلومات اللعبة'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: _showAbout,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'تُحفظ إعدادات اللعب على هذا الجهاز. مستوى التحدي الصعب مفعّل افتراضياً وفق إعدادات LUGHZ المعتمدة.',
            textAlign: TextAlign.center,
            style: TextStyle(color: LughzTheme.muted, fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 8, right: 4),
        child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
      );
}
