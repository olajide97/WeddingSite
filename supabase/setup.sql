-- ============================================================
--  RSVP database for The Oloruntimilehins wedding site
--  Run in Supabase: Dashboard -> SQL Editor -> New query -> paste -> Run
--  Safe to run again: it skips anything that already exists.
--
--  How it fits together
--    events       the four celebration days (one row each)
--    guests       one row per invite, with an invite code and whether they get a plus one
--    invitations  which guest is invited to which event
--    rsvps        every answer a guest submits, never overwritten. The newest row
--                 per guest + event is their current answer; older rows are history,
--                 which is what lets you see RSVP activity day by day.
--
--  Security
--    Row Level Security is on for every table with NO public policies, so the
--    website (anon key) cannot read or write any table directly. The site can only
--    call two functions: get_invite(code) and submit_rsvp(code, responses).
--    Guests never see anyone else's name or answers.
--    Supabase's Security Advisor will list "RLS enabled, no policy" for these four
--    tables as info. That's intended: no policy means no direct access.
-- ============================================================


-- ---------- Tables ----------

create table if not exists public.events (
  id          text primary key,              -- short slug the form uses, e.g. 'beach-day'
  name        text not null,
  event_date  date not null,
  sort_order  int  not null default 0
);

create table if not exists public.guests (
  id                bigint generated always as identity primary key,
  full_name         text not null check (char_length(full_name) between 1 and 200),
  email             text,
  -- 6-character code printed on the invite; generated automatically if left blank
  invite_code       text not null unique
                    default upper(substr(md5(gen_random_uuid()::text), 1, 6))
                    check (invite_code = upper(invite_code)),
  plus_one_allowed  boolean not null default false,
  created_at        timestamptz not null default now()
);

create table if not exists public.invitations (
  guest_id  bigint not null references public.guests(id) on delete cascade,
  event_id  text   not null references public.events(id) on delete cascade,
  primary key (guest_id, event_id)
);

create table if not exists public.rsvps (
  id                 bigint generated always as identity primary key,
  guest_id           bigint not null references public.guests(id) on delete cascade,
  event_id           text   not null references public.events(id) on delete cascade,
  attending          boolean not null,
  bringing_plus_one  boolean not null default false,
  plus_one_name      text check (char_length(plus_one_name) <= 120),
  created_at         timestamptz not null default now(),
  check (attending or not bringing_plus_one),        -- no plus one without the guest
  check (bringing_plus_one or plus_one_name is null) -- no name without a plus one
);

-- Newest answer per guest + event (used by the functions and current_rsvps).
-- Its leading guest_id column also covers the guest_id foreign key.
create index if not exists rsvps_latest_idx
  on public.rsvps (guest_id, event_id, created_at desc, id desc);
-- Foreign keys not covered by another index (keeps joins and cascades fast)
create index if not exists rsvps_event_id_idx       on public.rsvps (event_id);
create index if not exists invitations_event_id_idx on public.invitations (event_id);


-- ---------- Lock the tables down ----------

alter table public.events      enable row level security;
alter table public.guests      enable row level security;
alter table public.invitations enable row level security;
alter table public.rsvps       enable row level security;

revoke all on public.events, public.guests, public.invitations, public.rsvps
  from anon, authenticated;
revoke all on sequence public.guests_id_seq, public.rsvps_id_seq
  from anon, authenticated;


-- ---------- Functions the website calls ----------
-- security definer: they run as their owner, so they can read the locked tables,
-- but each one only touches the one guest whose code was given.
-- search_path is empty, so every name inside is written out in full (public.x).

-- Look up an invite by code. Returns the guest's name, whether they may
-- bring a plus one, and each event they're invited to with their current answer.
-- Returns null if the code doesn't exist.
create or replace function public.get_invite(p_code text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  g public.guests;
begin
  select * into g from public.guests where invite_code = upper(trim(p_code));
  if not found then
    return null;
  end if;

  return jsonb_build_object(
    'name', g.full_name,
    'plus_one_allowed', g.plus_one_allowed,
    'events', coalesce((
      select jsonb_agg(
               jsonb_build_object(
                 'id', e.id,
                 'name', e.name,
                 'date', e.event_date,
                 'attending', r.attending,
                 'bringing_plus_one', r.bringing_plus_one,
                 'plus_one_name', r.plus_one_name
               ) order by e.sort_order, e.event_date)
      from public.invitations i
      join public.events e on e.id = i.event_id
      left join lateral (
        select x.attending, x.bringing_plus_one, x.plus_one_name
        from public.rsvps x
        where x.guest_id = g.id and x.event_id = e.id
        order by x.created_at desc, x.id desc
        limit 1
      ) r on true
      where i.guest_id = g.id
    ), '[]'::jsonb)
  );
end;
$$;

-- Save a guest's answers. p_responses is a JSON list like:
--   [{"event_id":"beach-day","attending":true,"bringing_plus_one":true,"plus_one_name":"Sam"}, ...]
-- Adds a new row only when an answer actually changed, so the daily history
-- shows real changes rather than repeat submits. Returns how many rows were added.
create or replace function public.submit_rsvp(p_code text, p_responses jsonb)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  g            public.guests;
  item         jsonb;
  v_event      text;
  v_attending  boolean;
  v_plus       boolean;
  v_plus_name  text;
  added        int := 0;
begin
  -- "for update" locks this guest's row until the function finishes, so a
  -- double-click can't save the same answers twice
  select * into g from public.guests
  where invite_code = upper(trim(p_code))
  for update;
  if not found then
    raise exception 'Invite code not found';
  end if;

  if p_responses is null or jsonb_typeof(p_responses) <> 'array' then
    raise exception 'Responses must be a list';
  end if;
  if jsonb_array_length(p_responses) > 20 then
    raise exception 'Too many responses';
  end if;

  for item in select * from jsonb_array_elements(p_responses) loop
    v_event     := item->>'event_id';
    v_attending := (item->>'attending')::boolean;

    if v_attending is null then
      continue;                                   -- event left unanswered
    end if;

    if not exists (select 1 from public.invitations
                   where guest_id = g.id and event_id = v_event) then
      raise exception 'Not invited to event %', v_event;
    end if;

    -- a plus one only counts if the guest is coming and is allowed one
    v_plus      := v_attending and g.plus_one_allowed
                   and coalesce((item->>'bringing_plus_one')::boolean, false);
    v_plus_name := case when v_plus
                        then nullif(left(trim(coalesce(item->>'plus_one_name', '')), 120), '')
                   end;

    -- skip if nothing changed since their last answer for this event
    if exists (
      select 1 from (
        select x.attending, x.bringing_plus_one, x.plus_one_name
        from public.rsvps x
        where x.guest_id = g.id and x.event_id = v_event
        order by x.created_at desc, x.id desc
        limit 1
      ) last
      where last.attending = v_attending
        and last.bringing_plus_one = v_plus
        and last.plus_one_name is not distinct from v_plus_name
    ) then
      continue;
    end if;

    insert into public.rsvps (guest_id, event_id, attending, bringing_plus_one, plus_one_name)
    values (g.id, v_event, v_attending, v_plus, v_plus_name);
    added := added + 1;
  end loop;

  return added;
end;
$$;

-- Only the website (anon) and signed-in users may call these, nobody else by default
revoke execute on function public.get_invite(text)         from public;
revoke execute on function public.submit_rsvp(text, jsonb) from public;
grant  execute on function public.get_invite(text)         to anon, authenticated;
grant  execute on function public.submit_rsvp(text, jsonb) to anon, authenticated;


-- ---------- Views for you (dashboard / Superset) ----------
-- security_invoker: the views use the reader's own permissions, so the website
-- can't see them. Open them in Supabase's Table Editor or SQL Editor, or point
-- Superset at them.

-- Each guest's current answer for each event
create or replace view public.current_rsvps with (security_invoker = true) as
select distinct on (r.guest_id, r.event_id)
  g.full_name          as guest,
  e.name               as event,
  e.event_date,
  r.attending,
  r.bringing_plus_one,
  r.plus_one_name,
  r.created_at         as answered_at,
  e.sort_order,
  r.guest_id,
  r.event_id
from public.rsvps r
join public.guests g on g.id = r.guest_id
join public.events e on e.id = r.event_id
order by r.guest_id, r.event_id, r.created_at desc, r.id desc;

-- Headcount per event: who's coming, plus ones, declines, still waiting
create or replace view public.event_headcount with (security_invoker = true) as
select
  e.name                                                         as event,
  e.event_date,
  count(i.guest_id)                                              as invited,
  count(c.guest_id) filter (where c.attending)                   as guests_attending,
  count(c.guest_id) filter (where c.attending and c.bringing_plus_one) as plus_ones,
  count(c.guest_id) filter (where c.attending)
    + count(c.guest_id) filter (where c.attending and c.bringing_plus_one) as total_headcount,
  count(c.guest_id) filter (where not c.attending)               as declined,
  count(i.guest_id) - count(c.guest_id)                          as no_response
from public.events e
left join public.invitations i on i.event_id = e.id
left join public.current_rsvps c on c.event_id = i.event_id and c.guest_id = i.guest_id
group by e.id, e.name, e.event_date, e.sort_order
order by e.sort_order;

-- RSVP activity per day per event (Central time). Includes changed answers.
create or replace view public.daily_rsvp_activity with (security_invoker = true) as
select
  (r.created_at at time zone 'America/Chicago')::date               as day,
  e.name                                                            as event,
  count(*) filter (where r.attending)                               as yes_responses,
  count(*) filter (where not r.attending)                           as no_responses,
  count(*) filter (where r.attending and r.bringing_plus_one)       as with_plus_one
from public.rsvps r
join public.events e on e.id = r.event_id
group by 1, e.name, e.sort_order
order by 1, e.sort_order;

revoke all on public.current_rsvps, public.event_headcount, public.daily_rsvp_activity
  from anon, authenticated;


-- ---------- Starting data ----------

-- Same days as the Details page: Tue Oct 12 welcome party, Wed Oct 13 wedding,
-- Thu Oct 14 beach day, Fri Oct 15 optional activity.
-- Existing rows are kept as they are; to rename one later, run an update on public.events.
insert into public.events (id, name, event_date, sort_order) values
  ('welcome-party', 'Welcome Party',     '2027-10-12', 1),
  ('wedding-day',   'Wedding Day',       '2027-10-13', 2),
  ('beach-day',     'Beach Day',         '2027-10-14', 3),
  ('friday',        'Optional activity', '2027-10-15', 4)
on conflict (id) do nothing;

-- A test guest so you can try the form right away (code TEST01). Delete it later:
--   delete from public.guests where invite_code = 'TEST01';
insert into public.guests (full_name, email, invite_code, plus_one_allowed)
values ('Test Guest', 'test@example.com', 'TEST01', true)
on conflict (invite_code) do nothing;

-- Invite every guest to every event. Re-run after adding guests; it skips
-- invitations that already exist. Delete rows from invitations for anyone
-- who isn't invited to a particular event.
insert into public.invitations (guest_id, event_id)
select g.id, e.id from public.guests g cross join public.events e
on conflict do nothing;


-- ============================================================
--  Name search: guests can find their invite by full name.
--  The name is compared after normalizing case, accents, punctuation and spaces,
--  against full_name and any alternate_names you add (nicknames, maiden names,
--  spelling variants). Only an exact match to ONE guest is returned.
--  Lookups that find nothing are counted per visitor: after 10 in 10 minutes,
--  both name and code lookups are refused for a while (error 'rate_limited').
-- ============================================================

create extension if not exists unaccent with schema extensions;

alter table public.guests
  add column if not exists alternate_names text[] not null default '{}';

-- Helpers live in a schema the website can't reach
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists private.lookup_misses (
  id          bigint generated always as identity primary key,
  client      text not null,
  created_at  timestamptz not null default now()
);
create index if not exists lookup_misses_client_idx
  on private.lookup_misses (client, created_at);
alter table private.lookup_misses enable row level security;
revoke all on private.lookup_misses from public, anon, authenticated;

-- 'José García-Lopez' -> 'jose garcia lopez'; "O'Brien" -> 'obrien'
-- Any whitespace (tab, non-breaking space from pasted text) separates words like a space.
create or replace function private.normalize_name(p text)
returns text
language sql
stable
set search_path = ''
as $$
  select btrim(regexp_replace(regexp_replace(
           lower(extensions.unaccent('extensions.unaccent'::regdictionary, coalesce(p, ''))),
           '[^a-z0-9\s-]', '', 'g'),
         '[\s-]+', ' ', 'g'))
$$;

-- Who is asking. cf-connecting-ip is set by Supabase's edge and can't be forged by
-- the caller (Cloudflare rejects a request that sends its own). The first entry of
-- x-forwarded-for CAN be forged, so the fallback is its last entry, the one the
-- platform added. 'unknown' only if neither header is there.
create or replace function private.client_id()
returns text
language sql
stable
set search_path = ''
as $$
  with h as (select nullif(current_setting('request.headers', true), '')::jsonb as j)
  select coalesce(
    nullif(btrim(h.j->>'cf-connecting-ip'), ''),
    nullif(btrim((string_to_array(h.j->>'x-forwarded-for', ','))[
      cardinality(string_to_array(h.j->>'x-forwarded-for', ','))]), ''),
    'unknown')
  from h
$$;

create or replace function private.check_rate()
returns void
language plpgsql
set search_path = ''
as $$
begin
  if (select count(*) from private.lookup_misses
      where client = private.client_id()
        and created_at > now() - interval '10 minutes') >= 10 then
    raise exception 'rate_limited';
  end if;
end;
$$;

create or replace function private.note_miss()
returns void
language plpgsql
set search_path = ''
as $$
begin
  insert into private.lookup_misses (client) values (private.client_id());
  delete from private.lookup_misses where created_at < now() - interval '1 day';
end;
$$;

revoke all on all functions in schema private from public, anon, authenticated;

-- Find an invite by full name. Returns {"name": ..., "code": ...} for exactly one
-- matching guest; null for no match, several matches, or fewer than two words.
create or replace function public.find_invite_by_name(p_name text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_norm  text := private.normalize_name(p_name);
  v_ids   bigint[];
  g       public.guests;
begin
  perform private.check_rate();

  if v_norm = '' or array_length(string_to_array(v_norm, ' '), 1) < 2 then
    perform private.note_miss();
    return null;
  end if;

  select array_agg(distinct x.id) into v_ids
  from public.guests x
  where private.normalize_name(x.full_name) = v_norm
     or exists (select 1 from unnest(x.alternate_names) a
                where private.normalize_name(a) = v_norm);

  if coalesce(array_length(v_ids, 1), 0) <> 1 then
    perform private.note_miss();
    return null;
  end if;

  select * into g from public.guests where id = v_ids[1];
  return jsonb_build_object('name', g.full_name, 'code', g.invite_code);
end;
$$;

-- get_invite, now rate limited: a code that isn't found counts as a miss
create or replace function public.get_invite(p_code text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  g public.guests;
begin
  perform private.check_rate();

  select * into g from public.guests where invite_code = upper(trim(p_code));
  if not found then
    perform private.note_miss();
    return null;
  end if;

  return jsonb_build_object(
    'name', g.full_name,
    'plus_one_allowed', g.plus_one_allowed,
    'events', coalesce((
      select jsonb_agg(
               jsonb_build_object(
                 'id', e.id,
                 'name', e.name,
                 'date', e.event_date,
                 'attending', r.attending,
                 'bringing_plus_one', r.bringing_plus_one,
                 'plus_one_name', r.plus_one_name
               ) order by e.sort_order, e.event_date)
      from public.invitations i
      join public.events e on e.id = i.event_id
      left join lateral (
        select x.attending, x.bringing_plus_one, x.plus_one_name
        from public.rsvps x
        where x.guest_id = g.id and x.event_id = e.id
        order by x.created_at desc, x.id desc
        limit 1
      ) r on true
      where i.guest_id = g.id
    ), '[]'::jsonb)
  );
end;
$$;

revoke execute on function public.find_invite_by_name(text) from public;
grant  execute on function public.find_invite_by_name(text) to anon, authenticated;
revoke execute on function public.get_invite(text)          from public;
grant  execute on function public.get_invite(text)          to anon, authenticated;


-- ============================================================
--  Guest details: contact, trip dates, shirt sizes and the fun question.
--  Like rsvps, rows are only ever added: the newest row per guest is current,
--  older rows are history. Guests never edit the guests table you maintain.
-- ============================================================

create table if not exists public.guest_details (
  id                   bigint generated always as identity primary key,
  guest_id             bigint not null references public.guests(id) on delete cascade,
  phone                text check (char_length(phone) <= 40),
  email                text check (char_length(email) <= 200),
  arrival_date         date check (arrival_date between '2027-10-01' and '2027-10-31'),
  departure_date       date check (departure_date between '2027-10-01' and '2027-10-31'),
  shirt_size           text check (shirt_size in ('XS','S','M','L','XL','2XL','3XL')),
  plus_one_shirt_size  text check (plus_one_shirt_size in ('XS','S','M','L','XL','2XL','3XL')),
  fun_question         text check (char_length(fun_question) <= 300),
  fun_answer           text check (char_length(fun_answer) <= 200),
  created_at           timestamptz not null default now(),
  check (phone is not null or email is not null),
  check (departure_date >= arrival_date)
);
-- Newest details per guest; its leading guest_id also covers the foreign key
create index if not exists guest_details_latest_idx
  on public.guest_details (guest_id, created_at desc, id desc);

-- Dietary needs and allergies, for the guest and anyone coming with them
alter table public.guest_details
  add column if not exists dietary text check (char_length(dietary) <= 300);

alter table public.guest_details enable row level security;
revoke all on public.guest_details from anon, authenticated;
revoke all on sequence public.guest_details_id_seq from anon, authenticated;

-- A couple shares one invitation: list both full names in alternate_names so either
-- finds it, and put the other person in partner_name. The page greets both and
-- fills the partner in as the plus one (plus_one_allowed must be true).
alter table public.guests
  add column if not exists partner_name text check (char_length(partner_name) <= 120);
-- A half-filled couple would silently lose the partner, so refuse it
alter table public.guests drop constraint if exists guests_couple_complete;
alter table public.guests add constraint guests_couple_complete
  check (partner_name is null or (plus_one_allowed and partner_name = any(alternate_names)));

-- get_invite: also returns the guest's current details ('details', or null).
-- Phone and email are never returned in full, since anyone who knows a guest's name
-- can open their invite: only hints ('•••• 1234', 'j•••@example.com'). Dietary needs
-- (possibly health details) come back only as has_dietary. A blank phone, email or
-- dietary box on send keeps the saved value (see submit_rsvp).
create or replace function public.get_invite(p_code text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  g public.guests;
begin
  perform private.check_rate();

  select * into g from public.guests where invite_code = upper(trim(p_code));
  if not found then
    perform private.note_miss();
    return null;
  end if;

  return jsonb_build_object(
    'name', g.full_name,
    'plus_one_allowed', g.plus_one_allowed,
    'partner_name', g.partner_name,
    'events', coalesce((
      select jsonb_agg(
               jsonb_build_object(
                 'id', e.id,
                 'name', e.name,
                 'date', e.event_date,
                 'attending', r.attending,
                 'bringing_plus_one', r.bringing_plus_one,
                 'plus_one_name', r.plus_one_name
               ) order by e.sort_order, e.event_date)
      from public.invitations i
      join public.events e on e.id = i.event_id
      left join lateral (
        select x.attending, x.bringing_plus_one, x.plus_one_name
        from public.rsvps x
        where x.guest_id = g.id and x.event_id = e.id
        order by x.created_at desc, x.id desc
        limit 1
      ) r on true
      where i.guest_id = g.id
    ), '[]'::jsonb),
    'details', (
      select jsonb_build_object(
               'phone_hint', case when d.phone is not null
                                  then '•••• ' || right(regexp_replace(d.phone, '\D', '', 'g'), 4) end,
               'email_hint', case when d.email is not null
                                  then left(d.email, 1) || '•••' || substr(d.email, position('@' in d.email)) end,
               'arrival_date', d.arrival_date,
               'departure_date', d.departure_date,
               'shirt_size', d.shirt_size,
               'plus_one_shirt_size', d.plus_one_shirt_size,
               'has_dietary', d.dietary is not null,   -- can be health details: never the text
               'fun_question', d.fun_question,
               'fun_answer', d.fun_answer)
      from public.guest_details d
      where d.guest_id = g.id
      order by d.created_at desc, d.id desc
      limit 1)
  );
end;
$$;

-- submit_rsvp now saves the event answers and the guest details together.
-- p_details keys: phone, email, arrival_date, departure_date, shirt_size,
-- plus_one_shirt_size, dietary, fun_question, fun_answer (empty strings count as blank).
-- A blank phone, email or dietary keeps the saved one (the page never sees them in full).
-- Returns how many rows were added across rsvps and guest_details, or -1 for an
-- unknown code. Unknown codes count toward the lookup limit, so this can't be used
-- to guess codes; they return -1 instead of raising so the miss row is kept.
drop function if exists public.submit_rsvp(text, jsonb);

create or replace function public.submit_rsvp(p_code text, p_responses jsonb, p_details jsonb)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  g            public.guests;
  item         jsonb;
  v_event      text;
  v_attending  boolean;
  v_plus       boolean;
  v_plus_name  text;
  added        int := 0;
  dt           jsonb := coalesce(p_details, '{}'::jsonb);
  v_phone      text := left(nullif(btrim(dt->>'phone'), ''), 40);
  v_email      text := left(nullif(btrim(dt->>'email'), ''), 200);
  v_arrive     date := nullif(btrim(dt->>'arrival_date'), '')::date;
  v_leave      date := nullif(btrim(dt->>'departure_date'), '')::date;
  v_size       text := nullif(btrim(dt->>'shirt_size'), '');
  v_plus_size  text := nullif(btrim(dt->>'plus_one_shirt_size'), '');
  v_dietary    text := left(nullif(btrim(dt->>'dietary'), ''), 300);
  v_question   text := left(nullif(btrim(dt->>'fun_question'), ''), 300);
  v_answer     text := left(nullif(btrim(dt->>'fun_answer'), ''), 200);
  v_coming     boolean;
  v_bringing   boolean;
  v_old_phone  text;
  v_old_email  text;
  v_old_diet   text;
begin
  perform private.check_rate();

  -- "for update" locks this guest's row until the function finishes, so a
  -- double-click can't save the same answers twice
  select * into g from public.guests
  where invite_code = upper(trim(p_code))
  for update;
  if not found then
    perform private.note_miss();
    return -1;
  end if;

  -- Check what was typed, then fill blanks from the saved details
  if v_email is not null and position('@' in v_email) = 0 then
    raise exception 'Invalid email';
  end if;
  if v_phone is not null and char_length(regexp_replace(v_phone, '\D', '', 'g')) < 7 then
    raise exception 'Invalid phone';
  end if;
  select d.phone, d.email, d.dietary into v_old_phone, v_old_email, v_old_diet
  from public.guest_details d
  where d.guest_id = g.id
  order by d.created_at desc, d.id desc
  limit 1;
  v_phone   := coalesce(v_phone, v_old_phone);
  v_email   := coalesce(v_email, v_old_email);
  v_dietary := coalesce(v_dietary, v_old_diet);
  if v_phone is null and v_email is null then
    raise exception 'Phone or email required';
  end if;

  if p_responses is null or jsonb_typeof(p_responses) <> 'array' then
    raise exception 'Responses must be a list';
  end if;
  if jsonb_array_length(p_responses) > 20 then
    raise exception 'Too many responses';
  end if;

  for item in select * from jsonb_array_elements(p_responses) loop
    v_event     := item->>'event_id';
    v_attending := (item->>'attending')::boolean;

    if v_attending is null then
      continue;                                   -- event left unanswered
    end if;

    if not exists (select 1 from public.invitations
                   where guest_id = g.id and event_id = v_event) then
      raise exception 'Not invited to event %', v_event;
    end if;

    -- a plus one only counts if the guest is coming and is allowed one
    v_plus      := v_attending and g.plus_one_allowed
                   and coalesce((item->>'bringing_plus_one')::boolean, false);
    v_plus_name := case when v_plus
                        then nullif(left(trim(coalesce(item->>'plus_one_name', '')), 120), '')
                   end;

    -- skip if nothing changed since their last answer for this event
    if exists (
      select 1 from (
        select x.attending, x.bringing_plus_one, x.plus_one_name
        from public.rsvps x
        where x.guest_id = g.id and x.event_id = v_event
        order by x.created_at desc, x.id desc
        limit 1
      ) last
      where last.attending = v_attending
        and last.bringing_plus_one = v_plus
        and last.plus_one_name is not distinct from v_plus_name
    ) then
      continue;
    end if;

    insert into public.rsvps (guest_id, event_id, attending, bringing_plus_one, plus_one_name)
    values (g.id, v_event, v_attending, v_plus, v_plus_name);
    added := added + 1;
  end loop;

  -- Shirt sizes only count for guests coming to something; the plus-one size
  -- only if they bring a plus one to at least one event
  select coalesce(bool_or(c.attending), false),
         coalesce(bool_or(c.attending and c.bringing_plus_one), false)
    into v_coming, v_bringing
  from (
    select distinct on (x.event_id) x.attending, x.bringing_plus_one
    from public.rsvps x
    where x.guest_id = g.id
    order by x.event_id, x.created_at desc, x.id desc
  ) c;
  if not v_coming then
    v_size := null;
  end if;
  if not v_bringing then
    v_plus_size := null;
  end if;

  -- Add a details row only if something changed since the last one
  if not exists (
    select 1 from (
      select * from public.guest_details d
      where d.guest_id = g.id
      order by d.created_at desc, d.id desc
      limit 1
    ) last
    where last.phone is not distinct from v_phone
      and last.email is not distinct from v_email
      and last.arrival_date is not distinct from v_arrive
      and last.departure_date is not distinct from v_leave
      and last.shirt_size is not distinct from v_size
      and last.plus_one_shirt_size is not distinct from v_plus_size
      and last.dietary is not distinct from v_dietary
      and last.fun_question is not distinct from v_question
      and last.fun_answer is not distinct from v_answer
  ) then
    insert into public.guest_details (guest_id, phone, email, arrival_date, departure_date,
                                      shirt_size, plus_one_shirt_size, dietary, fun_question, fun_answer)
    values (g.id, v_phone, v_email, v_arrive, v_leave, v_size, v_plus_size, v_dietary, v_question, v_answer);
    added := added + 1;
  end if;

  return added;
end;
$$;

revoke execute on function public.submit_rsvp(text, jsonb, jsonb) from public;
grant  execute on function public.submit_rsvp(text, jsonb, jsonb) to anon, authenticated;

-- ---------- Planning views ----------

-- Each guest's current details
create or replace view public.current_guest_details with (security_invoker = true) as
select distinct on (d.guest_id)
  g.full_name          as guest,
  d.phone,
  d.email,
  d.arrival_date,
  d.departure_date,
  d.shirt_size,
  d.plus_one_shirt_size,
  d.fun_question,
  d.fun_answer,
  d.created_at         as updated_at,
  d.guest_id,
  d.dietary            -- last: "create or replace view" can only add columns at the end
from public.guest_details d
join public.guests g on g.id = d.guest_id
order by d.guest_id, d.created_at desc, d.id desc;

-- Who is in San Juan each day: guests coming to at least one event who gave both
-- dates, and the plus ones of guests bringing one to at least one event
create or replace view public.island_by_day with (security_invoker = true) as
with att as (
  select guest_id,
         bool_or(attending)                       as coming,
         bool_or(attending and bringing_plus_one) as plus
  from public.current_rsvps
  group by guest_id
)
select
  s.day::date                                   as day,
  count(*)::int                                 as guests,
  (count(*) filter (where a.plus))::int         as plus_ones,
  string_agg(c.guest, ', ' order by c.guest)    as names
from public.current_guest_details c
join att a on a.guest_id = c.guest_id and a.coming
cross join lateral generate_series(c.arrival_date, c.departure_date, interval '1 day') as s(day)
where c.arrival_date is not null and c.departure_date is not null
group by s.day
order by s.day;

-- Shirts to order, by size: guests coming to at least one event, plus their plus ones
create or replace view public.shirt_size_counts with (security_invoker = true) as
with att as (
  select guest_id,
         bool_or(attending)                       as coming,
         bool_or(attending and bringing_plus_one) as plus
  from public.current_rsvps
  group by guest_id
),
sizes as (
  select c.shirt_size as size
  from public.current_guest_details c
  join att a on a.guest_id = c.guest_id and a.coming
  where c.shirt_size is not null
  union all
  select c.plus_one_shirt_size
  from public.current_guest_details c
  join att a on a.guest_id = c.guest_id and a.plus
  where c.plus_one_shirt_size is not null
)
select size, count(*)::int as shirts
from sizes
group by size
order by array_position(array['XS','S','M','L','XL','2XL','3XL'], size);

revoke all on public.current_guest_details, public.island_by_day, public.shirt_size_counts
  from anon, authenticated;

-- Name search needs at least two words, so a one-word full_name could never be found.
-- A normalized name has single spaces and no spaces at the ends: a space means two words.
alter table public.guests drop constraint if exists guests_full_name_two_words;
alter table public.guests add constraint guests_full_name_two_words
  check (private.normalize_name(full_name) like '% %');

-- Names (after normalizing, full or alternate) that belong to more than one guest.
-- Those guests can't find themselves by name: change a full_name or alternate name
-- until this view is empty. One-word names are left out: search never uses them.
create or replace view public.duplicate_guest_names with (security_invoker = true) as
with n as (
  select id, private.normalize_name(full_name) as name from public.guests
  union
  select id, private.normalize_name(unnest(alternate_names)) from public.guests
)
select n.name,
       array_agg(distinct n.id)                          as guest_ids,
       array_agg(distinct g.full_name order by g.full_name) as guests
from n
join public.guests g on g.id = n.id
where n.name like '% %'
group by n.name
having count(distinct n.id) > 1;

revoke all on public.duplicate_guest_names from anon, authenticated;

-- A second test guest (no plus-one option) for the browser tests. Delete before launch:
--   delete from public.guests where invite_code in ('TEST01', 'TEST02');
insert into public.guests (full_name, email, invite_code, plus_one_allowed)
values ('Second Tester', 'second@example.com', 'TEST02', false)
on conflict (invite_code) do nothing;

insert into public.invitations (guest_id, event_id)
select g.id, e.id from public.guests g cross join public.events e
on conflict do nothing;


-- ============================================================
--  OPTIONAL: read-only login for Superset (or Metabase)
--  1. Replace CHANGE-ME with a strong password, select the lines below, and run them.
--  2. In Superset, add a PostgreSQL database using the "Session pooler" connection
--     string from Supabase (Connect button), with user superset_reader.<project-ref>
--     and this password.
-- ============================================================
-- create role superset_reader with login password 'CHANGE-ME';
-- grant usage on schema public to superset_reader;
-- grant select on public.events, public.guests, public.invitations, public.rsvps,
--                 public.current_rsvps, public.event_headcount, public.daily_rsvp_activity
--   to superset_reader;
-- create policy "superset reads events"      on public.events      for select to superset_reader using (true);
-- create policy "superset reads guests"      on public.guests      for select to superset_reader using (true);
-- create policy "superset reads invitations" on public.invitations for select to superset_reader using (true);
-- create policy "superset reads rsvps"       on public.rsvps       for select to superset_reader using (true);
