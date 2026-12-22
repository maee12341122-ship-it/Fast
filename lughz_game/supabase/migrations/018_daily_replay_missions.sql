-- LUGHZ 018 - idempotent daily replay tracking and the level-based daily challenge.
-- Apply after migrations 001-017. This migration preserves existing player data.
begin;

-- A level may be solved once per day for daily/weekly mission progress, even
-- when its lifetime player_progress row already exists. The primary key makes
-- retries and repeated sync calls idempotent.
create table if not exists public.player_daily_level_completions (
  player_id uuid not null references auth.users(id) on delete cascade,
  activity_date date not null,
  level_id text not null references public.levels(id) on delete cascade,
  solved_without_hint boolean not null default false,
  completed_at timestamptz not null default now(),
  primary key (player_id, activity_date, level_id)
);

alter table public.player_daily_level_completions enable row level security;
revoke all on table public.player_daily_level_completions from public, anon, authenticated;

-- Backfill each player's original completion day so applying this migration in
-- the middle of a day does not count the same original completion twice.
insert into public.player_daily_level_completions(
  player_id, activity_date, level_id, solved_without_hint, completed_at
)
select
  pp.player_id,
  (pp.completed_at at time zone 'Asia/Aden')::date,
  pp.level_id,
  false,
  pp.completed_at
from public.player_progress pp
where pp.is_completed and pp.completed_at is not null
on conflict (player_id, activity_date, level_id) do nothing;

-- The legacy daily aggregate did not retain the exact no-hint level IDs. Map
-- its old per-day total onto a deterministic subset so weekly progress is
-- preserved when it moves to distinct level IDs.
with ranked as (
  select
    c.player_id,
    c.activity_date,
    c.level_id,
    row_number() over (
      partition by c.player_id, c.activity_date
      order by c.level_id
    ) as row_number,
    coalesce(a.solved_without_hint, 0) as known_no_hint_count
  from public.player_daily_level_completions c
  left join public.player_daily_activity a
    on a.player_id = c.player_id and a.activity_date = c.activity_date
)
update public.player_daily_level_completions c
set solved_without_hint = ranked.row_number <= ranked.known_no_hint_count
from ranked
where c.player_id = ranked.player_id
  and c.activity_date = ranked.activity_date
  and c.level_id = ranked.level_id;

-- Preserve the existing lifetime XP/star rules, but record daily activity
-- before the already-completed return path. A replay on a new day now counts;
-- a second replay of the same level on that date does not count twice.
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
  v_activity_day date := coalesce(p_activity_date, timezone('Asia/Aden', now())::date);
  v_rows integer;
  v_daily_rows integer := 0;
begin
  if v_player is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;

  -- A server-recorded hint always overrides a false client flag.
  v_used_hint := coalesce(p_used_hint, false) or exists (
    select 1
    from public.player_hint_unlocks h
    where h.player_id = v_player and h.level_id = p_level_id
  );
  v_stars := least(
    greatest(coalesce(p_stars, 3), 1),
    case when v_used_hint then 1 else 3 end
  );

  if v_activity_day > timezone('Asia/Aden', now())::date + 1 then
    v_activity_day := timezone('Asia/Aden', now())::date;
  end if;

  -- Count this level once on this activity date, even if it was completed in
  -- a previous week/month. A later no-hint replay can upgrade the same row.
  insert into public.player_daily_level_completions(
    player_id, activity_date, level_id, solved_without_hint
  ) values (
    v_player, v_activity_day, p_level_id, not v_used_hint
  )
  on conflict (player_id, activity_date, level_id) do nothing;
  get diagnostics v_daily_rows = row_count;

  if v_daily_rows > 0 then
    insert into public.player_daily_activity(
      player_id, activity_date, solved, solved_without_hint, coins_earned
    ) values (
      v_player, v_activity_day, 1,
      case when v_used_hint then 0 else 1 end,
      0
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
  ) values (
    v_player, p_level_id, true, v_stars, now()
  )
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
      'ok', true,
      'already_completed', true,
      'stars_added', v_stars_added,
      'coins', (
        select coalesce(w.coins, 0)
        from public.wallets w
        where w.player_id = v_player
      )
    );
  end if;

  -- First lifetime completion only: replaying a stage never pays stage XP twice.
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
    'ok', true,
    'already_completed', false,
    'reward', 0,
    'stars_added', v_stars,
    'coins', (
      select coalesce(w.coins, 0)
      from public.wallets w
      where w.player_id = v_player
    ),
    'xp', v_xp
  );
end;
$$;
revoke all on function private.lughz_apply_verified_completion(text,boolean,integer,integer,date)
  from public, anon, authenticated;

-- Keep the two established daily missions unchanged. The dedicated challenge
-- below is claimed with a concrete stage ID instead of a generic daily count.
create or replace function public.claim_daily_mission_secure(
  p_code text,
  p_activity_date date
) returns jsonb
language plpgsql
security definer
set search_path = ''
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
  if p_activity_date is null or p_activity_date > v_today + 1 then
    return jsonb_build_object('ok', false, 'code', 'invalid_activity_date');
  end if;

  select solved, solved_without_hint
    into v_solved, v_without_hint
  from public.player_daily_activity
  where player_id = v_player and activity_date = p_activity_date;
  v_solved := coalesce(v_solved, 0);
  v_without_hint := coalesce(v_without_hint, 0);

  case p_code
    when 'solve_three' then
      v_eligible := v_solved >= 3;
      v_reward_xp := 30;
    when 'no_hint' then
      v_eligible := v_without_hint >= 1;
      v_reward_xp := 20;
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
returns jsonb
language sql
security definer
set search_path = ''
as $$
  select public.claim_daily_mission_secure(
    p_code, timezone('Asia/Aden', now())::date
  );
$$;
revoke all on function public.claim_daily_mission_secure(text) from public, anon;
grant execute on function public.claim_daily_mission_secure(text) to authenticated;

-- The 60 XP daily challenge is bound to the exact level selected in the app.
-- The server only rewards it if that level has a verified completion for the
-- supplied activity date, and the existing claim primary key prevents duplicates.
create or replace function public.claim_daily_challenge_secure(
  p_level_id text,
  p_activity_date date
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := auth.uid();
  v_today date := timezone('Asia/Aden', now())::date;
  v_reward_xp integer := 60;
  v_rows integer;
begin
  if v_player is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;
  if p_activity_date is null or p_activity_date > v_today + 1 then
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
  ) values (v_player, p_activity_date, 'daily_challenge', 0, v_reward_xp)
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
revoke all on function public.claim_daily_challenge_secure(text,date) from public, anon;
grant execute on function public.claim_daily_challenge_secure(text,date) to authenticated;


-- Weekly progress is based on distinct stage IDs during the week, rather than
-- summing daily replays of the same stage. A no-hint solve on any day upgrades
-- that stage's weekly no-hint status.
create or replace function public.claim_weekly_mission_secure(
  p_code text,
  p_week_start date
) returns jsonb
language plpgsql
security definer
set search_path = ''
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
  if p_week_start is null or p_week_start > v_week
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

commit;
