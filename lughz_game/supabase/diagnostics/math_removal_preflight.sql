-- Read-only preflight before applying migration 014.
-- Any rows returned as is_live_managed=true need review; migration 014 aborts safely if they remain.
select id, world_id, level_number, title, is_live_managed
from public.levels
where game_type = 'math_challenge'
order by world_id, level_number, id;
