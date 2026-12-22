-- LUGHZ 019 preflight checks. READ ONLY: run before 019_competition_seasons_security.sql.
-- No rows are changed by this script.

select 'seasons' as object_name, count(*) as row_count from public.seasons
union all
select 'season_rewards', count(*) from public.season_rewards
union all
select 'competitive_match_awards', count(*) from public.competitive_match_awards
union all
select 'live_matches', count(*) from public.live_matches;

-- Confirm the expected helper and tables exist.
select
  to_regprocedure('private.is_lughz_admin()') as admin_check_function,
  to_regprocedure('private.normalize_answer(text)') as answer_normalizer,
  to_regclass('public.player_daily_level_completions') as daily_completion_table,
  to_regclass('public.player_daily_activity') as daily_activity_table,
  to_regclass('public.player_daily_claims') as daily_claim_table,
  to_regclass('public.player_weekly_claims') as weekly_claim_table,
  to_regclass('public.wallet_ledger') as wallet_ledger_table;

-- Existing season constraint status. The migration adds only new columns/constraints.
select conname, pg_get_constraintdef(oid) as definition
from pg_constraint
where conrelid in ('public.seasons'::regclass, 'public.season_rewards'::regclass)
order by conrelid::regclass::text, conname;

-- Existing season reward rows that will remain as-is; rank-based rewards are added separately.
select id, season_id, reward_code, title, xp_required, reward_payload
from public.season_rewards
order by season_id, reward_code;

-- Existing match lifecycle counts (no cleanup is performed by migration 019).
select status, count(*) as matches
from public.live_matches
group by status
order by status;

-- Existing admin helper must return a function, not null.
select to_regprocedure('private.is_lughz_admin()') is not null as admin_helper_available;


-- Must return zero rows before applying the migration if the legacy unique
-- constraint is missing; duplicate codes are not auto-deleted or merged.
select season_id, reward_code, count(*) as duplicate_count
from public.season_rewards
group by season_id, reward_code
having count(*) > 1;

-- Invalid legacy season dates must be reviewed before adding any optional
-- integrity constraint or publishing those rows.
select id, code, starts_at, ends_at
from public.seasons
where ends_at <= starts_at;
