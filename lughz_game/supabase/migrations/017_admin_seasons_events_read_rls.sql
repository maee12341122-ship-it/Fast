-- LUGHZ 017: restore secure dashboard reads for seasons and game events.
-- Does not disable RLS and does not modify or delete any application data.

begin;

-- The private helper is SECURITY DEFINER and validates the signed-in user's
-- confirmed auth email against the private allowlist and admin_users record.
create or replace function public.is_lughz_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.is_lughz_admin();
$$;

revoke all on function public.is_lughz_admin() from public, anon;
grant execute on function public.is_lughz_admin() to authenticated;

alter table public.seasons enable row level security;
alter table public.game_events enable row level security;

-- Authenticated players retain access only to published/current rows through
-- the existing public policies. Verified admins additionally see all rows.
drop policy if exists "admins read all seasons" on public.seasons;
create policy "admins read all seasons"
  on public.seasons
  for select
  to authenticated
  using (public.is_lughz_admin());

drop policy if exists "admins read all events" on public.game_events;
create policy "admins read all events"
  on public.game_events
  for select
  to authenticated
  using (public.is_lughz_admin());

-- RLS policies do not replace PostgreSQL table privileges.
grant select on table public.seasons to authenticated;
grant select on table public.game_events to authenticated;

commit;
