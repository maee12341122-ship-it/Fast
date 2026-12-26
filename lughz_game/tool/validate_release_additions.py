#!/usr/bin/env python3
"""Dependency-free preflight for the LUGHZ recovery/reward/picture-crossword release.

This supplements (never replaces) flutter analyze, flutter test, and applying SQL
migrations to a staging Supabase project.
"""
from __future__ import annotations

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
checks: list[tuple[str, bool, str]] = []


def record(name: str, ok: bool, detail: str = "") -> None:
    checks.append((name, ok, detail))


def read(path: str) -> str:
    file = ROOT / path
    if not file.is_file():
        raise FileNotFoundError(path)
    return file.read_text(encoding="utf-8")


def transaction_ok(sql: str) -> bool:
    return (
        len(re.findall(r"^\s*begin\s*;", sql, re.I | re.M)) == 1
        and len(re.findall(r"^\s*commit\s*;", sql, re.I | re.M)) == 1
        and sql.count("$$") % 2 == 0
    )


try:
    progress = read("lib/src/services/progress_service.dart")
    sessions = read("lib/src/services/level_session_service.dart")
    sync = read("lib/src/services/sync_service.dart")
    profile = read("lib/src/screens/profile_screen.dart")
    economy = read("lib/src/widgets/player_economy_bar.dart")
    puzzle = read("lib/src/screens/puzzle_screen.dart")
    remote_puzzle = read("lib/src/screens/remote_puzzle_screen.dart")
    remote_content = read("lib/src/services/remote_content_service.dart")
    ads = read("lib/src/services/rewarded_hint_ads.dart")
    competition = read("lib/src/screens/competition_screen.dart")
    crosswords = read("lib/src/bonus_crossword_levels.dart")
    models = read("lib/src/models.dart")
    home = read("lib/src/screens/home_screen.dart")
    main_dart = read("lib/main.dart")
    root_codemagic = (ROOT.parent / "codemagic.yaml").read_text(encoding="utf-8")
    sql021 = read("supabase/migrations/021_rewards_recovery_sessions.sql")
    sql022 = read("supabase/migrations/022_picture_crossword_stages.sql")
    sql023 = read("supabase/migrations/023_distributed_crossword_worlds.sql")
    pubspec = read("pubspec.yaml")
    codemagic = read("codemagic.yaml")

    record("021 reward/recovery migration is transactional", transaction_ok(sql021))
    record("022 picture crossword migration is transactional", transaction_ok(sql022))
    record("021 pays stage coins from server-owned reward_coins", "l.reward_coins" in sql021 and "level_completion" in sql021 and "already_completed" in sql021)
    record("021 avoids client-supplied XP and coin payouts", "p_xp" not in sql021 and "p_coins" not in sql021)
    record("guest import validates text answers and interaction proofs", "private.level_answers" in sql021 and "private.lughz_validate_interaction" in sql021)
    record("guest import is idempotent per account and batch", "player_progress_import_batches" in sql021 and "on conflict (player_id, batch_id) do nothing" in sql021)
    record("cloud session save/restore/clear RPCs exist", all(name in sql021 for name in ["save_player_game_session_secure", "get_player_game_session_secure", "clear_player_game_session_secure"]))
    record("guest progress is copied locally without deleting its source", "mergeGuestProgressLocally" in progress and "guest_device" in progress and "remove(_guestImportPendingKey)" in progress)
    record("pending guest import retries after auth/network recovery", "syncGuestProgressImport" in progress and "import_guest_progress_secure" in progress and "SyncService().syncPending" in profile)
    record("profile auth flow restores guest progression and active session", all(name in profile for name in ["restoreGuestProgressToAccount", "mergeGuestSessionToAccount", "restoreCloudSession"]))
    record("cloud session restores only newer snapshots", "cloudUpdated.isBefore(localUpdated)" in sessions)
    record("offline session clear cannot resurrect old cloud stage", "_pendingCloudClearKey" in sessions and "clear_player_game_session_secure" in sessions)
    record("session cloud writes are serialized", "_cloudWriteTail" in sessions)
    record("sync restores guest data before cloud snapshot", "mergeGuestProgressLocally" in sync and "restoreCloudSession" in sync)
    record("wallet/XP bar is mounted in both puzzle shells", "PlayerEconomyBar" in puzzle and "PlayerEconomyBar" in remote_puzzle)
    record("local reward changes notify the live UI", progress.count("progressRevisionNotifier.value++") >= 3)
    record("season reward claim refreshes local wallet cache", "SyncService().syncPending()" in competition and "SEASON REWARD SNAPSHOT DEFERRED" in competition)
    record("competition sections load independently", "_safeRows" in competition and "seasons (migration 019)" in competition)
    record("ads default to disabled and interstitial cadence is ten stages", "defaultValue: false" in ads and "interstitialEveryCompletedLevels = 10" in ads)
    record("remote crossword publishes answer length but not answer", "answerLength" in models and "solutionLength" in models and "answerLength:" in remote_content and "answer: '', // The accepted answer is only kept in private.level_answers." in remote_content)

    # The 2026 catalogue replaced the three original 022 image names with 100
    # bundled JPG boards. Validate the actual packaged source of truth instead
    # of searching for obsolete PNG names in the Dart catalogue.
    bundled_ids = re.findall(r"^\s*id:\s*'((?:W\d{2}X\d{2}))'\s*,", crosswords, re.M)
    image_paths = re.findall(r"imageUrl:\s*'([^']+)'", crosswords)
    valid_image_paths = [
        path for path in image_paths
        if (ROOT / path).is_file() and (ROOT / path).stat().st_size > 2048
    ]
    record(
        "all 100 bundled crossword boards have packaged offline images",
        len(bundled_ids) == 100 and len(set(bundled_ids)) == 100
        and len(image_paths) == 100 and len(valid_image_paths) == 100,
        f"stages={len(bundled_ids)}, image_refs={len(image_paths)}, valid_images={len(valid_image_paths)}",
    )
    record(
        "crossword bonus stages are registered before app startup for offline play",
        all(stage in bundled_ids for stage in ["W20X01", "W20X02", "W20X03", "W20X04", "W20X05"])
        and "...bundledPictureCrosswordLevels" in remote_content
        and "captureBundledCatalogue" in remote_content
        and "RemoteContentService.captureBundledCatalogue();" in main_dart
        and main_dart.index("RemoteContentService.captureBundledCatalogue();") < main_dart.index("runApp("),
    )
    record(
        "023 replaces legacy W20X01 image with its bundled offline board",
        '"imageUrl":"assets/images/crossword/cw_20_01.jpg"' in sql023
        and "public_payload = excluded.public_payload" in sql023,
    )
    record(
        "023 replaces legacy W20X02 image with its bundled offline board",
        '"imageUrl":"assets/images/crossword/cw_20_02.jpg"' in sql023
        and "public_payload = excluded.public_payload" in sql023,
    )
    record(
        "023 replaces legacy W20X03 image with its bundled offline board",
        '"imageUrl":"assets/images/crossword/cw_20_03.jpg"' in sql023
        and "public_payload = excluded.public_payload" in sql023,
    )
    record("home restores a remote active stage before choosing a fallback", "RemoteContentService.refresh()" in home and "levelById(activeId) == null" in home)
    record("root and project Codemagic workflows are identical", root_codemagic == codemagic)
    record("crossword server seed contains three protected answers", all(stage in sql022 for stage in ["W20X01", "W20X02", "W20X03"]) and "private.level_answers" in sql022)
    record("image asset directory is declared", "- assets/images/" in pubspec)
    record("new regression tests are present", all((ROOT / f"test/{name}").is_file() for name in ["picture_crossword_stages_test.dart", "ads_disabled_by_default_test.dart", "recovery_reward_migrations_test.dart"]))
    record("Codemagic runs the additive preflight", "validate_release_additions.py" in codemagic)
except Exception as exc:
    print(f"PREFLIGHT COULD NOT RUN: {exc}")
    raise SystemExit(2)

failed = [item for item in checks if not item[1]]
for name, ok, detail in checks:
    print(f"{'PASS' if ok else 'FAIL'} | {name}" + (f" | {detail}" if detail else ""))
print(f"LUGHZ ADDITIONAL PREFLIGHT: {len(checks) - len(failed)}/{len(checks)} passed; {len(failed)} failed")
raise SystemExit(1 if failed else 0)
