import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/services/progress_service.dart';
import 'package:lughz/src/services/hint_service.dart';
import 'package:lughz/src/services/player_data_reset_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlayerDataResetService.resetForTesting();
  });

  test('progress snapshots remain isolated between two account identities', () async {
    var activeScope = 'account-a';
    final progress = ProgressService(scopeResolver: () => activeScope);

    await progress.mergeCloudState(completedIds: const ['L001'], cloudCoins: 75);
    expect(await progress.completed(), contains('L001'));
    expect(await progress.coins(), 75);

    activeScope = 'account-b';
    expect(await progress.completed(), isEmpty);
    expect(await progress.coins(), 0);

    activeScope = 'account-a';
    expect(await progress.completed(), contains('L001'));
    expect(await progress.coins(), 75);
  });

  test('hint entitlements and their pending sync queue remain account-scoped', () async {
    final hints = HintService.instance;
    await hints.grantRewardedSecondHint('L003', scope: 'account-a');

    expect(await hints.hasSecondHint('L003', scope: 'account-a'), isTrue);
    expect(await hints.hasSecondHint('L003', scope: 'account-b'), isFalse);
    expect(await hints.pendingEntitlements(scope: 'account-a'), hasLength(1));
    expect(await hints.pendingEntitlements(scope: 'account-b'), isEmpty);
  });

  test('legacy player data is cleared once and is not imported into guest scope', () async {
    SharedPreferences.setMockInitialValues({
      'lughz_completed_levels_v1': <String>['L002'],
      'lughz_coins_v1': 40,
      'lughz_pending_cloud_v1': '[{\"levelId\":\"L002\"}]',
      'lughz_hint1_unlocked_levels_v1': <String>['L002'],
    });

    final progress = ProgressService(scopeResolver: () => 'guest_device');
    expect(await progress.completed(), isEmpty);
    expect(await progress.coins(), 0);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('lughz_completed_levels_v1'), isNull);
    expect(prefs.getInt('lughz_coins_v1'), isNull);
    expect(prefs.getString('lughz_pending_cloud_v1'), isNull);
    expect(prefs.getStringList('lughz_hint1_unlocked_levels_v1'), isNull);
    expect(prefs.getBool('lughz_player_data_reset_v1_done'), isTrue);
  });
}
