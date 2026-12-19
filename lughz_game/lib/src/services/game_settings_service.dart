import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Real, persistent game preferences. Defaults keep the game accessible while
/// allowing players to disable sensory feedback at any time.
class GameSettingsService {
  static const _soundKey = 'lughz_settings_sound_v1';
  static const _vibrationKey = 'lughz_settings_vibration_v1';
  static const _confirmExitKey = 'lughz_settings_confirm_exit_v1';
  static const _hardModeKey = 'lughz_settings_hard_mode_v1';

  static final ValueNotifier<bool> soundEnabled = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> vibrationEnabled = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> confirmExitEnabled = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> hardModeEnabled = ValueNotifier<bool>(true);
  static bool _loaded = false;

  @visibleForTesting
  static void resetForTesting() {
    _loaded = false;
    soundEnabled.value = true;
    vibrationEnabled.value = true;
    confirmExitEnabled.value = true;
    hardModeEnabled.value = true;
  }

  static Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    soundEnabled.value = prefs.getBool(_soundKey) ?? true;
    vibrationEnabled.value = prefs.getBool(_vibrationKey) ?? true;
    confirmExitEnabled.value = prefs.getBool(_confirmExitKey) ?? true;
    hardModeEnabled.value = prefs.getBool(_hardModeKey) ?? true;
    _loaded = true;
  }

  static Future<void> setSound(bool value) async {
    await load();
    soundEnabled.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_soundKey, value);
  }

  static Future<void> setVibration(bool value) async {
    await load();
    vibrationEnabled.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_vibrationKey, value);
  }

  static Future<void> setConfirmExit(bool value) async {
    await load();
    confirmExitEnabled.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_confirmExitKey, value);
  }

  static Future<void> setHardMode(bool value) async {
    await load();
    hardModeEnabled.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_hardModeKey, value);
  }

  static Future<void> feedback() async {
    await load();
    if (vibrationEnabled.value) {
      try {
        await HapticFeedback.selectionClick();
      } catch (_) {
        // Unsupported devices simply omit haptic feedback.
      }
    }
    if (soundEnabled.value) {
      try {
        await SystemSound.play(SystemSoundType.click);
      } catch (_) {
        // System click sounds are optional and platform-dependent.
      }
    }
  }
}
