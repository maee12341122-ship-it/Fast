#!/usr/bin/env python3
"""Static preflight checks for the LUGHZ source package.

This script does not replace Dart/Flutter compilation, widget tests, SQL execution,
or an end-to-end test against a real backend. Run it from the Flutter project root.
"""
from __future__ import annotations

import re
import sys
import csv
import xml.etree.ElementTree as ET
from pathlib import Path

try:
    import yaml
except ImportError as exc:  # pragma: no cover - helpful CLI error
    print("MISSING: PyYAML is required (python -m pip install pyyaml)")
    raise SystemExit(2) from exc

ROOT = Path(__file__).resolve().parents[1]
checks: list[tuple[str, bool, str]] = []


def record(name: str, ok: bool, detail: str = "") -> None:
    checks.append((name, ok, detail))


def strip_dart_strings_and_comments(source: str) -> str:
    """Remove Dart comments/string bodies before checking delimiter balance."""
    out: list[str] = []
    i = 0
    n = len(source)
    while i < n:
        # Line comments.
        if source.startswith('//', i):
            end = source.find('\n', i)
            if end < 0:
                break
            out.append('\n')
            i = end + 1
            continue
        # Block comments (nested block comments are supported by Dart).
        if source.startswith('/*', i):
            depth = 1
            i += 2
            while i < n and depth:
                if source.startswith('/*', i):
                    depth += 1
                    i += 2
                elif source.startswith('*/', i):
                    depth -= 1
                    i += 2
                else:
                    if source[i] == '\n':
                        out.append('\n')
                    i += 1
            continue
        # Optional raw string prefix.
        if source[i] in 'rR' and i + 1 < n and source[i + 1] in "'\"":
            i += 1
        # Quoted and triple-quoted strings. Interpolation braces are inside the
        # string token and should not be counted as source delimiters here.
        if source[i] in "'\"":
            quote = source[i]
            triple = source.startswith(quote * 3, i)
            delim = quote * (3 if triple else 1)
            i += len(delim)
            while i < n:
                if source[i] == '\\':
                    i += 2
                    continue
                if source.startswith(delim, i):
                    i += len(delim)
                    break
                i += 1
            out.append(' ')
            continue
        out.append(source[i])
        i += 1
    return ''.join(out)


def balanced_dart_delimiters(path: Path) -> tuple[bool, str]:
    cleaned = strip_dart_strings_and_comments(path.read_text(encoding='utf-8'))
    pairs = {')': '(', ']': '[', '}': '{'}
    stack: list[tuple[str, int]] = []
    for pos, char in enumerate(cleaned):
        if char in '([{':
            stack.append((char, pos))
        elif char in ')]}':
            if not stack or stack[-1][0] != pairs[char]:
                return False, f"unexpected {char} near cleaned offset {pos}"
            stack.pop()
    if stack:
        return False, f"unclosed {stack[-1][0]} at cleaned offset {stack[-1][1]}"
    return True, "balanced delimiters"


# Package metadata and Android XML.
pubspec = yaml.safe_load((ROOT / 'pubspec.yaml').read_text(encoding='utf-8'))
record('pubspec YAML parses', isinstance(pubspec, dict) and 'dependencies' in pubspec)
manifest = ROOT / 'android/app/src/main/AndroidManifest.xml'
try:
    ET.parse(manifest)
    record('Android manifest XML parses', True)
except Exception as exc:
    record('Android manifest XML parses', False, str(exc))

# Cross-platform Gradle bootstrap scripts use the same pinned release and SHA-256.
gradle_sh = (ROOT / 'android/gradlew').read_text(encoding='utf-8')
gradle_bat_path = ROOT / 'android/gradlew.bat'
gradle_bat = gradle_bat_path.read_text(encoding='utf-8') if gradle_bat_path.is_file() else ''
expected_gradle_hash = 'b266d5ff6b90eada6dc3b20cb090e3731302e553a27c5d3e4df1f0d76beaff06'
record('POSIX Gradle bootstrap exists', (ROOT / 'android/gradlew').is_file())
record('Windows Gradle bootstrap exists', gradle_bat_path.is_file())
record('Gradle bootstrap pins version 9.3.1 on both platforms', 'GRADLE_VERSION="9.3.1"' in gradle_sh and 'GRADLE_VERSION=9.3.1' in gradle_bat)
record('Gradle bootstrap verifies official distribution SHA-256', expected_gradle_hash in gradle_sh and expected_gradle_hash in gradle_bat)

# Migration ordering and transaction balance for the new CMS/content migrations.
migration_dir = ROOT / 'supabase/migrations'
required_migrations = [
    '001_lughz_core.sql', '002_live_ops.sql', '003_full_game_systems.sql',
    '004_phase4_relations_admin.sql', '005_live_content_cms.sql',
    '006_world_mode_expansion.sql', '007_catalogue_1000.sql',
    '008_account_recovery_idempotent.sql',
]
for name in required_migrations:
    record(f'migration exists: {name}', (migration_dir / name).is_file())

for name in ['005_live_content_cms.sql', '006_world_mode_expansion.sql', '007_catalogue_1000.sql']:
    sql = (migration_dir / name).read_text(encoding='utf-8')
    balanced_dollar = sql.count('$$') % 2 == 0
    one_transaction = len(re.findall(r'^\s*begin\s*;', sql, re.I | re.M)) == 1 and len(re.findall(r'^\s*commit\s*;', sql, re.I | re.M)) == 1
    record(f'{name}: dollar quoting balanced', balanced_dollar)
    record(f'{name}: transaction begins and commits', one_transaction)

cms_sql = (migration_dir / '005_live_content_cms.sql').read_text(encoding='utf-8')
admin_sql = (migration_dir / '004_phase4_relations_admin.sql').read_text(encoding='utf-8')
for token in [
    'public.is_lughz_admin',
    'lughz_public_content_manifest', 'admin_upsert_world', 'admin_upsert_level',
    'admin_archive_level', 'admin_archive_world', 'admin_get_level_answers',
    'validate_published_level_answer', 'invalid_hints', 'dependency_chain',
]:
    record(f'CMS database contract: {token}', token in cms_sql)
for token in ['private.admin_emails', 'claim_admin_access']:
    record(f'admin identity contract: {token}', token in admin_sql)


account_sql = (migration_dir / '008_account_recovery_idempotent.sql').read_text(encoding='utf-8')
record('008 account migration has balanced dollar quoting', account_sql.count('$$') % 2 == 0)
record('008 account migration is transaction-wrapped',
       len(re.findall(r'^\s*begin\s*;', account_sql, re.I | re.M)) == 1
       and len(re.findall(r'^\s*commit\s*;', account_sql, re.I | re.M)) == 1)
for token in [
    'to_regclass', 'on conflict do nothing', 'pg_policies',
    'lughz_auth_user_created', 'lughz_auth_account_bootstrap_v1',
    "data_type='uuid'", 'where not exists', 'tgenabled in',
    "cmd = 'SELECT'", "cmd = 'UPDATE'", "ilike '%auth.uid()%'",
    "ilike '%player_id%'",
]:
    record(f'008 safe migration guard: {token}', token in account_sql)

# Full content catalogue: preserve all legacy IDs and add exactly 867 new stages.
content_migrations = [
    '003_full_game_systems.sql', '004_phase4_relations_admin.sql',
    '006_world_mode_expansion.sql', '007_catalogue_1000.sql',
    '008_account_recovery_idempotent.sql',
]
row_pattern = re.compile(
    r"\(\s*'([A-Za-z0-9_-]+)'\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*'([a-z_]+)'",
    re.I,
)
migration_rows: list[tuple[str, int, int, str]] = []
for name in content_migrations:
    sql = (migration_dir / name).read_text(encoding='utf-8')
    migration_rows.extend(
        (stage_id, int(world_id), int(level_number), game_type)
        for stage_id, world_id, level_number, game_type in row_pattern.findall(sql)
    )
migration_level_ids = {row[0] for row in migration_rows}
record('SQL seed contains exactly 1,000 unique stage IDs',
       len(migration_rows) == 1000 and len(migration_level_ids) == 1000,
       f'rows={len(migration_rows)}, unique={len(migration_level_ids)}')
record('SQL seed does not silently skip occupied stage slots',
       'where not exists (select 1 from public.levels occupied' not in (migration_dir / '007_catalogue_1000.sql').read_text(encoding='utf-8').lower())
world_counts = {world: 0 for world in range(1, 21)}
world_numbers: dict[int, set[int]] = {world: set() for world in range(1, 21)}
world_modes: dict[int, set[str]] = {world: set() for world in range(1, 21)}
world_mode_counts: dict[int, dict[str, int]] = {world: {} for world in range(1, 21)}
for _, world, number, game_type in migration_rows:
    if world in world_counts:
        world_counts[world] += 1
        world_numbers[world].add(number)
        world_modes[world].add(game_type)
        world_mode_counts[world][game_type] = world_mode_counts[world].get(game_type, 0) + 1
record('each of 20 database worlds has exactly 50 stages',
       all(world_counts[w] == 50 for w in world_counts), str(world_counts))
record('each database world has the complete 1..50 sequence',
       all(world_numbers[w] == set(range(1, 51)) for w in world_numbers))
record('each database world has 20 modes, at least twice each',
       all(len(world_modes[w]) == 20 and min(world_mode_counts[w].values(), default=0) >= 2
           for w in world_modes))

legacy_sql = ''.join((migration_dir / name).read_text(encoding='utf-8') for name in content_migrations[:3])
legacy_ids = set(re.findall(r"values\s*\(\s*'([A-Za-z0-9_-]+)'\s*,", legacy_sql, re.I))
record('all 133 legacy stage IDs remain seeded', len(legacy_ids) == 133,
       f'found {len(legacy_ids)}')
phase7_source = (ROOT / 'lib/src/generated_catalogue_1000.dart').read_text(encoding='utf-8')
record('offline Dart catalogue contains 867 generated stages',
       phase7_source.count('PuzzleLevel(') == 867,
       f"found {phase7_source.count('PuzzleLevel(')}")
content_source = (ROOT / 'lib/src/content.dart').read_text(encoding='utf-8')
phase7_world_source = (ROOT / 'lib/src/content_phase7.dart').read_text(encoding='utf-8')
record('offline catalogue is wired into the main levels list',
       "import 'generated_catalogue_1000.dart'" in content_source
       and '...generatedCatalogueLevels' in content_source)
record('worlds 17..20 are wired without changing the phase 4 migration source',
       "import 'content_phase7.dart'" in content_source
       and '...catalogue1000Worlds' in content_source
       and len(re.findall(r'\bid:\s*(?:17|18|19|20),', phase7_world_source)) == 4)


# First-run guidance, saved settings and social account-recovery wiring.
for rel in [
    'lib/src/services/first_run_service.dart',
    'lib/src/services/game_settings_service.dart',
    'lib/src/screens/settings_screen.dart',
    'test/first_run_service_test.dart',
]:
    record(f'account onboarding/settings source exists: {rel}', (ROOT / rel).is_file())
cloud_source = (ROOT / 'lib/src/services/cloud_service.dart').read_text(encoding='utf-8')
profile_source = (ROOT / 'lib/src/screens/profile_screen.dart').read_text(encoding='utf-8')
puzzle_source = (ROOT / 'lib/src/screens/puzzle_screen.dart').read_text(encoding='utf-8')
home_source = (ROOT / 'lib/src/screens/home_screen.dart').read_text(encoding='utf-8')
record('social OAuth code is removed; email OTP remains',
       'signInWithOAuth' not in cloud_source and 'linkIdentity' not in cloud_source
       and 'sendEmailCode' in cloud_source and 'verifyEmailCode' in cloud_source)
record('profile contains no social sign-in controls',
       'Facebook' not in profile_source and 'facebook' not in profile_source
       and '_signInWithFacebook' not in profile_source)
record('account recovery merges pending and remote cloud progress',
       'syncPending()' in profile_source and 'cloudCoins:' in (ROOT / 'lib/src/services/sync_service.dart').read_text(encoding='utf-8'))
record('saved sessions also restore cloud progress when account screen opens',
       'CloudService.currentUser != null' in profile_source and '_syncPendingSafely()' in profile_source)
record('login and identity-link sync calls are de-duplicated',
       '_syncInFlight' in profile_source and 'AuthChangeEvent.userUpdated' in profile_source)
record('first-install recovery prompt is wired from Home',
       'shouldShowWelcomePrompt' in home_source and 'markWelcomePromptSeen' in home_source
       and 'استعادة تقدمي' in home_source)
record('welcome prompt is only marked after a player choice',
       'markWelcomePromptSeen' in home_source and 'restore == null' in home_source)
record('intro tutorials remain available and engine guides cover other local stages',
       'isIntroLevel' in puzzle_source and 'markTutorialSeen' in puzzle_source
       and 'PuzzleGuide.showFirstVisit' in puzzle_source)
guide_source = (ROOT / 'lib/src/screens/puzzle_guide.dart').read_text(encoding='utf-8')
remote_puzzle_source = (ROOT / 'lib/src/screens/remote_puzzle_screen.dart').read_text(encoding='utf-8')
record('all twenty puzzle engines have dedicated guide content',
       guide_source.count('PuzzleType.') >= 20
       and 'Map<PuzzleType, PuzzleGuideContent>' in guide_source
       and 'PuzzleGuide.content.keys.toSet()' in (ROOT / 'test/puzzle_guide_test.dart').read_text(encoding='utf-8'))
record('engine guides open automatically on local and remote first visits',
       'PuzzleGuide.showFirstVisit' in puzzle_source
       and 'PuzzleGuide.showFirstVisit' in remote_puzzle_source)
record('manual puzzle help is available in local and remote screens',
       'شرح هذا النمط' in puzzle_source and 'شرح هذا النمط' in remote_puzzle_source)
record('Android startup integration test is included',
       (ROOT / 'integration_test/app_start_test.dart').is_file()
       and 'IntegrationTestWidgetsFlutterBinding.ensureInitialized' in (ROOT / 'integration_test/app_start_test.dart').read_text(encoding='utf-8'))
record('functional game settings are wired to game interactions',
       'GameSettingsService.feedback()' in puzzle_source and 'confirmExitEnabled' in puzzle_source)
shell_source = (ROOT / 'lib/src/screens/shell_screen.dart').read_text(encoding='utf-8')
record('functional side navigation drawer exists',
       'drawer: Drawer(' in shell_source and '_drawerDestination' in shell_source
       and 'openDrawer()' in home_source)
notifications_source = (ROOT / 'lib/src/screens/notifications_screen.dart').read_text(encoding='utf-8')
record('functional notifications inbox reuses secured friendship/challenge RPCs',
       "from('friendships')" in notifications_source and "from('player_challenges')" in notifications_source
       and 'respond_to_friend_request' in notifications_source and 'respond_to_challenge' in notifications_source
       and 'NotificationsScreen' in shell_source)
record('settings affect relation and challenge engines',
       'GameSettingsService.feedback()' in (ROOT / 'lib/src/screens/relation_engine.dart').read_text(encoding='utf-8')
       and 'GameSettingsService.feedback()' in (ROOT / 'lib/src/screens/challenge_engine.dart').read_text(encoding='utf-8'))
record('Android manifest has no obsolete OAuth return deep link',
       'io.supabase.flutter' not in (ROOT / 'android/app/src/main/AndroidManifest.xml').read_text(encoding='utf-8')
       and 'login-callback' not in (ROOT / 'android/app/src/main/AndroidManifest.xml').read_text(encoding='utf-8'))

# Public SQL payload must not leak the answer keys for relation/order/selection games.
seed_sql = (migration_dir / '007_catalogue_1000.sql').read_text(encoding='utf-8')
public_payloads = re.findall(r",('\{.*?\}'::jsonb),\d+,true,", seed_sql)
private_answers = re.findall(r"\('(W\d{2}L\d{2})',\s*array\[", seed_sql)
record('SQL migration has 867 private answer records', len(private_answers) == 867,
       f'found {len(private_answers)}')
record('public SQL payloads omit hidden answer structures',
       '"correctIndexes"' not in seed_sql and '"pairs"' not in seed_sql
       and len(public_payloads) == 867,
       f'payloads={len(public_payloads)}')
index_path = ROOT / 'docs/CATALOGUE_1000_INDEX.csv'
try:
    with index_path.open(encoding='utf-8-sig', newline='') as handle:
        index_rows = list(csv.DictReader(handle))
    index_ok = (len(index_rows) == 1000
                and len({row['stage_id'] for row in index_rows}) == 1000
                and all(sum(1 for row in index_rows if int(row['world_id']) == world) == 50
                        for world in range(1, 21)))
except Exception:
    index_rows = []
    index_ok = False
record('catalogue index CSV contains 1,000 unique rows and 50 per world',
       index_ok, f'rows={len(index_rows)}')

generated_ids = set(re.findall(r'\bid:\s*"(W\d{2}L\d{2})"', phase7_source))
private_answer_ids = set(private_answers)
record('generated Dart stage IDs match SQL seed IDs',
       len(generated_ids) == 867 and generated_ids == private_answer_ids,
       f'Dart={len(generated_ids)}, SQL={len(private_answer_ids)}')
record('every generated stage has a second hint',
       phase7_source.count('secondHintText:') == 867,
       f"found {phase7_source.count('secondHintText:')}")


phase6 = (ROOT / 'lib/src/content_phase6.dart').read_text(encoding='utf-8')
helper_ids = {f'L{int(world) * 100 + int(number)}' for world, number in re.findall(r"_(?:choice|select|ordered)\(world:\s*(\d+),\s*number:\s*(\d+)", phase6)}
helper_ids.update(re.findall(r"\bid\s*:\s*'([A-Za-z0-9_-]+)'", phase6))
migration6 = (migration_dir / '006_world_mode_expansion.sql').read_text(encoding='utf-8')
migration6_ids = set(re.findall(r"values\s*\(\s*'([A-Za-z0-9_-]+)'\s*,", migration6, re.I))
record('Phase 6 defines 18 local stage IDs', len(helper_ids) == 18, f'found {len(helper_ids)}')
record('Phase 6 local stages match migration 006 IDs', helper_ids == migration6_ids, f'local={len(helper_ids)}, database={len(migration6_ids)}')

models = (ROOT / 'lib/src/models.dart').read_text(encoding='utf-8')
enum_match = re.search(r'enum\s+PuzzleType\s*\{(.*?)\}', models, re.S)
mode_names = re.findall(r'^\s*(\w+)\s*,?', enum_match.group(1), re.M) if enum_match else []
record('20 puzzle types are declared', len(mode_names) == 20, f'found {len(mode_names)}')
world16_matches = re.findall(
    r'id:\s*"W16L\d{2}"\s*,\s*world:\s*16\s*,\s*number:\s*\d+\s*,\s*type:\s*PuzzleType\.\w+\s*,\s*difficulty:\s*(\d+)',
    phase7_source,
)
record('new championship stages keep difficulty 4 or 5',
       bool(world16_matches) and all(int(value) in (4, 5) for value in world16_matches),
       f'checked {len(world16_matches)} generated world-16 stages')

record('1,000-stage catalogue regression tests exist',
       (ROOT / 'test/catalogue_1000_test.dart').is_file()
       and '1,000 unique stable stage IDs' in (ROOT / 'test/catalogue_1000_test.dart').read_text(encoding='utf-8'))

# The content management service and profile-based administrator entry points.
admin_screen = (ROOT / 'lib/src/screens/admin_content_screen.dart').read_text(encoding='utf-8')
for token in ['admin_upsert_world', 'admin_upsert_level', 'admin_set_level_published', 'admin_archive_level', 'admin_get_level_answers']:
    record(f'in-app CMS calls {token}', token in admin_screen)
record('CMS edits seeded connect-pairs using the public options fallback', "payload['rightItems'] ?? payload['options']" in admin_screen)
record('CMS validates complete answer permutations for shuffled sequence-order payloads', 'order.toSet().containsAll(items)' in admin_screen)
profile = (ROOT / 'lib/src/screens/profile_screen.dart').read_text(encoding='utf-8')
cloud = (ROOT / 'lib/src/services/cloud_service.dart').read_text(encoding='utf-8')
record('profile exposes verified-admin button reactively', 'ValueListenableBuilder<bool>' in profile and 'CloudService.adminNotifier' in profile)
record('admin authority is checked by server RPC', "rpc('claim_admin_access')" in cloud)

# No accidental technical/vendor/demo labels in player-facing screens.
screen_text = '\n'.join(p.read_text(encoding='utf-8') for p in (ROOT / 'lib/src/screens').glob('*.dart'))
for pattern in [r'\bSupabase\b', r'\bsupabase\b', r'\bdemo\b', r'تجريبي', r'تجربة بريد']:
    found = re.search(pattern, screen_text, re.I) is not None
    record(f'player UI hides technical/demo label pattern {pattern}', not found)

# LUGHZ 2.5.0 home atlas, daily challenge, and Hard-profile wiring.
version = str(pubspec.get('version', ''))
record('release version is 2.8.0+14', version == '2.8.0+14', version)
reward_migration = ROOT / 'supabase/migrations/010_reward_economy_rebalance.sql'
reward_source = reward_migration.read_text(encoding='utf-8') if reward_migration.is_file() else ''
record('010 reward migration exists and is transaction-wrapped', reward_migration.is_file() and re.search(r'(?im)^begin;\s*$', reward_source) is not None and reward_source.strip().lower().endswith('commit;') and reward_source.count('$$') % 2 == 0)
record('010 hint unlock is server-authoritative and idempotent', 'player_hint_unlocks' in reward_source and 'unlock_first_hint_secure' in reward_source and 'on conflict(player_id,level_id,hint_number) do nothing' in reward_source)
record('010 daily mission rewards are balanced', all(token in reward_source for token in ['v_reward := 8', 'v_reward := 6']))
record('2.7 reward migration is explained in Arabic docs', '010_reward_economy_rebalance.sql' in (ROOT / 'اقرأني_أولاً_AR.txt').read_text(encoding='utf-8') and 'player_hint_unlocks' in (ROOT / 'docs/PHASE_15_UI_REWARD_REWORK_AR.md').read_text(encoding='utf-8'))
live_migration = ROOT / 'supabase/migrations/009_live_friend_matches.sql'
live_source = live_migration.read_text(encoding='utf-8') if live_migration.is_file() else ''
record('live friend match migration exists and has server answer validation', live_migration.is_file() and 'submit_live_match_answer' in live_source and 'private.level_answers' in live_source)
record('live match scoring is protected from client score writes', 'revoke insert, update, delete on public.live_match_submissions' in live_source and 'v_score :=' in live_source)
record('live match app screen uses Realtime and server RPC', 'onPostgresChanges' in (ROOT / 'lib/src/screens/live_match_screen.dart').read_text(encoding='utf-8') and "submit_live_match_answer" in (ROOT / 'lib/src/screens/live_match_screen.dart').read_text(encoding='utf-8') and "begin_live_match_item" in (ROOT / 'lib/src/screens/live_match_screen.dart').read_text(encoding='utf-8'))
record('live match event scoring is idempotent and server triggered', 'event_match_awards' in live_source and 'award_completed_live_match_events' in live_source and 'after update of status' in live_source.lower())
atlas_path = ROOT / 'lib/src/screens/world_atlas_widget.dart'
atlas_source = atlas_path.read_text(encoding='utf-8') if atlas_path.is_file() else ''
journey_source = (ROOT / 'lib/src/screens/journey_screen.dart').read_text(encoding='utf-8')
settings_source = (ROOT / 'lib/src/screens/settings_screen.dart').read_text(encoding='utf-8')
hard_clock_path = ROOT / 'lib/src/screens/hard_mode_clock.dart'
hard_clock_source = hard_clock_path.read_text(encoding='utf-8') if hard_clock_path.is_file() else ''
settings_service = (ROOT / 'lib/src/services/game_settings_service.dart').read_text(encoding='utf-8')
missions_source = (ROOT / 'lib/src/screens/missions_screen.dart').read_text(encoding='utf-8')
competition_source = (ROOT / 'lib/src/screens/competition_screen.dart').read_text(encoding='utf-8')
record('shared interactive atlas exists and uses all 20 world markers',
       atlas_path.is_file() and 'for (final world in worlds)' in atlas_source
       and 'onWorldTap(world)' in atlas_source)
record('atlas is embedded in Home and Journey screens',
       "import 'world_atlas_widget.dart'" in home_source
       and 'WorldAtlasWidget(' in home_source
       and "import 'world_atlas_widget.dart'" in journey_source
       and 'WorldAtlasWidget(' in journey_source)
record('Home exposes direct playable daily challenge',
       'Widget _dailyChallengeCard' in home_source
       and "label: const Text('ابدأ تحدي اليوم')" in home_source
       and '_playDailyChallenge' in home_source)
record('Missions screen provides a rotating local daily puzzle',
       '_todayChallenge()' in missions_source and '_playDailyChallenge' in missions_source)
record('Hard challenge preference defaults on and is persisted',
       "_hardModeKey = 'lughz_settings_hard_mode_v1'" in settings_service
       and re.search(r'hardModeEnabled\s*=\s*ValueNotifier<bool>\(true\)', settings_service) is not None
       and 'prefs.getBool(_hardModeKey) ?? true' in settings_service
       and 'setBool(_hardModeKey, value)' in settings_service)
record('Hard timer pauses in background and handles expiry without blocking solving',
       hard_clock_path.is_file() and 'didChangeAppLifecycleState' in hard_clock_source
       and 'AppLifecycleState.resumed' in hard_clock_source
       and 'widget.onExpired()' in hard_clock_source
       and 'أكمل الحل، لكن لن تحصل على نجمة السرعة' in hard_clock_source)
record('Hard timer is integrated into local and remote puzzle screens',
       'HardModeClock(' in puzzle_source
       and 'HardModeClock(' in (ROOT / 'lib/src/screens/remote_puzzle_screen.dart').read_text(encoding='utf-8'))
record('Hard expiry limits speed stars in local and server-submitted progress',
       'hardTimeExpired || hintShown' in puzzle_source
       and 'hardTimeExpired: hardTimeExpired' in puzzle_source
       and re.search(r'_hardTimeExpired\s*\?\s*1', (ROOT / 'lib/src/screens/remote_puzzle_screen.dart').read_text(encoding='utf-8')) is not None)
record('Hard mode settings and timing regression tests exist',
       (ROOT / 'test/hard_mode_settings_test.dart').is_file()
       and 'Hard challenge preference persists' in (ROOT / 'test/hard_mode_settings_test.dart').read_text(encoding='utf-8'))
record('friends leaderboard uses accepted relationships and existing global leaderboard',
       "relation['status'] != 'accepted'" in competition_source
       and "from('leaderboard_global')" in competition_source
       and 'friendsLeaderboard' in competition_source)
record('historical Phase 13 documentation records its migration status and feature limits',
       'لم تتم إضافة migration جديدة' in (ROOT / 'docs/PHASE_13_CHANGELOG_AR.md').read_text(encoding='utf-8')
       and 'مباريات 1v1 ليست realtime' in (ROOT / 'docs/PHASE_13_CHANGELOG_AR.md').read_text(encoding='utf-8'))

# Delimiter scan of every Dart file. This is a conservative static check only.
dart_files = list(ROOT.glob('lib/**/*.dart')) + list(ROOT.glob('test/**/*.dart')) + list(ROOT.glob('tool/**/*.dart'))
for path in dart_files:
    ok, detail = balanced_dart_delimiters(path)
    record(f'Dart delimiters: {path.relative_to(ROOT)}', ok, detail)

# AdMob configuration and the google_mobile_ads 9.3.0 release-startup workaround.
ad_source = (ROOT / 'lib/src/services/rewarded_hint_ads.dart').read_text(encoding='utf-8')
gradle = (ROOT / 'android/app/build.gradle').read_text(encoding='utf-8')
manifest = (ROOT / 'android/app/src/main/AndroidManifest.xml').read_text(encoding='utf-8')
proguard = ROOT / 'android/app/proguard-rules.pro'
record('AdMob App ID is configurable through the Android manifest placeholder',
       'System.getenv("ADMOB_APP_ID")' in gradle
       and '${ADMOB_APP_ID}' in manifest
       and 'ADMOB_REWARDED_UNIT_ID' in ad_source)
record('google_mobile_ads release startup keeps WorkManager Room constructor',
       proguard.is_file()
       and '-keep class androidx.work.impl.WorkDatabase_Impl { <init>(); }' in proguard.read_text(encoding='utf-8')
       and "'proguard-rules.pro'" in gradle)

# Basic secret-file check. Public keys are supplied by dart-define and are not
# committed in the source archive; actual key validity needs live configuration.
for forbidden in ['.env', '.env.production', 'android/key.properties', 'android/app/upload-keystore.jks']:
    record(f'no local secret/signing file: {forbidden}', not (ROOT / forbidden).exists())

passed = sum(1 for _, ok, _ in checks if ok)
failed = len(checks) - passed
print(f'LUGHZ STATIC PREFLIGHT: {passed}/{len(checks)} passed; {failed} failed')
for name, ok, detail in checks:
    print(('PASS' if ok else 'FAIL') + ' | ' + name + (f' | {detail}' if detail else ''))

if failed:
    raise SystemExit(1)
