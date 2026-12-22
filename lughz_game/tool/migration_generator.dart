import 'dart:convert';
import 'package:lughz/src/content.dart';
import 'package:lughz/src/content_v3.dart';
import 'package:lughz/src/models.dart';
import 'package:lughz/src/services/relation_logic.dart';

/// Historical generator for the original phase-4 seed migration (004).
/// Do not regenerate or overwrite migration 004 after later corrective
/// migrations have been added. Current bundled content corrections are kept
/// in the additive migration 015 and checked by migration_sync_test.dart.
const migrationPath = 'supabase/migrations/004_phase4_relations_admin.sql';

String _q(String value) => "'${value.replaceAll("'", "''")}'";
String _json(Object value) => "${_q(jsonEncode(value))}::jsonb";

List<String> _shuffledBy(List<String> items, String seed) {
  final order = deterministicOrder(items.length, seed);
  return [for (final i in order) items[i]];
}

Map<String, dynamic> payloadFor(PuzzleLevel level) {
  final base = <String, dynamic>{'emoji': level.emoji, 'hint': level.hint};
  switch (level.type) {
    case PuzzleType.connectPairs:
      return {
        ...base,
        'leftItems': [for (final p in level.pairs) p.left],
        'rightItems': _shuffledBy(
            [for (final p in level.pairs) p.right], '${level.id}:right'),
      };
    case PuzzleType.commonLink:
      return {...base, 'items': level.groupItems, 'options': level.options};
    case PuzzleType.multiSelect:
      return {
        ...base,
        'items': _shuffledBy(level.groupItems, '${level.id}:items')
      };
    case PuzzleType.sequenceOrder:
      return {
        ...base,
        'items': _shuffledBy(level.groupItems, '${level.id}:items')
      };
    case PuzzleType.mazePath:
      return {
        ...base,
        'rows': level.mazeRows,
        'cols': level.mazeCols,
        'blocked': level.mazeBlocked,
        'start': level.mazeStart,
        'end': level.mazeEnd,
      };
    default:
      return {
        ...base,
        if (level.letters.isNotEmpty) 'letters': level.letters,
        if (level.options.isNotEmpty) 'options': level.options,
      };
  }
}

String buildPhase4Migration() {
  final out = StringBuffer(_staticHeader);
  out.writeln(
      '\n-- ---------------------------------------------------------------');
  out.writeln('-- Worlds (generated from lib/src/content_v3.dart)');
  out.writeln(
      '-- ---------------------------------------------------------------');
  for (final world in phase4Worlds) {
    out.writeln(
        'insert into public.worlds(id,title,subtitle,sort_order,is_published) values '
        '(${world.id},${_q(world.name)},${_q(world.subtitle)},${worlds.indexOf(worlds.firstWhere((w) => w.id == world.id)) + 1},true) '
        'on conflict (id) do update set title=excluded.title, subtitle=excluded.subtitle, sort_order=excluded.sort_order, is_published=excluded.is_published;');
  }
  out.writeln(
      '\n-- Keep the journey order identical to the app for the original worlds.');
  for (var i = 0; i < worlds.length; i++) {
    // Phase 4 owns the original sixteen worlds only; the 17–20 world seeds
    // live in migration 007 and must not make migration 004 drift.
    if (worlds[i].id > 16) continue;
    out.writeln(
        'update public.worlds set sort_order = ${i + 1} where id = ${worlds[i].id};');
  }
  out.writeln(
      '\n-- ---------------------------------------------------------------');
  out.writeln('-- Levels and server-side answers (generated)');
  out.writeln(
      '-- ---------------------------------------------------------------');
  for (final level in phase4Levels) {
    out.writeln(
        'insert into public.levels(id,world_id,level_number,game_type,difficulty,title,clue,public_payload,reward_coins,is_published) values '
        '(${_q(level.id)},${level.world},${level.number},${_q(level.type.dbName)},${level.difficulty},${_q(level.title)},${_q(level.clue)},'
        '${_json(payloadFor(level))},${5 + level.difficulty},true) '
        'on conflict (id) do update set world_id=excluded.world_id, level_number=excluded.level_number, game_type=excluded.game_type, '
        'difficulty=excluded.difficulty, title=excluded.title, clue=excluded.clue, public_payload=excluded.public_payload, '
        'reward_coins=excluded.reward_coins, is_published=excluded.is_published;');
    final answer = serverAnswerFor(level);
    if (answer != null) {
      out.writeln(
          'insert into private.level_answers(level_id,accepted_answers) values '
          '(${_q(level.id)},array[${_q(answer)}]::text[]) '
          'on conflict (level_id) do update set accepted_answers=excluded.accepted_answers;');
    }
  }
  final fixed = levels.firstWhere((l) => l.id == 'L708');
  out.writeln('\n-- Clearer wording for an existing sequence level.');
  out.writeln(
      'update public.levels set clue = ${_q(fixed.clue)} where id = \'L708\';');
  out.writeln('\ncommit;');
  return out.toString();
}

const _staticHeader =
    r'''-- LUGHZ phase 4: relation puzzles, new worlds and email-based admin access.
-- GENERATED by tool/migration_generator.dart. Do not edit the level rows by hand;
-- change lib/src/content_v3.dart and regenerate instead.
-- Safe to run more than once. Run it after 001, 002 and 003.
begin;

-- 1. New puzzle types accepted by the levels table.
alter table public.levels drop constraint if exists levels_game_type_check;
alter table public.levels add constraint levels_game_type_check check (game_type = any (array[
  'picture_word','letter_grid','proverb','crossword','treasure','password',
  'number_pattern','memory_match','visual_pattern','quick_choice',
  'logic_riddle','maze_path','odd_one_out','sequence_challenge','picture_logic',
  'connect_pairs','common_link','multi_select','sequence_order'
]));

-- 2. Admins are recognised by a confirmed email address.
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists private.admin_emails (
  email text primary key check (email = lower(email) and position('@' in email) > 1),
  created_at timestamptz not null default now()
);
revoke all on table private.admin_emails from public, anon, authenticated;

alter table public.admin_users add column if not exists granted_via_email boolean not null default false;

-- Called by the app right after sign-in. The email comes from auth.users and is
-- trusted only when confirmed (the player proved ownership with the email code).
create or replace function public.claim_admin_access()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_email text;
  v_confirmed timestamptz;
  v_listed boolean := false;
begin
  if v_uid is null then
    return jsonb_build_object('ok',false,'is_admin',false,'code','not_signed_in');
  end if;
  select lower(u.email), u.email_confirmed_at into v_email, v_confirmed
  from auth.users u where u.id = v_uid;
  if v_email is not null and v_confirmed is not null then
    v_listed := exists (select 1 from private.admin_emails e where e.email = v_email);
  end if;
  if v_listed then
    insert into public.admin_users(user_id, granted_via_email) values (v_uid, true)
    on conflict (user_id) do nothing;
  else
    -- Removing an email from the allow-list also removes the access it granted.
    delete from public.admin_users where user_id = v_uid and granted_via_email;
  end if;
  return jsonb_build_object('ok',true,'is_admin',exists (select 1 from public.admin_users a where a.user_id = v_uid));
end;
$$;
revoke all on function public.claim_admin_access() from public, anon;
grant execute on function public.claim_admin_access() to authenticated;

-- 3. Admin dashboard helpers.
create or replace function public.admin_overview()
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or not exists(select 1 from public.admin_users a where a.user_id = auth.uid()) then
    return jsonb_build_object('ok',false,'code','admin_required');
  end if;
  return jsonb_build_object(
    'ok', true,
    'players', (select count(*) from public.profiles),
    'active_today', (select count(distinct player_id) from public.player_daily_activity where activity_date = current_date),
    'active_7d', (select count(distinct player_id) from public.player_daily_activity where activity_date >= current_date - 6),
    'completions', (select count(*) from public.player_progress where is_completed)
  );
end;
$$;
revoke all on function public.admin_overview() from public, anon;
grant execute on function public.admin_overview() to authenticated;

create or replace function public.admin_set_published(p_kind text, p_id uuid, p_published boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or not exists(select 1 from public.admin_users a where a.user_id = auth.uid()) then
    return jsonb_build_object('ok',false,'code','admin_required');
  end if;
  if p_kind = 'season' then
    update public.seasons set is_published = p_published where id = p_id;
  elsif p_kind = 'event' then
    update public.game_events set is_published = p_published where id = p_id;
  else
    return jsonb_build_object('ok',false,'code','invalid_kind');
  end if;
  if not found then
    return jsonb_build_object('ok',false,'code','not_found');
  end if;
  return jsonb_build_object('ok',true);
end;
$$;
revoke all on function public.admin_set_published(text,uuid,boolean) from public, anon;
grant execute on function public.admin_set_published(text,uuid,boolean) to authenticated;

-- Admins must also see unpublished seasons and events in the dashboard.
drop policy if exists "admins read all seasons" on public.seasons;
create policy "admins read all seasons" on public.seasons for select to authenticated
  using (exists (select 1 from public.admin_users a where a.user_id = auth.uid()));
drop policy if exists "admins read all events" on public.game_events;
create policy "admins read all events" on public.game_events for select to authenticated
  using (exists (select 1 from public.admin_users a where a.user_id = auth.uid()));
''';
