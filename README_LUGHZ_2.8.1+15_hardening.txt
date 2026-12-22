LUGHZ 2.8.1+15 — SECURITY + NON-MATH CONTENT PATCH
================================================

This archive contains ONLY modified and newly added files. It is not the full
Flutter project and it is NOT a completion of all eight planned development
phases.

WHAT THIS PATCH CHANGES
-----------------------
1. Adds Supabase migration 013:
   - Removes direct client INSERT privileges for friendships and challenges.
   - Adds authenticated RPCs that create pending friend requests/challenges.
   - Adds server-side level-attempt state and a 30-second cooldown after two
     incorrect answers.
   - Routes secure normal and interactive level completion through the attempt
     checks and caps stars using server-known hint/attempt history.
   - Keeps the completion reward path and XP formula from migration 012.
2. Updates the Flutter UI/services to use those RPCs and persist guest/offline
   attempt state on the device. Device-clock protection is best-effort offline;
   the authenticated server is authoritative online.
3. Retains per-account progress/sync namespaces, serializes sync, and stops
   unowned local queues from being uploaded under another signed-in account.
4. Performs a one-time local player-data reset on the first launch of this build.
   It clears local progress, balances, hints, attempt state and old pending sync
   queues. It preserves Supabase login sessions and game settings.
5. Adds a separate manual Supabase player-data reset SQL operation. It is NOT a
   migration and contains a confirmation gate. It preserves auth accounts,
   profiles, admins, content and event/season definitions; resets wallets to
   30 coins and heart wallets to 5 hearts.
6. Hardens Android release signing checks and keeps the Android-only Codemagic
   release workflow from the earlier Phase 1 patch.
7. Adds Supabase migration 014 and replaces all 59 math_challenge stages with
   distinct non-arithmetic reasoning/observation questions while preserving IDs.
   Updates the offline 1,000-stage catalogue, legacy Dart content, catalogue
   generator, admin type picker, catalogue index/report and a regression test.

SUPABASE DEPLOYMENT
-------------------
1. Take a fresh backup/export of the production Supabase database first.
2. Run supabase/diagnostics/security_attempts_preflight.sql in the SQL Editor.
   It is read-only. Review duplicate relationships and other returned rows.
3. Apply supabase/migrations/013_security_attempts_hardening.sql.
   This migration is additive and does NOT reset existing player data.
4. Run supabase/diagnostics/math_removal_preflight.sql (read-only), then apply
   supabase/migrations/014_remove_math_challenges.sql. It updates the 59
   bundled arithmetic stages and blocks the retired type. If a custom CMS math
   stage remains, the migration aborts safely and lists the IDs for review.
5. Publish the matching updated Android app. After migration 013, older app
   versions that still insert friendships/challenges directly will no longer
   be able to create those records; coordinate the app release accordingly.
6. ONLY when deliberately ready to erase old player gameplay data, open
   supabase/operations/manual_player_data_reset.sql, review its comments, and
   uncomment the SET LOCAL confirmation line near the top. If that line remains
   commented, the script raises an exception and performs no reset.

DATA RESET SCOPE
----------------
The manual SQL reset deletes progress, XP/stats, wallet-ledger history, social
relationships, challenges/matches, mission claims/progress, hint entitlements,
ad-reward receipts, and player event scores. It does not delete auth.users or
profiles. It restores every existing account to 30 coins and 5 hearts. Content,
worlds, levels, answer keys, admins, event definitions, and season definitions
remain. Local device state is cleared automatically once by the new app build.

NOT YET COMPLETED IN THIS PATCH
-------------------------------
- Completing the cosmetic store, ownership catalogue and purchase RPC.
- Completing season reward claims and their idempotency table/RPC.
- Full live-match readiness, reconnect/restore and abandoned-match lifecycle.
- Reworking and independently validating every one of the 1,000 stage contents;
  this phase replaces the 59 arithmetic stages but does not certify all content.
- Further security work on public answer-guess rate limits and interaction proof
  design (including the memory-match proof model).

VALIDATION LIMITS
-----------------
The catalogue validator passes for 867 generated records, 20 worlds, 50 stages
per world and 19 active puzzle modes. The prior security static preflight passes
58/58 checks. A source-level check also confirms 59 unique migration mappings and
no mathChallenge entries in the bundled 1,000-stage catalogue. Flutter/Dart and psql were not available in the build container, so
flutter analyze, flutter test, SQL execution against PostgreSQL, Android APK/AAB
builds, and live two-account Supabase tests were NOT run. Do not treat this
archive as production-verified until those tests have been run in your own
controlled release process.
