-- LUGHZ 013 - server-side attempt limits and secure relationship creation.
-- Additive only: does not delete player data, reset accounts, or rewrite progress.
-- Back up production and review diagnostics before applying this migration.

begin;

-- 1) Direct INSERT previously allowed clients to choose any friendship/challenge
-- status. Creation is moved to narrow server-side RPCs that always use pending.
drop policy if exists "users create friend requests" on public.friendships;
drop policy if exists "challenge participants create" on public.player_challenges;
revoke insert on public.friendships from public, anon, authenticated;
revoke insert on public.player_challenges from public, anon, authenticated;

create or replace function public.send_friend_request_secure(p_addressee_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_row public.friendships%rowtype;
begin
  if v_uid is null then return jsonb_build_object('ok',false,'code','auth_required'); end if;
  if p_addressee_id is null or p_addressee_id = v_uid then
    return jsonb_build_object('ok',false,'code','invalid_recipient');
  end if;
  perform pg_advisory_xact_lock(hashtextextended(
    least(v_uid::text,p_addressee_id::text)||':'||greatest(v_uid::text,p_addressee_id::text),0));
  if not exists(select 1 from auth.users u where u.id=p_addressee_id) then
    return jsonb_build_object('ok',false,'code','user_not_found');
  end if;
  if exists(select 1 from public.friendships f where
      ((f.requester_id=v_uid and f.addressee_id=p_addressee_id) or
       (f.requester_id=p_addressee_id and f.addressee_id=v_uid)) and f.status='blocked') then
    return jsonb_build_object('ok',false,'code','blocked');
  end if;
  if exists(select 1 from public.friendships f where
      ((f.requester_id=v_uid and f.addressee_id=p_addressee_id) or
       (f.requester_id=p_addressee_id and f.addressee_id=v_uid)) and f.status='accepted') then
    return jsonb_build_object('ok',false,'code','already_friends');
  end if;
  if exists(select 1 from public.friendships f where
      f.requester_id=p_addressee_id and f.addressee_id=v_uid and f.status='pending') then
    return jsonb_build_object('ok',false,'code','incoming_request_exists');
  end if;
  if exists(select 1 from public.friendships f where
      f.requester_id=v_uid and f.addressee_id=p_addressee_id and f.status='pending') then
    return jsonb_build_object('ok',true,'code','request_already_pending');
  end if;

  -- Reopen a prior declined request in the same direction; old reverse-direction
  -- declined rows remain historical and do not block a fresh request.
  select * into v_row from public.friendships f
   where f.requester_id=v_uid and f.addressee_id=p_addressee_id and f.status='declined'
   order by f.created_at desc limit 1 for update;
  if found then
    update public.friendships set status='pending',created_at=now() where id=v_row.id;
  else
    insert into public.friendships(requester_id,addressee_id,status)
    values(v_uid,p_addressee_id,'pending');
  end if;
  return jsonb_build_object('ok',true,'code','request_sent');
end;
$$;
revoke all on function public.send_friend_request_secure(uuid) from public, anon;
grant execute on function public.send_friend_request_secure(uuid) to authenticated;

create or replace function public.create_player_challenge_secure(p_opponent_id uuid,p_level_id text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_challenge_id uuid;
begin
  if v_uid is null then return jsonb_build_object('ok',false,'code','auth_required'); end if;
  if p_opponent_id is null or p_opponent_id=v_uid then
    return jsonb_build_object('ok',false,'code','invalid_opponent');
  end if;
  perform pg_advisory_xact_lock(hashtextextended(
    'challenge:'||least(v_uid::text,p_opponent_id::text)||':'||greatest(v_uid::text,p_opponent_id::text),0));
  if not exists(select 1 from auth.users u where u.id=p_opponent_id) then
    return jsonb_build_object('ok',false,'code','user_not_found');
  end if;
  if not exists(select 1 from public.friendships f where f.status='accepted' and
      ((f.requester_id=v_uid and f.addressee_id=p_opponent_id) or
       (f.requester_id=p_opponent_id and f.addressee_id=v_uid))) then
    return jsonb_build_object('ok',false,'code','accepted_friendship_required');
  end if;
  if p_level_id is not null and not exists(select 1 from public.levels l
      where l.id=p_level_id and l.is_published=true) then
    return jsonb_build_object('ok',false,'code','level_not_found');
  end if;
  update public.player_challenges set status='expired'
   where status='pending' and ends_at is not null and ends_at<=now()
     and ((challenger_id=v_uid and opponent_id=p_opponent_id) or
          (challenger_id=p_opponent_id and opponent_id=v_uid));
  select id into v_challenge_id from public.player_challenges c
   where c.status='pending' and (c.ends_at is null or c.ends_at>now())
     and ((c.challenger_id=v_uid and c.opponent_id=p_opponent_id) or
          (c.challenger_id=p_opponent_id and c.opponent_id=v_uid))
   order by c.created_at desc limit 1;
  if v_challenge_id is not null then
    return jsonb_build_object('ok',true,'code','challenge_already_pending','challenge_id',v_challenge_id);
  end if;
  insert into public.player_challenges(challenger_id,opponent_id,level_id,status,challenger_score,opponent_score,ends_at)
  values(v_uid,p_opponent_id,p_level_id,'pending',0,0,now()+interval '24 hours')
  returning id into v_challenge_id;
  return jsonb_build_object('ok',true,'code','challenge_sent','challenge_id',v_challenge_id);
end;
$$;
revoke all on function public.create_player_challenge_secure(uuid,text) from public, anon;
grant execute on function public.create_player_challenge_secure(uuid,text) to authenticated;

-- Expire an invitation at the server deadline rather than accepting it late.
create or replace function public.respond_to_challenge(p_challenge_id uuid,p_accept boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid:=auth.uid(); v_count integer;
begin
  if v_uid is null then return jsonb_build_object('ok',false,'code','auth_required'); end if;
  update public.player_challenges set status='expired'
   where id=p_challenge_id and opponent_id=v_uid and status='pending'
     and ends_at is not null and ends_at<=now();
  update public.player_challenges
     set status=case when p_accept then 'accepted' else 'declined' end
   where id=p_challenge_id and opponent_id=v_uid and status='pending'
     and (ends_at is null or ends_at>now());
  get diagnostics v_count=row_count;
  if v_count=0 then return jsonb_build_object('ok',false,'code','challenge_not_found_or_expired'); end if;
  return jsonb_build_object('ok',true);
end;
$$;
revoke all on function public.respond_to_challenge(uuid,boolean) from public, anon;
grant execute on function public.respond_to_challenge(uuid,boolean) to authenticated;

-- 2) Store server-side wrong attempts and 30-second cooldowns.
create table if not exists public.player_level_attempts (
  player_id uuid not null references auth.users(id) on delete cascade,
  level_id text not null references public.levels(id) on delete cascade,
  wrong_attempts smallint not null default 0 check (wrong_attempts between 0 and 2),
  total_wrong_attempts integer not null default 0 check (total_wrong_attempts >= 0),
  locked_until timestamptz,
  updated_at timestamptz not null default now(),
  primary key(player_id,level_id)
);
alter table public.player_level_attempts enable row level security;
drop policy if exists "players read own level attempts" on public.player_level_attempts;
-- All access is through scoped RPCs; clients cannot read or write the table directly.
revoke all on public.player_level_attempts from public, anon, authenticated;

create or replace function private.lughz_get_attempt_state(p_player_id uuid,p_level_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_row public.player_level_attempts%rowtype; v_remaining integer:=0;
begin
  insert into public.player_level_attempts(player_id,level_id) values(p_player_id,p_level_id)
  on conflict(player_id,level_id) do nothing;
  select * into v_row from public.player_level_attempts
   where player_id=p_player_id and level_id=p_level_id for update;
  if v_row.locked_until is not null and v_row.locked_until<=now() then
    update public.player_level_attempts set wrong_attempts=0,locked_until=null,updated_at=now()
     where player_id=p_player_id and level_id=p_level_id returning * into v_row;
  end if;
  if v_row.locked_until is not null then
    v_remaining:=greatest(1,ceil(extract(epoch from(v_row.locked_until-now())))::integer);
  end if;
  return jsonb_build_object('ok',true,'wrong_attempts',v_row.wrong_attempts,
    'attempts_remaining',greatest(0,2-v_row.wrong_attempts),
    'total_wrong_attempts',v_row.total_wrong_attempts,
    'locked',v_row.locked_until is not null and v_row.locked_until>now(),
    'locked_until',v_row.locked_until,'remaining_seconds',v_remaining);
end;
$$;
revoke all on function private.lughz_get_attempt_state(uuid,text) from public, anon, authenticated;

create or replace function private.lughz_register_wrong_attempt(p_player_id uuid,p_level_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_state jsonb; v_row public.player_level_attempts%rowtype;
begin
  v_state:=private.lughz_get_attempt_state(p_player_id,p_level_id);
  if coalesce((v_state->>'locked')::boolean,false) then
    return v_state||jsonb_build_object('ok',false,'code','attempts_locked');
  end if;
  update public.player_level_attempts
     set wrong_attempts=least(2,wrong_attempts+1),
         total_wrong_attempts=total_wrong_attempts+1,
         locked_until=case when wrong_attempts+1>=2 then now()+interval '30 seconds' else null end,
         updated_at=now()
   where player_id=p_player_id and level_id=p_level_id returning * into v_row;
  return jsonb_build_object('ok',false,
    'code',case when v_row.locked_until is not null then 'attempts_locked' else 'wrong_answer' end,
    'wrong_attempts',v_row.wrong_attempts,
    'attempts_remaining',greatest(0,2-v_row.wrong_attempts),
    'total_wrong_attempts',v_row.total_wrong_attempts,
    'locked',v_row.locked_until is not null and v_row.locked_until>now(),
    'locked_until',v_row.locked_until,
    'remaining_seconds',case when v_row.locked_until is null then 0
      else greatest(1,ceil(extract(epoch from(v_row.locked_until-now())))::integer) end);
end;
$$;
revoke all on function private.lughz_register_wrong_attempt(uuid,text) from public, anon, authenticated;

create or replace function public.get_level_attempt_state_secure(p_level_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid:=auth.uid();
begin
  if v_uid is null then return jsonb_build_object('ok',false,'code','auth_required'); end if;
  if not exists(select 1 from public.levels l where l.id=p_level_id and l.is_published=true) then
    return jsonb_build_object('ok',false,'code','level_not_found');
  end if;
  return private.lughz_get_attempt_state(v_uid,p_level_id);
end;
$$;
revoke all on function public.get_level_attempt_state_secure(text) from public, anon;
grant execute on function public.get_level_attempt_state_secure(text) to authenticated;

create or replace function public.record_level_wrong_attempt_secure(p_level_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid:=auth.uid();
begin
  if v_uid is null then return jsonb_build_object('ok',false,'code','auth_required'); end if;
  if not exists(select 1 from public.levels l where l.id=p_level_id and l.is_published=true) then
    return jsonb_build_object('ok',false,'code','level_not_found');
  end if;
  return private.lughz_register_wrong_attempt(v_uid,p_level_id);
end;
$$;
revoke all on function public.record_level_wrong_attempt_secure(text) from public, anon;
grant execute on function public.record_level_wrong_attempt_secure(text) to authenticated;

-- Replace the old completion RPC so wrong answers are recorded atomically with
-- validation, and client-supplied stars are capped by server-known history.
create or replace function public.complete_level_secure(
  p_level_id text,p_answer text,p_used_hint boolean,p_stars integer,p_activity_date date
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid:=auth.uid(); v_difficulty integer; v_state jsonb;
  v_total_wrong integer:=0; v_used_hint boolean; v_max_stars integer; v_stars integer;
begin
  if v_uid is null then return jsonb_build_object('ok',false,'code','auth_required'); end if;
  select difficulty into v_difficulty from public.levels where id=p_level_id and is_published=true;
  if not found then return jsonb_build_object('ok',false,'code','level_not_found'); end if;
  v_state:=private.lughz_get_attempt_state(v_uid,p_level_id);
  if coalesce((v_state->>'locked')::boolean,false) then
    return v_state||jsonb_build_object('ok',false,'code','attempts_locked');
  end if;
  if not exists(select 1 from private.level_answers a
    cross join lateral unnest(a.accepted_answers) as answers(value)
    where a.level_id=p_level_id
      and private.normalize_answer(answers.value)=private.normalize_answer(p_answer)) then
    return private.lughz_register_wrong_attempt(v_uid,p_level_id);
  end if;
  select total_wrong_attempts into v_total_wrong from public.player_level_attempts
   where player_id=v_uid and level_id=p_level_id;
  v_used_hint:=coalesce(p_used_hint,false) or exists(select 1 from public.player_hint_unlocks h
    where h.player_id=v_uid and h.level_id=p_level_id);
  v_max_stars:=case when v_used_hint or v_total_wrong>=2 then 1 when v_total_wrong=1 then 2 else 3 end;
  v_stars:=least(greatest(coalesce(p_stars,v_max_stars),1),v_max_stars);
  update public.player_level_attempts set wrong_attempts=0,total_wrong_attempts=0,locked_until=null,updated_at=now()
   where player_id=v_uid and level_id=p_level_id;
  return private.lughz_apply_verified_completion(p_level_id,v_used_hint,v_stars,v_difficulty,p_activity_date);
end;
$$;
revoke all on function public.complete_level_secure(text,text,boolean,integer,date) from public, anon;
grant execute on function public.complete_level_secure(text,text,boolean,integer,date) to authenticated;

create or replace function public.complete_level_secure(
  p_level_id text,p_answer text,p_used_hint boolean default false,p_stars integer default 3
) returns jsonb language sql security definer set search_path = '' as $$
  select public.complete_level_secure(p_level_id,p_answer,p_used_hint,p_stars,timezone('Asia/Aden',now())::date);
$$;
revoke all on function public.complete_level_secure(text,text,boolean,integer) from public, anon;
grant execute on function public.complete_level_secure(text,text,boolean,integer) to authenticated;

create or replace function public.complete_interactive_level_secure(
  p_level_id text,p_proof jsonb,p_used_hint boolean,p_stars integer,p_activity_date date
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid:=auth.uid(); v_check jsonb; v_state jsonb; v_difficulty integer;
  v_total_wrong integer:=0; v_used_hint boolean; v_max_stars integer; v_stars integer; v_code text;
begin
  if v_uid is null then return jsonb_build_object('ok',false,'code','auth_required'); end if;
  select difficulty into v_difficulty from public.levels where id=p_level_id and is_published=true;
  if not found then return jsonb_build_object('ok',false,'code','level_not_found'); end if;
  v_state:=private.lughz_get_attempt_state(v_uid,p_level_id);
  if coalesce((v_state->>'locked')::boolean,false) then
    return v_state||jsonb_build_object('ok',false,'code','attempts_locked');
  end if;
  v_check:=private.lughz_validate_interaction(p_level_id,p_proof);
  if v_check->>'ok'<>'true' then
    v_code:=coalesce(v_check->>'code','invalid_interaction_proof');
    if v_code in ('invalid_memory_board','invalid_memory_pair','incomplete_memory_pairs','invalid_maze_path','invalid_interaction_proof') then
      return private.lughz_register_wrong_attempt(v_uid,p_level_id);
    end if;
    return v_check;
  end if;
  select total_wrong_attempts into v_total_wrong from public.player_level_attempts
   where player_id=v_uid and level_id=p_level_id;
  v_used_hint:=coalesce(p_used_hint,false) or exists(select 1 from public.player_hint_unlocks h
    where h.player_id=v_uid and h.level_id=p_level_id);
  v_max_stars:=case when v_used_hint or v_total_wrong>=2 then 1 when v_total_wrong=1 then 2 else 3 end;
  v_stars:=least(greatest(coalesce(p_stars,v_max_stars),1),v_max_stars);
  update public.player_level_attempts set wrong_attempts=0,total_wrong_attempts=0,locked_until=null,updated_at=now()
   where player_id=v_uid and level_id=p_level_id;
  return private.lughz_apply_verified_completion(p_level_id,v_used_hint,v_stars,v_difficulty,p_activity_date);
end;
$$;
revoke all on function public.complete_interactive_level_secure(text,jsonb,boolean,integer,date) from public, anon;
grant execute on function public.complete_interactive_level_secure(text,jsonb,boolean,integer,date) to authenticated;

create or replace function public.complete_interactive_level_secure(
  p_level_id text,p_proof jsonb,p_used_hint boolean default false,p_stars integer default 3
) returns jsonb language sql security definer set search_path = '' as $$
  select public.complete_interactive_level_secure(p_level_id,p_proof,p_used_hint,p_stars,timezone('Asia/Aden',now())::date);
$$;
revoke all on function public.complete_interactive_level_secure(text,jsonb,boolean,integer) from public, anon;
grant execute on function public.complete_interactive_level_secure(text,jsonb,boolean,integer) to authenticated;

commit;
