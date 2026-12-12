-- Returning guests' phone and email are never sent back in full: get_invite gives only
-- hints, and a blank box on send keeps what's saved. Passes when it returns: result = ok.
do $$
declare
  t20  bigint;
  dt   jsonb;
  d    public.guest_details;
  msg  text;
  r    jsonb := '[{"event_id":"welcome-party","attending":true}]';
begin
  perform set_config('request.headers', '{"cf-connecting-ip":"zztest-mask"}', true);
  insert into public.guests (full_name, invite_code) values ('Mask Tester', 'ZZT020'), ('Fresh Tester', 'ZZT021');
  select id into t20 from public.guests where invite_code = 'ZZT020';
  insert into public.invitations (guest_id, event_id)
    select g.id, 'welcome-party' from public.guests g where g.invite_code in ('ZZT020', 'ZZT021');

  -- A guest with nothing saved still has to give a phone or email
  msg := null; begin perform public.submit_rsvp('ZZT021', r, '{}');
  exception when others then msg := sqlerrm; end;
  assert msg like '%Phone or email required%', 'contact still required with nothing saved, got ' || coalesce(msg, 'no error');

  perform public.submit_rsvp('ZZT020', r, '{"phone":"(787) 555-1234","email":"jane.doe@example.com"}');

  dt := public.get_invite('ZZT020')->'details';
  assert not (dt ? 'phone') and not (dt ? 'email'), 'full phone/email not returned: ' || dt::text;
  assert dt->>'phone_hint' = '•••• 1234', 'phone hint, got ' || coalesce(dt->>'phone_hint', 'null');
  assert dt->>'email_hint' = 'j•••@example.com', 'email hint, got ' || coalesce(dt->>'email_hint', 'null');

  -- Blank boxes keep what's saved (and an unchanged send adds no row)
  perform public.submit_rsvp('ZZT020', r, '{}');
  assert (select count(*) from public.guest_details where guest_id = t20) = 1, 'blank send changes nothing';

  -- Typing one replaces just that one
  perform public.submit_rsvp('ZZT020', r, '{"email":"new@example.com"}');
  select * into d from public.guest_details where guest_id = t20 order by created_at desc, id desc limit 1;
  assert d.phone = '(787) 555-1234' and d.email = 'new@example.com', 'phone kept, email replaced';

  -- A typed value is still checked
  msg := null; begin perform public.submit_rsvp('ZZT020', r, '{"phone":"12"}');
  exception when others then msg := sqlerrm; end;
  assert msg like '%Invalid phone%', 'typed phone still checked, got ' || coalesce(msg, 'no error');

  -- No saved phone: no phone hint
  assert public.get_invite('ZZT021')->>'details' is null, 'no details, no hints';

  delete from public.guests where invite_code in ('ZZT020', 'ZZT021');
  delete from private.lookup_misses where client like 'zztest-%';
end;
$$;

select 'ok' as result;
