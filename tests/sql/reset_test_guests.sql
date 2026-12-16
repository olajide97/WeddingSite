-- Puts the three test guests back to a known state before the browser tests.
--   TEST01  Test Guest     plus one allowed, no answers, no details
--   TEST02  Second Tester  no plus one, no answers, details with an OLD fun-question wording
--   TEST03  Pat & Sam Tester  a couple: found by either name, Sam is the plus one
-- Also clears every lookup miss, which only resets the "too many tries" wait.
-- Delete the test guests before launch:
--   delete from public.guests where invite_code in ('TEST01', 'TEST02', 'TEST03');
insert into public.guests (full_name, email, invite_code, plus_one_allowed)
values ('Test Guest', 'test@example.com', 'TEST01', true),
       ('Second Tester', 'second@example.com', 'TEST02', false)
on conflict (invite_code) do nothing;
insert into public.guests (full_name, invite_code, plus_one_allowed, partner_name, alternate_names)
values ('Pat & Sam Tester', 'TEST03', true, 'Sam Tester', '{"Pat Tester","Sam Tester"}')
on conflict (invite_code) do nothing;

insert into public.invitations (guest_id, event_id)
select g.id, e.id from public.guests g cross join public.events e
where g.invite_code in ('TEST01', 'TEST02', 'TEST03')
on conflict do nothing;

delete from public.rsvps
where guest_id in (select id from public.guests where invite_code in ('TEST01', 'TEST02', 'TEST03'));
delete from public.guest_details
where guest_id in (select id from public.guests where invite_code in ('TEST01', 'TEST02', 'TEST03'));

insert into public.guest_details (guest_id, email, fun_question, fun_answer)
select id, 'second@example.com', 'Old wording?', 'Old song'
from public.guests where invite_code = 'TEST02';

delete from private.lookup_misses;

select 'ok' as result;
