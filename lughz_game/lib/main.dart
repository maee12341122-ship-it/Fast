import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

import 'src/lughz_app.dart';
import 'src/services/cloud_service.dart';
import 'src/services/game_settings_service.dart';
import 'src/services/remote_content_service.dart';
import 'src/services/rewarded_hint_ads.dart';
import 'src/services/sync_service.dart';
import 'src/services/player_data_reset_service.dart';

/// Starts the game UI before waiting for optional platform services.
///
/// This is important on first launch and on devices where a platform channel
/// (for example SharedPreferences or Google Mobile Ads) is slow or unavailable.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _installErrorHandlers();

  // Player progress, balances, hints and local sync queues are intentionally
  // reset once for the new game-data season. Login credentials/settings remain.
  final localResetComplete = await PlayerDataResetService.resetOnce();
  if (!localResetComplete) {
    debugPrint('LUGHZ local player-data reset failed; cloud sync will stay disabled.');
  }

  // Freeze the packaged catalogue before anything (cloud refresh, CMS) can
  // modify the shared worlds/levels lists. See RemoteContentService.
  RemoteContentService.captureBundledCatalogue();

  runApp(const LughzApp());

  // None of these optional services is allowed to delay or block the game UI.
  unawaited(_loadLocalSettingsSafely());
  unawaited(_initializeAdsSafely());
  unawaited(_initializeCloudServices(allowSync: localResetComplete));
}

void _installErrorHandlers() {
  // A failing widget used to show Flutter's anonymous grey box in release
  // builds. Show a readable message instead so the player can keep navigating.
  ErrorWidget.builder = (FlutterErrorDetails details) =>
      _FriendlyErrorWidget(details: details);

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

Future<void> _initializeCloudServices({required bool allowSync}) async {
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

  if (!allowSync) return;

  try {
    await SyncService().syncPending();
  } catch (error, stack) {
    debugPrint('SYNC ERROR: $error');
    debugPrintStack(stackTrace: stack);
  }
}

class _FriendlyErrorWidget extends StatelessWidget {
  const _FriendlyErrorWidget({required this.details});
  final FlutterErrorDetails details;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: const Color(0xFF111329),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.extension_off_rounded,
                color: Color(0xFFFFC857), size: 42),
            const SizedBox(height: 12),
            const Text(
              'تعذر عرض هذا الجزء',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'انتقل إلى قسم آخر ثم عد إليه، أو أعد فتح اللعبة.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFFB5B9D2),
                fontSize: 13,
                decoration: TextDecoration.none,
              ),
            ),
            if (kDebugMode) ...[
              const SizedBox(height: 10),
              Text(
                details.exceptionAsString(),
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFFF6685),
                  fontSize: 11,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
