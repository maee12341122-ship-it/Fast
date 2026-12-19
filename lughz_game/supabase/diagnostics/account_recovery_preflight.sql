-- Read-only preflight for the additive LUGHZ 008 account patch.
select
  to_regclass('public.profiles') as profiles_table,
  to_regclass('public.wallets') as wallets_table,
  to_regclass('auth.users') as auth_users_table;

select table_name, column_name, data_type
from information_schema.columns
where table_schema = 'public'
  and table_name in ('profiles', 'wallets')
order by table_name, ordinal_position;

select schemaname, tablename, policyname, cmd
from pg_policies
where schemaname = 'public'
  and tablename in ('profiles', 'wallets')
order by tablename, policyname;

select tgname, tgenabled, pg_get_triggerdef(oid) as trigger_definition
from pg_trigger
where tgrelid = 'auth.users'::regclass
  and not tgisinternal
order by tgname;
