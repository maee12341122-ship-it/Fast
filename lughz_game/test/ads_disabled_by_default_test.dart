import 'package:flutter_test/flutter_test.dart';
import 'package:lughz/src/services/rewarded_hint_ads.dart';

void main() {
  test('all ad requests remain disabled unless explicitly enabled at build time', () {
    expect(RewardedHintAds.adsEnabled, isFalse);
    expect(RewardedHintAds.canRequestAds, isFalse);
    expect(RewardedHintAds.canRequestInterstitial, isFalse);
    expect(RewardedHintAds.interstitialEveryCompletedLevels, 10);
  });
}
