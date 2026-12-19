-- LUGHZ live friend matches (additive migration; preserves all existing rows/IDs).
-- Requires the existing 001/003 schema, especially player_challenges and private.level_answers.

create table if not exists public.live_matches (
  id uuid primary key default gen_random_uuid(),
  challenge_id uuid not null unique references public.player_challenges(id) on delete cascade,
  player_one uuid not null references auth.users(id) on delete cascade,
  player_two uuid not null references auth.users(id) on delete cascade,
  status text not null default 'active' check (status in ('active','completed','expired')),
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null default (now() + interval '10 minutes'),
  player_one_score integer not null default 0 check (player_one_score >= 0),
  player_two_score integer not null default 0 check (player_two_score >= 0),
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  check (player_one <> player_two),
  check (ends_at > starts_at)
);

create table if not exists public.live_match_items (
  match_id uuid not null references public.live_matches(id) on delete cascade,
  level_id text not null references public.levels(id) on delete restrict,
  position smallint not null check (position between 1 and 5),
  primary key (match_id, level_id),
  unique (match_id, position)
);

create table if not exists public.live_match_submissions (
  match_id uuid not null references public.live_matches(id) on delete cascade,
  player_id uuid not null references auth.users(id) on delete cascade,
  level_id text not null references public.levels(id) on delete restrict,
  score integer not null check (score between 100 and 1000),
  submitted_at timestamptz not null default now(),
  primary key (match_id, player_id, level_id)
);


create table if not exists public.live_match_item_timers (
  match_id uuid not null references public.live_matches(id) on delete cascade,
  player_id uuid not null references auth.users(id) on delete cascade,
  level_id text not null references public.levels(id) on delete restrict,
  started_at timestamptz not null,
  primary key (match_id, player_id, level_id)
);
alter table public.live_match_item_timers enable row level security;
revoke all on public.live_match_item_timers from anon, authenticated;

alter table public.live_matches enable row level security;
alter table public.live_match_items enable row level security;
alter table public.live_match_submissions enable row level security;

drop policy if exists "live match participants read" on public.live_matches;
create policy "live match participants read" on public.live_matches
for select to authenticated using (auth.uid() in (player_one, player_two));

drop policy if exists "live match participants see items" on public.live_match_items;
create policy "live match participants see items" on public.live_match_items
for select to authenticated using (exists (
  select 1 from public.live_matches m
  where m.id = match_id and auth.uid() in (m.player_one, m.player_two)
));

drop policy if exists "live match participants see submissions" on public.live_match_submissions;
create policy "live match participants see submissions" on public.live_match_submissions
for select to authenticated using (exists (
  select 1 from public.live_matches m
  where m.id = match_id and auth.uid() in (m.player_one, m.player_two)
));

revoke insert, update, delete on public.live_matches from anon, authenticated;
revoke insert, update, delete on public.live_match_items from anon, authenticated;
revoke insert, update, delete on public.live_match_submissions from anon, authenticated;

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
    insert into public.live_match_items(match_id, level_id, position)
    select v_match.id, l.id, row_number() over(order by random())::smallint
      from public.levels l
      join private.level_answers a on a.level_id = l.id
     where l.is_published = true
     order by random() limit 5;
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


create or replace function public.begin_live_match_item(p_match_id uuid, p_level_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_match public.live_matches%rowtype;
begin
  if v_uid is null then return jsonb_build_object('ok',false,'code','auth_required'); end if;
  select * into v_match from public.live_matches
   where id = p_match_id and v_uid in (player_one, player_two);
  if not found then return jsonb_build_object('ok',false,'code','match_not_found'); end if;
  if v_match.status <> 'active' or now() > v_match.ends_at then
    return jsonb_build_object('ok',false,'code','match_finished');
  end if;
  if not exists(select 1 from public.live_match_items where match_id = p_match_id and level_id = p_level_id) then
    return jsonb_build_object('ok',false,'code','level_not_in_match');
  end if;
  insert into public.live_match_item_timers(match_id, player_id, level_id, started_at)
  values (p_match_id, v_uid, p_level_id, now())
  on conflict (match_id, player_id, level_id) do nothing;
  return jsonb_build_object('ok',true);
end;
$$;

create or replace function public.submit_live_match_answer(
  p_match_id uuid, p_level_id text, p_answer text, p_elapsed_ms integer
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_match public.live_matches%rowtype;
  v_answers text[];
  v_score integer;
  v_count integer;
  v_elapsed_ms integer;
begin
  if v_uid is null then return jsonb_build_object('ok',false,'code','auth_required'); end if;
  if p_answer is null or length(trim(p_answer)) = 0 or length(p_answer) > 200
     or p_elapsed_ms is null or p_elapsed_ms < 0 or p_elapsed_ms > 600000 then
    return jsonb_build_object('ok',false,'code','invalid_input');
  end if;
  select * into v_match from public.live_matches
   where id = p_match_id and v_uid in (player_one, player_two)
   for update;
  if not found then return jsonb_build_object('ok',false,'code','match_not_found'); end if;
  if v_match.status <> 'active' or now() > v_match.ends_at then
    update public.live_matches set status = 'expired' where id = p_match_id and status = 'active';
    return jsonb_build_object('ok',false,'code','match_finished');
  end if;
  if not exists(select 1 from public.live_match_items where match_id = p_match_id and level_id = p_level_id) then
    return jsonb_build_object('ok',false,'code','level_not_in_match');
  end if;
  select accepted_answers into v_answers from private.level_answers where level_id = p_level_id;
  if not found then return jsonb_build_object('ok',false,'code','answer_key_missing'); end if;
  if not exists (
    select 1 from unnest(v_answers) a
    where lower(regexp_replace(trim(a), '\s+', '', 'g')) =
          lower(regexp_replace(trim(p_answer), '\s+', '', 'g'))
  ) then return jsonb_build_object('ok',true,'correct',false,'code','incorrect'); end if;

  select greatest(0, least(600000, (extract(epoch from (now() - started_at)) * 1000)::integer))
    into v_elapsed_ms from public.live_match_item_timers
   where match_id = p_match_id and player_id = v_uid and level_id = p_level_id;
  if v_elapsed_ms is null then return jsonb_build_object('ok',false,'code','timer_not_found'); end if;
  v_score := greatest(100, 1000 - (v_elapsed_ms / 1000) * 12);
  insert into public.live_match_submissions(match_id, player_id, level_id, score)
  values (p_match_id, v_uid, p_level_id, v_score)
  on conflict (match_id, player_id, level_id) do nothing;
  get diagnostics v_count = row_count;
  if v_count = 0 then return jsonb_build_object('ok',false,'code','already_scored'); end if;

  if v_uid = v_match.player_one then
    update public.live_matches set player_one_score = player_one_score + v_score where id = p_match_id returning * into v_match;
  else
    update public.live_matches set player_two_score = player_two_score + v_score where id = p_match_id returning * into v_match;
  end if;
  if (select count(*) from public.live_match_submissions where match_id = p_match_id and player_id = v_match.player_one) >= 5
     and (select count(*) from public.live_match_submissions where match_id = p_match_id and player_id = v_match.player_two) >= 5 then
    update public.live_matches set status = 'completed', completed_at = now() where id = p_match_id returning * into v_match;
  end if;
  return jsonb_build_object('ok',true,'correct',true,'score_added',v_score,
    'player_one_score',v_match.player_one_score,'player_two_score',v_match.player_two_score,
    'status',v_match.status);
end;
$$;

revoke all on function public.start_live_friend_match(uuid) from public, anon;
revoke all on function public.begin_live_match_item(uuid,text) from public, anon;
revoke all on function public.submit_live_match_answer(uuid,text,text,integer) from public, anon;
grant execute on function public.start_live_friend_match(uuid) to authenticated;
grant execute on function public.begin_live_match_item(uuid,text) to authenticated;
grant execute on function public.submit_live_match_answer(uuid,text,text,integer) to authenticated;

-- Enable realtime updates for match score/status only; safe on repeat application.
do $$ begin
  alter publication supabase_realtime add table public.live_matches;
exception when duplicate_object then null;
when undefined_object then null;
end $$;

-- Idempotency ledger for event points awarded from completed, server-scored matches.
create table if not exists public.event_match_awards (
  event_id uuid not null references public.game_events(id) on delete cascade,
  match_id uuid not null references public.live_matches(id) on delete cascade,
  player_id uuid not null references auth.users(id) on delete cascade,
  score_awarded integer not null check (score_awarded >= 0),
  awarded_at timestamptz not null default now(),
  primary key (event_id, match_id, player_id)
);
alter table public.event_match_awards enable row level security;
revoke all on public.event_match_awards from anon, authenticated;

create or replace function private.award_completed_live_match_events()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_event record;
  v_added integer;
begin
  if new.status <> 'completed' or old.status = 'completed' then return new; end if;
  for v_event in
    select id from public.game_events
    where is_published = true and starts_at <= now() and ends_at > now()
      and event_type in ('live_match','challenge')
  loop
    insert into public.event_match_awards(event_id, match_id, player_id, score_awarded)
    values
      (v_event.id, new.id, new.player_one, new.player_one_score),
      (v_event.id, new.id, new.player_two, new.player_two_score)
    on conflict (event_id, match_id, player_id) do nothing;
    get diagnostics v_added = row_count;
    if v_added > 0 then
      insert into public.player_event_scores(event_id, player_id, score, updated_at)
      values (v_event.id, new.player_one, new.player_one_score, now()),
             (v_event.id, new.player_two, new.player_two_score, now())
      on conflict (event_id, player_id) do update
        set score = public.player_event_scores.score + excluded.score,
            updated_at = now();
    end if;
  end loop;
  return new;
end;
$$;

drop trigger if exists award_live_match_event_scores on public.live_matches;
create trigger award_live_match_event_scores
after update of status on public.live_matches
for each row execute function private.award_completed_live_match_events();
