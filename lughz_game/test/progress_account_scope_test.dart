import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/services/progress_service.dart';
import 'package:lughz/src/services/hint_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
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


  test(
    'cloud per-level stars merge by maximum without double-counting or crossing accounts',
    () async {
      SharedPreferences.setMockInitialValues({
        'lughz_progress_v2_account-a_lughz_stars_v1': jsonEncode({
          'L001': 3,
          'L002': 1,
        }),
        'lughz_progress_v2_account-b_lughz_stars_v1': jsonEncode({
          'L009': 2,
        }),
      });

      final progress = ProgressService(scopeResolver: () => 'account-a');
      await progress.mergeCloudState(
        scope: 'account-a',
        completedIds: const [],
        cloudStars: 6,
        cloudLevelStars: const {
          'L001': 2,
          'L002': 3,
          'L003': 1,
        },
      );

      final prefs = await SharedPreferences.getInstance();
      final merged = Map<String, dynamic>.from(jsonDecode(
        prefs.getString('lughz_progress_v2_account-a_lughz_stars_v1')!,
      ) as Map);
      expect(merged, {'L001': 3, 'L002': 3, 'L003': 1});
      expect(await progress.stars(scope: 'account-a'), 7);

      // A separate account keeps its own local totals and receives no copied
      // per-level cache from account-a.
      expect(await progress.stars(scope: 'account-b'), 2);
      expect(
        prefs.getString('lughz_progress_v2_account-b_lughz_cloud_level_stars_v1'),
        isNull,
      );
    },
  );

  test('hint entitlements and their pending sync queue remain account-scoped', () async {
    final hints = HintService.instance;
    await hints.grantRewardedSecondHint('L003', scope: 'account-a');

    expect(await hints.hasSecondHint('L003', scope: 'account-a'), isTrue);
    expect(await hints.hasSecondHint('L003', scope: 'account-b'), isFalse);
    expect(await hints.pendingEntitlements(scope: 'account-a'), hasLength(1));
    expect(await hints.pendingEntitlements(scope: 'account-b'), isEmpty);
  });

  test('legacy player progress is preserved and imported into guest scope', () async {
    SharedPreferences.setMockInitialValues({
      'lughz_completed_levels_v1': <String>['L002'],
      'lughz_coins_v1': 40,
      'lughz_xp_v1': 125,
      'lughz_pending_cloud_v1': '[{\"levelId\":\"L002\"}]',
      'lughz_hint1_unlocked_levels_v1': <String>['L002'],
      'lughz_hint2_unlocked_levels_v1': <String>['L002'],
    });

    final progress = ProgressService(scopeResolver: () => 'guest_device');
    expect(await progress.completed(), contains('L002'));
    expect(await progress.coins(), 40);
    expect(await progress.xp(), 125);
    expect(await progress.pendingSync(), hasLength(1));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('lughz_completed_levels_v1'), contains('L002'));
    expect(prefs.getInt('lughz_coins_v1'), 40);
    expect(prefs.getString('lughz_pending_cloud_v1'), isNotNull);
    expect(prefs.getStringList('lughz_hint1_unlocked_levels_v1'), contains('L002'));
    expect(prefs.getStringList('lughz_hint2_unlocked_levels_v1'), contains('L002'));
    expect(prefs.getBool('lughz_legacy_guest_progress_migrated_v2'), isTrue);

    final hints = HintService.instance;
    expect(await hints.hasFirstHint('L002', scope: 'guest_device'), isTrue);
    expect(await hints.hasSecondHint('L002', scope: 'guest_device'), isTrue);
  });

  test('legacy guest data is never copied into a signed-in account', () async {
    SharedPreferences.setMockInitialValues({
      'lughz_completed_levels_v1': <String>['PRIVATE-GUEST-LEVEL'],
      'lughz_coins_v1': 99,
    });

    final progress = ProgressService(scopeResolver: () => 'account-c');
    expect(await progress.completed(), isEmpty);
    expect(await progress.coins(), 0);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('lughz_completed_levels_v1'), contains('PRIVATE-GUEST-LEVEL'));
    expect(prefs.getStringList('lughz_progress_v2_account-c_lughz_completed_levels_v1'), isNull);
  });

  test('guest progress merges into the signed-in account without deleting the guest backup', () async {
    SharedPreferences.setMockInitialValues({
      'lughz_progress_v2_guest_device_lughz_completed_levels_v1': <String>['W01L02'],
      'lughz_progress_v2_guest_device_lughz_stars_v1': jsonEncode({
        'W01L01': 3,
        'W01L02': 2,
      }),
      'lughz_progress_v2_guest_device_lughz_achievements_v1': <String>['first_step', 'explorer_10'],
      'lughz_progress_v2_account-a_lughz_completed_levels_v1': <String>['W01L01'],
      'lughz_progress_v2_account-a_lughz_stars_v1': jsonEncode({
        'W01L01': 1,
      }),
      'lughz_progress_v2_account-b_lughz_completed_levels_v1': <String>['W02L01'],
    });

    final progress = ProgressService(scopeResolver: () => 'account-a');
    final merged = await progress.mergeGuestProgressLocally(accountId: 'account-a');

    expect(merged, 2);
    expect(await progress.completed(scope: 'account-a'), {'W01L01', 'W01L02'});
    expect(await progress.completed(scope: 'account-b'), {'W02L01'});

    final prefs = await SharedPreferences.getInstance();
    final stars = Map<String, dynamic>.from(jsonDecode(
      prefs.getString('lughz_progress_v2_account-a_lughz_stars_v1')!,
    ) as Map);
    expect(stars, {'W01L01': 3, 'W01L02': 2});
    expect(
      prefs.getStringList('lughz_progress_v2_guest_device_lughz_completed_levels_v1'),
      isNotNull,
    );
    expect(
      prefs.getString('lughz_progress_v2_account-a_lughz_guest_import_pending_v1'),
      contains('W01L02'),
    );
  });

}

// Regression coverage for account recovery: guest progress is merged into one
// account by ID and best-stars, while the original guest backup stays intact.
