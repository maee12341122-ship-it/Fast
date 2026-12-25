-- LUGHZ 020 - narrowly scoped public display names for competition participants.
-- Additive migration. Does not modify player progress, wallets, hints, or catalogue data.

begin;

create or replace function public.get_competition_player_names_secure(
  p_player_ids uuid[]
)
returns table (
  player_id uuid,
  display_name text
)
language sql
stable
security definer
set search_path = ''
as $function$
  select
    p.id,
    coalesce(nullif(btrim(p.display_name), ''), 'لاعب')
  from public.profiles as p
  where auth.uid() is not null
    and p.id = any(coalesce(p_player_ids, '{}'::uuid[]))
    and (
      -- A player may always resolve their own display name.
      p.id = auth.uid()

      -- Accepted and pending friendship participants may see one another's
      -- public display names, without gaining access to private profile data.
      or exists (
        select 1
        from public.friendships as f
        where f.status in ('pending', 'accepted')
          and (
            (f.requester_id = auth.uid() and f.addressee_id = p.id)
            or (f.addressee_id = auth.uid() and f.requester_id = p.id)
          )
      )

      -- Names of players involved in this user's own challenges are needed
      -- to render incoming/outgoing challenge cards.
      or exists (
        select 1
        from public.player_challenges as c
        where c.status in ('pending', 'accepted', 'completed')
          and (
            (c.challenger_id = auth.uid() and c.opponent_id = p.id)
            or (c.opponent_id = auth.uid() and c.challenger_id = p.id)
          )
      )

      -- Names of players in a match with the current user are needed to show
      -- the match history. This does not expose unrelated match participants.
      or exists (
        select 1
        from public.live_matches as m
        where
          (m.player_one = auth.uid() and m.player_two = p.id)
          or (m.player_two = auth.uid() and m.player_one = p.id)
      )

      -- Event scoreboards are public competition surfaces. Only players with
      -- a score in a published event can be resolved through this branch.
      or exists (
        select 1
        from public.player_event_scores as s
        join public.game_events as e on e.id = s.event_id
        where s.player_id = p.id
          and e.is_published = true
      )

      -- Season leaderboards are also public competition surfaces. Reveal a
      -- display name only when the player has a result in a published season.
      or exists (
        select 1
        from public.season_results as r
        join public.seasons as season on season.id = r.season_id
        where r.player_id = p.id
          and season.is_published = true
      )
    )
  order by p.id
  limit 500;
$function$;

revoke all on function public.get_competition_player_names_secure(uuid[])
  from public, anon;
grant execute on function public.get_competition_player_names_secure(uuid[])
  to authenticated;

comment on function public.get_competition_player_names_secure(uuid[]) is
  'Returns only public display names for the current player, their friendship/challenge/match participants, and published event-score participants.';

commit;
