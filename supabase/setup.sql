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
-- Thu Oct 14 beach day, Fri Oct 15 (event to be announced).
insert into public.events (id, name, event_date, sort_order) values
  ('welcome-party', 'Welcome Party', '2027-10-12', 1),
  ('wedding-day',   'Wedding Day',   '2027-10-13', 2),
  ('beach-day',     'Beach Day',     '2027-10-14', 3),
  ('friday',        'Friday Event',  '2027-10-15', 4)    -- rename once the Friday event is set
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
