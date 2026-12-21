-- LUGHZ 012 - additive economy, hint hearts, achievements and competition.
-- Data-preserving: no player progress, balances, level identifiers, catalogue
-- rows, admin accounts or historical awards are deleted or rewritten here.
-- Review the live Supabase migration ledger before applying this file. Apply
-- to a staging project first; never replay migrations 001-011 as part of this.
begin;

-- ---------------------------------------------------------------------------
-- 1) Coins are no longer awarded by solo level completion or ordinary missions.
-- Existing wallet values are deliberately untouched; only the default changes.
alter table public.wallets alter column coins set default 0;

-- Ensure future accounts get a zero starting balance without changing existing
-- wallets. Keep the existing trigger and profile bootstrap semantics intact.
create or replace function public.lughz_account_bootstrap_v1()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(nullif(new.raw_user_meta_data->>'display_name', ''), 'لاعب جديد'))
  on conflict (id) do nothing;

  insert into public.wallets (player_id, coins)
  values (new.id, 0)
  on conflict (player_id) do nothing;
  return new;
end;
$$;

-- Migration 001 installs this trigger function under the original trigger
-- name. Replace its body too, otherwise the old function would still seed
-- new accounts with 30 coins even after the wallet default changes.
create or replace function public.on_user_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(nullif(new.raw_user_meta_data->>'display_name', ''), 'لاعب جديد'))
  on conflict (id) do nothing;

  insert into public.wallets (player_id, coins)
  values (new.id, 0)
  on conflict (player_id) do nothing;
  return new;
end;
$$;

-- This same function name is used by the optional 008 trigger as well.

-- Shared, idempotent completion writer. XP depends only on difficulty/stars;
-- stars and level progress are preserved and the coin balance is untouched.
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
begin
  if v_player is null then
    return jsonb_build_object('ok', false, 'code', 'auth_required');
  end if;
  -- Never trust a false client flag when a hint entitlement is already recorded
  -- by the server. A hinted solve can earn at most one star.
  v_used_hint := coalesce(p_used_hint, false) or exists (
    select 1 from public.player_hint_unlocks h
     where h.player_id = v_player and h.level_id = p_level_id
  );
  v_stars := least(greatest(coalesce(p_stars, 3), 1), case when v_used_hint then 1 else 3 end);
  if v_activity_day > timezone('Asia/Aden', now())::date + 1 then
    v_activity_day := timezone('Asia/Aden', now())::date;
  end if;

  insert into public.wallets(player_id, coins) values (v_player, 0)
  on conflict (player_id) do nothing;

  insert into public.player_progress(player_id, level_id, is_completed, stars, completed_at)
  values (v_player, p_level_id, true, v_stars, now())
  on conflict (player_id, level_id) do nothing;
  get diagnostics v_rows = row_count;

  if v_rows = 0 then
    update public.player_progress
      set is_completed = true,
          stars = greatest(stars, v_stars),
          completed_at = coalesce(completed_at, now())
      where player_id = v_player and level_id = p_level_id and is_completed = false;
    get diagnostics v_rows = row_count;
  end if;

  if v_rows = 0 then
    select stars into v_old_stars from public.player_progress
      where player_id = v_player and level_id = p_level_id and is_completed = true
      for update;
    if found and v_stars > v_old_stars then
      v_stars_added := v_stars - v_old_stars;
      update public.player_progress set stars = v_stars
        where player_id = v_player and level_id = p_level_id;
      update public.player_stats
        set total_stars = total_stars + v_stars_added, updated_at = now()
        where player_id = v_player;
    end if;
    return jsonb_build_object('ok', true, 'already_completed', true,
      'stars_added', v_stars_added,
      'coins', (select coalesce(w.coins, 0) from public.wallets w where w.player_id = v_player));
  end if;

  -- XP is a separate progression unit. It is deliberately independent of
  -- the legacy reward_coins column, which no longer drives solo rewards.
  v_xp := 10
        + (greatest(1, least(coalesce(p_difficulty, 1), 5)) * 2)
        + (v_stars * 2);

  insert into public.player_stats(player_id, xp, completed_levels, total_stars, updated_at)
  values (v_player, v_xp, 1, v_stars, now())
  on conflict (player_id) do update set
    xp = public.player_stats.xp + excluded.xp,
    completed_levels = public.player_stats.completed_levels + 1,
    total_stars = public.player_stats.total_stars + excluded.total_stars,
    updated_at = now();

  insert into public.player_daily_activity(player_id, activity_date, solved, solved_without_hint, coins_earned)
  values (v_player, v_activity_day, 1,
          case when v_used_hint then 0 else 1 end, 0)
  on conflict (player_id, activity_date) do update set
    solved = public.player_daily_activity.solved + 1,
    solved_without_hint = public.player_daily_activity.solved_without_hint
      + case when v_used_hint then 0 else 1 end;

  return jsonb_build_object('ok', true, 'already_completed', false,
    'reward', 0, 'stars_added', v_stars, 'coins',
    (select coalesce(w.coins, 0) from public.wallets w where w.player_id = v_player),
    'xp', v_xp);
end;
$$;
revoke all on function private.lughz_apply_verified_completion(text,boolean,integer,integer,date) from public, anon, authenticated;

create or replace function public.complete_level_secure(
  p_level_id text,
  p_answer text,
  p_used_hint boolean,
  p_stars integer,
  p_activity_date date
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_difficulty integer;
begin
  select difficulty into v_difficulty
  from public.levels where id = p_level_id and is_published = true;
  if not found then return jsonb_build_object('ok', false, 'code', 'level_not_found'); end if;

  if not exists (
    select 1 from private.level_answers a
    cross join lateral unnest(a.accepted_answers) as answers(value)
    where a.level_id = p_level_id
      and private.normalize_answer(answers.value) = private.normalize_answer(p_answer)
  ) then
    return jsonb_build_object('ok', false, 'code', 'wrong_answer');
  end if;

  return private.lughz_apply_verified_completion(
    p_level_id, p_used_hint, p_stars, v_difficulty, p_activity_date
  );
end;
$$;
revoke all on function public.complete_level_secure(text,text,boolean,integer,date) from public, anon;
grant execute on function public.complete_level_secure(text,text,boolean,integer,date) to authenticated;

-- Backward-compatible wrapper for older installed app versions.
create or replace function public.complete_level_secure(
  p_level_id text, p_answer text, p_used_hint boolean default false, p_stars integer default 3
) returns jsonb language sql security definer set search_path = '' as $$
  select public.complete_level_secure(
    p_level_id, p_answer, p_used_hint, p_stars, timezone('Asia/Aden', now())::date
  );
$$;
revoke all on function public.complete_level_secure(text,text,boolean,integer) from public, anon;
grant execute on function public.complete_level_secure(text,text,boolean,integer) to authenticated;

-- Ordinary missions give XP only. Legacy coin-earning mission codes are
-- intentionally rejected; reward_coins is retained at zero for old clients.
alter table public.player_daily_claims
  add column if not exists reward_xp integer not null default 0 check (reward_xp >= 0);
alter table public.player_daily_claims
  drop constraint if exists player_daily_claims_reward_coins_check;
alter table public.player_daily_claims
  add constraint player_daily_claims_reward_coins_check check (reward_coins >= 0);

create or replace function public.claim_daily_mission_secure(p_code text, p_activity_date date)
returns jsonb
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
  if v_player is null then return jsonb_build_object('ok', false, 'code', 'auth_required'); end if;
  -- Accept delayed offline claims for a bounded window, but never future days.
  if p_activity_date is null or p_activity_date > v_today + 1 then
    return jsonb_build_object('ok', false, 'code', 'invalid_activity_date');
  end if;
  select solved, solved_without_hint into v_solved, v_without_hint
  from public.player_daily_activity
  where player_id = v_player and activity_date = p_activity_date;
  v_solved := coalesce(v_solved, 0);
  v_without_hint := coalesce(v_without_hint, 0);
  case p_code
    when 'solve_three' then v_eligible := v_solved >= 3; v_reward_xp := 30;
    when 'no_hint' then v_eligible := v_without_hint >= 1; v_reward_xp := 20;
    else return jsonb_build_object('ok', false, 'code', 'unknown_mission');
  end case;
  if not v_eligible then return jsonb_build_object('ok', false, 'code', 'not_eligible'); end if;

  insert into public.player_daily_claims(player_id, activity_date, mission_code, reward_coins, reward_xp)
  values (v_player, p_activity_date, p_code, 0, v_reward_xp)
  on conflict (player_id, activity_date, mission_code) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then return jsonb_build_object('ok', true, 'already_claimed', true); end if;

  insert into public.player_stats(player_id, xp) values (v_player, v_reward_xp)
  on conflict (player_id) do update set xp = public.player_stats.xp + excluded.xp, updated_at = now();
  return jsonb_build_object('ok', true, 'reward_xp', v_reward_xp, 'coins', 0);
end;
$$;
revoke all on function public.claim_daily_mission_secure(text,date) from public, anon;
grant execute on function public.claim_daily_mission_secure(text,date) to authenticated;

-- Backward-compatible wrapper for older installed app versions.
create or replace function public.claim_daily_mission_secure(p_code text)
returns jsonb language sql security definer set search_path = '' as $$
  select public.claim_daily_mission_secure(p_code, timezone('Asia/Aden', now())::date);
$$;
revoke all on function public.claim_daily_mission_secure(text) from public, anon;
grant execute on function public.claim_daily_mission_secure(text) to authenticated;

-- Weekly missions are also XP-only and have a unique server-side claim key.
create table if not exists public.player_weekly_claims (
  player_id uuid not null references auth.users(id) on delete cascade,
  week_start date not null,
  mission_code text not null,
  reward_xp integer not null check (reward_xp >= 0),
  claimed_at timestamptz not null default now(),
  primary key (player_id, week_start, mission_code)
);
alter table public.player_weekly_claims enable row level security;
drop policy if exists "own weekly claims visible" on public.player_weekly_claims;
create policy "own weekly claims visible" on public.player_weekly_claims
  for select to authenticated using (player_id = auth.uid());
revoke insert, update, delete on public.player_weekly_claims from anon, authenticated;

create or replace function public.claim_weekly_mission_secure(p_code text, p_week_start date)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_player uuid := auth.uid();
  v_week date := date_trunc('week', timezone('Asia/Aden', now()))::date;
  v_solved integer := 0;
  v_without_hint integer := 0;
  v_reward_xp integer;
  v_rows integer;
begin
  if v_player is null then return jsonb_build_object('ok', false, 'code', 'auth_required'); end if;
  if p_week_start is null or p_week_start > v_week
      or extract(isodow from p_week_start) <> 1 then
    return jsonb_build_object('ok', false, 'code', 'invalid_week');
  end if;
  select coalesce(sum(solved), 0), coalesce(sum(solved_without_hint), 0)
    into v_solved, v_without_hint
    from public.player_daily_activity
   where player_id = v_player and activity_date >= p_week_start and activity_date < p_week_start + 7;
  case p_code
    when 'solve_fifteen' then
      if v_solved < 15 then return jsonb_build_object('ok', false, 'code', 'not_eligible'); end if;
      v_reward_xp := 40;
    when 'no_hint_five' then
      if v_without_hint < 5 then return jsonb_build_object('ok', false, 'code', 'not_eligible'); end if;
      v_reward_xp := 30;
    else return jsonb_build_object('ok', false, 'code', 'unknown_mission');
  end case;
  insert into public.player_weekly_claims(player_id, week_start, mission_code, reward_xp)
  values (v_player, p_week_start, p_code, v_reward_xp)
  on conflict (player_id, week_start, mission_code) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then return jsonb_build_object('ok', true, 'already_claimed', true); end if;
  insert into public.player_stats(player_id, xp) values (v_player, v_reward_xp)
  on conflict (player_id) do update set xp = public.player_stats.xp + excluded.xp, updated_at = now();
  return jsonb_build_object('ok', true, 'reward_xp', v_reward_xp);
end;
$$;
revoke all on function public.claim_weekly_mission_secure(text,date) from public, anon;
grant execute on function public.claim_weekly_mission_secure(text,date) to authenticated;

-- ---------------------------------------------------------------------------
-- 2) Heart wallet and per-level hint entitlements. No coin debit exists.
alter table public.player_hint_unlocks
  drop constraint if exists player_hint_unlocks_hint_number_check;
alter table public.player_hint_unlocks
  add constraint player_hint_unlocks_hint_number_check check (hint_number in (1, 2));

drop policy if exists "own hint unlocks visible" on public.player_hint_unlocks;
create policy "own hint unlocks visible" on public.player_hint_unlocks
  for select to authenticated using (player_id = auth.uid());

create table if not exists public.player_hint_wallets (
  player_id uuid primary key references auth.users(id) on delete cascade,
  hearts smallint not null default 5 check (hearts between 0 and 5),
  next_heart_at timestamptz,
  updated_at timestamptz not null default now()
);
alter table public.player_hint_wallets enable row level security;
drop policy if exists "own hint wallet visible" on public.player_hint_wallets;
create policy "own hint wallet visible" on public.player_hint_wallets
  for select to authenticated using (player_id = auth.uid());
revoke insert, update, delete on public.player_hint_wallets from anon, authenticated;

create or replace function public.unlock_first_hint_heart_secure(p_level_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_player uuid := auth.uid();
  v_hearts integer;
  v_next timestamptz;
  v_gained integer;
  v_rows integer;
  v_level text := trim(coalesce(p_level_id, ''));
begin
  if v_player is null then return jsonb_build_object('ok', false, 'code', 'auth_required'); end if;
  if v_level = '' or not exists(select 1 from public.levels where id = v_level and is_published = true) then
    return jsonb_build_object('ok', false, 'code', 'level_not_found');
  end if;
  insert into public.player_hint_wallets(player_id, hearts) values (v_player, 5)
  on conflict (player_id) do nothing;
  select hearts, next_heart_at into v_hearts, v_next
  from public.player_hint_wallets where player_id = v_player for update;

  if v_hearts < 5 and v_next is not null and now() >= v_next then
    v_gained := 1 + floor(extract(epoch from (now() - v_next)) / 1800)::integer;
    v_hearts := least(5, v_hearts + v_gained);
    if v_hearts = 5 then v_next := null;
    else v_next := v_next + make_interval(secs => v_gained * 1800); end if;
  end if;

  if exists(select 1 from public.player_hint_unlocks
    where player_id = v_player and level_id = v_level and hint_number = 1) then
    update public.player_hint_wallets set hearts = v_hearts, next_heart_at = v_next, updated_at = now()
    where player_id = v_player;
    return jsonb_build_object('ok', true, 'already_unlocked', true, 'hearts', v_hearts, 'next_heart_at', v_next);
  end if;
  if v_hearts <= 0 then
    update public.player_hint_wallets set hearts = v_hearts, next_heart_at = v_next, updated_at = now()
    where player_id = v_player;
    return jsonb_build_object('ok', false, 'code', 'no_hearts', 'hearts', 0, 'next_heart_at', v_next);
  end if;

  insert into public.player_hint_unlocks(player_id, level_id, hint_number)
  values (v_player, v_level, 1) on conflict do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    return jsonb_build_object('ok', true, 'already_unlocked', true, 'hearts', v_hearts, 'next_heart_at', v_next);
  end if;

  v_hearts := v_hearts - 1;
  if v_hearts = 4 and v_next is null then v_next := now() + interval '30 minutes'; end if;
  update public.player_hint_wallets set hearts = v_hearts, next_heart_at = v_next, updated_at = now()
  where player_id = v_player;
  return jsonb_build_object('ok', true, 'already_unlocked', false, 'hearts', v_hearts, 'next_heart_at', v_next);
end;
$$;
revoke all on function public.unlock_first_hint_heart_secure(text) from public, anon;
grant execute on function public.unlock_first_hint_heart_secure(text) to authenticated;
-- Disable the old 010 endpoint which charged coins; all clients now use the heart RPC.
revoke all on function public.unlock_first_hint_secure(text) from public, anon, authenticated;

-- AdMob Server-Side Verification receipts. Only the Edge Function (service
-- role) can insert receipts after validating Google's ECDSA signature.
create table if not exists public.admob_hint_ad_sessions (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references auth.users(id) on delete cascade,
  level_id text not null references public.levels(id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '30 minutes'),
  consumed_at timestamptz
);
create index if not exists admob_hint_ad_sessions_player_level_idx
  on public.admob_hint_ad_sessions(player_id, level_id, expires_at);
alter table public.admob_hint_ad_sessions enable row level security;
revoke all on public.admob_hint_ad_sessions from public, anon, authenticated;

create table if not exists public.admob_reward_receipts (
  transaction_id text primary key,
  session_id uuid not null unique references public.admob_hint_ad_sessions(id) on delete cascade,
  player_id uuid not null references auth.users(id) on delete cascade,
  level_id text not null,
  ad_unit text not null,
  reward_item text not null default '',
  reward_amount integer not null check (reward_amount > 0),
  rewarded_at timestamptz not null,
  received_at timestamptz not null default now(),
  consumed_at timestamptz
);
alter table public.admob_reward_receipts enable row level security;
revoke all on public.admob_reward_receipts from public, anon, authenticated;

create or replace function public.prepare_rewarded_hint_secure(p_level_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_player uuid := auth.uid();
  v_session uuid;
  v_level text := trim(coalesce(p_level_id, ''));
begin
  if v_player is null then return jsonb_build_object('ok', false, 'code', 'auth_required'); end if;
  if v_level = '' or not exists(select 1 from public.levels where id = v_level and is_published = true) then
    return jsonb_build_object('ok', false, 'code', 'level_not_found');
  end if;
  insert into public.admob_hint_ad_sessions(player_id, level_id)
  values (v_player, v_level) returning id into v_session;
  return jsonb_build_object('ok', true, 'session_id', v_session);
end;
$$;
revoke all on function public.prepare_rewarded_hint_secure(text) from public, anon;
grant execute on function public.prepare_rewarded_hint_secure(text) to authenticated;

-- Called only by the SSV Edge Function using the service-role key. It binds
-- the signed transaction to a one-time server-issued ad session.
create or replace function public.record_admob_reward_receipt_ssv(
  p_session_id uuid,
  p_player_id uuid,
  p_transaction_id text,
  p_ad_unit text,
  p_reward_item text,
  p_reward_amount integer,
  p_rewarded_at timestamptz
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_session public.admob_hint_ad_sessions%rowtype;
begin
  if exists(select 1 from public.admob_reward_receipts where transaction_id = p_transaction_id) then
    return jsonb_build_object('ok', true, 'duplicate', true);
  end if;
  select * into v_session from public.admob_hint_ad_sessions
   where id = p_session_id and player_id = p_player_id
     and consumed_at is null and expires_at >= now()
   for update;
  if not found then return jsonb_build_object('ok', false, 'code', 'invalid_or_expired_session'); end if;
  if p_transaction_id is null or length(p_transaction_id) = 0 or length(p_transaction_id) > 160
     or p_ad_unit is null or p_reward_amount is null or p_reward_amount < 1
     or p_rewarded_at is null or p_rewarded_at > now() + interval '5 minutes'
     or p_rewarded_at < now() - interval '24 hours' then
    return jsonb_build_object('ok', false, 'code', 'invalid_reward');
  end if;
  insert into public.admob_reward_receipts(
    transaction_id, session_id, player_id, level_id, ad_unit, reward_item,
    reward_amount, rewarded_at
  ) values (
    p_transaction_id, p_session_id, p_player_id, v_session.level_id, p_ad_unit,
    coalesce(p_reward_item, ''), p_reward_amount, p_rewarded_at
  );
  update public.admob_hint_ad_sessions set consumed_at = now() where id = p_session_id;
  return jsonb_build_object('ok', true, 'duplicate', false);
end;
$$;
revoke all on function public.record_admob_reward_receipt_ssv(uuid,uuid,text,text,text,integer,timestamptz) from public, anon, authenticated;
grant execute on function public.record_admob_reward_receipt_ssv(uuid,uuid,text,text,text,integer,timestamptz) to service_role;

-- The client can ask to claim a second hint, but cannot manufacture a receipt.
-- It succeeds only when Google's signed SSV callback has been persisted by
-- the server-side Edge Function for this exact account and level.
create or replace function public.claim_rewarded_second_hint_secure(p_level_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_player uuid := auth.uid();
  v_level text := trim(coalesce(p_level_id, ''));
  v_transaction_id text;
  v_rows integer;
begin
  if v_player is null then return jsonb_build_object('ok', false, 'code', 'auth_required'); end if;
  if v_level = '' or not exists(select 1 from public.levels where id = v_level and is_published = true) then
    return jsonb_build_object('ok', false, 'code', 'level_not_found');
  end if;
  if exists(select 1 from public.player_hint_unlocks
    where player_id = v_player and level_id = v_level and hint_number = 2) then
    return jsonb_build_object('ok', true, 'already_unlocked', true);
  end if;

  select r.transaction_id into v_transaction_id
    from public.admob_reward_receipts r
   where r.player_id = v_player and r.level_id = v_level and r.consumed_at is null
   order by r.rewarded_at
   limit 1
   for update skip locked;
  if v_transaction_id is null then
    return jsonb_build_object('ok', false, 'code', 'reward_verification_pending');
  end if;

  update public.admob_reward_receipts set consumed_at = now()
   where transaction_id = v_transaction_id and consumed_at is null;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    return jsonb_build_object('ok', false, 'code', 'reward_verification_pending');
  end if;

  insert into public.player_hint_unlocks(player_id, level_id, hint_number)
  values (v_player, v_level, 2) on conflict do nothing;
  return jsonb_build_object('ok', true, 'already_unlocked', false);
end;
$$;
revoke all on function public.claim_rewarded_second_hint_secure(text) from public, anon;
grant execute on function public.claim_rewarded_second_hint_secure(text) to authenticated;

-- ---------------------------------------------------------------------------
-- 3) Interactive proof validation for memory and maze levels. The server
-- checks the submitted board against public_payload; it does not trust a
-- client-side "won" boolean or an empty textual answer.
create or replace function private.lughz_validate_interaction(p_level_id text, p_proof jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_level public.levels%rowtype;
  v_original text[];
  v_submitted text[];
  v_cards jsonb;
  v_pairs jsonb;
  v_pair jsonb;
  v_seen integer[] := array[]::integer[];
  v_a integer;
  v_b integer;
  v_rows integer;
  v_cols integer;
  v_start integer;
  v_end integer;
  v_blocked jsonb;
  v_path jsonb;
  v_cell integer;
  v_previous integer;
  v_i integer;
begin
  select * into v_level from public.levels where id = p_level_id and is_published = true;
  if not found then return jsonb_build_object('ok', false, 'code', 'level_not_found'); end if;

  if v_level.game_type = 'memory_match' then
    v_cards := p_proof->'cards';
    v_pairs := p_proof->'pairs';
    if jsonb_typeof(v_cards) <> 'array' or jsonb_typeof(v_pairs) <> 'array'
      or jsonb_typeof(v_level.public_payload->'memoryCards') <> 'array' then
      return jsonb_build_object('ok', false, 'code', 'verification_data_missing');
    end if;
    if jsonb_array_length(v_cards) < 4 or jsonb_array_length(v_cards) > 16
      or jsonb_array_length(v_cards) <> jsonb_array_length(v_level.public_payload->'memoryCards')
      or mod(jsonb_array_length(v_cards), 2) <> 0 then
      return jsonb_build_object('ok', false, 'code', 'invalid_memory_board');
    end if;
    select array_agg(value order by value) into v_original
      from jsonb_array_elements_text(v_level.public_payload->'memoryCards') as t(value);
    select array_agg(value order by value) into v_submitted
      from jsonb_array_elements_text(v_cards) as t(value);
    if v_original is distinct from v_submitted then
      return jsonb_build_object('ok', false, 'code', 'invalid_memory_board');
    end if;
    for v_pair in select value from jsonb_array_elements(v_pairs) as p(value) loop
      if jsonb_typeof(v_pair) <> 'array' or jsonb_array_length(v_pair) <> 2 then
        return jsonb_build_object('ok', false, 'code', 'invalid_memory_pair');
      end if;
      v_a := (v_pair->>0)::integer;
      v_b := (v_pair->>1)::integer;
      if v_a < 0 or v_b < 0 or v_a >= jsonb_array_length(v_cards) or v_b >= jsonb_array_length(v_cards)
        or v_a = v_b or v_a = any(v_seen) or v_b = any(v_seen)
        or v_cards->>v_a is distinct from v_cards->>v_b then
        return jsonb_build_object('ok', false, 'code', 'invalid_memory_pair');
      end if;
      v_seen := array_append(array_append(v_seen, v_a), v_b);
    end loop;
    if cardinality(v_seen) <> jsonb_array_length(v_cards) then
      return jsonb_build_object('ok', false, 'code', 'incomplete_memory_pairs');
    end if;
    return jsonb_build_object('ok', true);
  elsif v_level.game_type = 'maze_path' then
    v_path := p_proof->'path';
    v_rows := coalesce((v_level.public_payload->>'mazeRows')::integer, (v_level.public_payload->>'rows')::integer);
    v_cols := coalesce((v_level.public_payload->>'mazeCols')::integer, (v_level.public_payload->>'cols')::integer);
    v_start := coalesce((v_level.public_payload->>'mazeStart')::integer, (v_level.public_payload->>'start')::integer);
    v_end := coalesce((v_level.public_payload->>'mazeEnd')::integer, (v_level.public_payload->>'end')::integer);
    v_blocked := coalesce(v_level.public_payload->'mazeBlocked', v_level.public_payload->'blocked', '[]'::jsonb);
    if v_rows is null or v_cols is null or v_start is null or v_end is null
      or jsonb_typeof(v_path) <> 'array' or jsonb_typeof(v_blocked) <> 'array'
      or v_rows < 2 or v_cols < 2 or v_rows > 8 or v_cols > 8 then
      return jsonb_build_object('ok', false, 'code', 'verification_data_missing');
    end if;
    if jsonb_array_length(v_path) < 2 or (v_path->>0)::integer <> v_start
      or (v_path->>(jsonb_array_length(v_path)-1))::integer <> v_end then
      return jsonb_build_object('ok', false, 'code', 'invalid_maze_path');
    end if;
    for v_i in 0..jsonb_array_length(v_path)-1 loop
      v_cell := (v_path->>v_i)::integer;
      if v_cell < 0 or v_cell >= v_rows*v_cols
        or exists(select 1 from jsonb_array_elements_text(v_blocked) as b(value) where value::integer = v_cell)
        or v_cell = any(v_seen) then
        return jsonb_build_object('ok', false, 'code', 'invalid_maze_path');
      end if;
      if v_i > 0 then
        v_previous := (v_path->>(v_i-1))::integer;
        if abs((v_previous / v_cols) - (v_cell / v_cols))
           + abs((v_previous % v_cols) - (v_cell % v_cols)) <> 1 then
          return jsonb_build_object('ok', false, 'code', 'invalid_maze_path');
        end if;
      end if;
      v_seen := array_append(v_seen, v_cell);
    end loop;
    return jsonb_build_object('ok', true);
  end if;
  return jsonb_build_object('ok', false, 'code', 'unsupported_interaction');
exception when others then
  return jsonb_build_object('ok', false, 'code', 'invalid_interaction_proof');
end;
$$;
revoke all on function private.lughz_validate_interaction(text,jsonb) from public, anon, authenticated;

create or replace function public.validate_published_level_interaction(p_level_id text, p_proof jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  return private.lughz_validate_interaction(p_level_id, p_proof);
end;
$$;
revoke all on function public.validate_published_level_interaction(text,jsonb) from public;
grant execute on function public.validate_published_level_interaction(text,jsonb) to anon, authenticated;

create or replace function public.complete_interactive_level_secure(
  p_level_id text, p_proof jsonb, p_used_hint boolean, p_stars integer, p_activity_date date
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_check jsonb;
  v_difficulty integer;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'code', 'auth_required'); end if;
  v_check := private.lughz_validate_interaction(p_level_id, p_proof);
  if v_check->>'ok' <> 'true' then return v_check; end if;
  select difficulty into v_difficulty
    from public.levels where id = p_level_id and is_published = true;
  if not found then return jsonb_build_object('ok', false, 'code', 'level_not_found'); end if;
  return private.lughz_apply_verified_completion(
    p_level_id, p_used_hint, p_stars, v_difficulty, p_activity_date
  );
end;
$$;
revoke all on function public.complete_interactive_level_secure(text,jsonb,boolean,integer,date) from public, anon;
grant execute on function public.complete_interactive_level_secure(text,jsonb,boolean,integer,date) to authenticated;

create or replace function public.complete_interactive_level_secure(
  p_level_id text, p_proof jsonb, p_used_hint boolean default false, p_stars integer default 3
) returns jsonb language sql security definer set search_path = '' as $$
  select public.complete_interactive_level_secure(
    p_level_id, p_proof, p_used_hint, p_stars, timezone('Asia/Aden', now())::date
  );
$$;
revoke all on function public.complete_interactive_level_secure(text,jsonb,boolean,integer) from public, anon;
grant execute on function public.complete_interactive_level_secure(text,jsonb,boolean,integer) to authenticated;

-- Keep live-match rounds compatible with the simple answer UI. The live
-- match screen can render public multiple-choice options or accept free text;
-- interaction-only engines (memory, maze, pairs, multi-select, ordering) are
-- excluded instead of creating an unanswerable round for either player.
create or replace function public.start_live_friend_match(p_challenge_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_challenge public.player_challenges%rowtype;
  v_match public.live_matches%rowtype;
  v_items jsonb;
begin
  if v_uid is null then return jsonb_build_object('ok',false,'code','auth_required'); end if;
  select * into v_challenge from public.player_challenges
   where id = p_challenge_id and status = 'accepted'
     and v_uid in (challenger_id, opponent_id)
   for update;
  if not found then return jsonb_build_object('ok',false,'code','challenge_not_available'); end if;
  if not exists (
    select 1 from public.friendships f
    where f.status = 'accepted'
      and ((f.requester_id = v_challenge.challenger_id and f.addressee_id = v_challenge.opponent_id)
        or (f.requester_id = v_challenge.opponent_id and f.addressee_id = v_challenge.challenger_id))
  ) then return jsonb_build_object('ok',false,'code','accepted_friendship_required'); end if;
  if exists(select 1 from public.live_matches where challenge_id = p_challenge_id) then
    select * into v_match from public.live_matches where challenge_id = p_challenge_id;
  else
    insert into public.live_matches(challenge_id, player_one, player_two)
    values (p_challenge_id, v_challenge.challenger_id, v_challenge.opponent_id)
    returning * into v_match;
    with picked as (
      select l.id, random() as random_order
        from public.levels l
        join private.level_answers a on a.level_id = l.id
       where l.is_published = true
         and l.game_type not in ('memory_match','maze_path','connect_pairs','multi_select','sequence_order')
       order by random_order
       limit 5
    )
    insert into public.live_match_items(match_id, level_id, position)
    select v_match.id, picked.id,
           row_number() over(order by picked.random_order)::smallint
      from picked;
    if (select count(*) from public.live_match_items where match_id = v_match.id) < 5 then
      delete from public.live_matches where id = v_match.id;
      return jsonb_build_object('ok',false,'code','not_enough_answered_levels');
    end if;
  end if;
  select jsonb_agg(jsonb_build_object(
    'level_id', l.id, 'position', i.position, 'title', l.title,
    'clue', l.clue, 'game_type', l.game_type, 'difficulty', l.difficulty,
    'public_payload', l.public_payload
  ) order by i.position) into v_items
  from public.live_match_items i join public.levels l on l.id = i.level_id
  where i.match_id = v_match.id;
  return jsonb_build_object('ok',true,'match_id',v_match.id,'status',v_match.status,
    'ends_at',v_match.ends_at,'player_one',v_match.player_one,'player_two',v_match.player_two,
    'player_one_score',v_match.player_one_score,'player_two_score',v_match.player_two_score,
    'items',coalesce(v_items,'[]'::jsonb));
end;
$$;
revoke all on function public.start_live_friend_match(uuid) from public, anon;
grant execute on function public.start_live_friend_match(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 4) Competitive points and server-side league/wallet awards.
alter table public.player_stats
  add column if not exists competition_points bigint not null default 0 check (competition_points >= 0);

create or replace view public.leaderboard_global as
select p.id as player_id,
       p.display_name,
       s.xp,
       s.completed_levels,
       s.total_stars,
       s.competition_points,
       case
         when s.competition_points >= 3000 then 'diamond'
         when s.competition_points >= 1500 then 'platinum'
         when s.competition_points >= 750 then 'gold'
         when s.competition_points >= 250 then 'silver'
         else 'bronze'
       end as league,
       row_number() over(order by s.competition_points desc, s.xp desc, s.completed_levels desc) as competition_rank
from public.player_stats s
join public.profiles p on p.id = s.player_id
order by s.competition_points desc, s.xp desc, s.completed_levels desc;
grant select on public.leaderboard_global to anon, authenticated;

create table if not exists public.competitive_match_awards (
  match_id uuid not null references public.live_matches(id) on delete cascade,
  player_id uuid not null references auth.users(id) on delete cascade,
  points_awarded integer not null check (points_awarded >= 0),
  coins_awarded integer not null check (coins_awarded >= 0),
  reason text not null,
  awarded_at timestamptz not null default now(),
  primary key (match_id, player_id)
);
alter table public.competitive_match_awards enable row level security;
revoke all on public.competitive_match_awards from anon, authenticated;

create or replace function private.award_live_match_competition()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_one_points integer;
  v_two_points integer;
  v_one_coins integer;
  v_two_coins integer;
  v_reason text;
  v_one_added integer := 0;
  v_two_added integer := 0;
begin
  if new.status <> 'completed' or old.status = 'completed' then return new; end if;
  if new.player_one_score = new.player_two_score then
    v_one_points := 20; v_two_points := 20;
    v_one_coins := 10; v_two_coins := 10; v_reason := 'draw';
  elsif new.player_one_score > new.player_two_score then
    v_one_points := 40; v_two_points := 8;
    v_one_coins := 25; v_two_coins := 0; v_reason := 'player_one_win';
  else
    v_one_points := 8; v_two_points := 40;
    v_one_coins := 0; v_two_coins := 25; v_reason := 'player_two_win';
  end if;

  insert into public.competitive_match_awards(match_id, player_id, points_awarded, coins_awarded, reason)
  values (new.id, new.player_one, v_one_points, v_one_coins, v_reason)
  on conflict (match_id, player_id) do nothing;
  get diagnostics v_one_added = row_count;

  insert into public.competitive_match_awards(match_id, player_id, points_awarded, coins_awarded, reason)
  values (new.id, new.player_two, v_two_points, v_two_coins, v_reason)
  on conflict (match_id, player_id) do nothing;
  get diagnostics v_two_added = row_count;

  if v_one_added = 1 then
    insert into public.player_stats(player_id, competition_points)
    values (new.player_one, v_one_points)
    on conflict (player_id) do update set
      competition_points = public.player_stats.competition_points + excluded.competition_points,
      updated_at = now();
    insert into public.player_achievements(player_id, achievement_code)
    select new.player_one, case
      when competition_points >= 3000 then 'league_diamond'
      when competition_points >= 1500 then 'league_platinum'
      when competition_points >= 750 then 'league_gold'
      when competition_points >= 250 then 'league_silver'
      else 'league_bronze' end
    from public.player_stats where player_id = new.player_one
    on conflict (player_id, achievement_code) do nothing;
    if v_reason = 'player_one_win' then
      if (select count(*) from public.competitive_match_awards a
          join public.live_matches m on m.id = a.match_id
          where a.player_id = new.player_one and m.status = 'completed'
            and ((m.player_one = a.player_id and m.player_one_score > m.player_two_score)
              or (m.player_two = a.player_id and m.player_two_score > m.player_one_score))) >= 10 then
        insert into public.player_achievements(player_id, achievement_code)
        values (new.player_one, 'competition_wins_10') on conflict do nothing;
      end if;
    end if;
    insert into public.wallets(player_id, coins) values (new.player_one, 0)
      on conflict (player_id) do nothing;
    if v_one_coins > 0 then
      update public.wallets set coins = coins + v_one_coins where player_id = new.player_one;
      insert into public.wallet_ledger(player_id, amount, reason, reference_id)
      values (new.player_one, v_one_coins, 'live_match_reward', 'match:' || new.id::text);
    end if;
  end if;
  if v_two_added = 1 then
    insert into public.player_stats(player_id, competition_points)
    values (new.player_two, v_two_points)
    on conflict (player_id) do update set
      competition_points = public.player_stats.competition_points + excluded.competition_points,
      updated_at = now();
    insert into public.player_achievements(player_id, achievement_code)
    select new.player_two, case
      when competition_points >= 3000 then 'league_diamond'
      when competition_points >= 1500 then 'league_platinum'
      when competition_points >= 750 then 'league_gold'
      when competition_points >= 250 then 'league_silver'
      else 'league_bronze' end
    from public.player_stats where player_id = new.player_two
    on conflict (player_id, achievement_code) do nothing;
    if v_reason = 'player_two_win' then
      if (select count(*) from public.competitive_match_awards a
          join public.live_matches m on m.id = a.match_id
          where a.player_id = new.player_two and m.status = 'completed'
            and ((m.player_one = a.player_id and m.player_one_score > m.player_two_score)
              or (m.player_two = a.player_id and m.player_two_score > m.player_one_score))) >= 10 then
        insert into public.player_achievements(player_id, achievement_code)
        values (new.player_two, 'competition_wins_10') on conflict do nothing;
      end if;
    end if;
    insert into public.wallets(player_id, coins) values (new.player_two, 0)
      on conflict (player_id) do nothing;
    if v_two_coins > 0 then
      update public.wallets set coins = coins + v_two_coins where player_id = new.player_two;
      insert into public.wallet_ledger(player_id, amount, reason, reference_id)
      values (new.player_two, v_two_coins, 'live_match_reward', 'match:' || new.id::text);
    end if;
  end if;

  if v_reason = 'player_one_win' and v_one_added = 1 then
    insert into public.player_achievements(player_id, achievement_code)
    values (new.player_one, 'competition_first_win') on conflict do nothing;
  elsif v_reason = 'player_two_win' and v_two_added = 1 then
    insert into public.player_achievements(player_id, achievement_code)
    values (new.player_two, 'competition_first_win') on conflict do nothing;
  end if;
  return new;
end;
$$;
revoke all on function private.award_live_match_competition() from public, anon, authenticated;
drop trigger if exists award_live_match_competition on public.live_matches;
create trigger award_live_match_competition
after update of status on public.live_matches
for each row execute function private.award_live_match_competition();

-- Re-define the existing event award handler so a partial retry cannot add
-- one player's event score twice when only the other player's ledger row was new.
create or replace function private.award_completed_live_match_events()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_event record;
  v_one_added integer;
  v_two_added integer;
begin
  if new.status <> 'completed' or old.status = 'completed' then return new; end if;
  for v_event in
    select id from public.game_events
    where is_published = true and starts_at <= now() and ends_at > now()
      and event_type in ('live_match','challenge')
  loop
    insert into public.event_match_awards(event_id, match_id, player_id, score_awarded)
    values (v_event.id, new.id, new.player_one, new.player_one_score)
    on conflict (event_id, match_id, player_id) do nothing;
    get diagnostics v_one_added = row_count;
    insert into public.event_match_awards(event_id, match_id, player_id, score_awarded)
    values (v_event.id, new.id, new.player_two, new.player_two_score)
    on conflict (event_id, match_id, player_id) do nothing;
    get diagnostics v_two_added = row_count;
    if v_one_added = 1 then
      insert into public.player_event_scores(event_id, player_id, score, updated_at)
      values (v_event.id, new.player_one, new.player_one_score, now())
      on conflict (event_id, player_id) do update
        set score = public.player_event_scores.score + excluded.score, updated_at = now();
    end if;
    if v_two_added = 1 then
      insert into public.player_event_scores(event_id, player_id, score, updated_at)
      values (v_event.id, new.player_two, new.player_two_score, now())
      on conflict (event_id, player_id) do update
        set score = public.player_event_scores.score + excluded.score, updated_at = now();
    end if;
  end loop;
  return new;
end;
$$;
revoke all on function private.award_completed_live_match_events() from public, anon, authenticated;

create or replace function public.sync_player_achievements_secure(p_codes text[])
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_player uuid := auth.uid();
  v_completed integer := 0;
  v_total_stars integer := 0;
  v_no_hint integer := 0;
  v_consecutive_days integer := 0;
  v_last_activity date;
  v_valid text[] := array[]::text[];
  v_rows integer;
begin
  if v_player is null then return jsonb_build_object('ok', false, 'code', 'auth_required'); end if;
  if coalesce(cardinality(p_codes), 0) > 100 then return jsonb_build_object('ok', false, 'code', 'too_many_codes'); end if;

  select coalesce(completed_levels, 0), coalesce(total_stars, 0)
    into v_completed, v_total_stars
    from public.player_stats where player_id = v_player;
  select coalesce(sum(solved_without_hint), 0), max(activity_date)
    into v_no_hint, v_last_activity
    from public.player_daily_activity where player_id = v_player;

  if v_completed >= 1 then v_valid := array_append(v_valid, 'first_step'); end if;
  if v_completed >= 10 then
    v_valid := array_append(v_valid, 'explorer_10');
    v_valid := array_append(v_valid, 'journey_bronze');
  end if;
  if v_completed >= 50 then v_valid := array_append(v_valid, 'master_50'); end if;
  if v_completed >= 100 then v_valid := array_append(v_valid, 'journey_silver'); end if;
  if v_completed >= 500 then v_valid := array_append(v_valid, 'journey_gold'); end if;
  if v_no_hint >= 1 then v_valid := array_append(v_valid, 'no_hint'); end if;
  if v_no_hint >= 5 then v_valid := array_append(v_valid, 'skill_bronze'); end if;
  if v_no_hint >= 25 then v_valid := array_append(v_valid, 'skill_silver'); end if;
  if v_no_hint >= 100 then v_valid := array_append(v_valid, 'skill_gold'); end if;
  if v_total_stars >= 15 then v_valid := array_append(v_valid, 'star_collector'); end if;
  if v_total_stars >= 30 then v_valid := array_append(v_valid, 'stars_bronze'); end if;
  if v_total_stars >= 150 then v_valid := array_append(v_valid, 'stars_silver'); end if;
  if v_total_stars >= 500 then v_valid := array_append(v_valid, 'stars_gold'); end if;

  if v_last_activity is not null then
    select count(*) into v_consecutive_days
      from generate_series(0, 2) as offsets(day_offset)
     where exists (
       select 1 from public.player_daily_activity a
        where a.player_id = v_player
          and a.activity_date = v_last_activity - offsets.day_offset
          and a.solved > 0
     );
    if v_consecutive_days = 3 then v_valid := array_append(v_valid, 'streak_3'); end if;
  end if;

  -- Client input is only a request list. Every accepted unlock is derived
  -- from server-owned progress counters/activity rows, never from the claim.
  insert into public.player_achievements(player_id, achievement_code)
  select v_player, requested.code
    from unnest(coalesce(p_codes, array[]::text[])) as requested(code)
   where requested.code = any(v_valid)
  on conflict (player_id, achievement_code) do nothing;
  get diagnostics v_rows = row_count;
  return jsonb_build_object('ok', true, 'new_unlocks', v_rows);
end;
$$;
revoke all on function public.sync_player_achievements_secure(text[]) from public, anon;
grant execute on function public.sync_player_achievements_secure(text[]) to authenticated;

-- ---------------------------------------------------------------------------
-- 5) Admin owner/moderator roles. Existing manually assigned admins remain
-- admins; email allow-list changes only affect rows granted by email.
alter table private.admin_emails add column if not exists role text not null default 'moderator';
alter table public.admin_users add column if not exists role text not null default 'moderator';
alter table private.admin_emails drop constraint if exists admin_emails_role_check;
alter table private.admin_emails add constraint admin_emails_role_check check (role in ('owner','moderator'));
alter table public.admin_users drop constraint if exists admin_users_role_check;
alter table public.admin_users add constraint admin_users_role_check check (role in ('owner','moderator'));

-- Preserve previously provisioned administrators by importing their confirmed
-- account emails into the private allow-list. Thereafter the allow-list and a
-- confirmed auth.users email are mandatory for every admin operation.
insert into private.admin_emails(email, role)
select lower(u.email), coalesce(a.role, 'moderator')
  from public.admin_users a
  join auth.users u on u.id = a.user_id
 where u.email is not null and length(trim(u.email)) > 2
on conflict (email) do nothing;

create or replace function private.is_lughz_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and exists (
    select 1
      from auth.users u
      join private.admin_emails e on e.email = lower(u.email)
      join public.admin_users a on a.user_id = u.id
     where u.id = auth.uid() and u.email_confirmed_at is not null
  );
$$;
revoke all on function private.is_lughz_admin() from public, anon, authenticated;

create or replace function private.is_lughz_owner()
returns boolean language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and exists (
    select 1
      from auth.users u
      join private.admin_emails e on e.email = lower(u.email) and e.role = 'owner'
      join public.admin_users a on a.user_id = u.id
     where u.id = auth.uid() and u.email_confirmed_at is not null
  );
$$;
revoke all on function private.is_lughz_owner() from public, anon, authenticated;

-- Existing season/event read policies call this public shim, so strengthening
-- the shim also closes direct REST reads of unpublished content.
create or replace function public.is_lughz_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_lughz_admin();
$$;
revoke all on function public.is_lughz_admin() from public, anon;
grant execute on function public.is_lughz_admin() to authenticated;

-- The older 004 policies trusted an admin_users row directly. Rebind these
-- reads to the strengthened helper so stale/manual rows cannot expose draft
-- seasons or events through PostgREST.
drop policy if exists "admins read all seasons" on public.seasons;
create policy "admins read all seasons" on public.seasons
  for select to authenticated using (public.is_lughz_admin());
drop policy if exists "admins read all events" on public.game_events;
create policy "admins read all events" on public.game_events
  for select to authenticated using (public.is_lughz_admin());

create or replace function public.claim_admin_access()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_email text;
  v_confirmed timestamptz;
  v_role text;
  v_admin boolean;
begin
  if v_uid is null then return jsonb_build_object('ok', false, 'is_admin', false, 'role', null, 'code', 'not_signed_in'); end if;
  select lower(u.email), u.email_confirmed_at into v_email, v_confirmed
  from auth.users u where u.id = v_uid;
  if v_email is not null and v_confirmed is not null then
    select e.role into v_role from private.admin_emails e where e.email = v_email;
  end if;
  if v_role is not null then
    insert into public.admin_users(user_id, granted_via_email, role)
    values (v_uid, true, v_role)
    on conflict (user_id) do update set
      role = excluded.role,
      granted_via_email = true;
  else
    delete from public.admin_users where user_id = v_uid;
  end if;
  select exists(select 1 from public.admin_users a where a.user_id = v_uid),
         (select a.role from public.admin_users a where a.user_id = v_uid)
    into v_admin, v_role;
  return jsonb_build_object('ok', true, 'is_admin', coalesce(v_admin, false), 'role', v_role);
end;
$$;
revoke all on function public.claim_admin_access() from public, anon;
grant execute on function public.claim_admin_access() to authenticated;

create or replace function public.admin_manage_admin_email(p_email text, p_role text, p_enabled boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_email text := lower(trim(coalesce(p_email, '')));
  v_owner_count integer;
begin
  if not private.is_lughz_owner() then return jsonb_build_object('ok', false, 'code', 'owner_required'); end if;
  if v_email = '' or position('@' in v_email) < 2 or p_role not in ('owner','moderator') then
    return jsonb_build_object('ok', false, 'code', 'invalid_input');
  end if;
  if coalesce(p_enabled, false) then
    if p_role <> 'owner'
       and exists(select 1 from private.admin_emails where email = v_email and role = 'owner') then
      select count(*) into v_owner_count from private.admin_emails where role = 'owner';
      if v_owner_count <= 1 then
        return jsonb_build_object('ok', false, 'code', 'last_owner');
      end if;
    end if;
    insert into private.admin_emails(email, role) values (v_email, p_role)
    on conflict (email) do update set role = excluded.role;
  else
    select count(*) into v_owner_count from private.admin_emails where role = 'owner';
    if exists(select 1 from private.admin_emails where email = v_email and role = 'owner') and v_owner_count <= 1 then
      return jsonb_build_object('ok', false, 'code', 'last_owner');
    end if;
    delete from private.admin_emails where email = v_email;
  end if;
  return jsonb_build_object('ok', true);
end;
$$;
revoke all on function public.admin_manage_admin_email(text,text,boolean) from public, anon;

grant execute on function public.admin_manage_admin_email(text,text,boolean) to authenticated;

create or replace function public.admin_list_admin_emails_secure()
returns table(email text, role text, created_at timestamptz)
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_lughz_owner() then
    raise exception 'owner_required';
  end if;
  return query select e.email, e.role, e.created_at from private.admin_emails e order by e.created_at;
end;
$$;
revoke all on function public.admin_list_admin_emails_secure() from public, anon;
grant execute on function public.admin_list_admin_emails_secure() to authenticated;


-- Override older admin RPCs that previously tested admin_users alone. Every
-- privileged function now enforces confirmed email + private allow-list.
create or replace function public.admin_overview()
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_lughz_admin() then
    return jsonb_build_object('ok',false,'code','admin_required');
  end if;
  return jsonb_build_object(
    'ok', true,
    'players', (select count(*) from public.profiles),
    'active_today', (select count(distinct player_id) from public.player_daily_activity where activity_date = current_date),
    'active_7d', (select count(distinct player_id) from public.player_daily_activity where activity_date >= current_date - 6),
    'completions', (select count(*) from public.player_progress where is_completed)
  );
end;
$$;
revoke all on function public.admin_overview() from public, anon;
grant execute on function public.admin_overview() to authenticated;

create or replace function public.admin_set_published(p_kind text, p_id uuid, p_published boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_lughz_admin() then
    return jsonb_build_object('ok',false,'code','admin_required');
  end if;
  if p_kind = 'season' then
    update public.seasons set is_published = p_published where id = p_id;
  elsif p_kind = 'event' then
    update public.game_events set is_published = p_published where id = p_id;
  else
    return jsonb_build_object('ok',false,'code','invalid_kind');
  end if;
  if not found then return jsonb_build_object('ok',false,'code','not_found'); end if;
  return jsonb_build_object('ok',true);
end;
$$;
revoke all on function public.admin_set_published(text,uuid,boolean) from public, anon;
grant execute on function public.admin_set_published(text,uuid,boolean) to authenticated;

create or replace function public.admin_create_season(
  p_code text, p_title text, p_starts_at timestamptz, p_ends_at timestamptz
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if not private.is_lughz_admin() then
    return jsonb_build_object('ok',false,'code','admin_required');
  end if;
  if length(trim(coalesce(p_code,''))) < 2 or length(trim(coalesce(p_title,''))) < 3
     or p_starts_at is null or p_ends_at is null or p_ends_at <= p_starts_at then
    return jsonb_build_object('ok',false,'code','invalid_input');
  end if;
  insert into public.seasons(code,title,starts_at,ends_at,is_published)
  values (trim(p_code),trim(p_title),p_starts_at,p_ends_at,true)
  returning id into v_id;
  return jsonb_build_object('ok',true,'id',v_id);
exception when unique_violation then
  return jsonb_build_object('ok',false,'code','duplicate_code');
end;
$$;
revoke all on function public.admin_create_season(text,text,timestamptz,timestamptz) from public, anon;
grant execute on function public.admin_create_season(text,text,timestamptz,timestamptz) to authenticated;

create or replace function public.admin_create_event(
  p_code text, p_title text, p_description text, p_starts_at timestamptz,
  p_ends_at timestamptz, p_event_type text
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if not private.is_lughz_admin() then
    return jsonb_build_object('ok',false,'code','admin_required');
  end if;
  if length(trim(coalesce(p_code,''))) < 2 or length(trim(coalesce(p_title,''))) < 3
     or p_starts_at is null or p_ends_at is null or p_ends_at <= p_starts_at
     or length(trim(coalesce(p_event_type,''))) < 2 then
    return jsonb_build_object('ok',false,'code','invalid_input');
  end if;
  insert into public.game_events(code,title,description,starts_at,ends_at,event_type,is_published)
  values (trim(p_code),trim(p_title),coalesce(p_description,''),p_starts_at,p_ends_at,trim(p_event_type),true)
  returning id into v_id;
  return jsonb_build_object('ok',true,'id',v_id);
exception when unique_violation then
  return jsonb_build_object('ok',false,'code','duplicate_code');
end;
$$;
revoke all on function public.admin_create_event(text,text,text,timestamptz,timestamptz,text) from public, anon;
grant execute on function public.admin_create_event(text,text,text,timestamptz,timestamptz,text) to authenticated;

-- Refresh only the 867 generated catalogue rows with reviewed, non-answering hints.
-- Live-managed CMS content and all 133 legacy catalogue rows remain untouched.
update public.levels as l
set hint_first = seed.hint_first,
    hint_second = seed.hint_second
from (values
    ('W01L05', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W01L06', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W01L07', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'اضرب كل حد في 3 لتحصل على الحد التالي.'),
    ('W01L08', 'حوّل المدة إلى ساعات ودقائق ثم أضفها إلى وقت البداية.', 'المدة الكلية 135 دقيقة؛ اجمعها مع وقت الانطلاق مع مراعاة تجاوز الساعة.'),
    ('W01L09', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 09 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W01L10', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W01L11', 'اختبر قواسم العدد الصحيحة غير الواحد ونفسه.', 'اختبر القسمة على الأعداد الصحيحة الواقعة بين الواحد والعدد نفسه.'),
    ('W01L12', 'اكتب ترتيب الوصول كما تسمح به الجملتان.', 'ارسم ترتيب الوصول وفق العلاقتين، ثم اختر الموضع الذي يطابق السؤال.'),
    ('W01L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W01L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W01L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'تزيد الفروق بأعداد زوجية متتابعة.'),
    ('W01L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 3 × 6 أولاً، ثم أضف 9.'),
    ('W01L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W01L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W01L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W01L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W01L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W01L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 5 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W01L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W01L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W01L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W01L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W01L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الحدود مربعات أعداد صحيحة متتالية مع مقدار ثابت.'),
    ('W01L28', 'مساحة المربع تساوي طول الضلع مضروباً في نفسه.', 'احسب 19² ثم 2² واطرح المساحة الأصغر.'),
    ('W01L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W01L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W01L31', 'عدد الأضلاع هو الذي يحدد اسم المضلع.', 'عدّ الأضلاع أولاً، ثم طابق عددها مع اسم المضلع المناسب.'),
    ('W01L32', 'اكتب ترتيب الوصول كما تسمح به الجملتان.', 'ارسم ترتيب الوصول وفق العلاقتين، ثم اختر الموضع الذي يطابق السؤال.'),
    ('W01L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 11 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W01L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W01L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق هي 3 ثم 5 ثم 7 ثم 9 ثم 11.'),
    ('W01L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 9 × 2 أولاً، ثم أضف 5.'),
    ('W01L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W01L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W01L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W01L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W01L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W01L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 6 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W01L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W01L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W01L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W01L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W01L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الفروق تزداد واحداً في كل خطوة: 1 ثم 2 ثم 3 ثم 4 ثم 5.'),
    ('W01L48', 'ابدأ بالضرب لحساب محتوى العلب، ثم أضف القطع المنفردة.', 'احسب (14 × 9) + 7 مع احترام ترتيب العمليات.'),
    ('W01L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W01L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W02L05', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W02L06', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W02L07', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الحدود مربعات أعداد صحيحة متتالية مع مقدار ثابت.'),
    ('W02L08', 'ابدأ بالضرب لحساب محتوى العلب، ثم أضف القطع المنفردة.', 'احسب (5 × 8) + 4 مع احترام ترتيب العمليات.'),
    ('W02L09', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 09 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W02L10', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W02L11', 'عدد الأضلاع هو الذي يحدد اسم المضلع.', 'عدّ الأضلاع أولاً، ثم طابق عددها مع اسم المضلع المناسب.'),
    ('W02L12', 'حوّل المقارنات إلى ترتيب واحد.', 'حوّل المقارنات إلى سلسلة من الأطول إلى الأقصر، ثم اختر الطرف الذي يطلبه السؤال.'),
    ('W02L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 13 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W02L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W02L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الحد رقم n يساوي n مضروباً في العدد الأساسي ثم نضيف n-1.'),
    ('W02L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 8 × 1 أولاً، ثم أضف 8.'),
    ('W02L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W02L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W02L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W02L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W02L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W02L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W02L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W02L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W02L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W02L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W02L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الفروق تزداد واحداً في كل خطوة: 1 ثم 2 ثم 3 ثم 4 ثم 5.'),
    ('W02L28', 'عدد المجموعات × عدد العناصر في كل مجموعة.', 'احسب 16 × 13؛ لا تجمع العددين.'),
    ('W02L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W02L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W02L31', 'الحقيبة جسم نريد قياس كتلته لا حجمه أو طوله.', 'ركّز على قياس كتلة جسم، واستبعد وحدات الزمن والطول والسعة.'),
    ('W02L32', 'حوّل المقارنات إلى ترتيب واحد.', 'حوّل المقارنات إلى سلسلة من الأطول إلى الأقصر، ثم اختر الطرف الذي يطلبه السؤال.'),
    ('W02L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W02L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W02L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق بين الحدود هي 2 ثم 4 ثم 6 ثم 8 ثم 10.'),
    ('W02L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 7 × 3 أولاً، ثم أضف 4.'),
    ('W02L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W02L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W02L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W02L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W02L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W02L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 5 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W02L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W02L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W02L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W02L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W02L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'أضف العدد 5 في كل انتقال.'),
    ('W02L48', 'احسب مقدار الخصم أولاً ثم اطرحه من السعر الأصلي.', '20% من 142 تساوي 28، اطرحها من الثمن.'),
    ('W02L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W02L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W03L05', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W03L06', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W03L07', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الفروق تزداد واحداً في كل خطوة: 1 ثم 2 ثم 3 ثم 4 ثم 5.'),
    ('W03L08', 'احسب مقدار الخصم أولاً ثم اطرحه من السعر الأصلي.', '30% من 229 تساوي 68، اطرحها من الثمن.'),
    ('W03L09', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 09 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W03L10', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W03L11', 'السؤال عن مقدار سائل داخل وعاء صغير.', 'ابحث عن وحدة تقيس مقدار السائل في وعاء صغير، لا المسافة أو الوزن.'),
    ('W03L12', 'رتّب الأوزان من الأكبر إلى الأصغر.', 'حوّل عبارتي الوزن إلى سلسلة واحدة، ثم حدّد الطرف الأخف.'),
    ('W03L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W03L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W03L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'تزيد الفروق بأعداد زوجية متتابعة.'),
    ('W03L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 6 × 2 أولاً، ثم أضف 7.'),
    ('W03L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W03L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W03L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W03L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W03L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W03L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 6 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W03L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W03L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W03L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W03L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W03L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'أضف العدد 8 في كل انتقال.'),
    ('W03L28', 'حوّل المدة إلى ساعات ودقائق ثم أضفها إلى وقت البداية.', 'المدة الكلية 585 دقيقة؛ اجمعها مع وقت الانطلاق مع مراعاة تجاوز الساعة.'),
    ('W03L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W03L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W03L31', 'أضف الدقائق ثم حوّل كل 60 دقيقة إلى ساعة.', 'أضف 45 دقيقة إلى 03:22 مع حمل الساعة عند تجاوز 60.'),
    ('W03L32', 'رتّب الأوزان من الأكبر إلى الأصغر.', 'حوّل عبارتي الوزن إلى سلسلة واحدة، ثم حدّد الطرف الأخف.'),
    ('W03L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W03L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W03L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق هي 3 ثم 5 ثم 7 ثم 9 ثم 11.'),
    ('W03L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 5 × 4 أولاً، ثم أضف 3.'),
    ('W03L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W03L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W03L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W03L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W03L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W03L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W03L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W03L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W03L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W03L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W03L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'اضرب كل حد في 3 لتحصل على الحد التالي.'),
    ('W03L48', 'مساحة المربع تساوي طول الضلع مضروباً في نفسه.', 'احسب 15² ثم 6² واطرح المساحة الأصغر.'),
    ('W03L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W03L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W04L05', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W04L06', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W04L07', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'أضف العدد 3 في كل انتقال.'),
    ('W04L08', 'مساحة المربع تساوي طول الضلع مضروباً في نفسه.', 'احسب 8² ثم 3² واطرح المساحة الأصغر.'),
    ('W04L09', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 09 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W04L10', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W04L11', 'أضف الدقائق ثم حوّل كل 60 دقيقة إلى ساعة.', 'أضف 30 دقيقة إلى 10:39 مع حمل الساعة عند تجاوز 60.'),
    ('W04L12', 'رتّب الأشخاص وفق زمن الوصول من الأول إلى الأخير.', 'اكتب علاقات الوصول كسلسلة، ثم حدّد العنصر الواقع بين الطرفين.'),
    ('W04L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W04L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W04L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الحد رقم n يساوي n مضروباً في العدد الأساسي ثم نضيف n-1.'),
    ('W04L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 4 × 3 أولاً، ثم أضف 6.'),
    ('W04L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W04L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W04L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W04L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W04L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W04L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 3 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W04L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W04L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W04L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W04L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W04L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'اضرب كل حد في 4 لتحصل على الحد التالي.'),
    ('W04L28', 'ابدأ بالضرب لحساب محتوى العلب، ثم أضف القطع المنفردة.', 'احسب (7 × 2) + 6 مع احترام ترتيب العمليات.'),
    ('W04L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W04L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W04L31', 'الزاوية القائمة تمثل ربع دورة كاملة.', 'الزاوية القائمة تقسّم الدورة الكاملة إلى أربعة أجزاء متساوية؛ استخدم هذه العلاقة.'),
    ('W04L32', 'رتّب الأشخاص وفق زمن الوصول من الأول إلى الأخير.', 'اكتب علاقات الوصول كسلسلة، ثم حدّد العنصر الواقع بين الطرفين.'),
    ('W04L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W04L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W04L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق بين الحدود هي 2 ثم 4 ثم 6 ثم 8 ثم 10.'),
    ('W04L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 3 × 5 أولاً، ثم أضف 2.'),
    ('W04L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W04L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W04L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W04L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W04L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W04L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 6 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W04L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W04L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W04L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W04L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W04L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الحدود مربعات أعداد صحيحة متتالية مع مقدار ثابت.'),
    ('W04L48', 'عدد المجموعات × عدد العناصر في كل مجموعة.', 'احسب 24 × 14؛ لا تجمع العددين.'),
    ('W04L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W04L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W05L05', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W05L06', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W05L07', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'اضرب كل حد في 2 لتحصل على الحد التالي.'),
    ('W05L08', 'عدد المجموعات × عدد العناصر في كل مجموعة.', 'احسب 39 × 10؛ لا تجمع العددين.'),
    ('W05L09', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 09 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W05L10', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W05L11', 'الزاوية القائمة تمثل ربع دورة كاملة.', 'الزاوية القائمة تقسّم الدورة الكاملة إلى أربعة أجزاء متساوية؛ استخدم هذه العلاقة.'),
    ('W05L12', 'افحص صحة العبارة المنفية قبل استخدام لون الصندوق كدليل.', 'إذا كانت العبارة المنفية خاطئة، فحوّلها إلى نقيضها ثم طبّق الاستنتاج على الخيارات.'),
    ('W05L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W05L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W05L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'تزيد الفروق بأعداد زوجية متتابعة.'),
    ('W05L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 9 × 4 أولاً، ثم أضف 5.'),
    ('W05L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W05L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W05L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W05L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W05L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W05L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 5 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W05L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W05L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W05L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W05L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W05L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الحدود مربعات أعداد صحيحة متتالية مع مقدار ثابت.'),
    ('W05L28', 'احسب مقدار الخصم أولاً ثم اطرحه من السعر الأصلي.', '25% من 183 تساوي 45، اطرحها من الثمن.'),
    ('W05L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W05L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W05L31', 'اجمع المقدارين معاً.', 'اجمع المقدارين خطوة خطوة، ثم راجع الناتج بمقارنة أثر الإضافة على العدد الأول.'),
    ('W05L32', 'افحص صحة العبارة المنفية قبل استخدام لون الصندوق كدليل.', 'إذا كانت العبارة المنفية خاطئة، فحوّلها إلى نقيضها ثم طبّق الاستنتاج على الخيارات.'),
    ('W05L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 11 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W05L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W05L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق هي 3 ثم 5 ثم 7 ثم 9 ثم 11.'),
    ('W05L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 8 × 6 أولاً، ثم أضف 9.'),
    ('W05L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W05L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W05L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W05L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W05L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W05L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W05L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W05L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W05L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W05L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W05L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الفروق تزداد واحداً في كل خطوة: 1 ثم 2 ثم 3 ثم 4 ثم 5.'),
    ('W05L48', 'حوّل المدة إلى ساعات ودقائق ثم أضفها إلى وقت البداية.', 'المدة الكلية 330 دقيقة؛ اجمعها مع وقت الانطلاق مع مراعاة تجاوز الساعة.'),
    ('W05L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W05L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W06L11', 'اجمع المقدارين معاً.', 'اجمع المقدارين خطوة خطوة، ثم راجع الناتج بمقارنة أثر الإضافة على العدد الأول.'),
    ('W06L12', 'اكتب ترتيب الوصول كما تسمح به الجملتان.', 'ارسم ترتيب الوصول وفق العلاقتين، ثم اختر الموضع الذي يطابق السؤال.'),
    ('W06L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W06L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W06L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الحد رقم n يساوي n مضروباً في العدد الأساسي ثم نضيف n-1.'),
    ('W06L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 7 × 5 أولاً، ثم أضف 4.'),
    ('W06L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W06L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W06L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W06L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W06L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W06L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 5 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W06L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W06L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W06L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W06L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W06L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الفروق تزداد واحداً في كل خطوة: 1 ثم 2 ثم 3 ثم 4 ثم 5.'),
    ('W06L28', 'مساحة المربع تساوي طول الضلع مضروباً في نفسه.', 'احسب 18² ثم 2² واطرح المساحة الأصغر.'),
    ('W06L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W06L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W06L31', 'اختبر قواسم العدد الصحيحة غير الواحد ونفسه.', 'اختبر القسمة على الأعداد الصحيحة الواقعة بين الواحد والعدد نفسه.'),
    ('W06L32', 'اكتب ترتيب الوصول كما تسمح به الجملتان.', 'ارسم ترتيب الوصول وفق العلاقتين، ثم اختر الموضع الذي يطابق السؤال.'),
    ('W06L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W06L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W06L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق بين الحدود هي 2 ثم 4 ثم 6 ثم 8 ثم 10.'),
    ('W06L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 6 × 1 أولاً، ثم أضف 8.'),
    ('W06L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W06L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W06L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W06L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W06L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W06L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W06L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W06L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W06L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W06L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W06L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'أضف العدد 9 في كل انتقال.'),
    ('W06L48', 'ابدأ بالضرب لحساب محتوى العلب، ثم أضف القطع المنفردة.', 'احسب (9 × 4) + 2 مع احترام ترتيب العمليات.'),
    ('W06L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W06L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W07L11', 'اختبر قواسم العدد الصحيحة غير الواحد ونفسه.', 'اختبر القسمة على الأعداد الصحيحة الواقعة بين الواحد والعدد نفسه.'),
    ('W07L12', 'حوّل المقارنات إلى ترتيب واحد.', 'حوّل المقارنات إلى سلسلة من الأطول إلى الأقصر، ثم اختر الطرف الذي يطلبه السؤال.'),
    ('W07L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W07L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W07L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'تزيد الفروق بأعداد زوجية متتابعة.'),
    ('W07L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 5 × 6 أولاً، ثم أضف 3.'),
    ('W07L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W07L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W07L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W07L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W07L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W07L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W07L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W07L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W07L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W07L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W07L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'أضف العدد 4 في كل انتقال.'),
    ('W07L28', 'عدد المجموعات × عدد العناصر في كل مجموعة.', 'احسب 20 × 11؛ لا تجمع العددين.'),
    ('W07L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W07L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W07L31', 'عدد الأضلاع هو الذي يحدد اسم المضلع.', 'عدّ الأضلاع أولاً، ثم طابق عددها مع اسم المضلع المناسب.'),
    ('W07L32', 'حوّل المقارنات إلى ترتيب واحد.', 'حوّل المقارنات إلى سلسلة من الأطول إلى الأقصر، ثم اختر الطرف الذي يطلبه السؤال.'),
    ('W07L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W07L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W07L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق هي 3 ثم 5 ثم 7 ثم 9 ثم 11.'),
    ('W07L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 4 × 2 أولاً، ثم أضف 7.'),
    ('W07L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W07L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W07L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W07L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W07L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W07L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 5 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W07L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W07L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W07L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W07L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W07L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'اضرب كل حد في 2 لتحصل على الحد التالي.'),
    ('W07L48', 'احسب مقدار الخصم أولاً ثم اطرحه من السعر الأصلي.', '20% من 137 تساوي 27، اطرحها من الثمن.'),
    ('W07L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W07L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W08L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W08L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الحد رقم n يساوي n مضروباً في العدد الأساسي ثم نضيف n-1.'),
    ('W08L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 3 × 1 أولاً، ثم أضف 2.'),
    ('W08L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W08L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W08L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W08L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W08L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W08L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W08L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W08L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W08L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W08L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W08L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'اضرب كل حد في 3 لتحصل على الحد التالي.'),
    ('W08L28', 'حوّل المدة إلى ساعات ودقائق ثم أضفها إلى وقت البداية.', 'المدة الكلية 315 دقيقة؛ اجمعها مع وقت الانطلاق مع مراعاة تجاوز الساعة.'),
    ('W08L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W08L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W08L31', 'السؤال عن مقدار سائل داخل وعاء صغير.', 'ابحث عن وحدة تقيس مقدار السائل في وعاء صغير، لا المسافة أو الوزن.'),
    ('W08L32', 'رتّب الأوزان من الأكبر إلى الأصغر.', 'حوّل عبارتي الوزن إلى سلسلة واحدة، ثم حدّد الطرف الأخف.'),
    ('W08L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W08L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W08L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق بين الحدود هي 2 ثم 4 ثم 6 ثم 8 ثم 10.'),
    ('W08L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 9 × 3 أولاً، ثم أضف 6.'),
    ('W08L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W08L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W08L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W08L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W08L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W08L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W08L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W08L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W08L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W08L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W08L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الحدود مربعات أعداد صحيحة متتالية مع مقدار ثابت.'),
    ('W08L48', 'مساحة المربع تساوي طول الضلع مضروباً في نفسه.', 'احسب 14² ثم 6² واطرح المساحة الأصغر.'),
    ('W08L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W08L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W09L11', 'السؤال عن مقدار سائل داخل وعاء صغير.', 'ابحث عن وحدة تقيس مقدار السائل في وعاء صغير، لا المسافة أو الوزن.'),
    ('W09L12', 'رتّب الأشخاص وفق زمن الوصول من الأول إلى الأخير.', 'اكتب علاقات الوصول كسلسلة، ثم حدّد العنصر الواقع بين الطرفين.'),
    ('W09L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W09L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W09L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'تزيد الفروق بأعداد زوجية متتابعة.'),
    ('W09L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 8 × 2 أولاً، ثم أضف 9.'),
    ('W09L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W09L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W09L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W09L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W09L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W09L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W09L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W09L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W09L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W09L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W09L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الحدود مربعات أعداد صحيحة متتالية مع مقدار ثابت.'),
    ('W09L28', 'ابدأ بالضرب لحساب محتوى العلب، ثم أضف القطع المنفردة.', 'احسب (14 × 5) + 7 مع احترام ترتيب العمليات.'),
    ('W09L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W09L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W09L31', 'أضف الدقائق ثم حوّل كل 60 دقيقة إلى ساعة.', 'أضف 15 دقيقة إلى 09:04 مع حمل الساعة عند تجاوز 60.'),
    ('W09L32', 'رتّب الأشخاص وفق زمن الوصول من الأول إلى الأخير.', 'اكتب علاقات الوصول كسلسلة، ثم حدّد العنصر الواقع بين الطرفين.'),
    ('W09L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W09L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W09L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق هي 3 ثم 5 ثم 7 ثم 9 ثم 11.'),
    ('W09L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 7 × 4 أولاً، ثم أضف 5.'),
    ('W09L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W09L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W09L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W09L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W09L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W09L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 5 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W09L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W09L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W09L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W09L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W09L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الفروق تزداد واحداً في كل خطوة: 1 ثم 2 ثم 3 ثم 4 ثم 5.'),
    ('W09L48', 'عدد المجموعات × عدد العناصر في كل مجموعة.', 'احسب 28 × 12؛ لا تجمع العددين.'),
    ('W09L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W09L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W10L11', 'أضف الدقائق ثم حوّل كل 60 دقيقة إلى ساعة.', 'أضف 60 دقيقة إلى 04:21 مع حمل الساعة عند تجاوز 60.'),
    ('W10L12', 'افحص صحة العبارة المنفية قبل استخدام لون الصندوق كدليل.', 'إذا كانت العبارة المنفية خاطئة، فحوّلها إلى نقيضها ثم طبّق الاستنتاج على الخيارات.'),
    ('W10L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W10L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W10L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الحد رقم n يساوي n مضروباً في العدد الأساسي ثم نضيف n-1.'),
    ('W10L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 6 × 3 أولاً، ثم أضف 8.'),
    ('W10L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W10L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W10L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W10L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W10L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W10L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W10L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W10L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W10L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W10L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W10L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الفروق تزداد واحداً في كل خطوة: 1 ثم 2 ثم 3 ثم 4 ثم 5.'),
    ('W10L28', 'احسب مقدار الخصم أولاً ثم اطرحه من السعر الأصلي.', '25% من 178 تساوي 44، اطرحها من الثمن.'),
    ('W10L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W10L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W10L31', 'الزاوية القائمة تمثل ربع دورة كاملة.', 'الزاوية القائمة تقسّم الدورة الكاملة إلى أربعة أجزاء متساوية؛ استخدم هذه العلاقة.'),
    ('W10L32', 'افحص صحة العبارة المنفية قبل استخدام لون الصندوق كدليل.', 'إذا كانت العبارة المنفية خاطئة، فحوّلها إلى نقيضها ثم طبّق الاستنتاج على الخيارات.'),
    ('W10L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W10L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W10L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق بين الحدود هي 2 ثم 4 ثم 6 ثم 8 ثم 10.'),
    ('W10L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 5 × 5 أولاً، ثم أضف 4.'),
    ('W10L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W10L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W10L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W10L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W10L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W10L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 6 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W10L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W10L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W10L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W10L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W10L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'أضف العدد 5 في كل انتقال.'),
    ('W10L48', 'حوّل المدة إلى ساعات ودقائق ثم أضفها إلى وقت البداية.', 'المدة الكلية 765 دقيقة؛ اجمعها مع وقت الانطلاق مع مراعاة تجاوز الساعة.'),
    ('W10L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W10L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W11L10', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W11L11', 'الزاوية القائمة تمثل ربع دورة كاملة.', 'الزاوية القائمة تقسّم الدورة الكاملة إلى أربعة أجزاء متساوية؛ استخدم هذه العلاقة.'),
    ('W11L12', 'اكتب ترتيب الوصول كما تسمح به الجملتان.', 'ارسم ترتيب الوصول وفق العلاقتين، ثم اختر الموضع الذي يطابق السؤال.'),
    ('W11L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W11L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W11L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'تزيد الفروق بأعداد زوجية متتابعة.'),
    ('W11L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 4 × 4 أولاً، ثم أضف 7.'),
    ('W11L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W11L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W11L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W11L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W11L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W11L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W11L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W11L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W11L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W11L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W11L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'أضف العدد 8 في كل انتقال.'),
    ('W11L28', 'مساحة المربع تساوي طول الضلع مضروباً في نفسه.', 'احسب 17² ثم 2² واطرح المساحة الأصغر.'),
    ('W11L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W11L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W11L31', 'اجمع المقدارين معاً.', 'اجمع المقدارين خطوة خطوة، ثم راجع الناتج بمقارنة أثر الإضافة على العدد الأول.'),
    ('W11L32', 'اكتب ترتيب الوصول كما تسمح به الجملتان.', 'ارسم ترتيب الوصول وفق العلاقتين، ثم اختر الموضع الذي يطابق السؤال.'),
    ('W11L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W11L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W11L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق هي 3 ثم 5 ثم 7 ثم 9 ثم 11.'),
    ('W11L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 3 × 6 أولاً، ثم أضف 3.'),
    ('W11L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W11L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W11L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W11L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W11L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W11L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 3 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W11L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W11L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W11L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W11L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W11L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'اضرب كل حد في 4 لتحصل على الحد التالي.'),
    ('W11L48', 'ابدأ بالضرب لحساب محتوى العلب، ثم أضف القطع المنفردة.', 'احسب (4 × 7) + 3 مع احترام ترتيب العمليات.'),
    ('W11L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W11L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W12L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W12L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W12L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الحد رقم n يساوي n مضروباً في العدد الأساسي ثم نضيف n-1.'),
    ('W12L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 9 × 5 أولاً، ثم أضف 6.'),
    ('W12L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W12L18', 'اجمع المقدارين معاً.', 'اجمع المقدارين خطوة خطوة، ثم راجع الناتج بمقارنة أثر الإضافة على العدد الأول.'),
    ('W12L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W12L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W12L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W12L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 5 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W12L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W12L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W12L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W12L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W12L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'اضرب كل حد في 2 لتحصل على الحد التالي.'),
    ('W12L28', 'عدد المجموعات × عدد العناصر في كل مجموعة.', 'احسب 24 × 9؛ لا تجمع العددين.'),
    ('W12L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W12L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W12L31', 'اختبر قواسم العدد الصحيحة غير الواحد ونفسه.', 'اختبر القسمة على الأعداد الصحيحة الواقعة بين الواحد والعدد نفسه.'),
    ('W12L32', 'حوّل المقارنات إلى ترتيب واحد.', 'حوّل المقارنات إلى سلسلة من الأطول إلى الأقصر، ثم اختر الطرف الذي يطلبه السؤال.'),
    ('W12L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W12L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W12L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق بين الحدود هي 2 ثم 4 ثم 6 ثم 8 ثم 10.'),
    ('W12L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 8 × 1 أولاً، ثم أضف 2.'),
    ('W12L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W12L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W12L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W12L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W12L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W12L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 3 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W12L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W12L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W12L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W12L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W12L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الحدود مربعات أعداد صحيحة متتالية مع مقدار ثابت.'),
    ('W12L48', 'احسب مقدار الخصم أولاً ثم اطرحه من السعر الأصلي.', '20% من 132 تساوي 26، اطرحها من الثمن.'),
    ('W12L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W12L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W13L10', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W13L11', 'اختبر قواسم العدد الصحيحة غير الواحد ونفسه.', 'اختبر القسمة على الأعداد الصحيحة الواقعة بين الواحد والعدد نفسه.'),
    ('W13L12', 'رتّب الأوزان من الأكبر إلى الأصغر.', 'حوّل عبارتي الوزن إلى سلسلة واحدة، ثم حدّد الطرف الأخف.'),
    ('W13L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W13L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W13L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'تزيد الفروق بأعداد زوجية متتابعة.'),
    ('W13L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 7 × 6 أولاً، ثم أضف 5.'),
    ('W13L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W13L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W13L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W13L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W13L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W13L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W13L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W13L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W13L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W13L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W13L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الحدود مربعات أعداد صحيحة متتالية مع مقدار ثابت.'),
    ('W13L28', 'حوّل المدة إلى ساعات ودقائق ثم أضفها إلى وقت البداية.', 'المدة الكلية 750 دقيقة؛ اجمعها مع وقت الانطلاق مع مراعاة تجاوز الساعة.'),
    ('W13L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W13L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W13L31', 'عدد الأضلاع هو الذي يحدد اسم المضلع.', 'عدّ الأضلاع أولاً، ثم طابق عددها مع اسم المضلع المناسب.'),
    ('W13L32', 'رتّب الأوزان من الأكبر إلى الأصغر.', 'حوّل عبارتي الوزن إلى سلسلة واحدة، ثم حدّد الطرف الأخف.'),
    ('W13L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W13L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W13L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق هي 3 ثم 5 ثم 7 ثم 9 ثم 11.'),
    ('W13L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 6 × 2 أولاً، ثم أضف 9.'),
    ('W13L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W13L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W13L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W13L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W13L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W13L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W13L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W13L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W13L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W13L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W13L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الفروق تزداد واحداً في كل خطوة: 1 ثم 2 ثم 3 ثم 4 ثم 5.'),
    ('W13L48', 'مساحة المربع تساوي طول الضلع مضروباً في نفسه.', 'احسب 13² ثم 6² واطرح المساحة الأصغر.'),
    ('W13L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W13L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W14L10', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W14L11', 'عدد الأضلاع هو الذي يحدد اسم المضلع.', 'عدّ الأضلاع أولاً، ثم طابق عددها مع اسم المضلع المناسب.'),
    ('W14L12', 'رتّب الأشخاص وفق زمن الوصول من الأول إلى الأخير.', 'اكتب علاقات الوصول كسلسلة، ثم حدّد العنصر الواقع بين الطرفين.'),
    ('W14L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W14L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W14L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الحد رقم n يساوي n مضروباً في العدد الأساسي ثم نضيف n-1.'),
    ('W14L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 5 × 1 أولاً، ثم أضف 4.'),
    ('W14L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W14L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W14L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W14L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W14L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W14L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 5 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W14L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W14L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W14L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W14L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W14L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الفروق تزداد واحداً في كل خطوة: 1 ثم 2 ثم 3 ثم 4 ثم 5.'),
    ('W14L28', 'ابدأ بالضرب لحساب محتوى العلب، ثم أضف القطع المنفردة.', 'احسب (9 × 8) + 2 مع احترام ترتيب العمليات.'),
    ('W14L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W14L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W14L31', 'السؤال عن مقدار سائل داخل وعاء صغير.', 'ابحث عن وحدة تقيس مقدار السائل في وعاء صغير، لا المسافة أو الوزن.'),
    ('W14L32', 'رتّب الأشخاص وفق زمن الوصول من الأول إلى الأخير.', 'اكتب علاقات الوصول كسلسلة، ثم حدّد العنصر الواقع بين الطرفين.'),
    ('W14L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W14L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W14L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق بين الحدود هي 2 ثم 4 ثم 6 ثم 8 ثم 10.'),
    ('W14L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 4 × 3 أولاً، ثم أضف 8.'),
    ('W14L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W14L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W14L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W14L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W14L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W14L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 5 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W14L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W14L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W14L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W14L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W14L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'أضف العدد 9 في كل انتقال.'),
    ('W14L48', 'عدد المجموعات × عدد العناصر في كل مجموعة.', 'احسب 32 × 10؛ لا تجمع العددين.'),
    ('W14L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W14L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W15L12', 'افحص صحة العبارة المنفية قبل استخدام لون الصندوق كدليل.', 'إذا كانت العبارة المنفية خاطئة، فحوّلها إلى نقيضها ثم طبّق الاستنتاج على الخيارات.'),
    ('W15L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W15L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W15L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'تزيد الفروق بأعداد زوجية متتابعة.'),
    ('W15L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 3 × 2 أولاً، ثم أضف 3.'),
    ('W15L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W15L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W15L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W15L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W15L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W15L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 3 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W15L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W15L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W15L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W15L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W15L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'أضف العدد 4 في كل انتقال.'),
    ('W15L28', 'احسب مقدار الخصم أولاً ثم اطرحه من السعر الأصلي.', '25% من 173 تساوي 43، اطرحها من الثمن.'),
    ('W15L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W15L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W15L31', 'أضف الدقائق ثم حوّل كل 60 دقيقة إلى ساعة.', 'أضف 45 دقيقة إلى 03:46 مع حمل الساعة عند تجاوز 60.'),
    ('W15L32', 'افحص صحة العبارة المنفية قبل استخدام لون الصندوق كدليل.', 'إذا كانت العبارة المنفية خاطئة، فحوّلها إلى نقيضها ثم طبّق الاستنتاج على الخيارات.'),
    ('W15L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W15L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W15L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق هي 3 ثم 5 ثم 7 ثم 9 ثم 11.'),
    ('W15L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 9 × 4 أولاً، ثم أضف 7.'),
    ('W15L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W15L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W15L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W15L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W15L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W15L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W15L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W15L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W15L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W15L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W15L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'اضرب كل حد في 3 لتحصل على الحد التالي.'),
    ('W15L48', 'حوّل المدة إلى ساعات ودقائق ثم أضفها إلى وقت البداية.', 'المدة الكلية 495 دقيقة؛ اجمعها مع وقت الانطلاق مع مراعاة تجاوز الساعة.'),
    ('W15L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W15L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W16L11', 'أضف الدقائق ثم حوّل كل 60 دقيقة إلى ساعة.', 'أضف 30 دقيقة إلى 10:03 مع حمل الساعة عند تجاوز 60.'),
    ('W16L12', 'اكتب ترتيب الوصول كما تسمح به الجملتان.', 'ارسم ترتيب الوصول وفق العلاقتين، ثم اختر الموضع الذي يطابق السؤال.'),
    ('W16L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W16L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W16L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الحد رقم n يساوي n مضروباً في العدد الأساسي ثم نضيف n-1.'),
    ('W16L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 8 × 3 أولاً، ثم أضف 2.'),
    ('W16L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W16L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W16L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W16L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W16L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W16L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 5 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W16L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W16L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W16L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W16L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W16L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'اضرب كل حد في 4 لتحصل على الحد التالي.'),
    ('W16L28', 'مساحة المربع تساوي طول الضلع مضروباً في نفسه.', 'احسب 16² ثم 2² واطرح المساحة الأصغر.'),
    ('W16L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W16L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W16L31', 'الزاوية القائمة تمثل ربع دورة كاملة.', 'الزاوية القائمة تقسّم الدورة الكاملة إلى أربعة أجزاء متساوية؛ استخدم هذه العلاقة.'),
    ('W16L32', 'اكتب ترتيب الوصول كما تسمح به الجملتان.', 'ارسم ترتيب الوصول وفق العلاقتين، ثم اختر الموضع الذي يطابق السؤال.'),
    ('W16L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W16L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W16L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق بين الحدود هي 2 ثم 4 ثم 6 ثم 8 ثم 10.'),
    ('W16L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 7 × 5 أولاً، ثم أضف 6.'),
    ('W16L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W16L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W16L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W16L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W16L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W16L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 3 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W16L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W16L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W16L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W16L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W16L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الحدود مربعات أعداد صحيحة متتالية مع مقدار ثابت.'),
    ('W16L48', 'ابدأ بالضرب لحساب محتوى العلب، ثم أضف القطع المنفردة.', 'احسب (11 × 2) + 4 مع احترام ترتيب العمليات.'),
    ('W16L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W16L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W17L01', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W17L02', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 8 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W17L03', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W17L04', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W17L05', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W17L06', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W17L07', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'اضرب كل حد في 2 لتحصل على الحد التالي.'),
    ('W17L08', 'ابدأ بالضرب لحساب محتوى العلب، ثم أضف القطع المنفردة.', 'احسب (14 × 9) + 7 مع احترام ترتيب العمليات.'),
    ('W17L09', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 09 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W17L10', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W17L11', 'الزاوية القائمة تمثل ربع دورة كاملة.', 'الزاوية القائمة تقسّم الدورة الكاملة إلى أربعة أجزاء متساوية؛ استخدم هذه العلاقة.'),
    ('W17L12', 'حوّل المقارنات إلى ترتيب واحد.', 'حوّل المقارنات إلى سلسلة من الأطول إلى الأقصر، ثم اختر الطرف الذي يطلبه السؤال.'),
    ('W17L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W17L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W17L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'تزيد الفروق بأعداد زوجية متتابعة.'),
    ('W17L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 6 × 4 أولاً، ثم أضف 9.'),
    ('W17L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W17L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W17L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W17L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W17L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W17L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W17L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W17L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W17L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W17L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W17L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الحدود مربعات أعداد صحيحة متتالية مع مقدار ثابت.'),
    ('W17L28', 'عدد المجموعات × عدد العناصر في كل مجموعة.', 'احسب 28 × 7؛ لا تجمع العددين.'),
    ('W17L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W17L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W17L31', 'اجمع المقدارين معاً.', 'اجمع المقدارين خطوة خطوة، ثم راجع الناتج بمقارنة أثر الإضافة على العدد الأول.'),
    ('W17L32', 'حوّل المقارنات إلى ترتيب واحد.', 'حوّل المقارنات إلى سلسلة من الأطول إلى الأقصر، ثم اختر الطرف الذي يطلبه السؤال.'),
    ('W17L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 13 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W17L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W17L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق هي 3 ثم 5 ثم 7 ثم 9 ثم 11.'),
    ('W17L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 5 × 6 أولاً، ثم أضف 5.'),
    ('W17L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W17L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W17L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W17L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W17L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W17L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 5 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W17L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W17L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W17L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W17L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W17L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الفروق تزداد واحداً في كل خطوة: 1 ثم 2 ثم 3 ثم 4 ثم 5.'),
    ('W17L48', 'احسب مقدار الخصم أولاً ثم اطرحه من السعر الأصلي.', '20% من 127 تساوي 25، اطرحها من الثمن.'),
    ('W17L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W17L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W18L01', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W18L02', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 3 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W18L03', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W18L04', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W18L05', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W18L06', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W18L07', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الحدود مربعات أعداد صحيحة متتالية مع مقدار ثابت.'),
    ('W18L08', 'احسب مقدار الخصم أولاً ثم اطرحه من السعر الأصلي.', '30% من 214 تساوي 64، اطرحها من الثمن.'),
    ('W18L09', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 09 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W18L10', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W18L11', 'اجمع المقدارين معاً.', 'اجمع المقدارين خطوة خطوة، ثم راجع الناتج بمقارنة أثر الإضافة على العدد الأول.'),
    ('W18L12', 'رتّب الأوزان من الأكبر إلى الأصغر.', 'حوّل عبارتي الوزن إلى سلسلة واحدة، ثم حدّد الطرف الأخف.'),
    ('W18L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W18L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W18L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الحد رقم n يساوي n مضروباً في العدد الأساسي ثم نضيف n-1.'),
    ('W18L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 4 × 5 أولاً، ثم أضف 8.'),
    ('W18L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W18L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W18L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W18L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W18L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W18L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W18L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W18L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W18L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W18L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W18L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الفروق تزداد واحداً في كل خطوة: 1 ثم 2 ثم 3 ثم 4 ثم 5.'),
    ('W18L28', 'حوّل المدة إلى ساعات ودقائق ثم أضفها إلى وقت البداية.', 'المدة الكلية 525 دقيقة؛ اجمعها مع وقت الانطلاق مع مراعاة تجاوز الساعة.'),
    ('W18L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W18L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W18L31', 'اختبر قواسم العدد الصحيحة غير الواحد ونفسه.', 'اختبر القسمة على الأعداد الصحيحة الواقعة بين الواحد والعدد نفسه.'),
    ('W18L32', 'رتّب الأوزان من الأكبر إلى الأصغر.', 'حوّل عبارتي الوزن إلى سلسلة واحدة، ثم حدّد الطرف الأخف.'),
    ('W18L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W18L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W18L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق بين الحدود هي 2 ثم 4 ثم 6 ثم 8 ثم 10.'),
    ('W18L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 3 × 1 أولاً، ثم أضف 4.'),
    ('W18L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W18L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W18L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W18L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W18L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W18L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 6 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W18L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W18L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W18L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W18L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W18L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'أضف العدد 5 في كل انتقال.'),
    ('W18L48', 'مساحة المربع تساوي طول الضلع مضروباً في نفسه.', 'احسب 12² ثم 6² واطرح المساحة الأصغر.'),
    ('W18L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W18L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W19L01', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W19L02', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W19L03', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W19L04', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W19L05', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W19L06', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W19L07', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الفروق تزداد واحداً في كل خطوة: 1 ثم 2 ثم 3 ثم 4 ثم 5.'),
    ('W19L08', 'مساحة المربع تساوي طول الضلع مضروباً في نفسه.', 'احسب 19² ثم 3² واطرح المساحة الأصغر.'),
    ('W19L09', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 09 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W19L10', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W19L11', 'اختبر قواسم العدد الصحيحة غير الواحد ونفسه.', 'اختبر القسمة على الأعداد الصحيحة الواقعة بين الواحد والعدد نفسه.'),
    ('W19L12', 'رتّب الأشخاص وفق زمن الوصول من الأول إلى الأخير.', 'اكتب علاقات الوصول كسلسلة، ثم حدّد العنصر الواقع بين الطرفين.'),
    ('W19L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W19L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W19L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'تزيد الفروق بأعداد زوجية متتابعة.'),
    ('W19L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 9 × 6 أولاً، ثم أضف 7.'),
    ('W19L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W19L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W19L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W19L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W19L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W19L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W19L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W19L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W19L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W19L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W19L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'أضف العدد 8 في كل انتقال.'),
    ('W19L28', 'ابدأ بالضرب لحساب محتوى العلب، ثم أضف القطع المنفردة.', 'احسب (4 × 3) + 3 مع احترام ترتيب العمليات.'),
    ('W19L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W19L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W19L31', 'عدد الأضلاع هو الذي يحدد اسم المضلع.', 'عدّ الأضلاع أولاً، ثم طابق عددها مع اسم المضلع المناسب.'),
    ('W19L32', 'رتّب الأشخاص وفق زمن الوصول من الأول إلى الأخير.', 'اكتب علاقات الوصول كسلسلة، ثم حدّد العنصر الواقع بين الطرفين.'),
    ('W19L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W19L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W19L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق هي 3 ثم 5 ثم 7 ثم 9 ثم 11.'),
    ('W19L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 8 × 2 أولاً، ثم أضف 3.'),
    ('W19L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W19L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W19L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W19L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W19L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W19L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W19L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W19L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W19L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W19L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W19L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'اضرب كل حد في 2 لتحصل على الحد التالي.'),
    ('W19L48', 'عدد المجموعات × عدد العناصر في كل مجموعة.', 'احسب 36 × 8؛ لا تجمع العددين.'),
    ('W19L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 4 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W19L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W20L01', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W20L02', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 4 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W20L03', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W20L04', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W20L05', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W20L06', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W20L07', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'أضف العدد 3 في كل انتقال.'),
    ('W20L08', 'عدد المجموعات × عدد العناصر في كل مجموعة.', 'احسب 24 × 4؛ لا تجمع العددين.'),
    ('W20L09', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 09 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W20L10', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W20L11', 'عدد الأضلاع هو الذي يحدد اسم المضلع.', 'عدّ الأضلاع أولاً، ثم طابق عددها مع اسم المضلع المناسب.'),
    ('W20L12', 'افحص صحة العبارة المنفية قبل استخدام لون الصندوق كدليل.', 'إذا كانت العبارة المنفية خاطئة، فحوّلها إلى نقيضها ثم طبّق الاستنتاج على الخيارات.'),
    ('W20L13', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W20L14', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W20L15', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الحد رقم n يساوي n مضروباً في العدد الأساسي ثم نضيف n-1.'),
    ('W20L16', 'ابدأ بالضرب قبل الجمع.', 'احسب 7 × 1 أولاً، ثم أضف 6.'),
    ('W20L17', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W20L18', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W20L19', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W20L20', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W20L21', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W20L22', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 5 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W20L23', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W20L24', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W20L25', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W20L26', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W20L27', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'اضرب كل حد في 3 لتحصل على الحد التالي.'),
    ('W20L28', 'احسب مقدار الخصم أولاً ثم اطرحه من السعر الأصلي.', '25% من 168 تساوي 42، اطرحها من الثمن.'),
    ('W20L29', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 29 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W20L30', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.'),
    ('W20L31', 'السؤال عن مقدار سائل داخل وعاء صغير.', 'ابحث عن وحدة تقيس مقدار السائل في وعاء صغير، لا المسافة أو الوزن.'),
    ('W20L32', 'افحص صحة العبارة المنفية قبل استخدام لون الصندوق كدليل.', 'إذا كانت العبارة المنفية خاطئة، فحوّلها إلى نقيضها ثم طبّق الاستنتاج على الخيارات.'),
    ('W20L33', 'لا تقفز بين الخانات؛ تحرك أفقياً أو عمودياً فقط، وارجع عند الوصول إلى فرع مسدود.', 'الممر الرئيسي يتكون من 9 خانات. عند التفرع، افحص الاتصال بالخانة التالية قبل اختيار المسار.'),
    ('W20L34', 'ابحث عن صفة مشتركة تجمع ثلاثة عناصر وتستثني الرابع.', 'قارن العناصر الأربعة وفق الفئة أو الخاصية المشتركة، ثم تأكد أن الاستثناء لا يشاركها.'),
    ('W20L35', 'احسب الفروق بين كل حد والذي يليه، ثم ابحث عن قاعدة للفروق.', 'الفروق بين الحدود هي 2 ثم 4 ثم 6 ثم 8 ثم 10.'),
    ('W20L36', 'ابدأ بالضرب قبل الجمع.', 'احسب 6 × 3 أولاً، ثم أضف 2.'),
    ('W20L37', 'ابدأ بالأزواج التي لا تحتمل إلا وصفاً واحداً واضحاً.', 'قارن وظيفة كل عنصر بالوصف، ولا تستخدم الوصف نفسه لأكثر من عنصر.'),
    ('W20L38', 'ابحث عن تصنيف واحد صحيح ينطبق على العناصر الأربعة جميعاً.', 'ابحث عن اسم الفئة الأوسع التي تضم العناصر الأربعة، واستبعد أي تصنيف لا يناسبها جميعاً.'),
    ('W20L39', 'اختبر كل عنصر بمفرده وفق معيار السؤال.', 'استبعد كل عنصر لا يحقق الشرط بالكامل، ولا تتوقف عند أول اختيار.'),
    ('W20L40', 'حدّد نقطة البداية أولاً ثم اتبع الاعتماد الطبيعي بين كل مرحلة والتي تليها.', 'كل عنصر يعتمد على المرحلة السابقة؛ راجع التسلسل السببي أو الزمني لا ترتيب الكلمات.'),
    ('W20L41', 'اربط الرمز بمعناه الشائع، ثم فكّر في الكلمة التي تصفه.', 'حدّد السمة الأساسية للمعنى، ثم قارنها بالكلمات المتاحة واستبعد المتشابه غير الدقيق.'),
    ('W20L42', 'ركّز على معنى الوصف، وتذكّر أن الكلمة تتكوّن من 5 أحرف.', 'ابدأ بحرف يناسب المعنى، ثم رتّب بقية الحروف لتكوين كلمة مألوفة.'),
    ('W20L43', 'اقرأ الحكمة كاملة وابحث عن الفكرة التي تربط طرفيها.', 'جرّب إكمال العبارة بكلمة تجعل معناها متماسكاً، ثم راجع انسجامها مع بقية الجملة.'),
    ('W20L44', 'ابدأ بالمجال الذي ينتمي إليه الوصف، ثم تذكّر المصطلح الشائع داخله.', 'استبعد المرادفات الواسعة، وابحث عن المصطلح الدقيق الذي يطابق الاستخدام أو النوع المذكور.'),
    ('W20L45', 'فكّر في الشيء الذي ينتمي إلى هذا المجال، واستبعد الأسماء القريبة.', 'حدّد المجال الذي ينتمي إليه الشيء أولاً، ثم اختر اسمه المحدد من الحروف.'),
    ('W20L46', 'اربط الرمز بفكرته العامة، لا بشكله فقط.', 'اربط الرمز بوظيفته أو دلالته الشائعة، ثم جرّب المصطلح الأكثر مباشرة.'),
    ('W20L47', 'قارن الفروق بين الحدود المتتابعة، ولاحظ هل هي ثابتة أم تتغير.', 'الحدود مربعات أعداد صحيحة متتالية مع مقدار ثابت.'),
    ('W20L48', 'حوّل المدة إلى ساعات ودقائق ثم أضفها إلى وقت البداية.', 'المدة الكلية 270 دقيقة؛ اجمعها مع وقت الانطلاق مع مراعاة تجاوز الساعة.'),
    ('W20L49', 'ابدأ بحفظ مواضع الرموز التي ظهرت، ولا تفتح بطاقات متجاورة عشوائياً.', 'في محطة 49 يوجد 5 أزواج. احتفظ بموقع كل رمز ظهر، واستخدم ترتيب ظهور البطاقات لتقليل المحاولات.'),
    ('W20L50', 'راقب ترتيب الرموز الأولى، ولاحظ طول الدورة قبل اختيار الرمز التالي.', 'قسّم الرموز إلى مجموعات متساوية الطول، ثم حدّد موضع العلامة التالية داخل الدورة.')) as seed(id, hint_first, hint_second)
where l.id = seed.id and l.is_live_managed = false;

commit;
