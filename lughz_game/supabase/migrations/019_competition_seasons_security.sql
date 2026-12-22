-- LUGHZ 019 - competition seasons, safe mission dates and live-match recovery.
-- ADDITIVE migration. Apply only after 001-018. Does not reset, delete, or rewrite player progress.
-- Review 019_PREFLIGHT.sql first. Run this file once in Supabase SQL Editor.

begin;

-- ---------------------------------------------------------------------------
-- 1) Bound offline activity dates to a short server-validated window.
-- Asia/Aden remains the canonical game-day timezone. A 72-hour grace window
-- allows a player to sync recent offline play without accepting arbitrary dates.
-- ---------------------------------------------------------------------------

create or replace function private.lughz_apply_verified_completion(
  p_level_id text,
  p_used_hint boolean,
  p_stars integer,
  p_difficulty integer,
  p_activity_date date
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := auth.uid();
  v_stars smallint;
  v_used_hint boolean;
  v_xp integer;
  v_old_stars smallint;
  v_stars_added integer := 0;
  v_today date := timezone('Asia/Aden', now())::date;
  v_activity_day date := coalesce(p_activity_date, timezone('Asia/Aden', now())::date);
  v_rows integer;
  v_daily_rows integer := 0;
begin
  if v_player is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;

  if v_activity_day < v_today - 2 or v_activity_day > v_today then
    return jsonb_build_object('ok', false, 'code', 'invalid_activity_date',
      'server_date', v_today, 'minimum_date', v_today - 2);
  end if;

  v_used_hint := coalesce(p_used_hint, false) or exists (
    select 1 from public.player_hint_unlocks h
    where h.player_id = v_player and h.level_id = p_level_id
  );
  v_stars := least(greatest(coalesce(p_stars, 3), 1),
    case when v_used_hint then 1 else 3 end);

  insert into public.player_daily_level_completions(
    player_id, activity_date, level_id, solved_without_hint
  ) values (v_player, v_activity_day, p_level_id, not v_used_hint)
  on conflict (player_id, activity_date, level_id) do nothing;
  get diagnostics v_daily_rows = row_count;

  if v_daily_rows > 0 then
    insert into public.player_daily_activity(
      player_id, activity_date, solved, solved_without_hint, coins_earned
    ) values (
      v_player, v_activity_day, 1,
      case when v_used_hint then 0 else 1 end, 0
    )
    on conflict (player_id, activity_date) do update set
      solved = public.player_daily_activity.solved + 1,
      solved_without_hint = public.player_daily_activity.solved_without_hint
        + case when v_used_hint then 0 else 1 end;
  elsif not v_used_hint then
    update public.player_daily_level_completions
      set solved_without_hint = true
    where player_id = v_player
      and activity_date = v_activity_day
      and level_id = p_level_id
      and solved_without_hint = false;
    get diagnostics v_daily_rows = row_count;

    if v_daily_rows > 0 then
      insert into public.player_daily_activity(
        player_id, activity_date, solved, solved_without_hint, coins_earned
      ) values (v_player, v_activity_day, 0, 1, 0)
      on conflict (player_id, activity_date) do update set
        solved_without_hint = public.player_daily_activity.solved_without_hint + 1;
    end if;
  end if;

  insert into public.wallets(player_id, coins)
  values (v_player, 0)
  on conflict (player_id) do nothing;

  insert into public.player_progress(
    player_id, level_id, is_completed, stars, completed_at
  ) values (v_player, p_level_id, true, v_stars, now())
  on conflict (player_id, level_id) do nothing;
  get diagnostics v_rows = row_count;

  if v_rows = 0 then
    update public.player_progress
      set is_completed = true,
          stars = greatest(stars, v_stars),
          completed_at = coalesce(completed_at, now())
    where player_id = v_player
      and level_id = p_level_id
      and is_completed = false;
    get diagnostics v_rows = row_count;
  end if;

  if v_rows = 0 then
    select stars into v_old_stars
    from public.player_progress
    where player_id = v_player
      and level_id = p_level_id
      and is_completed = true
    for update;

    if found and v_stars > v_old_stars then
      v_stars_added := v_stars - v_old_stars;
      update public.player_progress
        set stars = v_stars
      where player_id = v_player and level_id = p_level_id;
      update public.player_stats
        set total_stars = total_stars + v_stars_added,
            updated_at = now()
      where player_id = v_player;
    end if;

    return jsonb_build_object(
      'ok', true, 'already_completed', true,
      'stars_added', v_stars_added,
      'coins', (select coalesce(w.coins, 0) from public.wallets w
                where w.player_id = v_player)
    );
  end if;

  v_xp := 10
        + (greatest(1, least(coalesce(p_difficulty, 1), 5)) * 2)
        + (v_stars * 2);

  insert into public.player_stats(
    player_id, xp, completed_levels, total_stars, updated_at
  ) values (v_player, v_xp, 1, v_stars, now())
  on conflict (player_id) do update set
    xp = public.player_stats.xp + excluded.xp,
    completed_levels = public.player_stats.completed_levels + 1,
    total_stars = public.player_stats.total_stars + excluded.total_stars,
    updated_at = now();

  return jsonb_build_object(
    'ok', true, 'already_completed', false, 'reward', 0,
    'stars_added', v_stars,
    'coins', (select coalesce(w.coins, 0) from public.wallets w
              where w.player_id = v_player),
    'xp', v_xp
  );
end;
$$;

revoke all on function private.lughz_apply_verified_completion(text,boolean,integer,integer,date)
  from public, anon, authenticated;

-- Daily claims: only today or the previous two days are accepted.
create or replace function public.claim_daily_mission_secure(
  p_code text, p_activity_date date
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_player uuid := auth.uid();
  v_today date := timezone('Asia/Aden', now())::date;
  v_solved integer := 0;
  v_without_hint integer := 0;
  v_reward_xp integer;
  v_eligible boolean := false;
  v_rows integer;
begin
  if v_player is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;
  if p_activity_date is null or p_activity_date < v_today - 2
     or p_activity_date > v_today then
    return jsonb_build_object('ok', false, 'code', 'invalid_activity_date');
  end if;

  select solved, solved_without_hint into v_solved, v_without_hint
  from public.player_daily_activity
  where player_id = v_player and activity_date = p_activity_date;
  v_solved := coalesce(v_solved, 0);
  v_without_hint := coalesce(v_without_hint, 0);

  case p_code
    when 'solve_three' then
      v_eligible := v_solved >= 3; v_reward_xp := 30;
    when 'no_hint' then
      v_eligible := v_without_hint >= 1; v_reward_xp := 20;
    else
      return jsonb_build_object('ok', false, 'code', 'unknown_mission');
  end case;

  if not v_eligible then
    return jsonb_build_object('ok', false, 'code', 'not_eligible');
  end if;

  insert into public.player_daily_claims(
    player_id, activity_date, mission_code, reward_coins, reward_xp
  ) values (v_player, p_activity_date, p_code, 0, v_reward_xp)
  on conflict (player_id, activity_date, mission_code) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    return jsonb_build_object('ok', true, 'already_claimed', true);
  end if;

  insert into public.player_stats(player_id, xp)
  values (v_player, v_reward_xp)
  on conflict (player_id) do update set
    xp = public.player_stats.xp + excluded.xp,
    updated_at = now();

  return jsonb_build_object('ok', true, 'reward_xp', v_reward_xp, 'coins', 0);
end;
$$;
revoke all on function public.claim_daily_mission_secure(text,date) from public, anon;
grant execute on function public.claim_daily_mission_secure(text,date) to authenticated;

create or replace function public.claim_daily_mission_secure(p_code text)
returns jsonb language sql security definer set search_path = ''
as $$
  select public.claim_daily_mission_secure(
    p_code, timezone('Asia/Aden', now())::date
  );
$$;
revoke all on function public.claim_daily_mission_secure(text) from public, anon;
grant execute on function public.claim_daily_mission_secure(text) to authenticated;

create or replace function public.claim_daily_challenge_secure(
  p_level_id text, p_activity_date date
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_player uuid := auth.uid();
  v_today date := timezone('Asia/Aden', now())::date;
  v_rows integer;
begin
  if v_player is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;
  if p_activity_date is null or p_activity_date < v_today - 2
     or p_activity_date > v_today then
    return jsonb_build_object('ok', false, 'code', 'invalid_activity_date');
  end if;
  if p_level_id is null or not exists (
    select 1
    from public.player_daily_level_completions c
    join public.levels l on l.id = c.level_id
    where c.player_id = v_player
      and c.activity_date = p_activity_date
      and c.level_id = p_level_id
      and l.difficulty >= 3
  ) then
    return jsonb_build_object('ok', false, 'code', 'not_eligible');
  end if;

  insert into public.player_daily_claims(
    player_id, activity_date, mission_code, reward_coins, reward_xp
  ) values (v_player, p_activity_date, 'daily_challenge', 0, 60)
  on conflict (player_id, activity_date, mission_code) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    return jsonb_build_object('ok', true, 'already_claimed', true);
  end if;

  insert into public.player_stats(player_id, xp)
  values (v_player, 60)
  on conflict (player_id) do update set
    xp = public.player_stats.xp + excluded.xp,
    updated_at = now();

  return jsonb_build_object('ok', true, 'reward_xp', 60, 'coins', 0);
end;
$$;
revoke all on function public.claim_daily_challenge_secure(text,date) from public, anon;
grant execute on function public.claim_daily_challenge_secure(text,date) to authenticated;

-- Weekly claims are limited to this ISO week or the immediately preceding one.
create or replace function public.claim_weekly_mission_secure(
  p_code text, p_week_start date
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_player uuid := auth.uid();
  v_week date := date_trunc('week', timezone('Asia/Aden', now()))::date;
  v_solved integer := 0;
  v_without_hint integer := 0;
  v_reward_xp integer;
  v_rows integer;
begin
  if v_player is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;
  if p_week_start is null
     or p_week_start < v_week - 7
     or p_week_start > v_week
     or extract(isodow from p_week_start) <> 1 then
    return jsonb_build_object('ok', false, 'code', 'invalid_week');
  end if;

  select
    count(distinct c.level_id)::integer,
    count(distinct c.level_id) filter (where c.solved_without_hint)::integer
  into v_solved, v_without_hint
  from public.player_daily_level_completions c
  where c.player_id = v_player
    and c.activity_date >= p_week_start
    and c.activity_date < p_week_start + 7;

  case p_code
    when 'solve_fifteen' then
      if v_solved < 15 then
        return jsonb_build_object('ok', false, 'code', 'not_eligible');
      end if;
      v_reward_xp := 40;
    when 'no_hint_five' then
      if v_without_hint < 5 then
        return jsonb_build_object('ok', false, 'code', 'not_eligible');
      end if;
      v_reward_xp := 30;
    else
      return jsonb_build_object('ok', false, 'code', 'unknown_mission');
  end case;

  insert into public.player_weekly_claims(
    player_id, week_start, mission_code, reward_xp
  ) values (v_player, p_week_start, p_code, v_reward_xp)
  on conflict (player_id, week_start, mission_code) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    return jsonb_build_object('ok', true, 'already_claimed', true);
  end if;

  insert into public.player_stats(player_id, xp)
  values (v_player, v_reward_xp)
  on conflict (player_id) do update set
    xp = public.player_stats.xp + excluded.xp,
    updated_at = now();

  return jsonb_build_object('ok', true, 'reward_xp', v_reward_xp);
end;
$$;
revoke all on function public.claim_weekly_mission_secure(text,date) from public, anon;
grant execute on function public.claim_weekly_mission_secure(text,date) to authenticated;

-- ---------------------------------------------------------------------------
-- 2) Seasons: rank-based snapshots and one-time server-side reward claims.
-- Existing xp_required/reward_payload columns and rows remain untouched.
-- Reward values are controlled by admins through the new secure RPC.
-- ---------------------------------------------------------------------------

alter table public.seasons
  add column if not exists finalized_at timestamptz;

alter table public.season_rewards
  add column if not exists rank_from integer,
  add column if not exists rank_to integer,
  add column if not exists reward_coins integer not null default 0,
  add column if not exists reward_xp integer not null default 0;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.season_rewards'::regclass
      and conname = 'season_rewards_season_id_reward_code_key'
  ) and not exists (
    select 1
    from public.season_rewards
    group by season_id, reward_code
    having count(*) > 1
  ) then
    alter table public.season_rewards
      add constraint season_rewards_season_id_reward_code_key
      unique (season_id, reward_code);
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.season_rewards'::regclass
      and conname = 'season_rewards_rank_range_check'
  ) then
    alter table public.season_rewards
      add constraint season_rewards_rank_range_check
      check (
        ((rank_from is null) = (rank_to is null))
        and (rank_from is null or (rank_from >= 1 and rank_to >= rank_from))
      );
  end if;
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.season_rewards'::regclass
      and conname = 'season_rewards_nonnegative_payout_check'
  ) then
    alter table public.season_rewards
      add constraint season_rewards_nonnegative_payout_check
      check (reward_coins >= 0 and reward_xp >= 0);
  end if;
end $$;

create table if not exists public.season_results (
  season_id uuid not null references public.seasons(id) on delete cascade,
  player_id uuid not null references auth.users(id) on delete cascade,
  season_points bigint not null default 0 check (season_points >= 0),
  final_rank bigint not null check (final_rank >= 1),
  finalized_at timestamptz not null default now(),
  primary key (season_id, player_id)
);
alter table public.season_results enable row level security;
revoke all on public.season_results from public, anon, authenticated;
drop policy if exists "published season results readable" on public.season_results;
create policy "published season results readable"
on public.season_results for select to authenticated
using (exists (
  select 1 from public.seasons s
  where s.id = season_id and s.is_published = true
));

create table if not exists public.season_reward_claims (
  season_id uuid not null,
  player_id uuid not null references auth.users(id) on delete cascade,
  reward_id uuid not null references public.season_rewards(id) on delete restrict,
  final_rank bigint not null,
  reward_coins integer not null default 0 check (reward_coins >= 0),
  reward_xp integer not null default 0 check (reward_xp >= 0),
  claimed_at timestamptz not null default now(),
  primary key (season_id, player_id),
  foreign key (season_id, player_id)
    references public.season_results(season_id, player_id) on delete cascade
);
alter table public.season_reward_claims enable row level security;
revoke all on public.season_reward_claims from public, anon, authenticated;

create index if not exists season_results_rank_idx
  on public.season_results(season_id, final_rank);
create index if not exists competitive_match_awards_season_idx
  on public.competitive_match_awards(awarded_at, player_id);

-- New seasons are created as drafts. Admin must configure rewards and publish.
create or replace function public.admin_create_season(
  p_code text, p_title text, p_starts_at timestamptz, p_ends_at timestamptz
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare v_id uuid;
begin
  if not private.is_lughz_admin() then
    return jsonb_build_object('ok', false, 'code', 'admin_required');
  end if;
  if length(trim(coalesce(p_code, ''))) < 2
     or length(trim(coalesce(p_title, ''))) < 3
     or p_starts_at is null or p_ends_at is null
     or p_ends_at <= p_starts_at then
    return jsonb_build_object('ok', false, 'code', 'invalid_input');
  end if;

  insert into public.seasons(code, title, starts_at, ends_at, is_published)
  values (trim(p_code), trim(p_title), p_starts_at, p_ends_at, false)
  returning id into v_id;

  return jsonb_build_object('ok', true, 'id', v_id, 'is_published', false);
exception when unique_violation then
  return jsonb_build_object('ok', false, 'code', 'duplicate_code');
end;
$$;
revoke all on function public.admin_create_season(text,text,timestamptz,timestamptz)
  from public, anon;
grant execute on function public.admin_create_season(text,text,timestamptz,timestamptz)
  to authenticated;

create or replace function public.admin_set_season_reward(
  p_season_id uuid,
  p_reward_code text,
  p_title text,
  p_rank_from integer,
  p_rank_to integer,
  p_reward_coins integer,
  p_reward_xp integer
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare v_reward_id uuid;
begin
  if not private.is_lughz_admin() then
    return jsonb_build_object('ok', false, 'code', 'admin_required');
  end if;
  if p_season_id is null
     or length(trim(coalesce(p_reward_code, ''))) < 2
     or length(trim(coalesce(p_title, ''))) < 2
     or p_rank_from is null or p_rank_from < 1
     or p_rank_to is null or p_rank_to < p_rank_from
     or p_rank_to > 100000
     or p_reward_coins is null or p_reward_coins < 0 or p_reward_coins > 10000
     or p_reward_xp is null or p_reward_xp < 0 or p_reward_xp > 100000 then
    return jsonb_build_object('ok', false, 'code', 'invalid_input');
  end if;
  if not exists (
    select 1 from public.seasons s
    where s.id = p_season_id and s.is_published = false
      and s.finalized_at is null
  ) then
    return jsonb_build_object('ok', false, 'code', 'season_not_editable');
  end if;

  if exists (
    select 1 from public.season_rewards r
    where r.season_id = p_season_id
      and r.reward_code <> p_reward_code
      and r.rank_from is not null
      and int4range(r.rank_from, r.rank_to, '[]')
          && int4range(p_rank_from, p_rank_to, '[]')
  ) then
    return jsonb_build_object('ok', false, 'code', 'rank_range_overlap');
  end if;

  insert into public.season_rewards(
    season_id, reward_code, title, xp_required, reward_payload,
    rank_from, rank_to, reward_coins, reward_xp
  ) values (
    p_season_id, trim(p_reward_code), trim(p_title), 0,
    jsonb_build_object('coins', p_reward_coins, 'xp', p_reward_xp),
    p_rank_from, p_rank_to, p_reward_coins, p_reward_xp
  )
  on conflict (season_id, reward_code) do update set
    title = excluded.title,
    reward_payload = excluded.reward_payload,
    rank_from = excluded.rank_from,
    rank_to = excluded.rank_to,
    reward_coins = excluded.reward_coins,
    reward_xp = excluded.reward_xp
  returning id into v_reward_id;

  return jsonb_build_object('ok', true, 'reward_id', v_reward_id);
end;
$$;
revoke all on function public.admin_set_season_reward(uuid,text,text,integer,integer,integer,integer)
  from public, anon;
grant execute on function public.admin_set_season_reward(uuid,text,text,integer,integer,integer,integer)
  to authenticated;

create or replace function public.admin_finalize_season(p_season_id uuid)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_season public.seasons%rowtype;
  v_count integer;
begin
  if not private.is_lughz_admin() then
    return jsonb_build_object('ok', false, 'code', 'admin_required');
  end if;

  select * into v_season
  from public.seasons
  where id = p_season_id
  for update;
  if not found then
    return jsonb_build_object('ok', false, 'code', 'season_not_found');
  end if;
  if v_season.finalized_at is not null then
    select count(*) into v_count
    from public.season_results where season_id = p_season_id;
    return jsonb_build_object('ok', true, 'already_finalized', true, 'players', v_count);
  end if;
  if v_season.ends_at > now() then
    return jsonb_build_object('ok', false, 'code', 'season_not_ended');
  end if;
  if not exists (
    select 1 from public.season_rewards r
    where r.season_id = p_season_id and r.rank_from is not null
  ) then
    return jsonb_build_object('ok', false, 'code', 'season_rewards_missing');
  end if;

  insert into public.season_results(
    season_id, player_id, season_points, final_rank
  )
  select p_season_id, ranked.player_id, ranked.points,
         rank() over(order by ranked.points desc)
  from (
    select a.player_id, sum(a.points_awarded)::bigint as points
    from public.competitive_match_awards a
    where a.awarded_at >= v_season.starts_at
      and a.awarded_at < v_season.ends_at
    group by a.player_id
  ) ranked
  on conflict (season_id, player_id) do nothing;

  get diagnostics v_count = row_count;
  update public.seasons
    set finalized_at = now(), is_published = true
  where id = p_season_id;

  return jsonb_build_object('ok', true, 'players_added', v_count);
end;
$$;
revoke all on function public.admin_finalize_season(uuid) from public, anon;
grant execute on function public.admin_finalize_season(uuid) to authenticated;

create or replace function public.get_season_leaderboard_secure(
  p_season_id uuid, p_limit integer default 50
) returns table (
  player_id uuid,
  display_name text,
  season_points bigint,
  final_rank bigint
)
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'auth_required';
  end if;
  if not exists (
    select 1 from public.seasons s
    where s.id = p_season_id and s.is_published = true
  ) then
    raise exception 'season_not_found';
  end if;
  return query
    select r.player_id, p.display_name, r.season_points, r.final_rank
    from public.season_results r
    join public.profiles p on p.id = r.player_id
    where r.season_id = p_season_id
    order by r.final_rank, r.player_id
    limit greatest(1, least(coalesce(p_limit, 50), 100));
end;
$$;
revoke all on function public.get_season_leaderboard_secure(uuid,integer) from public, anon;
grant execute on function public.get_season_leaderboard_secure(uuid,integer) to authenticated;

create or replace function public.claim_season_reward_secure(p_season_id uuid)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_result public.season_results%rowtype;
  v_reward public.season_rewards%rowtype;
  v_claim public.season_reward_claims%rowtype;
  v_rows integer;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;

  select * into v_result
  from public.season_results r
  where r.season_id = p_season_id and r.player_id = v_uid;
  if not found then
    return jsonb_build_object('ok', false, 'code', 'no_season_result');
  end if;

  select * into v_reward
  from public.season_rewards r
  where r.season_id = p_season_id
    and r.rank_from is not null
    and v_result.final_rank between r.rank_from and r.rank_to
  order by r.rank_from desc
  limit 1;
  if not found then
    return jsonb_build_object('ok', false, 'code', 'no_reward_for_rank');
  end if;

  insert into public.season_reward_claims(
    season_id, player_id, reward_id, final_rank, reward_coins, reward_xp
  ) values (
    p_season_id, v_uid, v_reward.id, v_result.final_rank,
    v_reward.reward_coins, v_reward.reward_xp
  )
  on conflict (season_id, player_id) do nothing
  returning * into v_claim;
  get diagnostics v_rows = row_count;

  if v_rows = 0 then
    select * into v_claim
    from public.season_reward_claims c
    where c.season_id = p_season_id and c.player_id = v_uid;
    return jsonb_build_object(
      'ok', true, 'already_claimed', true,
      'coins', v_claim.reward_coins, 'xp', v_claim.reward_xp
    );
  end if;

  if v_claim.reward_coins > 0 then
    insert into public.wallets(player_id, coins)
    values (v_uid, 0)
    on conflict (player_id) do nothing;

    update public.wallets
      set coins = coins + v_claim.reward_coins
    where player_id = v_uid;

    insert into public.wallet_ledger(player_id, amount, reason, reference_id)
    values (
      v_uid, v_claim.reward_coins, 'season_reward',
      'season:' || p_season_id::text
    );
  end if;

  if v_claim.reward_xp > 0 then
    insert into public.player_stats(player_id, xp)
    values (v_uid, v_claim.reward_xp)
    on conflict (player_id) do update set
      xp = public.player_stats.xp + excluded.xp,
      updated_at = now();
  end if;

  return jsonb_build_object(
    'ok', true, 'already_claimed', false,
    'coins', v_claim.reward_coins, 'xp', v_claim.reward_xp,
    'rank', v_claim.final_rank
  );
end;
$$;
revoke all on function public.claim_season_reward_secure(uuid) from public, anon;
grant execute on function public.claim_season_reward_secure(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 3) Live match recovery. Any participant can finalize an expired match.
-- At least one scored answer => completed (existing award trigger decides win/draw).
-- No scored answers => expired and no competitive payout.
-- ---------------------------------------------------------------------------

create or replace function public.finalize_expired_live_match(p_match_id uuid)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_match public.live_matches%rowtype;
  v_status text;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;

  select * into v_match
  from public.live_matches m
  where m.id = p_match_id and v_uid in (m.player_one, m.player_two)
  for update;
  if not found then
    return jsonb_build_object('ok', false, 'code', 'match_not_found');
  end if;

  if v_match.status <> 'active' then
    return jsonb_build_object('ok', true, 'status', v_match.status, 'already_finalized', true);
  end if;
  if v_match.ends_at > now() then
    return jsonb_build_object('ok', false, 'code', 'match_still_active');
  end if;

  if v_match.player_one_score > 0 or v_match.player_two_score > 0 then
    v_status := 'completed';
  else
    v_status := 'expired';
  end if;

  update public.live_matches
  set status = v_status, completed_at = now()
  where id = p_match_id and status = 'active';

  return jsonb_build_object('ok', true, 'status', v_status);
end;
$$;
revoke all on function public.finalize_expired_live_match(uuid) from public, anon;
grant execute on function public.finalize_expired_live_match(uuid) to authenticated;

-- Use the same Arabic answer normalizer as solo stages.
create or replace function public.submit_live_match_answer(
  p_match_id uuid, p_level_id text, p_answer text, p_elapsed_ms integer
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_match public.live_matches%rowtype;
  v_answers text[];
  v_score integer;
  v_count integer;
  v_elapsed_ms integer;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;
  if p_answer is null or length(trim(p_answer)) = 0 or length(p_answer) > 200
     or p_elapsed_ms is null or p_elapsed_ms < 0 or p_elapsed_ms > 600000 then
    return jsonb_build_object('ok', false, 'code', 'invalid_input');
  end if;

  select * into v_match
  from public.live_matches
  where id = p_match_id and v_uid in (player_one, player_two)
  for update;
  if not found then
    return jsonb_build_object('ok', false, 'code', 'match_not_found');
  end if;
  if v_match.status <> 'active' or now() > v_match.ends_at then
    if v_match.status = 'active' then
      update public.live_matches
      set status = case
        when player_one_score > 0 or player_two_score > 0 then 'completed'
        else 'expired'
      end,
      completed_at = now()
      where id = p_match_id;
    end if;
    return jsonb_build_object('ok', false, 'code', 'match_finished');
  end if;

  if not exists (
    select 1 from public.live_match_items
    where match_id = p_match_id and level_id = p_level_id
  ) then
    return jsonb_build_object('ok', false, 'code', 'level_not_in_match');
  end if;

  select accepted_answers into v_answers
  from private.level_answers where level_id = p_level_id;
  if not found then
    return jsonb_build_object('ok', false, 'code', 'answer_key_missing');
  end if;

  if not exists (
    select 1 from unnest(v_answers) a
    where private.normalize_answer(a) = private.normalize_answer(p_answer)
  ) then
    return jsonb_build_object('ok', true, 'correct', false, 'code', 'incorrect');
  end if;

  select greatest(0, least(600000,
    (extract(epoch from (now() - started_at)) * 1000)::integer))
  into v_elapsed_ms
  from public.live_match_item_timers
  where match_id = p_match_id and player_id = v_uid and level_id = p_level_id;
  if v_elapsed_ms is null then
    return jsonb_build_object('ok', false, 'code', 'timer_not_found');
  end if;

  v_score := greatest(100, 1000 - (v_elapsed_ms / 1000) * 12);
  insert into public.live_match_submissions(match_id, player_id, level_id, score)
  values (p_match_id, v_uid, p_level_id, v_score)
  on conflict (match_id, player_id, level_id) do nothing;
  get diagnostics v_count = row_count;
  if v_count = 0 then
    return jsonb_build_object('ok', false, 'code', 'already_scored');
  end if;

  if v_uid = v_match.player_one then
    update public.live_matches
    set player_one_score = player_one_score + v_score
    where id = p_match_id returning * into v_match;
  else
    update public.live_matches
    set player_two_score = player_two_score + v_score
    where id = p_match_id returning * into v_match;
  end if;

  if (
    select count(*) from public.live_match_submissions
    where match_id = p_match_id and player_id = v_match.player_one
  ) >= 5 and (
    select count(*) from public.live_match_submissions
    where match_id = p_match_id and player_id = v_match.player_two
  ) >= 5 then
    update public.live_matches
    set status = 'completed', completed_at = now()
    where id = p_match_id returning * into v_match;
  end if;

  return jsonb_build_object(
    'ok', true, 'correct', true, 'score_added', v_score,
    'player_one_score', v_match.player_one_score,
    'player_two_score', v_match.player_two_score,
    'status', v_match.status
  );
end;
$$;
revoke all on function public.submit_live_match_answer(uuid,text,text,integer)
  from public, anon;
grant execute on function public.submit_live_match_answer(uuid,text,text,integer)
  to authenticated;

commit;
