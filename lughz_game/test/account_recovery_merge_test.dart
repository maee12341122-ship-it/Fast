import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lughz/src/content.dart';
import 'package:lughz/src/services/level_session_service.dart';
import 'package:lughz/src/services/hint_service.dart';
import 'package:lughz/src/services/progress_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await HintService.instance.resetForTesting();
  });

  test('guest progress and pending rewards merge into the account once', () async {
    final guest = ProgressService(scopeResolver: () => 'guest_device');
    final account = ProgressService(scopeResolver: () => 'player-a');
    final firstLevel = levels.first;
    final secondLevel = levels[1];

    await guest.complete(
      firstLevel.id,
      difficulty: firstLevel.difficulty,
      starsEarned: 2,
      answer: firstLevel.answer,
      xpEarned: 18,
    );
    await account.complete(
      secondLevel.id,
      difficulty: secondLevel.difficulty,
      starsEarned: 3,
      answer: secondLevel.answer,
      xpEarned: 24,
    );

    await account.mergeGuestProgressIntoAccount(accountId: 'player-a');
    final completed = await account.completed(scope: 'player-a');
    expect(completed, containsAll({firstLevel.id, secondLevel.id}));
    expect(await account.xp(scope: 'player-a'), 42);

    final queue = await account.pendingSync(scope: 'player-a');
    expect(queue, hasLength(2));
    expect(queue.every((item) => item['ownerId'] == 'player-a'), isTrue);

    // A second startup/login must not import the same XP or queue rows again.
    await account.mergeGuestProgressIntoAccount(accountId: 'player-a');
    expect(await account.xp(scope: 'player-a'), 42);
    expect(await account.pendingSync(scope: 'player-a'), hasLength(2));

    // Original guest data remains available until a later verified backup or
    // explicit user action; account recovery is non-destructive.
    expect(await guest.completed(scope: 'guest_device'), contains(firstLevel.id));
    expect(await guest.pendingSync(scope: 'guest_device'), hasLength(1));
  });

  test('guest first-hint entitlement is restored without resetting account hearts', () async {
    final hints = HintService.instance;
    final levelId = levels.first.id;
    await hints.unlockFirstHint(levelId);
    expect(await hints.hasFirstHint(levelId, scope: 'guest_device'), isTrue);
    expect(await hints.hearts(scope: 'guest_device'), 4);

    await hints.mergeGuestEntitlementsIntoAccount(
      levelIds: [levelId],
      accountId: 'player-hints',
    );
    expect(await hints.hasFirstHint(levelId, scope: 'player-hints'), isTrue);
    expect(await hints.hearts(scope: 'player-hints'), 5,
        reason: 'guest recovery must not overwrite the account heart wallet');
  });

  test('guest active stage and draft copy without overwriting an account draft', () async {
    final sessions = LevelSessionService.instance;
    await sessions.activate('W01L07');
    await sessions.saveDraft('W01L07', {
      'letters': ['ا', 'ب'],
      'selected': [1],
      'firstHintApplied': true,
    });

    await sessions.mergeGuestSessionIntoAccount(accountId: 'player-b');
    var prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('lughz_active_level_v1_player-b'), 'W01L07');
    expect(prefs.getString('lughz_level_draft_v1_player-b_W01L07'), isNotNull);

    await prefs.setString('lughz_active_level_v1_player-b', 'W02L03');
    await prefs.setString(
      'lughz_level_draft_v1_player-b_W01L07',
      '{"selected":[0]}',
    );
    await sessions.mergeGuestSessionIntoAccount(accountId: 'player-b');
    prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('lughz_active_level_v1_player-b'), 'W02L03');
    expect(prefs.getString('lughz_level_draft_v1_player-b_W01L07'), '{"selected":[0]}');
  });
}
