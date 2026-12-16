-- LUGHZ initial secure schema.
-- Run in Supabase SQL Editor. Review before production deployment.

create extension if not exists pgcrypto;
create schema if not exists private;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'لاعب جديد',
  username text unique,
  avatar_url text,
  created_at timestamptz not null default now()
);

create table if not exists public.worlds (
  id integer primary key,
  title text not null,
  subtitle text,
  cover_url text,
  sort_order integer not null default 0,
  is_published boolean not null default false
);

create table if not exists public.levels (
  id text primary key,
  world_id integer not null references public.worlds(id),
  level_number integer not null,
  game_type text not null check (game_type in
    ('picture_word','letter_grid','proverb','crossword','treasure','password')),
  difficulty smallint not null check (difficulty between 1 and 5),
  title text not null,
  clue text not null,
  public_payload jsonb not null default '{}'::jsonb,
  reward_coins integer not null default 5,
  is_published boolean not null default false,
  unique(world_id, level_number)
);

create table if not exists private.level_answers (
  level_id text primary key references public.levels(id) on delete cascade,
  accepted_answers text[] not null
);

create table if not exists public.player_progress (
  player_id uuid not null references auth.users(id) on delete cascade,
  level_id text not null references public.levels(id) on delete cascade,
  is_completed boolean not null default false,
  stars smallint not null default 0 check (stars between 0 and 3),
  completed_at timestamptz,
  primary key(player_id, level_id)
);

create table if not exists public.wallets (
  player_id uuid primary key references auth.users(id) on delete cascade,
  coins bigint not null default 30 check (coins >= 0)
);

create table if not exists public.wallet_ledger (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references auth.users(id) on delete cascade,
  amount bigint not null check (amount <> 0),
  reason text not null,
  reference_id text,
  created_at timestamptz not null default now()
);

create table if not exists public.daily_missions (
  id uuid primary key default gen_random_uuid(),
  mission_date date not null,
  code text not null,
  title text not null,
  target integer not null default 1,
  reward_coins integer not null default 10,
  is_active boolean not null default true,
  unique(mission_date, code)
);

create table if not exists public.mission_progress (
  player_id uuid not null references auth.users(id) on delete cascade,
  mission_id uuid not null references public.daily_missions(id) on delete cascade,
  progress integer not null default 0,
  claimed_at timestamptz,
  primary key(player_id, mission_id)
);

alter table public.profiles enable row level security;
alter table public.worlds enable row level security;
alter table public.levels enable row level security;
alter table public.player_progress enable row level security;
alter table public.wallets enable row level security;
alter table public.wallet_ledger enable row level security;
alter table public.daily_missions enable row level security;
alter table public.mission_progress enable row level security;

create policy "published worlds visible" on public.worlds
for select to anon, authenticated using (is_published);

create policy "published levels visible" on public.levels
for select to anon, authenticated using (is_published);

create policy "own profile visible" on public.profiles
for select to authenticated using (id = auth.uid());

create policy "own profile update" on public.profiles
for update to authenticated using (id = auth.uid())
with check (id = auth.uid());

create policy "own progress visible" on public.player_progress
for select to authenticated using (player_id = auth.uid());

create policy "own wallet visible" on public.wallets
for select to authenticated using (player_id = auth.uid());

create policy "own ledger visible" on public.wallet_ledger
for select to authenticated using (player_id = auth.uid());

create policy "active missions visible" on public.daily_missions
for select to authenticated using (is_active);

create policy "own mission progress visible" on public.mission_progress
for select to authenticated using (player_id = auth.uid());

revoke all on schema private from public, anon, authenticated;
revoke all on private.level_answers from public, anon, authenticated;

-- New accounts get a profile and wallet.
create or replace function public.on_user_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles(id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'display_name', 'لاعب جديد'))
  on conflict (id) do nothing;

  insert into public.wallets(player_id, coins)
  values (new.id, 30)
  on conflict (player_id) do nothing;

  return new;
end;
$$;

drop trigger if exists lughz_auth_user_created on auth.users;
create trigger lughz_auth_user_created
after insert on auth.users
for each row execute function public.on_user_created();

-- IMPORTANT:
-- Do not expose answer verification or wallet writes to the client until
-- a hardened RPC has been added and tested with authenticated users.
-- The current downloadable build is an offline prototype and stores local
-- progress on-device. Cloud sync and competitive rewards remain disabled.
