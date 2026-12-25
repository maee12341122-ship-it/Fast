-- LUGHZ 021: complete the reward contract and recover guest progress/session safely.
-- Additive only. Does not delete, reset, or rewrite existing player records.
-- Apply after migrations 001-020. Run once in Supabase SQL Editor.

begin;

-- ---------------------------------------------------------------------------
-- 1) Correct solo-stage payouts. Migration 019 replaced this function but
-- returned reward=0 without crediting levels.reward_coins. This version pays
-- only when a level changes from incomplete to completed, in the same DB
-- transaction as progress/XP. Replays never pay coins again.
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
  v_reward_coins integer := 0;
  v_wallet_coins bigint := 0;
begin
  if v_player is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;

  if v_activity_day < v_today - 2 or v_activity_day > v_today then
    return jsonb_build_object('ok', false, 'code', 'invalid_activity_date',
      'server_date', v_today, 'minimum_date', v_today - 2);
  end if;

  if not exists (
    select 1 from public.levels l
    where l.id = p_level_id and l.is_published = true
  ) then
    return jsonb_build_object('ok', false, 'code', 'level_not_found');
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
      insert into public.player_stats(player_id) values (v_player)
        on conflict (player_id) do nothing;
      update public.player_progress
        set stars = v_stars
      where player_id = v_player and level_id = p_level_id;
      update public.player_stats
        set total_stars = total_stars + v_stars_added,
            updated_at = now()
      where player_id = v_player;
    end if;

    select coalesce(w.coins, 0) into v_wallet_coins
    from public.wallets w where w.player_id = v_player;
    return jsonb_build_object(
      'ok', true, 'already_completed', true,
      'stars_added', v_stars_added,
      'coins', v_wallet_coins,
      'reward_coins', 0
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

  select greatest(0, coalesce(l.reward_coins, 0))
    into v_reward_coins
  from public.levels l where l.id = p_level_id;

  if v_reward_coins > 0 then
    update public.wallets
      set coins = coins + v_reward_coins
    where player_id = v_player
    returning coins into v_wallet_coins;

    insert into public.wallet_ledger(player_id, amount, reason, reference_id)
    values (v_player, v_reward_coins, 'level_completion', 'level:' || p_level_id);
  else
    select coalesce(w.coins, 0) into v_wallet_coins
    from public.wallets w where w.player_id = v_player;
  end if;

  return jsonb_build_object(
    'ok', true, 'already_completed', false,
    'reward', v_reward_coins,
    'reward_coins', v_reward_coins,
    'stars_added', v_stars,
    'coins', v_wallet_coins,
    'xp', v_xp
  );
end;
$$;
revoke all on function private.lughz_apply_verified_completion(text,boolean,integer,integer,date)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2) One-time server-side import of guest progress. The client supplies only
-- stable stage IDs and star counts; XP and coins are derived from server-owned
-- levels rows. A batch UUID makes retries idempotent.
-- ---------------------------------------------------------------------------
create table if not exists public.player_progress_import_batches (
  player_id uuid not null references auth.users(id) on delete cascade,
  batch_id uuid not null,
  imported_at timestamptz not null default now(),
  completed_added integer not null default 0,
  primary key (player_id, batch_id)
);
alter table public.player_progress_import_batches enable row level security;
revoke all on public.player_progress_import_batches from public, anon, authenticated;

create or replace function public.import_guest_progress_secure(
  p_batch_id uuid,
  p_levels jsonb,
  p_achievement_codes text[] default array[]::text[]
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := auth.uid();
  v_item jsonb;
  v_level_id text;
  v_stars smallint;
  v_used_hint boolean;
  v_answer text;
  v_proof jsonb;
  v_check jsonb;
  v_result jsonb;
  v_existing public.player_progress%rowtype;
  v_rows integer;
  v_completed_added integer := 0;
  v_xp_added bigint := 0;
  v_stars_added integer := 0;
  v_coins_added bigint := 0;
  v_seen text[] := array[]::text[];
  v_batch_inserted integer;
  v_today date := timezone('Asia/Aden', now())::date;
begin
  if v_player is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;
  if p_batch_id is null or p_levels is null
     or jsonb_typeof(p_levels) <> 'array'
     or jsonb_array_length(p_levels) > 1500 then
    return jsonb_build_object('ok', false, 'code', 'invalid_payload');
  end if;

  insert into public.player_progress_import_batches(player_id, batch_id)
  values (v_player, p_batch_id)
  on conflict (player_id, batch_id) do nothing;
  get diagnostics v_batch_inserted = row_count;
  if v_batch_inserted = 0 then
    return jsonb_build_object('ok', true, 'already_imported', true,
      'completed_added', 0, 'xp_added', 0, 'coins_added', 0);
  end if;

  for v_item in select value from jsonb_array_elements(p_levels)
  loop
    v_level_id := nullif(trim(coalesce(v_item->>'id', '')), '');
    if v_level_id is null or v_level_id = any(v_seen) then
      continue;
    end if;
    v_seen := array_append(v_seen, v_level_id);

    v_stars := greatest(1, least(3,
      case when coalesce(v_item->>'stars', '') ~ '^[0-9]+$'
           then (v_item->>'stars')::integer else 1 end
    ))::smallint;
    v_used_hint := coalesce(v_item->>'usedHint', 'false') = 'true';
    v_answer := coalesce(v_item->>'answer', '');
    v_proof := v_item->'proof';

    if not exists (
      select 1 from public.levels l
      where l.id = v_level_id and l.is_published = true
    ) then
      continue;
    end if;

    -- Verify guest work against the private answer key or the server's
    -- interaction validator before touching account progress or rewards.
    if jsonb_typeof(v_proof) = 'object' then
      v_check := private.lughz_validate_interaction(v_level_id, v_proof);
      if coalesce(v_check->>'ok', 'false') <> 'true' then
        continue;
      end if;
    else
      if length(trim(v_answer)) = 0 or not exists (
        select 1
        from private.level_answers a
        cross join lateral unnest(a.accepted_answers) as answers(value)
        where a.level_id = v_level_id
          and private.normalize_answer(answers.value) = private.normalize_answer(v_answer)
      ) then
        continue;
      end if;
    end if;

    select * into v_existing
    from public.player_progress p
    where p.player_id = v_player and p.level_id = v_level_id
    for update;

    if found and v_existing.is_completed then
      -- Merge a better verified star result without replaying XP or coin payout.
      if v_stars > v_existing.stars then
        v_rows := v_stars - v_existing.stars;
        insert into public.player_stats(player_id) values (v_player)
          on conflict (player_id) do nothing;
        update public.player_progress
          set stars = v_stars
        where player_id = v_player and level_id = v_level_id;
        update public.player_stats
          set total_stars = total_stars + v_rows,
              updated_at = now()
        where player_id = v_player;
        v_stars_added := v_stars_added + v_rows;
      end if;
      continue;
    end if;

    if jsonb_typeof(v_proof) = 'object' then
      v_result := public.complete_interactive_level_secure(
        v_level_id, v_proof, v_used_hint, v_stars, v_today
      );
    else
      v_result := public.complete_level_secure(
        v_level_id, v_answer, v_used_hint, v_stars, v_today
      );
    end if;

    if coalesce(v_result->>'ok', 'false') = 'true' then
      if coalesce(v_result->>'already_completed', 'false') <> 'true' then
        v_completed_added := v_completed_added + 1;
        v_xp_added := v_xp_added + coalesce((v_result->>'xp')::bigint, 0);
        v_coins_added := v_coins_added + coalesce((v_result->>'reward_coins')::bigint, 0);
        v_stars_added := v_stars_added + coalesce((v_result->>'stars_added')::integer, 0);
      else
        v_stars_added := v_stars_added + coalesce((v_result->>'stars_added')::integer, 0);
      end if;
    end if;
  end loop;

  update public.player_progress_import_batches
    set completed_added = v_completed_added
  where player_id = v_player and batch_id = p_batch_id;

  -- The server validates eligibility against the newly verified progress rows.
  perform public.sync_player_achievements_secure(coalesce(p_achievement_codes, array[]::text[]));

  return jsonb_build_object(
    'ok', true,
    'already_imported', false,
    'completed_added', v_completed_added,
    'xp_added', v_xp_added,
    'stars_added', v_stars_added,
    'coins_added', v_coins_added
  );
end;
$$;
revoke all on function public.import_guest_progress_secure(uuid,jsonb,text[]) from public, anon;
grant execute on function public.import_guest_progress_secure(uuid,jsonb,text[]) to authenticated;

-- ---------------------------------------------------------------------------
-- 3) Cloud session snapshot. The app still writes locally first; these RPCs
-- merely mirror the active level and draft so a signed-in player can resume on
-- another device. They never replace the local save on a failed request.
-- ---------------------------------------------------------------------------
create table if not exists public.player_game_sessions (
  player_id uuid primary key references auth.users(id) on delete cascade,
  level_id text not null references public.levels(id) on delete cascade,
  draft jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  constraint player_game_sessions_draft_object check (jsonb_typeof(draft) = 'object')
);
alter table public.player_game_sessions enable row level security;
revoke all on public.player_game_sessions from public, anon, authenticated;

create or replace function public.save_player_game_session_secure(
  p_level_id text,
  p_draft jsonb
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := auth.uid();
begin
  if v_player is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;
  if p_level_id is null or length(trim(p_level_id)) = 0
     or p_draft is null or jsonb_typeof(p_draft) <> 'object'
     or octet_length(p_draft::text) > 16384 then
    return jsonb_build_object('ok', false, 'code', 'invalid_session');
  end if;
  if not exists (
    select 1 from public.levels l where l.id = trim(p_level_id) and l.is_published = true
  ) then
    return jsonb_build_object('ok', false, 'code', 'level_not_found');
  end if;
  insert into public.player_game_sessions(player_id, level_id, draft, updated_at)
  values (v_player, trim(p_level_id), p_draft, now())
  on conflict (player_id) do update set
    level_id = excluded.level_id,
    draft = excluded.draft,
    updated_at = excluded.updated_at;
  return jsonb_build_object('ok', true);
end;
$$;
revoke all on function public.save_player_game_session_secure(text,jsonb) from public, anon;
grant execute on function public.save_player_game_session_secure(text,jsonb) to authenticated;

create or replace function public.get_player_game_session_secure()
returns table(level_id text, draft jsonb, updated_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'auth_required';
  end if;
  return query
    select s.level_id, s.draft, s.updated_at
    from public.player_game_sessions s
    where s.player_id = auth.uid();
end;
$$;
revoke all on function public.get_player_game_session_secure() from public, anon;
grant execute on function public.get_player_game_session_secure() to authenticated;

create or replace function public.clear_player_game_session_secure()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;
  delete from public.player_game_sessions where player_id = auth.uid();
  return jsonb_build_object('ok', true);
end;
$$;
revoke all on function public.clear_player_game_session_secure() from public, anon;
grant execute on function public.clear_player_game_session_secure() to authenticated;

commit;
