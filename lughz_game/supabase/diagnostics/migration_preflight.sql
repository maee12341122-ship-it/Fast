-- Read-only database preflight. Run this BEFORE choosing a migration path.
-- It does not create, alter, update, or delete anything.

select
  to_regclass('public.profiles') as profiles_table,
  to_regclass('public.wallets') as wallets_table,
  to_regclass('public.worlds') as worlds_table,
  to_regclass('public.levels') as levels_table,
  to_regclass('public.player_progress') as player_progress_table,
  to_regclass('private.level_answers') as private_level_answers_table,
  to_regclass('private.admin_emails') as private_admin_emails_table;

select table_schema, table_name, column_name, data_type
from information_schema.columns
where (table_schema = 'public' and table_name in (
  'profiles', 'wallets', 'worlds', 'levels', 'player_progress', 'player_stats'
)) or (table_schema = 'private' and table_name in (
  'level_answers', 'admin_emails'
))
order by table_schema, table_name, ordinal_position;

select schemaname, tablename, policyname, cmd, roles
from pg_policies
where (schemaname = 'public' and tablename in (
  'profiles', 'wallets', 'worlds', 'levels', 'player_progress'
)) or (schemaname = 'private' and tablename in ('level_answers', 'admin_emails'))
order by schemaname, tablename, policyname;

select tgname, tgenabled, pg_get_triggerdef(oid) as trigger_definition
from pg_trigger
where tgrelid = 'auth.users'::regclass and not tgisinternal
order by tgname;

-- If Supabase CLI is used, inspect its migration ledger rather than re-running
-- historical files manually. This query is guarded for projects where the
-- internal ledger schema/table is not visible to the SQL Editor role.
do $$
begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    raise notice 'Supabase migration ledger exists. Use `supabase migration list` / `supabase db push` to apply only pending versions.';
  else
    raise notice 'No visible Supabase migration ledger. Compare the schema above with the project migration history before applying SQL manually.';
  end if;
end;
$$;
