-- The website's role (anon) can't read any table or view, can't use the private
-- helpers, and can call the public lookup. Passes when it returns: result = ok.
do $$
declare
  rel text;
  denied boolean;
begin
  set local role anon;

  foreach rel in array array[
    'public.events', 'public.guests', 'public.invitations', 'public.rsvps', 'public.guest_details',
    'public.current_rsvps', 'public.event_headcount', 'public.daily_rsvp_activity',
    'public.current_guest_details', 'public.island_by_day', 'public.shirt_size_counts',
    'private.lookup_misses']
  loop
    denied := false;
    begin
      execute format('select 1 from %s limit 1', rel);
    exception when insufficient_privilege then denied := true;
    end;
    assert denied, 'anon could read ' || rel;
  end loop;

  denied := false;
  begin
    perform private.normalize_name('a b');
  exception when insufficient_privilege then denied := true;
  end;
  assert denied, 'anon could call private.normalize_name';

  perform public.find_invite_by_name('nobody at all');   -- allowed (counts as one miss for "unknown")

  reset role;
end;
$$;

select 'ok' as result;
