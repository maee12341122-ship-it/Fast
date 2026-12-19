import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Rewarded video gateway for the second hint. A reward is granted only from
/// AdMob's onUserEarnedReward callback, never from close/load callbacks.
class RewardedHintAds {
  RewardedHintAds._();

  // No test or placeholder unit is shipped as a fallback. Configure the
  // real rewarded unit through ADMOB_REWARDED_UNIT_ID for release builds.
  static const _androidUnit = String.fromEnvironment(
    'ADMOB_REWARDED_UNIT_ID',
    defaultValue: '',
  );

  static bool _initialized = false;
  static bool _canRequestAds = false;
  static bool _initializing = false;

  static bool get canRequestAds => _androidUnit.isNotEmpty && _initialized && _canRequestAds;

  static Future<void> initialize() async {
    if (kIsWeb || !Platform.isAndroid || _androidUnit.isEmpty) return;
    if (_initialized || _initializing) return;
    _initializing = true;
    try {
      final done = Completer<void>();
      ConsentInformation.instance.requestConsentInfoUpdate(
        const ConsentRequestParameters(),
        () {
          unawaited(_finishConsentFlow(done));
        },
        (FormError error) {
          // Consent update may fail offline. A valid cached consent can still
          // permit requests; otherwise ads remain unavailable.
          unawaited(_initializeIfPermitted().whenComplete(() {
            if (!done.isCompleted) done.complete();
          }));
        },
      );
      await done.future.timeout(const Duration(seconds: 25), onTimeout: () async {
        await _initializeIfPermitted();
      });
    } catch (_) {
      _canRequestAds = false;
    } finally {
      _initializing = false;
    }
  }

  static Future<void> _finishConsentFlow(Completer<void> done) async {
    try {
      await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
    } catch (_) {
      // A failed form must not block offline gameplay.
    }
    await _initializeIfPermitted();
    if (!done.isCompleted) done.complete();
  }

  static Future<void> _initializeIfPermitted() async {
    try {
      _canRequestAds = await ConsentInformation.instance.canRequestAds();
      if (_canRequestAds && !_initialized) {
        await MobileAds.instance.initialize();
        _initialized = true;
      }
    } catch (_) {
      _canRequestAds = false;
    }
  }

  /// Returns true only when the user actually earns the reward.
  static Future<bool> showSecondHintReward() async {
    if (kIsWeb || !Platform.isAndroid || !canRequestAds) return false;
    final result = Completer<bool>();
    var rewardEarned = false;

    try {
      RewardedAd.load(
      adUnitId: _androidUnit,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (ad) {
              ad.dispose();
              if (!result.isCompleted) result.complete(rewardEarned);
            },
            onAdFailedToShowFullScreenContent: (ad, error) {
              ad.dispose();
              if (!result.isCompleted) result.complete(false);
            },
          );
          try {
            ad.show(onUserEarnedReward: (adWithoutView, reward) {
              rewardEarned = true;
              if (!result.isCompleted) result.complete(true);
            });
          } catch (_) {
            ad.dispose();
            if (!result.isCompleted) result.complete(false);
          }
        },
        onAdFailedToLoad: (error) {
          if (!result.isCompleted) result.complete(false);
        },
      ),
      );
    } catch (_) {
      if (!result.isCompleted) result.complete(false);
    }

    try {
      return await result.future.timeout(const Duration(seconds: 75),
          onTimeout: () => false);
    } catch (_) {
      return false;
    }
  }

  /// Entry point to expose in Settings when UMP says a privacy options form is
  /// required. The settings screen can call this without depending on ad state.
  static Future<bool> get privacyOptionsRequired async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      return await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } catch (_) {
      return false;
    }
  }

  static Future<void> showPrivacyOptions() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await ConsentForm.showPrivacyOptionsForm((_) {});
      await _initializeIfPermitted();
    } catch (_) {
      // Keep gameplay functional if a privacy form is temporarily unavailable.
    }
  }
}
