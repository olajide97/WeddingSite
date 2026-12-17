-- Guest details: history, the send rules, and the planning views.
-- Run the whole file in Supabase. Passes when it returns one row: result = ok.
do $$
declare
  t10   bigint;
  t11   bigint;
  q     text := 'What song will get you on the dance floor?';
  r_yes_plus  jsonb := '[{"event_id":"welcome-party","attending":true,"bringing_plus_one":true,"plus_one_name":"Pat"},
                         {"event_id":"wedding-day","attending":false},
                         {"event_id":"beach-day","attending":false},
                         {"event_id":"friday","attending":false}]';
  r_all_noplus jsonb := '[{"event_id":"welcome-party","attending":true},{"event_id":"wedding-day","attending":true},
                          {"event_id":"beach-day","attending":true},{"event_id":"friday","attending":true}]';
  r_all_plus  jsonb := '[{"event_id":"welcome-party","attending":true,"bringing_plus_one":true,"plus_one_name":"Pat"},
                         {"event_id":"wedding-day","attending":true,"bringing_plus_one":true,"plus_one_name":"Pat"},
                         {"event_id":"beach-day","attending":true,"bringing_plus_one":true,"plus_one_name":"Pat"},
                         {"event_id":"friday","attending":true,"bringing_plus_one":true,"plus_one_name":"Pat"}]';
  r_none      jsonb := '[{"event_id":"welcome-party","attending":false},{"event_id":"wedding-day","attending":false},
                         {"event_id":"beach-day","attending":false},{"event_id":"friday","attending":false}]';
  d     public.guest_details;
  msg   text;
begin
  perform set_config('request.headers', '{"x-forwarded-for":"zztest-d"}', true);

  insert into public.guests (full_name, invite_code, plus_one_allowed) values
    ('Details Tester', 'ZZT010', true), ('No Plus', 'ZZT011', false);
  select id into t10 from public.guests where invite_code = 'ZZT010';
  select id into t11 from public.guests where invite_code = 'ZZT011';
  insert into public.invitations (guest_id, event_id)
    select g.id, e.id from public.guests g cross join public.events e
    where g.invite_code in ('ZZT010', 'ZZT011');

  -- Saved; an unchanged re-send adds nothing; a change adds a row
  -- Contact required (nothing saved yet; once saved, blank keeps it: contact_masking_test.sql)
  msg := null; begin perform public.submit_rsvp('ZZT010', r_yes_plus, '{}');
  exception when others then msg := sqlerrm; end;
  assert msg like '%Phone or email required%', 'contact required, got ' || coalesce(msg, 'no error');

  perform public.submit_rsvp('ZZT010', r_yes_plus, jsonb_build_object(
    'email', 'a@b.co', 'shirt_size', 'M', 'plus_one_shirt_size', 'L', 'fun_question', q, 'fun_answer', 'Golden'));
  assert (select count(*) from public.guest_details where guest_id = t10) = 1, 'first send saves details';
  perform public.submit_rsvp('ZZT010', r_yes_plus, jsonb_build_object(
    'email', 'a@b.co', 'shirt_size', 'M', 'plus_one_shirt_size', 'L', 'fun_question', q, 'fun_answer', 'Golden'));
  assert (select count(*) from public.guest_details where guest_id = t10) = 1, 'unchanged re-send adds no row';
  perform public.submit_rsvp('ZZT010', r_yes_plus, jsonb_build_object(
    'email', 'a@b.co', 'shirt_size', 'S', 'plus_one_shirt_size', 'L', 'fun_question', q, 'fun_answer', 'Golden'));
  assert (select count(*) from public.guest_details where guest_id = t10) = 2, 'a change adds a row';
  assert (public.get_invite('ZZT010')->'details'->>'shirt_size') = 'S', 'get_invite returns newest details';
  assert (public.get_invite('ZZT010')->'details'->>'fun_answer') = 'Golden', 'get_invite returns the song';
  perform public.submit_rsvp('ZZT010', r_yes_plus, jsonb_build_object(
    'email', 'a@b.co', 'shirt_size', 'S', 'plus_one_shirt_size', 'L', 'dietary', '  Nut allergy  ',
    'fun_question', q, 'fun_answer', 'Golden'));
  assert (select count(*) from public.guest_details where guest_id = t10) = 3, 'a dietary change adds a row';
  -- Dietary needs can be health details: like phone and email, the page only learns that one is saved
  assert not (public.get_invite('ZZT010')->'details') ? 'dietary', 'get_invite never returns dietary text';
  assert (public.get_invite('ZZT010')->'details'->>'has_dietary')::boolean, 'get_invite says dietary is saved';
  assert exists (select 1 from public.current_guest_details where guest_id = t10 and dietary = 'Nut allergy'),
    'dietary shows in current_guest_details, trimmed';
  perform public.submit_rsvp('ZZT010', r_yes_plus, jsonb_build_object(
    'email', 'a@b.co', 'shirt_size', 'S', 'plus_one_shirt_size', 'L', 'dietary', '',
    'fun_question', q, 'fun_answer', 'Golden'));
  assert (select count(*) from public.guest_details where guest_id = t10) = 3, 'blank dietary keeps the saved one';
  perform public.submit_rsvp('ZZT010', r_yes_plus, jsonb_build_object(
    'email', 'a@b.co', 'shirt_size', 'S', 'plus_one_shirt_size', 'L', 'dietary', 'Vegan',
    'fun_question', q, 'fun_answer', 'Golden'));
  assert exists (select 1 from public.current_guest_details where guest_id = t10 and dietary = 'Vegan'),
    'typing a new dietary answer replaces it';

  -- Rejected sends

  msg := null; begin perform public.submit_rsvp('ZZT010', r_yes_plus, '{"email":"nope"}');
  exception when others then msg := sqlerrm; end;
  assert msg like '%Invalid email%', 'email needs @, got ' || coalesce(msg, 'no error');

  msg := null; begin perform public.submit_rsvp('ZZT010', r_yes_plus, '{"phone":"123-45"}');
  exception when others then msg := sqlerrm; end;
  assert msg like '%Invalid phone%', 'phone needs 7 digits, got ' || coalesce(msg, 'no error');

  msg := null; begin perform public.submit_rsvp('ZZT010', r_yes_plus, '{"email":"a@b.co","shirt_size":"XXL"}');
  exception when others then msg := sqlerrm; end;
  assert msg like '%check constraint%', 'unknown size rejected, got ' || coalesce(msg, 'no error');

  msg := null; begin perform public.submit_rsvp('ZZT010', r_yes_plus,
    '{"email":"a@b.co","arrival_date":"2027-10-14","departure_date":"2027-10-12"}');
  exception when others then msg := sqlerrm; end;
  assert msg like '%check constraint%', 'leave before arrive rejected, got ' || coalesce(msg, 'no error');

  msg := null; begin perform public.submit_rsvp('ZZT010', r_yes_plus, '{"email":"a@b.co","arrival_date":"2027-09-30"}');
  exception when others then msg := sqlerrm; end;
  assert msg like '%check constraint%', 'date outside October 2027 rejected, got ' || coalesce(msg, 'no error');

  -- Plus-one size cleared when not bringing one; both sizes cleared when declining everything
  perform public.submit_rsvp('ZZT010', r_all_noplus, '{"email":"a@b.co","shirt_size":"M","plus_one_shirt_size":"L"}');
  select * into d from public.guest_details where guest_id = t10 order by created_at desc, id desc limit 1;
  assert d.shirt_size = 'M' and d.plus_one_shirt_size is null, 'plus-one size cleared without a plus one';

  perform public.submit_rsvp('ZZT010', r_none, '{"email":"a@b.co","shirt_size":"M","plus_one_shirt_size":"L"}');
  select * into d from public.guest_details where guest_id = t10 order by created_at desc, id desc limit 1;
  assert d.shirt_size is null and d.plus_one_shirt_size is null, 'sizes cleared when declining every event';

  -- Review Focus 3: no plus-one option means no plus-one size, even if sent
  perform public.submit_rsvp('ZZT011', r_all_plus, '{"email":"c@d.co","shirt_size":"S","plus_one_shirt_size":"M"}');
  select * into d from public.guest_details where guest_id = t11 order by created_at desc, id desc limit 1;
  assert d.shirt_size = 'S' and d.plus_one_shirt_size is null, 'no plus-one option stores no plus-one size';

  -- Review Focus 5: a departure date alone is accepted and ignored by island_by_day
  perform public.submit_rsvp('ZZT011', r_all_plus, '{"email":"c@d.co","departure_date":"2027-10-15"}');
  assert not exists (select 1 from public.island_by_day where names like '%No Plus%'), 'incomplete stay not counted';

  -- Reports
  perform public.submit_rsvp('ZZT010', r_all_plus, '{"email":"a@b.co","arrival_date":"2027-10-12",
    "departure_date":"2027-10-14","shirt_size":"M","plus_one_shirt_size":"L"}');
  assert (select guests from public.island_by_day where day = '2027-10-13') >= 1, 'guest on the island Oct 13';
  assert (select plus_ones from public.island_by_day where day = '2027-10-13') >= 1, 'plus one on the island Oct 13';
  assert (select names from public.island_by_day where day = '2027-10-13') like '%Details Tester%', 'name listed';
  assert not exists (select 1 from public.island_by_day where day = '2027-10-15' and names like '%Details Tester%'),
    'not on the island after leaving';
  assert exists (select 1 from public.shirt_size_counts where size = 'L' and shirts >= 1), 'plus-one size counted';
  assert exists (select 1 from public.current_guest_details where guest = 'Details Tester' and shirt_size = 'M'),
    'current details view';

  delete from public.guests where invite_code in ('ZZT010', 'ZZT011');
  delete from private.lookup_misses where client like 'zztest-%';
end;
$$;

select 'ok' as result;
