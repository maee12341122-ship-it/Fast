import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';

import 'src/lughz_app.dart';
import 'src/services/cloud_service.dart';
import 'src/services/game_settings_service.dart';
import 'src/services/rewarded_hint_ads.dart';
import 'src/services/sync_service.dart';

/// Starts the game UI before waiting for optional platform services.
///
/// This is important on first launch and on devices where a platform channel
/// (for example SharedPreferences or Google Mobile Ads) is slow or unavailable.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _installErrorHandlers();

  runApp(const LughzApp());

  // None of these optional services is allowed to delay or block the game UI.
  unawaited(_loadLocalSettingsSafely());
  unawaited(_initializeAdsSafely());
  unawaited(_initializeCloudServices());
}

void _installErrorHandlers() {
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('FLUTTER ERROR: ${details.exception}');
    debugPrintStack(stackTrace: details.stack);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('UNHANDLED ERROR: $error');
    debugPrintStack(stackTrace: stack);
    // The error is logged. Optional service errors must not terminate gameplay.
    return true;
  };
}

Future<void> _loadLocalSettingsSafely() async {
  try {
    await GameSettingsService.load();
    debugPrint('Game settings loaded successfully.');
  } catch (error, stack) {
    debugPrint('GAME SETTINGS ERROR: $error');
    debugPrintStack(stackTrace: stack);
  }
}

Future<void> _initializeAdsSafely() async {
  try {
    await RewardedHintAds.initialize();
    debugPrint('Rewarded ads initialized.');
  } catch (error, stack) {
    debugPrint('REWARDED ADS ERROR: $error');
    debugPrintStack(stackTrace: stack);
  }
}

Future<void> _initializeCloudServices() async {
  try {
    await CloudService.initialize();
  } catch (error, stack) {
    debugPrint('CLOUD INITIALIZATION ERROR: $error');
    debugPrintStack(stackTrace: stack);
    return;
  }

  if (!CloudService.initialized) {
    debugPrint('Supabase is not configured; continuing in offline mode.');
    return;
  }

  try {
    await CloudService.refreshAdminStatus();
  } catch (error, stack) {
    debugPrint('ADMIN STATUS ERROR: $error');
    debugPrintStack(stackTrace: stack);
  }

  try {
    await SyncService().syncPending();
  } catch (error, stack) {
    debugPrint('SYNC ERROR: $error');
    debugPrintStack(stackTrace: stack);
  }
}
