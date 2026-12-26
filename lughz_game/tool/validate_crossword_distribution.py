#!/usr/bin/env python3
"""Static release gate for the 100 distributed picture-crossword stages."""
from __future__ import annotations
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
checks: list[tuple[str, bool, str]] = []

def record(name: str, ok: bool, detail: str = '') -> None:
    checks.append((name, ok, detail))

levels_path = ROOT / 'lib/src/bonus_crossword_levels.dart'
levels = levels_path.read_text(encoding='utf-8')
ids = re.findall(r"^\s*id:\s*'((?:W\d{2}X\d{2}))'\s*,", levels, re.M)
record('100 bundled crossword IDs are present', len(ids) == 100, f'found={len(ids)}')
record('crossword IDs are unique', len(set(ids)) == 100, f'unique={len(set(ids))}')
world_counts = {world: 0 for world in range(1, 21)}
for stage_id in ids:
    world_counts[int(stage_id[1:3])] += 1
record('each of the 20 worlds has exactly five crossword stages',
       all(value == 5 for value in world_counts.values()), str(world_counts))
record('legacy world-20 IDs are retained',
       all(stage_id in ids for stage_id in ('W20X01', 'W20X02', 'W20X03')))
record('stages use 51..55 in each world',
       all({int(stage_id[-2:]) for stage_id in ids if int(stage_id[1:3]) == world}
           == {1, 2, 3, 4, 5} for world in range(1, 21)))
record('all entries use the new crossword grid model',
       levels.count('crosswordLayout: CrosswordLayout(') == 100,
       f'layouts={levels.count("crosswordLayout: CrosswordLayout(")}')
record('every board has five entries', levels.count('CrosswordEntry(') == 500,
       f'entries={levels.count("CrosswordEntry(")}')
record('first hint text is bundled for all stages', levels.count('hint: ') == 100)
record('second hint text is bundled for all stages', levels.count('secondHintText: ') == 100)
record('all levels use local image assets', levels.count("imageUrl: 'assets/images/crossword/") == 100)

assets = list((ROOT / 'assets/images/crossword').glob('cw_*.jpg'))
record('100 local crossword images exist', len(assets) == 100, f'images={len(assets)}')
valid_images = [p for p in assets if p.stat().st_size > 2048]
record('all crossword images have nontrivial content', len(valid_images) == 100,
       f'valid={len(valid_images)}')

sql_path = ROOT / 'supabase/migrations/023_distributed_crossword_worlds.sql'
sql = sql_path.read_text(encoding='utf-8')
sql_ids = re.findall(r"\('((?:W\d{2}X\d{2}))',\s*\d+,\s*5[1-5]\)", sql)
record('SQL migration preflights 100 stage slots', len(sql_ids) == 100, f'rows={len(sql_ids)}')
crossword_rows = sql.count("'crossword'")
record('SQL migration publishes 100 crossword rows', crossword_rows >= 100,
       f'game_type_rows={crossword_rows}')
record('accepted answers are stored in the private schema',
       'insert into private.level_answers' in sql)
record('public payload does not serialize answer fields',
       "'answer':" not in sql and '"answer":' not in sql)
record('existing player progress is not deleted',
       'delete from public.player_progress' not in sql.lower())
record('CMS ownership is disabled for bundled stages', 'is_live_managed = false' in sql)
record('migration is transaction-wrapped',
       re.search(r'^begin;\s*$', sql, re.I | re.M) is not None and
       re.search(r'^commit;\s*$', sql, re.I | re.M) is not None)

engine = (ROOT / 'lib/src/screens/crossword_grid_engine.dart').read_text(encoding='utf-8')
for token in [
    '_hintedLetterAt', 'HintService.instance.unlockFirstHint',
    'RewardedHintAds.showSecondHintReward', 'LevelSessionService.instance.loadDraft',
    'LevelSessionService.instance.saveDraft', '_progress.complete',
    'SyncService().syncPending', '!_draftReady',
]:
    record(f'crossword gameplay integration: {token}', token in engine)

content = (ROOT / 'lib/src/content.dart').read_text(encoding='utf-8')
record('optional crosswords do not relock worlds',
       'bool isWorldCrosswordBonus' in content and
       '.where((level) => level.number <= 50)' in content)
record('main progression skips optional crosswords',
       'if (isWorldCrosswordBonus(level)) continue;' in content)

world_screen = (ROOT / 'lib/src/screens/world_detail_screen.dart').read_text(encoding='utf-8')
record('world page exposes a dedicated picture-crossword filter',
       'شبكات صور متقاطعة' in world_screen and 'pictureCrosswordFilter' in world_screen)
remote_content = (ROOT / 'lib/src/services/remote_content_service.dart').read_text(encoding='utf-8')
puzzle_screen = (ROOT / 'lib/src/screens/puzzle_screen.dart').read_text(encoding='utf-8')
record('bundled catalogue registers the 100 optional crossword stages',
       'bundledPictureCrosswordLevels' in remote_content and 'bundledCrosswordStageIds' in remote_content)
record('main puzzle screen routes grid layouts to the dedicated engine',
       'CrosswordGridEngine' in puzzle_screen and 'crosswordLayout' in puzzle_screen)

hint_service = (ROOT / 'lib/src/services/hint_service.dart').read_text(encoding='utf-8')
record('account recovery preserves guest first-hint entitlements',
       'mergeGuestEntitlementsIntoAccount' in hint_service and 'hasFirstHint(id, scope:' in hint_service)
record('second hint remains controlled by rewarded-ad availability',
       'RewardedHintAds.showSecondHintReward' in engine and
       'RewardedHintAds.canRequestAds' in engine)

pubspec = (ROOT / 'pubspec.yaml').read_text(encoding='utf-8')
record('package version is 2.8.4+20', 'version: 2.8.4+20' in pubspec)

progress = (ROOT / 'lib/src/services/progress_service.dart').read_text(encoding='utf-8')
sessions = (ROOT / 'lib/src/services/level_session_service.dart').read_text(encoding='utf-8')
profile = (ROOT / 'lib/src/screens/profile_screen.dart').read_text(encoding='utf-8')
record('guest progress merges into the authenticated account',
       'mergeGuestProgressIntoAccount' in progress and 'ownerId' in progress)
record('guest active-stage drafts merge without overwriting account drafts',
       'mergeGuestSessionIntoAccount' in sessions and 'prefs.containsKey(targetKey)' in sessions)
# The current sign-in flow uses the full recovery entry point rather than
# calling the lower-level merge method directly. Keep this gate aligned with
# the public API and verify that all recovery steps precede the cloud sync.
progress_recovery = profile.find(
    'recoveredStages = await _progress.restoreGuestProgressToAccount();'
)
session_merge = profile.find(
    'await LevelSessionService.instance.mergeGuestSessionToAccount();'
)
cloud_restore = profile.find(
    'await LevelSessionService.instance.restoreCloudSession();'
)
cloud_sync = profile.find('await SyncService().syncPending()')
record(
    'account sign-in performs progress/session recovery before cloud sync',
    progress_recovery >= 0
    and session_merge > progress_recovery
    and cloud_restore > session_merge
    and cloud_sync > cloud_restore,
)

failed = [item for item in checks if not item[1]]
for name, ok, detail in checks:
    print(('PASS' if ok else 'FAIL') + ': ' + name + (f' ({detail})' if detail else ''))
print(f'\nRESULT: {len(checks)-len(failed)}/{len(checks)} checks passed')
if failed:
    raise SystemExit(1)
