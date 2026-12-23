
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'cloud_service.dart';

/// Rewarded video gateway for the second hint.
///
/// A reward is granted only through AdMob's onUserEarnedReward callback.
class RewardedHintAds {
  RewardedHintAds._();

  static const String _androidUnit = String.fromEnvironment(
    'ADMOB_REWARDED_UNIT_ID',
    defaultValue: '',
  );

  static bool _initialized = false;
  static bool _canRequestAds = false;
  static bool _initializing = false;

  static bool get canRequestAds =>
      _androidUnit.isNotEmpty && _initialized && _canRequestAds;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Initializes consent and Mobile Ads without blocking gameplay.
  static Future<void> initialize() async {
    if (!_isAndroid || _androidUnit.isEmpty) return;
    if (_initialized || _initializing) return;

    _initializing = true;

    try {
      final done = Completer<void>();

      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () {
          unawaited(_finishConsentFlow(done));
        },
        (FormError error) {
          debugPrint('Ad consent update failed: ${error.message}');

          unawaited(() async {
            try {
              await _initializeIfPermitted();
            } finally {
              if (!done.isCompleted) done.complete();
            }
          }());
        },
      );

      try {
        await done.future.timeout(
          const Duration(seconds: 25),
        );
      } on TimeoutException {
        debugPrint('Ad consent initialization timed out.');
        await _initializeIfPermitted();
      }
    } catch (e, stack) {
      debugPrint('RewardedHintAds.initialize error: $e');
      debugPrintStack(stackTrace: stack);
      _canRequestAds = false;
    } finally {
      _initializing = false;
    }
  }

  static Future<void> _finishConsentFlow(
    Completer<void> done,
  ) async {
    try {
      await ConsentForm.loadAndShowConsentFormIfRequired(
        (_) {},
      );
    } catch (e) {
      debugPrint('Consent form error: $e');
    }

    try {
      await _initializeIfPermitted();
    } finally {
      if (!done.isCompleted) {
        done.complete();
      }
    }
  }

  static Future<void> _initializeIfPermitted() async {
    try {
      _canRequestAds =
          await ConsentInformation.instance.canRequestAds();

      if (_canRequestAds && !_initialized) {
        await MobileAds.instance.initialize();
        _initialized = true;
      }
    } catch (e, stack) {
      debugPrint('Mobile Ads initialization error: $e');
      debugPrintStack(stackTrace: stack);
      _canRequestAds = false;
    }
  }

  /// Returns true only if the user actually earns the reward.
  static Future<bool> showSecondHintReward({required String levelId}) async {
    if (!_isAndroid || !canRequestAds) {
      return false;
    }

    final result = Completer<bool>();
    var rewardEarned = false;
    String? serverAdSession;
    final currentUser = CloudService.currentUser;
    final signedInPlayerId = currentUser?.id;
    final cloud = CloudService.client;
    if (currentUser != null) {
      // Never show an ad for a signed-in account if the authenticated cloud
      // client is unavailable: without a server-issued SSV session the reward
      // cannot be safely attached to this account and stage.
      if (cloud == null) return false;
      try {
        final prepared = await cloud.rpc(
          'prepare_rewarded_hint_secure',
          params: {'p_level_id': levelId},
        );
        if (prepared is Map && prepared['ok'] == true &&
            CloudService.currentUser?.id == signedInPlayerId) {
          serverAdSession = prepared['session_id'] as String?;
        }
      } catch (e) {
        debugPrint('Rewarded hint session preparation failed: $e');
      }
      // A signed-in player must have a server-issued session so the SSV
      // callback can be tied to this exact account and stage. Never show an
      // ad that could grant an unverified account-level entitlement.
      if (serverAdSession == null) return false;
    }

    try {
      RewardedAd.load(
        adUnitId: _androidUnit,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            ad.fullScreenContentCallback =
                FullScreenContentCallback(
              onAdDismissedFullScreenContent: (ad) {
                ad.dispose();
                // If the player earned a reward, the asynchronous SSV check
                // below owns completion of the result. Do not accept the
                // local callback as a substitute for server verification.
                if (!rewardEarned && !result.isCompleted) {
                  result.complete(false);
                }
              },
              onAdFailedToShowFullScreenContent: (ad, error) {
                debugPrint(
                  'Rewarded ad display failed: ${error.message}',
                );

                ad.dispose();

                if (!result.isCompleted) {
                  result.complete(false);
                }
              },
            );

            unawaited(() async {
              try {
                final userId = CloudService.currentUser?.id;
                if (signedInPlayerId != null &&
                    (userId != signedInPlayerId || serverAdSession == null)) {
                  throw StateError('account_changed_before_rewarded_ad');
                }
                if (userId != null && serverAdSession != null) {
                  await ad.setServerSideOptions(
                    ServerSideVerificationOptions(
                      userId: userId,
                      customData: serverAdSession,
                    ),
                  );
                }

                ad.show(
                  onUserEarnedReward: (adWithoutView, reward) {
                    rewardEarned = true;
                    // A local AdMob callback is not the final authority for a
                    // signed-in account. Wait until the signed SSV receipt is
                    // stored and consumed by the database RPC.
                    unawaited(() async {
                      if (signedInPlayerId == null) {
                        if (!result.isCompleted) result.complete(true);
                        return;
                      }
                      final verified = await _waitForServerReward(
                        levelId: levelId,
                        playerId: signedInPlayerId,
                        cloud: cloud!,
                      );
                      if (!result.isCompleted) result.complete(verified);
                    }());
                  },
                );
              } catch (e) {
                debugPrint('Rewarded ad show/SSV setup error: $e');
                ad.dispose();
                if (!result.isCompleted) result.complete(false);
              }
            }());
          },
          onAdFailedToLoad: (error) {
            debugPrint(
              'Rewarded ad loading failed: ${error.message}',
            );

            if (!result.isCompleted) {
              result.complete(false);
            }
          },
        ),
      );
    } catch (e) {
      debugPrint('Rewarded ad request error: $e');

      if (!result.isCompleted) {
        result.complete(false);
      }
    }

    try {
      return await result.future.timeout(
        const Duration(seconds: 75),
        onTimeout: () {
          debugPrint('Rewarded ad request timed out.');
          return false;
        },
      );
    } catch (e) {
      debugPrint('Rewarded ad result error: $e');
      return false;
    }
  }

  static Future<bool> _waitForServerReward({
    required String levelId,
    required String playerId,
    required SupabaseClient cloud,
  }) async {
    for (var attempt = 0; attempt < 15; attempt++) {
      if (CloudService.currentUser?.id != playerId) return false;
      try {
        final raw = await cloud.rpc(
          'claim_rewarded_second_hint_secure',
          params: {'p_level_id': levelId},
        );
        final data = raw is Map
            ? Map<String, dynamic>.from(raw)
            : <String, dynamic>{};
        if (data['ok'] == true) return true;
        if (data['code'] != 'reward_verification_pending') return false;
      } catch (error) {
        debugPrint('Rewarded hint server verification attempt failed: $error');
      }
      if (attempt < 14) {
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    }
    debugPrint('Rewarded hint SSV receipt was not confirmed before timeout.');
    return false;
  }

  /// Checks whether the privacy options form is required.
  static Future<bool> get privacyOptionsRequired async {
    if (!_isAndroid) return false;

    try {
      final status = await ConsentInformation.instance
          .getPrivacyOptionsRequirementStatus();

      return status ==
          PrivacyOptionsRequirementStatus.required;
    } catch (e) {
      debugPrint('Privacy options status error: $e');
      return false;
    }
  }

  /// Displays the privacy options form.
  static Future<void> showPrivacyOptions() async {
    if (!_isAndroid) return;

    try {
      await ConsentForm.showPrivacyOptionsForm((error) {
        if (error != null) {
          debugPrint(
            'Privacy options form error: ${error.message}',
          );
        }
      });

      await _initializeIfPermitted();
    } catch (e) {
      debugPrint('Show privacy options error: $e');
    }
  }
}
