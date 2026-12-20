
import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';

import 'src/lughz_app.dart';
import 'src/services/cloud_service.dart';
import 'src/services/rewarded_hint_ads.dart';
import 'src/services/game_settings_service.dart';
import 'src/services/sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // تسجيل أخطاء Flutter بدل ضياعها.
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('FLUTTER ERROR: ${details.exception}');
    debugPrintStack(stackTrace: details.stack);
  };

  // تسجيل الأخطاء غير المعالجة على مستوى التطبيق.
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('UNHANDLED ERROR: $error');
    debugPrintStack(stackTrace: stack);
    return true;
  };

  // لا تجعل فشل الإعدادات يمنع ظهور التطبيق.
  try {
    await GameSettingsService.load();
    debugPrint('Game settings loaded successfully.');
  } catch (error, stack) {
    debugPrint('GAME SETTINGS ERROR: $error');
    debugPrintStack(stackTrace: stack);
  }

  // تشغيل التطبيق قبل انتظار الإعلانات والاتصال بالسحابة.
  runApp(const LughzApp());

  // تهيئة الإعلانات بشكل مستقل وآمن.
  unawaited(_initializeAdsSafely());

  // تهيئة الخدمات السحابية دون تعطيل اللعب المحلي.
  unawaited(_initializeCloudServices());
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
    debugPrint('Cloud service initialized.');
  } catch (error, stack) {
    debugPrint('CLOUD INITIALIZATION ERROR: $error');
    debugPrintStack(stackTrace: stack);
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
