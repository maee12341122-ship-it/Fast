-- LUGHZ Phase 6: secure live content CMS and player/admin metadata.
-- Apply AFTER migrations 001..004. Migration 006 seeds mixed-mode content. Safe to re-run.
begin;

alter table public.worlds
  add column if not exists country_code text,
  add column if not exists country_name text,
  add column if not exists emoji text not null default '🌍',
  add column if not exists theme_color text not null default '#20D6C2',
  add column if not exists unlock_after integer references public.worlds(id),
  add column if not exists title_en text,
  add column if not exists subtitle_en text,
  add column if not exists description text not null default '',
  add column if not exists is_live_managed boolean not null default false;

alter table public.levels
  add column if not exists hint_first text not null default '',
  add column if not exists hint_second text not null default '',
  add column if not exists title_en text,
  add column if not exists clue_en text,
  add column if not exists sort_order integer,
  add column if not exists is_live_managed boolean not null default false;

update public.levels set sort_order = level_number where sort_order is null;
create index if not exists levels_published_world_sort_idx
  on public.levels(world_id, is_published, sort_order, level_number);
create index if not exists worlds_published_sort_idx
  on public.worlds(is_published, sort_order);

create table if not exists public.admin_content_audit (
  id bigint generated always as identity primary key,
  admin_id uuid not null references auth.users(id) on delete cascade,
  operation text not null,
  entity_type text not null,
  entity_id text not null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
alter table public.admin_content_audit enable row level security;
revoke all on public.admin_content_audit from public, anon, authenticated;

create or replace function private.is_lughz_admin()
returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and exists(
    select 1 from public.admin_users a where a.user_id = auth.uid()
  );
$$;
revoke all on function private.is_lughz_admin() from public, anon, authenticated;

-- RLS expressions execute as the querying user, who must not receive USAGE on
-- the private schema. Expose only this boolean through a SECURITY DEFINER shim.
create or replace function public.is_lughz_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_lughz_admin();
$$;
revoke all on function public.is_lughz_admin() from public, anon;
grant execute on function public.is_lughz_admin() to authenticated;

-- A tiny public manifest lets clients respect admin publish/archive actions while
-- revealing IDs only (never draft text or answers). It also distinguishes a
-- fresh/unseeded project from a catalog whose content was intentionally hidden.
create or replace function public.lughz_public_content_manifest()
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'has_catalog', exists(select 1 from public.worlds),
    'world_ids', coalesce((
      select jsonb_agg(w.id order by w.sort_order, w.id)
      from public.worlds w where w.is_published
    ), '[]'::jsonb),
    'level_ids', coalesce((
      select jsonb_agg(l.id order by l.world_id, l.level_number)
      from public.levels l
      join public.worlds w on w.id=l.world_id
      where l.is_published and w.is_published
    ), '[]'::jsonb)
  );
$$;
revoke all on function public.lughz_public_content_manifest() from public;
grant execute on function public.lughz_public_content_manifest() to anon, authenticated;

-- Admins can read drafts; players and guests only see published items through
-- the original public policies.
drop policy if exists "admins read all worlds" on public.worlds;
create policy "admins read all worlds" on public.worlds for select to authenticated
  using (public.is_lughz_admin());
drop policy if exists "admins read all levels" on public.levels;
create policy "admins read all levels" on public.levels for select to authenticated
  using (public.is_lughz_admin());

create or replace function public.admin_upsert_world(
  p_world_id integer,
  p_title text,
  p_subtitle text,
  p_country_code text,
  p_country_name text,
  p_emoji text,
  p_theme_color text,
  p_sort_order integer,
  p_unlock_after integer,
  p_title_en text,
  p_subtitle_en text,
  p_description text,
  p_is_published boolean
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_id integer;
begin
  if not private.is_lughz_admin() then
    return jsonb_build_object('ok',false,'code','admin_required');
  end if;
  if length(trim(coalesce(p_title,''))) < 2 or length(trim(coalesce(p_subtitle,''))) < 2 then
    return jsonb_build_object('ok',false,'code','invalid_title');
  end if;
  if coalesce(p_theme_color,'') !~ '^#[0-9A-Fa-f]{6}$' then
    return jsonb_build_object('ok',false,'code','invalid_color');
  end if;
  if p_world_id is null then
    perform pg_advisory_xact_lock(hashtext('lughz_world_id_allocator'));
    select coalesce(max(id),0) + 1 into v_id from public.worlds;
  else
    v_id := p_world_id;
  end if;
  if p_unlock_after is not null and exists (
    with recursive dependency_chain(world_id) as (
      select p_unlock_after
      union
      select w.unlock_after
      from public.worlds w
      join dependency_chain d on d.world_id = w.id
      where w.unlock_after is not null
    )
    select 1 from dependency_chain where world_id = v_id
  ) then
    return jsonb_build_object('ok',false,'code','invalid_unlock_dependency');
  end if;

  insert into public.worlds(
    id,title,subtitle,country_code,country_name,emoji,theme_color,
    sort_order,unlock_after,title_en,subtitle_en,description,is_published,is_live_managed
  ) values (
    v_id,trim(p_title),trim(p_subtitle),nullif(upper(trim(coalesce(p_country_code,''))),''),
    nullif(trim(coalesce(p_country_name,'')),''),coalesce(nullif(trim(p_emoji),''),'🌍'),
    p_theme_color,coalesce(p_sort_order,v_id),p_unlock_after,
    nullif(trim(coalesce(p_title_en,'')),''),nullif(trim(coalesce(p_subtitle_en,'')),''),
    coalesce(p_description,''),coalesce(p_is_published,false),true
  ) on conflict(id) do update set
    title=excluded.title, subtitle=excluded.subtitle, country_code=excluded.country_code,
    country_name=excluded.country_name, emoji=excluded.emoji, theme_color=excluded.theme_color,
    sort_order=excluded.sort_order, unlock_after=excluded.unlock_after,
    title_en=excluded.title_en, subtitle_en=excluded.subtitle_en,
    description=excluded.description, is_published=excluded.is_published,
    is_live_managed=true;

  insert into public.admin_content_audit(admin_id,operation,entity_type,entity_id,details)
  values(auth.uid(),case when p_world_id is null then 'create' else 'update' end,
    'world',v_id::text,jsonb_build_object('title',p_title,'published',p_is_published));
  return jsonb_build_object('ok',true,'world_id',v_id);
end;
$$;
revoke all on function public.admin_upsert_world(integer,text,text,text,text,text,text,integer,integer,text,text,text,boolean) from public, anon;
grant execute on function public.admin_upsert_world(integer,text,text,text,text,text,text,integer,integer,text,text,text,boolean) to authenticated;

create or replace function public.admin_set_world_published(p_world_id integer,p_published boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_lughz_admin() then return jsonb_build_object('ok',false,'code','admin_required'); end if;
  update public.worlds set is_published=p_published where id=p_world_id;
  if not found then return jsonb_build_object('ok',false,'code','not_found'); end if;
  insert into public.admin_content_audit(admin_id,operation,entity_type,entity_id,details)
  values(auth.uid(),'publish_toggle','world',p_world_id::text,jsonb_build_object('published',p_published));
  return jsonb_build_object('ok',true);
end; $$;
revoke all on function public.admin_set_world_published(integer,boolean) from public, anon;
grant execute on function public.admin_set_world_published(integer,boolean) to authenticated;

create or replace function public.admin_upsert_level(
  p_level_id text,
  p_world_id integer,
  p_level_number integer,
  p_game_type text,
  p_difficulty integer,
  p_title text,
  p_clue text,
  p_public_payload jsonb,
  p_hint_first text,
  p_hint_second text,
  p_reward_coins integer,
  p_accepted_answers text[],
  p_title_en text,
  p_clue_en text,
  p_is_published boolean
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_id text := trim(coalesce(p_level_id,''));
begin
  if not private.is_lughz_admin() then return jsonb_build_object('ok',false,'code','admin_required'); end if;
  if v_id = '' or length(v_id) > 48 or v_id !~ '^[A-Za-z0-9_-]+$' then return jsonb_build_object('ok',false,'code','invalid_level_id'); end if;
  if not exists(select 1 from public.worlds where id=p_world_id) then return jsonb_build_object('ok',false,'code','world_not_found'); end if;
  if p_level_number < 1 or p_level_number > 10000 then return jsonb_build_object('ok',false,'code','invalid_level_number'); end if;
  if p_difficulty < 1 or p_difficulty > 5 then return jsonb_build_object('ok',false,'code','invalid_difficulty'); end if;
  if p_game_type not in (
    'picture_word','letter_grid','proverb','crossword','treasure','password',
    'number_pattern','math_challenge','memory_match','visual_pattern','quick_choice',
    'logic_riddle','maze_path','odd_one_out','sequence_challenge','picture_logic',
    'connect_pairs','common_link','multi_select','sequence_order'
  ) then return jsonb_build_object('ok',false,'code','invalid_game_type'); end if;
  if length(trim(coalesce(p_title,''))) < 2 or length(trim(coalesce(p_clue,''))) < 3 then
    return jsonb_build_object('ok',false,'code','invalid_content');
  end if;
  if length(trim(coalesce(p_hint_first,''))) < 3
     or length(trim(coalesce(p_hint_second,''))) < 3 then
    return jsonb_build_object('ok',false,'code','invalid_hints');
  end if;
  if jsonb_typeof(coalesce(p_public_payload,'{}'::jsonb)) <> 'object' then
    return jsonb_build_object('ok',false,'code','payload_must_be_object');
  end if;
  if pg_column_size(coalesce(p_public_payload,'{}'::jsonb)) > 65536 then
    return jsonb_build_object('ok',false,'code','payload_too_large');
  end if;
  if coalesce(array_length(p_accepted_answers,1),0) = 0
     or not exists(select 1 from unnest(p_accepted_answers) a(value) where length(trim(coalesce(a.value,''))) > 0) then
    return jsonb_build_object('ok',false,'code','missing_answer');
  end if;

  insert into public.levels(
    id,world_id,level_number,game_type,difficulty,title,clue,public_payload,
    reward_coins,is_published,hint_first,hint_second,title_en,clue_en,sort_order,is_live_managed
  ) values (
    v_id,p_world_id,p_level_number,p_game_type,p_difficulty,trim(p_title),trim(p_clue),
    coalesce(p_public_payload,'{}'::jsonb),greatest(0,least(coalesce(p_reward_coins,5),100)),
    coalesce(p_is_published,false),coalesce(p_hint_first,''),coalesce(p_hint_second,''),
    nullif(trim(coalesce(p_title_en,'')),''),nullif(trim(coalesce(p_clue_en,'')),''),p_level_number,true
  ) on conflict(id) do update set
    world_id=excluded.world_id,level_number=excluded.level_number,game_type=excluded.game_type,
    difficulty=excluded.difficulty,title=excluded.title,clue=excluded.clue,
    public_payload=excluded.public_payload,reward_coins=excluded.reward_coins,
    is_published=excluded.is_published,hint_first=excluded.hint_first,
    hint_second=excluded.hint_second,title_en=excluded.title_en,
    clue_en=excluded.clue_en,sort_order=excluded.sort_order,is_live_managed=true;

  insert into private.level_answers(level_id,accepted_answers)
    values(v_id,p_accepted_answers)
    on conflict(level_id) do update set accepted_answers=excluded.accepted_answers;

  insert into public.admin_content_audit(admin_id,operation,entity_type,entity_id,details)
  values(auth.uid(),case when exists(select 1 from public.admin_content_audit a where a.entity_type='level' and a.entity_id=v_id) then 'update' else 'upsert' end,
    'level',v_id,jsonb_build_object('world_id',p_world_id,'game_type',p_game_type,'published',p_is_published));
  return jsonb_build_object('ok',true,'level_id',v_id);
end; $$;
revoke all on function public.admin_upsert_level(text,integer,integer,text,integer,text,text,jsonb,text,text,integer,text[],text,text,boolean) from public, anon;
grant execute on function public.admin_upsert_level(text,integer,integer,text,integer,text,text,jsonb,text,text,integer,text[],text,text,boolean) to authenticated;

create or replace function public.admin_set_level_published(p_level_id text,p_published boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_lughz_admin() then return jsonb_build_object('ok',false,'code','admin_required'); end if;
  update public.levels set is_published=p_published where id=p_level_id;
  if not found then return jsonb_build_object('ok',false,'code','not_found'); end if;
  insert into public.admin_content_audit(admin_id,operation,entity_type,entity_id,details)
  values(auth.uid(),'publish_toggle','level',p_level_id,jsonb_build_object('published',p_published));
  return jsonb_build_object('ok',true);
end; $$;
revoke all on function public.admin_set_level_published(text,boolean) from public, anon;
grant execute on function public.admin_set_level_published(text,boolean) to authenticated;

-- A delete from the editor is intentionally a soft-delete: player progress and
-- historical leaderboard records must remain intact.
create or replace function public.admin_archive_level(p_level_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_lughz_admin() then return jsonb_build_object('ok',false,'code','admin_required'); end if;
  update public.levels set is_published=false where id=p_level_id;
  if not found then return jsonb_build_object('ok',false,'code','not_found'); end if;
  insert into public.admin_content_audit(admin_id,operation,entity_type,entity_id)
  values(auth.uid(),'archive','level',p_level_id);
  return jsonb_build_object('ok',true);
end; $$;
revoke all on function public.admin_archive_level(text) from public, anon;
grant execute on function public.admin_archive_level(text) to authenticated;

create or replace function public.admin_archive_world(p_world_id integer)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_rows integer;
begin
  if not private.is_lughz_admin() then return jsonb_build_object('ok',false,'code','admin_required'); end if;
  update public.worlds set is_published=false where id=p_world_id;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then return jsonb_build_object('ok',false,'code','not_found'); end if;
  update public.levels set is_published=false where world_id=p_world_id;
  insert into public.admin_content_audit(admin_id,operation,entity_type,entity_id)
  values(auth.uid(),'archive','world',p_world_id::text);
  return jsonb_build_object('ok',true);
end; $$;
revoke all on function public.admin_archive_world(integer) from public, anon;
grant execute on function public.admin_archive_world(integer) to authenticated;


create or replace function public.admin_get_level_answers(p_level_id text)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_lughz_admin() then return jsonb_build_object('ok',false,'code','admin_required'); end if;
  return jsonb_build_object('ok',true,'answers',coalesce((
    select to_jsonb(a.accepted_answers) from private.level_answers a where a.level_id=p_level_id
  ),'[]'::jsonb));
end; $$;
revoke all on function public.admin_get_level_answers(text) from public, anon;
grant execute on function public.admin_get_level_answers(text) to authenticated;

-- Anonymous visitors may play live CMS levels without creating an account.
-- This check grants no XP, coins, leaderboard score or cloud progress; those
-- are available only through complete_level_secure for signed-in accounts.
create or replace function public.validate_published_level_answer(p_level_id text,p_answer text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_ok boolean := false;
begin
  if not exists(
    select 1 from public.levels l join public.worlds w on w.id=l.world_id
    where l.id=p_level_id and l.is_published=true and w.is_published=true
  ) then
    return jsonb_build_object('ok',false,'code','level_not_found');
  end if;
  select exists(
    select 1 from private.level_answers a
    cross join lateral unnest(a.accepted_answers) as answers(value)
    where a.level_id=p_level_id
      and private.normalize_answer(answers.value)=private.normalize_answer(p_answer)
  ) into v_ok;
  return jsonb_build_object('ok',v_ok,'code',case when v_ok then 'correct' else 'wrong_answer' end);
end; $$;
revoke all on function public.validate_published_level_answer(text,text) from public;
grant execute on function public.validate_published_level_answer(text,text) to anon, authenticated;

commit;
