
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Real, persistent game preferences.
class GameSettingsService {
  static const _soundKey = 'lughz_settings_sound_v1';
  static const _vibrationKey = 'lughz_settings_vibration_v1';
  static const _confirmExitKey = 'lughz_settings_confirm_exit_v1';
  static const _hardModeKey = 'lughz_settings_hard_mode_v1';

  static final ValueNotifier<bool> soundEnabled =
      ValueNotifier<bool>(true);

  static final ValueNotifier<bool> vibrationEnabled =
      ValueNotifier<bool>(true);

  static final ValueNotifier<bool> confirmExitEnabled =
      ValueNotifier<bool>(true);

  static final ValueNotifier<bool> hardModeEnabled =
      ValueNotifier<bool>(true);

  static bool _loaded = false;
  static DateTime? _lastNotificationFeedback;

  @visibleForTesting
  static void resetForTesting() {
    _loaded = false;
    soundEnabled.value = true;
    vibrationEnabled.value = true;
    confirmExitEnabled.value = true;
    hardModeEnabled.value = true;
  }

  /// Loads saved settings without preventing the app from starting.
  static Future<void> load() async {
    if (_loaded) return;

    try {
      final prefs = await SharedPreferences.getInstance();

      soundEnabled.value = prefs.getBool(_soundKey) ?? true;
      vibrationEnabled.value = prefs.getBool(_vibrationKey) ?? true;
      confirmExitEnabled.value =
          prefs.getBool(_confirmExitKey) ?? true;
      hardModeEnabled.value = prefs.getBool(_hardModeKey) ?? true;
    } catch (e, stack) {
      debugPrint('GameSettingsService.load error: $e');
      debugPrintStack(stackTrace: stack);
    } finally {
      _loaded = true;
    }
  }

  static Future<void> setSound(bool value) async {
    await load();
    soundEnabled.value = value;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_soundKey, value);
    } catch (e) {
      debugPrint('setSound error: $e');
    }
  }

  static Future<void> setVibration(bool value) async {
    await load();
    vibrationEnabled.value = value;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_vibrationKey, value);
    } catch (e) {
      debugPrint('setVibration error: $e');
    }
  }

  static Future<void> setConfirmExit(bool value) async {
    await load();
    confirmExitEnabled.value = value;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_confirmExitKey, value);
    } catch (e) {
      debugPrint('setConfirmExit error: $e');
    }
  }

  static Future<void> setHardMode(bool value) async {
    await load();
    hardModeEnabled.value = value;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_hardModeKey, value);
    } catch (e) {
      debugPrint('setHardMode error: $e');
    }
  }


  /// Plays one gentle system click and a light haptic for a new in-app
  /// notification. Repeated events within two seconds are coalesced.
  static Future<void> notificationFeedback() async {
    await load();
    final now = DateTime.now();
    final previous = _lastNotificationFeedback;
    if (previous != null &&
        now.difference(previous) < const Duration(seconds: 2)) {
      return;
    }
    _lastNotificationFeedback = now;

    if (vibrationEnabled.value) {
      try {
        await HapticFeedback.lightImpact();
      } catch (e) {
        debugPrint('Notification haptic error: $e');
      }
    }
    if (soundEnabled.value) {
      try {
        await SystemSound.play(SystemSoundType.click);
      } catch (e) {
        debugPrint('Notification sound error: $e');
      }
    }
  }

  static Future<void> feedback() async {
    await load();

    if (vibrationEnabled.value) {
      try {
        await HapticFeedback.selectionClick();
      } catch (e) {
        debugPrint('Haptic feedback error: $e');
      }
    }

    if (soundEnabled.value) {
      try {
        await SystemSound.play(SystemSoundType.click);
      } catch (e) {
        debugPrint('System sound error: $e');
      }
    }
  }
}
