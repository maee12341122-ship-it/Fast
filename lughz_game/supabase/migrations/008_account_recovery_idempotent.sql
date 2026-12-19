-- LUGHZ email account recovery and safe account bootstrap support.
-- SAFE PATCH: additive only, never drops or replaces existing tables, columns,
-- policies, triggers, user rows, or player progress. Safe to run repeatedly.
-- Run after the existing LUGHZ migrations (001-007).

begin;

-- Create only the two account tables if they do not exist. Existing definitions
-- and records are left untouched.
do $$
begin
  if to_regclass('public.profiles') is null then
    create table public.profiles (
      id uuid primary key references auth.users(id) on delete cascade,
      display_name text not null default 'لاعب جديد',
      username text unique,
      avatar_url text,
      created_at timestamptz not null default now()
    );
  end if;

  if to_regclass('public.wallets') is null then
    create table public.wallets (
      player_id uuid primary key references auth.users(id) on delete cascade,
      coins bigint not null default 30 check (coins >= 0)
    );
  end if;
end;
$$;

-- Turn on RLS only for tables whose account key has the expected UUID type.
-- An unrelated/custom table with the same name is left completely untouched.
do $$
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles'
      and column_name='id' and data_type='uuid'
  ) and exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles'
      and column_name='display_name' and data_type in ('text', 'character varying')
  ) then
    alter table public.profiles enable row level security;
  end if;
  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='wallets'
      and column_name='player_id' and data_type='uuid'
  ) and exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='wallets'
      and column_name='coins' and data_type in ('bigint', 'integer', 'numeric')
  ) then
    alter table public.wallets enable row level security;
  end if;
end;
$$;

-- Add narrowly scoped self-access policies only when an equivalent self-access policy is absent.
-- The original 001 migration already creates three equivalent policies; this avoids duplicates.
do $$
begin
  if to_regclass('public.profiles') is not null
     and exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='id' and data_type='uuid')
     and exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='display_name' and data_type in ('text', 'character varying'))
     and not exists (
       select 1 from pg_policies
       where schemaname = 'public' and tablename = 'profiles'
         and cmd = 'SELECT' and roles @> ARRAY['authenticated']::name[]
         and coalesce(qual, '') ilike '%auth.uid()%'
         and coalesce(qual, '') ilike '%id%'
     ) then
    create policy lughz_profile_self_select_v1 on public.profiles
      for select to authenticated using (id = auth.uid());
  end if;

  if to_regclass('public.profiles') is not null
     and exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='id' and data_type='uuid')
     and exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='display_name' and data_type in ('text', 'character varying'))
     and not exists (
       select 1 from pg_policies
       where schemaname = 'public' and tablename = 'profiles'
         and cmd = 'UPDATE' and roles @> ARRAY['authenticated']::name[]
         and coalesce(qual, '') ilike '%auth.uid()%'
         and coalesce(qual, '') ilike '%id%'
         and coalesce(with_check, '') ilike '%auth.uid()%'
         and coalesce(with_check, '') ilike '%id%'
     ) then
    create policy lughz_profile_self_update_v1 on public.profiles
      for update to authenticated using (id = auth.uid())
      with check (id = auth.uid());
  end if;

  if to_regclass('public.wallets') is not null
     and exists (select 1 from information_schema.columns where table_schema='public' and table_name='wallets' and column_name='player_id' and data_type='uuid')
     and exists (select 1 from information_schema.columns where table_schema='public' and table_name='wallets' and column_name='coins' and data_type in ('bigint', 'integer', 'numeric'))
     and not exists (
       select 1 from pg_policies
       where schemaname = 'public' and tablename = 'wallets'
         and cmd = 'SELECT' and roles @> ARRAY['authenticated']::name[]
         and coalesce(qual, '') ilike '%auth.uid()%'
         and coalesce(qual, '') ilike '%player_id%'
     ) then
    create policy lughz_wallet_self_select_v1 on public.wallets
      for select to authenticated using (player_id = auth.uid());
  end if;

  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles' and column_name='id' and data_type='uuid'
  ) and exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles' and column_name='display_name' and data_type in ('text', 'character varying')
  ) then
    grant select, update on public.profiles to authenticated;
  end if;

  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='wallets' and column_name='player_id' and data_type='uuid'
  ) and exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='wallets' and column_name='coins' and data_type in ('bigint', 'integer', 'numeric')
  ) then
    grant select on public.wallets to authenticated;
  end if;
end;
$$;

-- Bootstrap existing accounts without changing existing profile names or coins.
-- This block is guarded for installations whose tables have a custom schema.
do $$
declare
  profile_ready boolean;
  wallet_ready boolean;
begin
  select
    exists (select 1 from information_schema.columns
            where table_schema = 'public' and table_name = 'profiles' and column_name = 'id' and data_type = 'uuid')
    and exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'profiles' and column_name = 'display_name' and data_type in ('text', 'character varying'))
    into profile_ready;

  select
    exists (select 1 from information_schema.columns
            where table_schema = 'public' and table_name = 'wallets' and column_name = 'player_id' and data_type = 'uuid')
    and exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'wallets' and column_name = 'coins' and data_type in ('bigint', 'integer', 'numeric'))
    into wallet_ready;

  if profile_ready then
    insert into public.profiles (id, display_name)
    select u.id, coalesce(nullif(u.raw_user_meta_data->>'display_name', ''), 'لاعب جديد')
    from auth.users u
    where not exists (select 1 from public.profiles p where p.id = u.id)
    on conflict do nothing;
  else
    raise notice 'LUGHZ: skipped profile backfill because the existing profiles table has a custom/incomplete column layout.';
  end if;

  if wallet_ready then
    insert into public.wallets (player_id, coins)
    select u.id, 30
    from auth.users u
    where not exists (select 1 from public.wallets w where w.player_id = u.id)
    on conflict do nothing;
  else
    raise notice 'LUGHZ: skipped wallet backfill because the existing wallets table has a custom/incomplete column layout.';
  end if;
end;
$$;

-- Create a namespaced account bootstrap function only if it does not exist and
-- only when the expected columns are present. Existing triggers/functions stay.
do $$
begin
  if to_regprocedure('public.lughz_account_bootstrap_v1()') is null
     and exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='id' and data_type='uuid')
     and exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='display_name' and data_type in ('text', 'character varying'))
     and exists (select 1 from information_schema.columns where table_schema='public' and table_name='wallets' and column_name='player_id' and data_type='uuid')
     and exists (select 1 from information_schema.columns where table_schema='public' and table_name='wallets' and column_name='coins' and data_type in ('bigint', 'integer', 'numeric')) then
    execute $function$
      create function public.lughz_account_bootstrap_v1()
      returns trigger
      language plpgsql
      security definer
      set search_path = ''
      as $body$
      begin
        insert into public.profiles (id, display_name)
        select
          new.id,
          coalesce(nullif(new.raw_user_meta_data->>'display_name', ''), 'لاعب جديد')
        where not exists (select 1 from public.profiles p where p.id = new.id)
        on conflict do nothing;

        insert into public.wallets (player_id, coins)
        select new.id, 30
        where not exists (select 1 from public.wallets w where w.player_id = new.id)
        on conflict do nothing;

        return new;
      end;
      $body$;
    $function$;
  end if;
end;
$$;

-- If the original LUGHZ auth trigger already exists, do not add another one.
-- The unique new trigger name also makes repeated execution safe.
do $$
begin
  if to_regprocedure('public.lughz_account_bootstrap_v1()') is not null
     and not exists (
       select 1 from pg_trigger
       where tgrelid = 'auth.users'::regclass
         and not tgisinternal
         and tgname in ('lughz_auth_user_created', 'lughz_auth_account_bootstrap_v1')
         and tgenabled in ('O', 'A', 'R')
     ) then
    create trigger lughz_auth_account_bootstrap_v1
      after insert on auth.users
      for each row execute function public.lughz_account_bootstrap_v1();
  end if;
end;
$$;

commit;
