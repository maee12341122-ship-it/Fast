-- Read-only checks to review data before applying migration 013.
-- Run as an administrator in Supabase SQL Editor. These statements do not mutate data.

-- 1) Existing friendship pairs with duplicate rows in either direction.
select least(requester_id::text, addressee_id::text) as player_a,
       greatest(requester_id::text, addressee_id::text) as player_b,
       count(*) as relationship_rows,
       array_agg(status order by created_at desc) as statuses
from public.friendships
group by 1, 2
having count(*) > 1
order by relationship_rows desc;

-- 2) Pending challenges whose acceptance deadline has passed.
select id, challenger_id, opponent_id, status, ends_at
from public.player_challenges
where status = 'pending' and ends_at is not null and ends_at <= now()
order by ends_at;

-- 3) Review current INSERT policies on the relationship tables.
select schemaname, tablename, policyname, cmd, roles, with_check
from pg_policies
where schemaname = 'public'
  and tablename in ('friendships', 'player_challenges')
order by tablename, policyname;

-- 4) Check published stages missing their private accepted-answer rows.
select count(*) as published_levels from public.levels where is_published;
select count(*) as published_levels_without_private_answer
from public.levels l
left join private.level_answers a on a.level_id = l.id
where l.is_published and a.level_id is null;
