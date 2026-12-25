#!/usr/bin/env python3
"""Static safety and feature preflight for LUGHZ 2.8.4+18.

This is intentionally not a substitute for Dart analysis, Flutter tests,
PostgreSQL migration execution, AdMob SSV integration tests, or Android builds.
"""
from __future__ import annotations
import re
import xml.etree.ElementTree as ET
from pathlib import Path
import yaml

ROOT = Path(__file__).resolve().parents[1]
checks: list[tuple[str, bool, str]] = []

def check(name: str, ok: bool, detail: str = "") -> None:
    checks.append((name, bool(ok), detail))

def strip_dart(source: str) -> str:
    out: list[str] = []
    i = 0
    n = len(source)
    while i < n:
        if source.startswith('//', i):
            end = source.find('\n', i)
            if end < 0: break
            out.append('\n'); i = end + 1; continue
        if source.startswith('/*', i):
            depth = 1; i += 2
            while i < n and depth:
                if source.startswith('/*', i): depth += 1; i += 2
                elif source.startswith('*/', i): depth -= 1; i += 2
                else:
                    if source[i] == '\n': out.append('\n')
                    i += 1
            continue
        if source[i] in 'rR' and i + 1 < n and source[i + 1] in "'\"": i += 1
        if source[i] in "'\"":
            q = source[i]; delim = q * (3 if source.startswith(q * 3, i) else 1); i += len(delim)
            while i < n:
                if source[i] == '\\': i += 2; continue
                if source.startswith(delim, i): i += len(delim); break
                i += 1
            out.append(' '); continue
        out.append(source[i]); i += 1
    return ''.join(out)

def balanced(path: Path) -> bool:
    s = strip_dart(path.read_text(encoding='utf-8'))
    pairs = {')':'(', ']':'[', '}':'{'}; stack=[]
    for ch in s:
        if ch in '([{': stack.append(ch)
        elif ch in ')]}':
            if not stack or stack.pop() != pairs[ch]: return False
    return not stack

# Package and Android metadata.
try:
    pubspec = yaml.safe_load((ROOT / 'pubspec.yaml').read_text(encoding='utf-8'))
    check('pubspec YAML and dependencies parse', isinstance(pubspec, dict) and 'dependencies' in pubspec)
except Exception as exc:
    pubspec = {}; check('pubspec YAML and dependencies parse', False, str(exc))
try:
    ET.parse(ROOT / 'android/app/src/main/AndroidManifest.xml')
    check('Android manifest XML parses', True)
except Exception as exc:
    check('Android manifest XML parses', False, str(exc))
check('audio assets declared in pubspec', 'assets/audio/' in (ROOT / 'pubspec.yaml').read_text(encoding='utf-8')
      and all((ROOT / 'assets/audio' / f'{name}.wav').is_file() for name in ['tap','select','correct','wrong','success','achievement','notification']))

# Unified hint service and rewarded-ad gates.
hint = (ROOT / 'lib/src/services/hint_service.dart').read_text(encoding='utf-8')
ad = (ROOT / 'lib/src/services/rewarded_hint_ads.dart').read_text(encoding='utf-8')
for rel in ['puzzle_screen.dart','remote_puzzle_screen.dart','challenge_engine.dart','relation_engine.dart']:
    source = (ROOT / 'lib/src/screens' / rel).read_text(encoding='utf-8')
    check(f'{rel} uses central HintService', 'HintService.instance' in source)
check('hint wallet settings are 5 hearts / 30 minutes', 'maxHearts = 5' in hint and 'Duration(minutes: 30)' in hint)
check('first hint is idempotent and no coin spend', 'hasFirstHint(normalizedId, scope: activeScope)' in hint and 'unlock_first_hint_heart_secure' in hint and 'spendCoins' not in hint)
check('signed-in rewarded hints wait for AdMob server-side verification', 'onUserEarnedReward:' in ad and '_waitForServerReward' in ad and 'claim_rewarded_second_hint_secure' in ad and 'reward_verification_pending' in ad and 'ADMOB_REWARDED_UNIT_ID' in ad)
check('ad is unavailable when unit ID is blank', "defaultValue: ''" in ad and '_androidUnit.isNotEmpty' in ad)
check('legacy coin purchase entry point is disabled', 'Future<bool> spendCoins(int amount) async => false' in (ROOT / 'lib/src/services/progress_service.dart').read_text(encoding='utf-8'))

# Economy, competition, achievements and sync.
sql = (ROOT / 'supabase/migrations/012_progress_economy_hints_competition_admin.sql').read_text(encoding='utf-8')
progress = (ROOT / 'lib/src/services/progress_service.dart').read_text(encoding='utf-8')
legacy_progress_migration = progress.split('static const _completedKey', 1)[0]
sync = (ROOT / 'lib/src/services/sync_service.dart').read_text(encoding='utf-8')
check('012 is a single transaction with balanced dollar quotes', sql.count('$$') % 2 == 0 and len(re.findall(r'(?im)^begin;\s*$', sql)) == 1 and len(re.findall(r'(?im)^commit;\s*$', sql)) == 1)
check('new wallet defaults and auth bootstrap start at zero', 'alter column coins set default 0' in sql and sql.count('values (new.id, 0)') >= 2)
sql021 = (ROOT / 'supabase/migrations/021_rewards_recovery_sessions.sql').read_text(encoding='utf-8')
check('solo completion pays configured coins once and replays do not pay twice', 'v_reward_coins' in sql021 and 'level_completion' in sql021 and 'already_completed' in sql021 and 'spendCoins' in progress and 'async => false' in progress)
check('solo XP formula is independent of legacy coin reward column', 'v_xp := 10' in sql and 'coalesce(p_reward,' not in sql and '10 + difficulty * 2 + starsEarned * 2' in progress)
check('competition points are separate from XP and coin wallet', 'competition_points bigint' in sql and 'leaderboard_global' in sql and 'competitive_match_awards' in sql)
check('competitive match payouts are unique per player and match', 'primary key (match_id, player_id)' in sql and 'on conflict (match_id, player_id) do nothing' in sql)
check('live match positions are renumbered 1-5 after random sampling', 'with picked as (' in sql and 'row_number() over(order by picked.random_order)::smallint' in sql)
check('competition achievements are granted by server result trigger', 'competition_first_win' in sql and 'competition_wins_10' in sql and 'award_live_match_competition' in sql)
check('achievement sync is server-validated and idempotent', 'sync_player_achievements_secure' in sql and 'on conflict (player_id, achievement_code) do nothing' in sql and '_syncAchievements(client, ownerId)' in sync)
check('blank-answer interactive stages include proofs in the sync queue', "'answer': answer ?? ''" in progress and "if (proof != null) 'proof': proof" in progress and "proof is Map" in sync)
check('offline replay preserves the best pending stars', 'pendingStars' not in progress and "pending['starsEarned']" in progress and "'starsEarned': starsEarned.clamp(1, 3)" in progress)
check('cloud coin snapshot refreshes despite unrelated pending work', 'if (cloudCoins != null) await p.setInt(_coinsKey, cloudCoins);' in progress)
check('automatic sync subscribes to app/network changes', 'connectivity_plus' in (ROOT / 'lib/src/lughz_app.dart').read_text(encoding='utf-8') and 'AppLifecycleState.resumed' in (ROOT / 'lib/src/lughz_app.dart').read_text(encoding='utf-8'))
check('hint queue sync occurs before completion upload', sync.find('_syncHintEntitlements(client)') < sync.find('for (final item in ordered)'))

# Admin gate: UI visibility plus server-side allowlist checks/RLS.
cloud = (ROOT / 'lib/src/services/cloud_service.dart').read_text(encoding='utf-8')
shell = (ROOT / 'lib/src/screens/shell_screen.dart').read_text(encoding='utf-8')
profile = (ROOT / 'lib/src/screens/profile_screen.dart').read_text(encoding='utf-8')
check('admin requires confirmed email and private allowlist', 'u.email_confirmed_at is not null' in sql and 'join private.admin_emails e' in sql and 'private.is_lughz_admin()' in sql)
check('owner-only admin management exists', 'private.is_lughz_owner()' in sql and 'owner_required' in sql and 'admin_manage_admin_email' in sql)
check('season/event RLS uses strengthened admin predicate', 'create policy "admins read all seasons" on public.seasons' in sql and 'create policy "admins read all events" on public.game_events' in sql and sql.count('using (public.is_lughz_admin())') >= 2)
admin_gate = (ROOT / 'lib/src/screens/admin_login_screen.dart').read_text(encoding='utf-8')
check('admin tab only appears when server notifier is true', 'if (isAdmin) const AdminLoginScreen()' in shell and 'CloudService.adminNotifier' in shell and 'refreshAdminStatus()' in admin_gate and 'if (!_allowed || !CloudService.isAdmin)' in admin_gate)
check('profile does not expose direct administration navigation', not re.search(r'AdminScreen|admin_screen|لوحة المشرف|بوابة الإدارة', profile, re.I))
check('admin authority refresh invokes protected claim RPC', "rpc('claim_admin_access')" in cloud)

# Player UX and sound settings.
settings = (ROOT / 'lib/src/screens/settings_screen.dart').read_text(encoding='utf-8')
for key in ['الأصوات','الاهتزاز','تأكيد مغادرة المرحلة','عن لُغز']:
    check(f'settings show {key}', key in settings)
check('settings does not expose timer or difficulty controls', 'hardModeEnabled' not in settings and 'المؤقت' not in settings and 'الصعوبة' not in settings)
for rel in ['puzzle_screen.dart','remote_puzzle_screen.dart','challenge_engine.dart','relation_engine.dart']:
    source = (ROOT / 'lib/src/screens' / rel).read_text(encoding='utf-8')
    check(f'{rel} enforces confirm-exit setting', 'confirmExitEnabled' in source and 'هل تريد مغادرة المرحلة؟' in source)
audio = (ROOT / 'lib/src/services/game_audio_service.dart').read_text(encoding='utf-8')
settings_service = (ROOT / 'lib/src/services/game_settings_service.dart').read_text(encoding='utf-8')
check('audio playback is gated by the sound setting', 'audioplayers' in audio and 'if (soundEnabled.value) await GameAudioService.' in settings_service)
check('vibration feedback respects setting', 'vibrationEnabled' in (ROOT / 'lib/src/services/game_settings_service.dart').read_text(encoding='utf-8'))

# SSV backend and migration guardrails.
edge = (ROOT / 'supabase/functions/admob-rewarded-hint/index.ts').read_text(encoding='utf-8')
config = (ROOT / 'supabase/config.toml').read_text(encoding='utf-8')
check('AdMob SSV verifies ECDSA signatures and Google key IDs', 'crypto.subtle.verify' in edge and 'verifier-keys.json' in edge and 'key_id' in edge)
check('SSV receipt is tied to server-issued account/stage session', 'prepare_rewarded_hint_secure' in sql and 'record_admob_reward_receipt_ssv' in sql and 'custom_data' in edge and 'user_id' in edge)
check('SSV transaction replay is blocked', 'transaction_id text primary key' in sql and 'session_id uuid not null unique' in sql)
check('external AdMob callback function has JWT verification disabled only for that route', '[functions.admob-rewarded-hint]' in config and 'verify_jwt = false' in config)
check('no app-bundled service-role secrets or signing keystore', all(not (ROOT / name).exists() for name in ['.env','.env.production','android/key.properties','android/app/upload-keystore.jks']))

# Dart delimiters (syntactic sanity only).
dart_files = list((ROOT / 'lib').rglob('*.dart')) + list((ROOT / 'test').rglob('*.dart')) + list((ROOT / 'tool').glob('*.dart'))
failed_dart = []
for path in dart_files:
    if not balanced(path): failed_dart.append(str(path.relative_to(ROOT)))
check('all Dart source delimiters are balanced', not failed_dart, ', '.join(failed_dart[:8]))

# 013 hardening and player-data reset.
migration_013 = (ROOT / 'supabase/migrations/013_security_attempts_hardening.sql').read_text(encoding='utf-8').lower()
reset_sql = (ROOT / 'supabase/operations/manual_player_data_reset.sql').read_text(encoding='utf-8')
reset_service = (ROOT / 'lib/src/services/player_data_reset_service.dart').read_text(encoding='utf-8')
main = (ROOT / 'lib/main.dart').read_text(encoding='utf-8')
competition = (ROOT / 'lib/src/screens/competition_screen.dart').read_text(encoding='utf-8')
check('013 is transactional and does not delete player records', migration_013.count('begin;') == 1 and migration_013.count('commit;') == 1 and 'delete from public.' not in migration_013)
check('friend and challenge INSERT are revoked including PUBLIC', 'revoke insert on public.friendships from public, anon, authenticated' in migration_013 and 'revoke insert on public.player_challenges from public, anon, authenticated' in migration_013)
check('relationship creation uses scoped pending-only RPCs', 'send_friend_request_secure' in migration_013 and "'pending'" in migration_013 and 'create_player_challenge_secure' in migration_013)
check('server attempt table enforces two errors and a 30-second lock', 'wrong_attempts between 0 and 2' in migration_013 and "interval '30 seconds'" in migration_013)
check('normal and interactive completion both pass through attempt checks', migration_013.count('private.lughz_get_attempt_state(v_uid,p_level_id)') >= 2 and 'private.lughz_register_wrong_attempt(v_uid,p_level_id)' in migration_013)
check('Flutter uses secure relationship RPCs instead of direct inserts', 'send_friend_request_secure' in competition and 'create_player_challenge_secure' in competition and not re.search(r"\.from\(['\"](?:friendships|player_challenges)['\"]\)\s*\.insert", '\n'.join(p.read_text(encoding='utf-8') for p in (ROOT / 'lib').rglob('*.dart'))))
check('app startup never calls a player-data reset and still syncs', 'PlayerDataResetService' not in main and 'await SyncService().syncPending()' in main and 'allowSync' not in main)
check('retired reset service is a non-destructive compatibility shim', 'static Future<bool> resetOnce() async => false' in reset_service and 'SharedPreferences' not in reset_service and 'remove(' not in reset_service)
check('legacy guest progress is imported without deleting original values', '_migrateLegacyGuestProgress' in progress and 'lughz_legacy_guest_progress_migrated_v2' in progress and "if (activeScope == 'guest_device')" in progress and '.remove(' not in legacy_progress_migration and 'lughz_progress_v2_guest_device_' in progress)
check('guest progress is merged per account while the source backup is retained', 'mergeGuestProgressLocally' in progress and 'syncGuestProgressImport' in progress and 'guest_device' in progress and 'remove(_guestImportPendingKey)' in progress)
check('live matches restore submissions and use the existing expired-match finalizer', 'live_match_submissions' in (ROOT / 'lib/src/screens/live_match_screen.dart').read_text(encoding='utf-8') and 'finalize_expired_live_match' in (ROOT / 'lib/src/screens/live_match_screen.dart').read_text(encoding='utf-8'))
check('friend challenge lets the server select its actual five match levels', "'p_level_id': null" in competition)
check('global player rank is queried independently of the first leaderboard page', "eq('player_id', user.id).maybeSingle()" in competition and 'myStanding = ownBoardRow' in competition)
check('season rewards can be configured and finalized through migration 019 RPCs', 'admin_set_season_reward' in (ROOT / 'lib/src/screens/admin_screen.dart').read_text(encoding='utf-8') and 'admin_finalize_season' in (ROOT / 'lib/src/screens/admin_screen.dart').read_text(encoding='utf-8'))
check('season leaderboard and claims use server-authoritative RPCs', 'get_season_leaderboard_secure' in competition and 'claim_season_reward_secure' in competition)
check('event score table is surfaced in competition UI', 'player_event_scores' in competition and '_eventCard' in competition)
check('manual cloud reset has an explicit authorization gate', "current_setting('lughz.allow_player_data_reset', true)" in reset_sql and 'YES_DELETE_LUGHZ_PLAYER_DATA' in reset_sql and 'delete from public.player_progress' in reset_sql)

passed = sum(ok for _, ok, _ in checks)
failed = len(checks) - passed
print(f'LUGHZ STATIC PREFLIGHT: {passed}/{len(checks)} passed; {failed} failed')
for name, ok, detail in checks:
    print(('PASS' if ok else 'FAIL') + ' | ' + name + (f' | {detail}' if detail else ''))
if failed: raise SystemExit(1)
