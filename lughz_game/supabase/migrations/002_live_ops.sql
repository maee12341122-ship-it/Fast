-- LUGHZ live operations foundation. Apply after 001_lughz_core.sql on a NEW Supabase project.
create table if not exists public.weekly_missions (
  id uuid primary key default gen_random_uuid(),
  week_start date not null,
  code text not null,
  title text not null,
  description text not null default '',
  target integer not null check (target > 0),
  reward_coins integer not null default 0 check (reward_coins >= 0),
  is_active boolean not null default true,
  unique (week_start, code)
);

create table if not exists public.game_events (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  title text not null,
  description text not null default '',
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  event_type text not null default 'challenge',
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  check (ends_at > starts_at)
);

create table if not exists public.player_event_scores (
  event_id uuid not null references public.game_events(id) on delete cascade,
  player_id uuid not null references auth.users(id) on delete cascade,
  score bigint not null default 0 check (score >= 0),
  updated_at timestamptz not null default now(),
  primary key (event_id, player_id)
);

alter table public.weekly_missions enable row level security;
alter table public.game_events enable row level security;
alter table public.player_event_scores enable row level security;

create policy "active weekly missions visible" on public.weekly_missions
for select to authenticated using (is_active);
create policy "published events visible" on public.game_events
for select to anon, authenticated using (is_published and now() < ends_at);
create policy "event scores visible to players" on public.player_event_scores
for select to authenticated using (true);

-- Deliberately no client INSERT/UPDATE policies for scores, wallet, or progress.
-- Add audited SECURITY DEFINER RPCs after server-side answer validation is implemented.
