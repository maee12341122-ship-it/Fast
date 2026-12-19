import 'dart:async';

import 'package:flutter/material.dart';
import 'src/lughz_app.dart';
import 'src/services/cloud_service.dart';
import 'src/services/rewarded_hint_ads.dart';
import 'src/services/game_settings_service.dart';
import 'src/services/sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Start consent collection without holding the first frame hostage.
  // Rewarded ads remain unavailable until consent and SDK initialization finish.
  unawaited(RewardedHintAds.initialize());
  await GameSettingsService.load();
  // Show the animated brand intro immediately. Cloud setup continues while
  // the intro is visible, so a slow network never delays the first frame.
  runApp(const LughzApp());
  unawaited(_initializeCloudServices());
}

Future<void> _initializeCloudServices() async {
  try {
    await CloudService.initialize();
    await CloudService.refreshAdminStatus();
    await SyncService().syncPending();
  } catch (_) {
    // Preserve local play when cloud configuration or connectivity is absent.
  }
}
