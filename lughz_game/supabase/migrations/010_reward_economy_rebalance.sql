-- LUGHZ reward balance update.
-- Keeps every level ID, answer, player_progress row, wallet balance and star record
-- unchanged. Only future level-completion payouts and mission payouts are reduced.
begin;

-- Reduce positive static catalogue rewards by roughly 30%, without increasing
-- small rewards or changing zero-value records. CMS-managed content is untouched.
update public.levels
set reward_coins = greatest(1, least(7, ceil(reward_coins * 0.70)::integer))
where coalesce(is_live_managed, false) = false and reward_coins > 0;


-- Keep paid hint unlocks in the signed-in player's server wallet. The primary
-- key makes repeat taps/reopening a stage idempotent without a second charge.
create table if not exists public.player_hint_unlocks (
  player_id uuid not null references auth.users(id) on delete cascade,
  level_id text not null references public.levels(id) on delete cascade,
  hint_number smallint not null default 1 check (hint_number = 1),
  unlocked_at timestamptz not null default now(),
  primary key (player_id, level_id, hint_number)
);
alter table public.player_hint_unlocks enable row level security;

create or replace function public.unlock_first_hint_secure(p_level_id text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := auth.uid();
  v_rows integer := 0;
  v_coins bigint := 0;
begin
  if v_player is null then
    return jsonb_build_object('ok',false,'code','auth_required');
  end if;
  if nullif(trim(coalesce(p_level_id,'')),'') is null or not exists (
    select 1 from public.levels
    where id = trim(p_level_id) and is_published = true
  ) then
    return jsonb_build_object('ok',false,'code','level_not_found');
  end if;

  insert into public.wallets(player_id,coins) values(v_player,30)
  on conflict(player_id) do nothing;

  insert into public.player_hint_unlocks(player_id,level_id,hint_number)
  values(v_player,trim(p_level_id),1)
  on conflict(player_id,level_id,hint_number) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    select coins into v_coins from public.wallets where player_id = v_player;
    return jsonb_build_object('ok',true,'already_unlocked',true,'coins',coalesce(v_coins,0));
  end if;

  update public.wallets
    set coins = coins - 12
    where player_id = v_player and coins >= 12
    returning coins into v_coins;
  if not found then
    delete from public.player_hint_unlocks
      where player_id = v_player and level_id = trim(p_level_id) and hint_number = 1;
    select coins into v_coins from public.wallets where player_id = v_player;
    return jsonb_build_object('ok',false,'code','insufficient_coins','coins',coalesce(v_coins,0));
  end if;

  insert into public.wallet_ledger(player_id,amount,reason,reference_id)
  values(v_player,-12,'hint_unlock',trim(p_level_id));
  return jsonb_build_object('ok',true,'already_unlocked',false,'coins',v_coins);
end;
$$;
revoke all on function public.unlock_first_hint_secure(text) from public, anon;
grant execute on function public.unlock_first_hint_secure(text) to authenticated;

create or replace function public.claim_daily_mission_secure(p_code text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_player uuid := auth.uid();
  v_day date := timezone('Asia/Aden', now())::date;
  v_solved integer := 0;
  v_without_hint integer := 0;
  v_coins_earned integer := 0;
  v_reward integer;
  v_eligible boolean := false;
  v_rows integer;
begin
  if v_player is null then
    return jsonb_build_object('ok',false,'code','auth_required');
  end if;

  select solved, solved_without_hint, coins_earned
    into v_solved, v_without_hint, v_coins_earned
    from public.player_daily_activity
    where player_id = v_player and activity_date = v_day;
  v_solved := coalesce(v_solved,0);
  v_without_hint := coalesce(v_without_hint,0);
  v_coins_earned := coalesce(v_coins_earned,0);

  case p_code
    when 'solve_three' then v_eligible := v_solved >= 3; v_reward := 8;
    when 'no_hint' then v_eligible := v_without_hint >= 1; v_reward := 6;
    when 'earn_coins' then v_eligible := v_coins_earned >= 10; v_reward := 6;
    else return jsonb_build_object('ok',false,'code','unknown_mission');
  end case;
  if not v_eligible then
    return jsonb_build_object('ok',false,'code','not_eligible');
  end if;

  insert into public.player_daily_claims(player_id, activity_date, mission_code, reward_coins)
  values (v_player, v_day, p_code, v_reward)
  on conflict(player_id,activity_date,mission_code) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    return jsonb_build_object('ok',true,'already_claimed',true);
  end if;

  insert into public.wallets(player_id, coins) values (v_player,30)
  on conflict(player_id) do nothing;
  update public.wallets set coins = coins + v_reward where player_id = v_player;
  insert into public.wallet_ledger(player_id,amount,reason,reference_id)
  values (v_player,v_reward,'daily_mission',p_code);
  insert into public.player_stats(player_id,xp) values (v_player,v_reward * 2)
  on conflict(player_id) do update set
    xp = public.player_stats.xp + excluded.xp,
    updated_at = now();

  return jsonb_build_object('ok',true,'reward',v_reward);
end;
$$;

revoke all on function public.claim_daily_mission_secure(text) from public, anon;
grant execute on function public.claim_daily_mission_secure(text) to authenticated;

commit;
