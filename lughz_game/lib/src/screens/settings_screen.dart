import 'package:flutter/material.dart';
import '../services/game_settings_service.dart';
import '../services/rewarded_hint_ads.dart';
import '../theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  void initState() {
    super.initState();
    GameSettingsService.load();
  }

  Future<void> _openPrivacyOptions() async {
    await RewardedHintAds.showPrivacyOptions();
  }

  void _showAbout() {
    showAboutDialog(
      context: context,
      applicationName: 'لُغز',
      applicationVersion: '2.8.3',
      applicationLegalese: 'لعبة ألغاز عربية للتفكير والملاحظة والمنطق.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Card(
            child: Column(
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: GameSettingsService.soundEnabled,
                  builder: (context, value, _) => SwitchListTile.adaptive(
                    secondary: const Icon(Icons.volume_up_outlined, color: LughzTheme.mint),
                    title: const Text('الأصوات'),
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
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('عن لُغز'),
              trailing: const Icon(Icons.chevron_left),
              onTap: _showAbout,
            ),
          ),
          FutureBuilder<bool>(
            future: RewardedHintAds.privacyOptionsRequired,
            builder: (context, snapshot) => snapshot.data == true
                ? Card(
                    child: ListTile(
                      leading: const Icon(Icons.privacy_tip_outlined, color: LughzTheme.mint),
                      title: const Text('خيارات الخصوصية'),
                      trailing: const Icon(Icons.chevron_left),
                      onTap: _openPrivacyOptions,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
