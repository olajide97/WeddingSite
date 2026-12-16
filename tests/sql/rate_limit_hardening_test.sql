-- Rate limit can't be dodged: a forged first x-forwarded-for entry doesn't change who is
-- counted (the platform's cf-connecting-ip wins), and guessing codes through submit_rsvp
-- counts as misses. Passes when it returns one row: result = ok.
do $$
declare
  i   int;
  n   int;
  msg text;
begin
  delete from private.lookup_misses where client like 'zztest-%';

  -- Forged first entries, same real address: still one client
  for i in 1..10 loop
    perform set_config('request.headers', format(
      '{"x-forwarded-for":"spoof-%s, zztest-real","cf-connecting-ip":"zztest-real"}', i), true);
    assert public.get_invite('ZZZ999') is null, 'miss before limit';
  end loop;
  msg := null;
  begin perform public.get_invite('ZZZ999');
  exception when others then msg := sqlerrm; end;
  assert msg = 'rate_limited', 'forged x-forwarded-for dodged the limit, got ' || coalesce(msg, 'no error');

  -- Without cf-connecting-ip, the last x-forwarded-for entry (added by the platform) counts
  perform set_config('request.headers', '{"x-forwarded-for":"spoof-x, zztest-last"}', true);
  perform public.get_invite('ZZZ999');
  assert exists (select 1 from private.lookup_misses where client = 'zztest-last'), 'last entry is the client';

  -- Unknown codes sent to submit_rsvp count as misses and return -1
  perform set_config('request.headers', '{"cf-connecting-ip":"zztest-submit"}', true);
  for i in 1..10 loop
    n := public.submit_rsvp('ZZZ999', '[]'::jsonb, '{}'::jsonb);
    assert n = -1, 'unknown code returns -1, got ' || coalesce(n::text, 'null');
  end loop;
  msg := null;
  begin perform public.submit_rsvp('ZZZ999', '[]'::jsonb, '{}'::jsonb);
  exception when others then msg := sqlerrm; end;
  assert msg = 'rate_limited', 'submit_rsvp code guessing not limited, got ' || coalesce(msg, 'no error');

  delete from private.lookup_misses where client like 'zztest-%';
end;
$$;

select 'ok' as result;
