-- Name search and lookup rate limit. Run the whole file in Supabase (SQL Editor or MCP execute_sql).
-- Passes when it returns one row: result = ok. Any failed assert rolls everything back.
do $$
declare
  r   jsonb;
  i   int;
  msg text;
begin
  perform set_config('request.headers', '{"x-forwarded-for":"zztest-a"}', true);
  delete from private.lookup_misses where client like 'zztest-%';

  insert into public.guests (full_name, invite_code, alternate_names) values
    ('José García-Lopez', 'ZZT001', '{}'),
    ('Bob Smith',         'ZZT002', '{"Robert Smith"}'),
    ('Sam Twin',          'ZZT003', '{}'),
    ('Sam Twin',          'ZZT004', '{}'),
    ('Dara O''Brien',     'ZZT005', '{}');

  assert (public.find_invite_by_name('  jose   GARCIA lopez ')->>'code') = 'ZZT001', 'case, accents, hyphen, spaces';
  assert (public.find_invite_by_name('Jose Garcia-Lopez')->>'code') = 'ZZT001', 'hyphen kept as typed';
  assert (public.find_invite_by_name('robert smith')->>'name') = 'Bob Smith', 'alternate name shows real name';
  assert (public.find_invite_by_name('dara obrien')->>'code') = 'ZZT005', 'apostrophe dropped';
  assert public.find_invite_by_name('sam twin') is null, 'ambiguous name returns nothing';
  assert public.find_invite_by_name('jose') is null, 'one word returns nothing';
  assert public.find_invite_by_name('jose garc') is null, 'no partial matches';
  -- pasted text can carry a non-breaking space or a tab: both still separate words
  insert into public.guests (full_name, invite_code) values ('Ada' || chr(160) || 'Obi', 'ZZT00D');
  assert (public.find_invite_by_name(E'ada\tobi')->>'code') = 'ZZT00D', 'non-breaking space and tab are spaces';

  -- duplicate_guest_names: names (after normalizing) that belong to more than one guest
  insert into public.guests (full_name, invite_code, alternate_names) values
    ('Jose Garcia Lopez', 'ZZT006', '{}'),
    ('Robert Smith',      'ZZT007', '{}');   -- clashes with Bob Smith's alternate name
  assert (select guests from public.duplicate_guest_names where name = 'jose garcia lopez')
         = '{"Jose Garcia Lopez","José García-Lopez"}', 'accent/hyphen variants are duplicates';
  assert (select guests from public.duplicate_guest_names where name = 'robert smith')
         = '{"Bob Smith","Robert Smith"}', 'alternate name clashing with a full name';
  assert (select array_length(guest_ids, 1) from public.duplicate_guest_names where name = 'sam twin') = 2,
         'same full name';
  assert not exists (select 1 from public.duplicate_guest_names where name = 'dara obrien'),
         'unique names not listed';

  -- One-word names can't be searched, so they are refused, and never listed as duplicates
  insert into public.guests (full_name, invite_code, alternate_names) values
    ('Bob Jones', 'ZZT008', '{"Bob"}'),
    ('Bob Lee',   'ZZT009', '{"Bob"}'),
    ('J. Smith-Jones', 'ZZT00A', '{}');                -- punctuation and hyphen still leave two words
  assert not exists (select 1 from public.duplicate_guest_names where name = 'bob'),
         'one-word alternate names are not reported';
  msg := null;
  begin
    insert into public.guests (full_name, invite_code) values ('Cher', 'ZZT00B');
  exception when check_violation then msg := 'refused';
  end;
  assert msg = 'refused', 'one-word full name refused';
  msg := null;
  begin
    insert into public.guests (full_name, invite_code) values ('!!!', 'ZZT00C');
  exception when check_violation then msg := 'refused';
  end;
  assert msg = 'refused', 'name with no letters refused';

  -- A couple needs plus_one_allowed and the partner's name in alternate_names
  msg := null;
  begin
    insert into public.guests (full_name, invite_code, partner_name, alternate_names)
    values ('Ann & Lee Couple', 'ZZT00E', 'Lee Couple', '{"Ann Couple","Lee Couple"}');
  exception when check_violation then msg := 'refused';
  end;
  assert msg = 'refused', 'couple without plus one refused';
  msg := null;
  begin
    insert into public.guests (full_name, invite_code, plus_one_allowed, partner_name, alternate_names)
    values ('Ann & Lee Couple', 'ZZT00E', true, 'Lee Couple', '{"Ann Couple"}');
  exception when check_violation then msg := 'refused';
  end;
  assert msg = 'refused', 'couple without partner in alternate names refused';
  insert into public.guests (full_name, invite_code, plus_one_allowed, partner_name, alternate_names)
  values ('Ann & Lee Couple', 'ZZT00E', true, 'Lee Couple', '{"Ann Couple","Lee Couple"}');

  -- Rate limit: 10 misses (names and codes) in 10 minutes, then refused
  perform set_config('request.headers', '{"x-forwarded-for":"zztest-b"}', true);
  for i in 1..7 loop
    assert public.find_invite_by_name('nobody here') is null, 'miss before limit';
  end loop;
  for i in 1..3 loop
    assert public.get_invite('ZZZ999') is null, 'code miss before limit';
  end loop;

  msg := null;
  begin
    perform public.find_invite_by_name('nobody here');
  exception when others then msg := sqlerrm;
  end;
  assert msg = 'rate_limited', 'name lookup refused after 10 misses, got ' || coalesce(msg, 'no error');

  msg := null;
  begin
    perform public.get_invite('ZZT001');
  exception when others then msg := sqlerrm;
  end;
  assert msg = 'rate_limited', 'code lookup refused after 10 misses, got ' || coalesce(msg, 'no error');

  -- Hits never count toward the limit
  perform set_config('request.headers', '{"x-forwarded-for":"zztest-c"}', true);
  for i in 1..15 loop
    assert (public.find_invite_by_name('bob smith')->>'code') = 'ZZT002', 'hits are not limited';
  end loop;

  delete from public.guests where invite_code like 'ZZT00%';
  delete from private.lookup_misses where client like 'zztest-%';
end;
$$;

select 'ok' as result;
