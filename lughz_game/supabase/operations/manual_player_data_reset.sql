-- LUGHZ: MANUAL PLAYER DATA RESET (NOT A MIGRATION)
-- Run only after reviewing the backup and only after migration 013 is applied.
-- Preserves auth.users, profiles, admin_users, admin_email_allowlist,
-- admin_content_audit, worlds, levels, answers, missions, events and seasons.
-- Deletes player gameplay history, friendships, challenges and competition records.
-- Resets every existing player's wallet to 30 coins and heart wallet to 5 hearts.
--
-- SAFETY GATE: leave the SET LOCAL line commented to make this script abort.
-- To authorize the reset, uncomment the line below and run the WHOLE script.
-- SET LOCAL lughz.allow_player_data_reset = 'YES_DELETE_LUGHZ_PLAYER_DATA';

begin;

do $$
begin
  if current_setting('lughz.allow_player_data_reset', true)
       is distinct from 'YES_DELETE_LUGHZ_PLAYER_DATA' then
    raise exception 'LUGHZ player reset blocked. Review the file, then explicitly uncomment the SET LOCAL authorization line.';
  end if;
end;
$$;

-- Child rows of live_matches first.
delete from public.event_match_awards;
delete from public.competitive_match_awards;
delete from public.live_match_submissions;
delete from public.live_match_item_timers;
delete from public.live_match_items;
delete from public.live_matches;

-- Social and challenge history.
delete from public.player_challenges;
delete from public.friendships;

-- Ad reward receipts refer to ad sessions.
delete from public.admob_reward_receipts;
delete from public.admob_hint_ad_sessions;

-- Other player-owned records.
delete from public.player_level_attempts;
delete from public.player_hint_unlocks;
delete from public.player_hint_wallets;
delete from public.player_event_scores;
delete from public.mission_progress;
delete from public.player_daily_claims;
delete from public.player_weekly_claims;
delete from public.player_daily_activity;
delete from public.player_achievements;
delete from public.player_progress;
delete from public.player_stats;
delete from public.wallet_ledger;

-- Keep login accounts and profiles, but reset starting balances.
insert into public.wallets(player_id, coins)
select u.id, 30 from auth.users u
on conflict (player_id) do update set coins = 30;

insert into public.player_hint_wallets(player_id, hearts, next_heart_at, updated_at)
select u.id, 5, null, now() from auth.users u
on conflict (player_id) do update
  set hearts = 5, next_heart_at = null, updated_at = now();

commit;
