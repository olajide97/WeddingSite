# RSVP name search and guest details: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let guests find their RSVP by full name. Each reply also collects contact details, trip dates, shirt sizes and a song, kept with history.

**Architecture:**
- **Database:** new pieces in the existing Supabase project, reached only through security-definer functions.
  - `find_invite_by_name` looks up an invite by full name.
  - `get_invite` and `submit_rsvp` are extended.
  - A new append-only `guest_details` table, plus three reporting views.
  - A `private` schema holds the helpers: name normalization and the miss-based rate limit.
- **Page:** the static RSVP page gets a name-first lookup with a code fallback, and a details section under the event cards.

**Tech Stack:**
- Supabase Postgres (PL/pgSQL, the `unaccent` extension).
- Plain HTML, CSS and ES-module JS, with supabase-js 2.120.0 from jsDelivr.
- Tests: Playwright for Python, using the installed Chrome. SQL tests run through the Supabase MCP `execute_sql`.

**Spec:** `docs/superpowers/specs/2026-12-11-rsvp-guest-details-design.md`

## Global Constraints

**Where the work happens**
- Repo `C:\Users\cusic\projects_1\Wedding_site`, branch `feature/rsvp-supabase`.
- Supabase project ref `bdyrulaypjeuwcimyjjd`.
- Git is at `C:\Program Files\Git\cmd\git.exe`.
- No Claude attribution lines in commits.

**Database rules**
- The website uses only the publishable key. All reads and writes go through security-definer functions with `set search_path = ''` and fully qualified names.
- Views use `security_invoker = true` and are revoked from `anon, authenticated`.
- Every foreign key is indexed.
- `supabase/setup.sql` stays safe to re-run. Every change in this plan is appended to it, and the same SQL is applied as a named migration.
- New tables get RLS on, no policies, and `revoke all ... from anon, authenticated`.
- The `private` schema is not executable by `anon` or `authenticated`.

**Page rules**
- User-visible text is built with DOM methods (`textContent` and `append`), never `innerHTML`.
- Edit `rsvp.html`, `rsvp.js`, `rsvp.css` and `README.md` only. Do not edit `styles.css`.
- Use only the existing palette variables and fonts: Cormorant Garamond (`var(--serif)`), Jost, Splatink. Must work at 390 px wide.
- supabase-js stays at `https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.120.0/+esm`.

**Values copied from the spec**
- Shirt sizes: `XS, S, M, L, XL, 2XL, 3XL`.
- Trip dates between `2027-10-01` and `2027-10-31`, with departure on or after arrival.
- Fun question: `What song will get you on the dance floor?`
- Light format checks: an email must contain `@`; a phone needs at least 7 digits.
- Contact rule: phone or email is required on every send.

**Rate limit**
- 10 unsuccessful lookups (by name or code) per 10 minutes per client. The client is the first `x-forwarded-for` entry of `request.headers`, or `unknown` if there's none.
- Ruling: count only misses, so returning guests aren't locked out, and enumeration (which is mostly misses) is still slowed.

**Name normalization**
- Lower case, accents removed, hyphens turned into spaces, other non-letters and non-digits removed, spaces collapsed and trimmed.
- Ruling: hyphens become spaces rather than being deleted, so "Smith-Jones" matches "smith jones".
- At least two words after normalization.

**Exact error copy, used by the JS**

| Case | Message |
|------|---------|
| Not found | `We couldn't find that name. Try the name on your invitation, or use your code.` |
| Rate limited | `Too many tries. Please wait a few minutes or use the code on your invitation.` |
| No contact | `Please add a phone number or email so we can reach you.` |
| Bad email | `Please check your email address.` |
| Bad phone | `Please check your phone number.` |
| Dates reversed | `Your leave date is before your arrival date.` |

**How tests run**
- **SQL tests** are files in `tests/sql/`. Each is one `do $$ … $$;` block, which rolls back everything if an `assert` fails and deletes its `ZZT…` fixtures on success, followed by `select 'ok' as result;`. Run a file by passing its whole contents to MCP `execute_sql` on `bdyrulaypjeuwcimyjjd`. A pass returns `[{"result":"ok"}]`.
- **Browser tests** live in `tests/rsvp_browser_test.py`.
  - Run `tests/sql/reset_test_guests.sql` through `execute_sql` first.
  - Serve the repo with `python -m http.server 8000 --bind 127.0.0.1`.
  - Run with a venv that has `playwright` installed, kept outside the repo: `python tests/rsvp_browser_test.py http://127.0.0.1:8000 <screenshot dir>`.
  - A pass prints `N/N passed` and exits 0.

## Review Focus

The inputs most likely to bite a guest that the spec implies but doesn't spell out. Each has its test in the task that owns it.

1. **Apostrophe names.** "Dara O'Brien" typed as `dara obrien` must find the guest. Test: Task 1, `name_search_test.sql`.
2. **Code link after rate limiting.** A guest who hit the rate limit and then opens a `?code=` link sees the rate-limit message, not "couldn't find". Test: Task 3, browser check "rate-limited code shows wait message".
3. **Guest without a plus-one option.** They never see the plus-one shirt size, and a crafted request can't store one. Tests: Task 2 SQL and Task 4 browser (`TEST02`).
4. **Fun question reworded.** A returning guest whose saved answer was under an older wording sees the song field empty. Test: Task 4 browser (`TEST02` is seeded with an old-wording answer).
5. **Departure only.** A guest who gives a departure date but no arrival can send, and `island_by_day` ignores their incomplete stay instead of erroring. Test: Task 2, `guest_details_test.sql`.

---

### Task 1: Database: name search and rate limit

**Files:**
- Modify: `supabase/setup.sql` (append the "Name search" section)
- Create: `tests/sql/name_search_test.sql`

**Interfaces:**
- Produces:
  - `public.find_invite_by_name(p_name text) returns jsonb`. It returns `{"name": <full_name>, "code": <invite_code>}`, or `null` for zero matches, several guests matching, or fewer than two words. It raises an exception whose message is `rate_limited` when the client has 10 or more misses in the last 10 minutes. It's executable by `anon, authenticated`.
  - `public.get_invite(p_code text)` keeps its result shape. It's now volatile, raises `rate_limited` under the same rule, and records a miss when the code isn't found.
  - `public.guests.alternate_names text[] not null default '{}'`.
  - `private.normalize_name(text) returns text`.
  - `private.lookup_misses(id bigint identity pk, client text not null, created_at timestamptz default now())`, with an index on `(client, created_at)`.
  - `private.client_id() returns text`, `private.check_rate() returns void` (raises `rate_limited`), and `private.note_miss() returns void` (inserts a row and deletes rows older than 1 day).

- [ ] **Step 1: Write `tests/sql/name_search_test.sql`**

  One `do` block. Set `set_config('request.headers', '{"x-forwarded-for":"zztest-a"}', true)` and delete `private.lookup_misses` rows whose `client like 'zztest-%'`. Insert these guests:

  | Name | Code | Alternate names |
  |------|------|-----------------|
  | `José García-Lopez` | `ZZT001` | none |
  | `Bob Smith` | `ZZT002` | `{"Robert Smith"}` |
  | `Sam Twin` | `ZZT003` | none |
  | `Sam Twin` | `ZZT004` | none |
  | `Dara O'Brien` | `ZZT005` | none |

  Then assert:
  ```sql
  assert (public.find_invite_by_name('  jose   GARCIA lopez ')->>'code') = 'ZZT001';  -- case, accents, hyphen, spaces
  assert (public.find_invite_by_name('Jose Garcia-Lopez')->>'code') = 'ZZT001';
  assert (public.find_invite_by_name('robert smith')->>'name') = 'Bob Smith';      -- alternate name, shows real name
  assert (public.find_invite_by_name('dara obrien')->>'code') = 'ZZT005';          -- Review Focus 1
  assert public.find_invite_by_name('sam twin') is null;                            -- ambiguous
  assert public.find_invite_by_name('jose') is null;                                -- one word
  assert public.find_invite_by_name('jose garc') is null;                           -- no partial match
  ```
  Then switch the header to `zztest-b`. Seven misses (`find_invite_by_name('nobody here')`) plus three `get_invite('ZZZ999')` must all succeed. The next `find_invite_by_name('nobody here')` and the next `get_invite('ZZT001')` must both raise with `sqlerrm = 'rate_limited'`; check each in a `begin … exception when others then …` sub-block that asserts the message.

  Switch to `zztest-c`. Fifteen `find_invite_by_name('bob smith')` calls must all return code `ZZT002`, since hits don't count.

  Finally, delete the `ZZT00%` guests and the `zztest-%` miss rows, then `select 'ok' as result;`.

- [ ] **Step 2: Run it to see it fail**

  Run `execute_sql` with the file contents.
  Expected: an error that `public.find_invite_by_name` or the column `alternate_names` does not exist.

- [ ] **Step 3: Append the "Name search" section to `supabase/setup.sql`**

  Contents, in order:
  - `create extension if not exists unaccent with schema extensions;`
  - `alter table public.guests add column if not exists alternate_names text[] not null default '{}';`
  - `create schema if not exists private;` and `revoke all on schema private from public, anon, authenticated;`
  - the `private.lookup_misses` table and its index;
  - the four private functions;
  - `find_invite_by_name`;
  - `get_invite` re-created with the check and miss logic, with the `stable` keyword removed;
  - the grants: `revoke execute on function public.find_invite_by_name(text) from public; grant … to anon, authenticated`.

  `private.normalize_name` must call unaccent with an explicit dictionary, because `search_path` is empty:
  ```sql
  select btrim(regexp_replace(regexp_replace(
           lower(extensions.unaccent('extensions.unaccent'::regdictionary, coalesce(p, ''))),
           '[^a-z0-9 -]', '', 'g'),           -- drop apostrophes, periods, etc.
         '[\s-]+', ' ', 'g'))                  -- hyphens and runs of spaces -> one space
  ```
  `find_invite_by_name` does these in order:
  1. Calls `private.check_rate()`.
  2. Normalizes the input. If it has fewer than two words, notes a miss and returns null.
  3. Collects the distinct `guests.id` whose normalized `full_name`, or any normalized element of `alternate_names`, equals the input.
  4. With exactly one id, returns `jsonb_build_object('name', full_name, 'code', invite_code)`.
  5. Otherwise notes a miss and returns null.

  `private.client_id()` is `coalesce(nullif(btrim(split_part(current_setting('request.headers', true)::jsonb->>'x-forwarded-for', ',', 1)), ''), 'unknown')`.

- [ ] **Step 4: Apply it and run the test**

  Apply the new section with `apply_migration` named `rsvp_name_search`. Run `execute_sql` with the test file.
  Expected: `[{"result":"ok"}]`.

- [ ] **Step 5: Commit**

  ```bash
  git add supabase/setup.sql tests/sql/name_search_test.sql
  git commit -m "Add RSVP name search and lookup rate limit"
  ```

---

### Task 2: Database: guest details, extended send, and reports

**Files:**
- Modify: `supabase/setup.sql` (append the "Guest details" section)
- Create: `tests/sql/guest_details_test.sql`, `tests/sql/security_test.sql`, `tests/sql/reset_test_guests.sql`

**Interfaces:**
- Consumes: `private` schema and `get_invite(p_code)` from Task 1.
- Produces:
  - **Table `public.guest_details`:**
    - `id bigint identity pk`
    - `guest_id bigint not null` references `guests on delete cascade`, indexed `(guest_id, created_at desc, id desc)`
    - `phone text` (≤ 40) and `email text` (≤ 200), with `check (phone is not null or email is not null)`
    - `arrival_date date`, `departure_date date`, each `between '2027-10-01' and '2027-10-31'`, with `check (departure_date >= arrival_date)` (nulls pass)
    - `shirt_size text` and `plus_one_shirt_size text`, each `in ('XS','S','M','L','XL','2XL','3XL')`
    - `fun_question text` (≤ 300) and `fun_answer text` (≤ 200)
    - `created_at timestamptz default now()`
  - **`submit_rsvp`:** `public.submit_rsvp(p_code text, p_responses jsonb, p_details jsonb) returns int`. The old 2-argument version is dropped with `drop function if exists public.submit_rsvp(text, jsonb);`.
    - It returns the rows added across `rsvps` and `guest_details`.
    - `p_details` keys are `phone, email, arrival_date, departure_date, shirt_size, plus_one_shirt_size, fun_question, fun_answer`. Empty strings are treated as null.
    - It raises `Phone or email required`, `Invalid email` (no `@`), or `Invalid phone` (fewer than 7 digits).
    - After saving responses, it clears both sizes if the guest's current answers attend no event. It clears `plus_one_shirt_size` if no current answer has `bringing_plus_one`.
    - It inserts a details row only if any field differs (`is distinct from`) from the guest's newest row.
  - **`get_invite`** result gains `'details'`: the newest `guest_details` row as an object with the eight keys above, or `null`.
  - **Views:**
    - `public.current_guest_details`: newest row per guest, plus `guest` (`full_name`).
    - `public.island_by_day`: columns `day date, guests int, plus_ones int, names text`. One row per day from `generate_series(arrival_date, departure_date, '1 day')`, for guests with both dates and at least one attending event. Plus ones count when any current answer has `bringing_plus_one`.
    - `public.shirt_size_counts`: columns `size text, shirts int`, summing guest sizes and plus-one sizes for guests attending at least one event, ordered XS to 3XL.
  - **`tests/sql/reset_test_guests.sql`:**
    - Ensures guest `TEST02` exists: `Second Tester`, `plus_one_allowed false`, invited to all events.
    - Deletes `rsvps` and `guest_details` for `TEST01` and `TEST02`.
    - Seeds `TEST02` with one details row: `email 'second@example.com'`, `fun_question 'Old wording?'`, `fun_answer 'Old song'`.
    - Deletes every row in `private.lookup_misses`. Ruling: browser requests reach Supabase from the machine's public IP, which the script can't know. Clearing all rows only resets wait timers, so it's harmless even after launch.

- [ ] **Step 1: Write `tests/sql/guest_details_test.sql`**

  Fixtures:
  - Guest `ZZT010` (`Details Tester`, `plus_one_allowed true`) and guest `ZZT011` (`No Plus`, `plus_one_allowed false`), both invited to every event.
  - Let `R_yes_plus` be: `welcome-party` attending with plus one `Pat`, and every other event declined.

  Assertions, each error case in a sub-block checking that `sqlerrm` contains the given text:
  ```sql
  -- details saved, unchanged re-send adds nothing, change adds a row
  submit_rsvp('ZZT010', R_yes_plus, '{"email":"a@b.co","shirt_size":"M","plus_one_shirt_size":"L","fun_question":"What song will get you on the dance floor?","fun_answer":"Golden"}')
  assert (select count(*) from guest_details where guest_id = <ZZT010 id>) = 1;
  -- same call again -> still 1; then shirt_size 'S' -> 2
  assert (get_invite('ZZT010')->'details'->>'shirt_size') = 'S';
  -- errors
  p_details '{}'                       -> 'Phone or email required'
  '{"email":"nope"}'                   -> 'Invalid email'
  '{"phone":"123-45"}'                 -> 'Invalid phone'
  '{"email":"a@b.co","shirt_size":"XXL"}'                                  -> check violation
  '{"email":"a@b.co","arrival_date":"2027-10-14","departure_date":"2027-10-12"}' -> check violation
  '{"email":"a@b.co","arrival_date":"2027-09-30"}'                         -> check violation
  -- plus-one size cleared when not bringing one; sizes cleared when declining all
  ZZT010 with all events attending, no plus one, plus_one_shirt_size 'L' -> newest row plus_one_shirt_size is null
  ZZT010 declining every event, shirt_size 'M' -> newest row shirt_size is null and plus_one_shirt_size is null
  -- Review Focus 3: no plus-one option means no plus-one size stored even if sent
  ZZT011 attending all with bringing_plus_one true and plus_one_shirt_size 'M' -> newest row plus_one_shirt_size is null
  -- Review Focus 5: departure only is accepted and ignored by island_by_day
  ZZT011 '{"email":"c@d.co","departure_date":"2027-10-15"}' succeeds;
  assert not exists (select 1 from island_by_day where names like '%No Plus%');
  -- reports
  ZZT010 attending all with plus one, arrival 2027-10-12, departure 2027-10-14, shirt 'M', plus-one 'L':
  assert (select guests from island_by_day where day = '2027-10-13') >= 1 and (select names ...) like '%Details Tester%';
  assert exists (select 1 from shirt_size_counts where size = 'L' and shirts >= 1);
  ```
  Clean up the `ZZT01%` guests (cascade removes their rows), then `select 'ok' as result;`.

- [ ] **Step 2: Write `tests/sql/security_test.sql`**

  One `do` block that runs `set local role anon`. For each of `public.events, public.guests, public.invitations, public.rsvps, public.guest_details, public.current_rsvps, public.event_headcount, public.daily_rsvp_activity, public.current_guest_details, public.island_by_day, public.shirt_size_counts, private.lookup_misses`, it runs `execute format('select 1 from %s limit 1', rel)` and asserts it raises `insufficient_privilege`. It also asserts that `perform private.normalize_name('a b')` raises `insufficient_privilege`, and that `perform public.find_invite_by_name('nobody at all')` succeeds. Then `reset role`.

  Note: the rate limit applies here; the client is `unknown`. Then `select 'ok' as result;`.

- [ ] **Step 3: Run both tests to see them fail**

  Expected:
  - `guest_details_test.sql` errors because `submit_rsvp` with 3 arguments doesn't exist.
  - `security_test.sql` errors because `public.guest_details` does not exist.

- [ ] **Step 4: Append the "Guest details" section to `supabase/setup.sql`**

  It contains the table, the index, RLS and revokes; `drop function if exists public.submit_rsvp(text, jsonb)` and the new 3-argument function; `get_invite` re-created with `'details'` (keeping Task 1's rate logic); the three views and their revokes; grants on the new `submit_rsvp`; and the `TEST02` seed from the reset script (`on conflict do nothing`). Write `reset_test_guests.sql`.

- [ ] **Step 5: Apply, then run all three SQL tests**

  Apply with `apply_migration` named `rsvp_guest_details`. Then run `name_search_test.sql`, `guest_details_test.sql` and `security_test.sql`.
  Expected: each returns `[{"result":"ok"}]`.

- [ ] **Step 6: Run the advisors**

  Run `get_advisors` with `security`, then with `performance`.
  Expected:
  - Security: only the known WARNs (anon and authenticated can execute the public security-definer RSVP functions, now including `find_invite_by_name`) and INFO "RLS enabled, no policy" on the tables.
  - No "security definer view" errors, and no unindexed foreign keys.

- [ ] **Step 7: Commit**

  ```bash
  git add supabase/setup.sql tests/sql/
  git commit -m "Add guest details with history, extended RSVP send, and planning views"
  ```

---

### Task 3: Page: name-first lookup with code fallback

**Files:**
- Modify: `rsvp.html` (lookup form, plus a new confirm panel)
- Modify: `rsvp.js` (name lookup, confirm, rate-limit handling)
- Modify: `rsvp.css`
- Create: `tests/rsvp_browser_test.py`, carrying over the 18 existing checks from the earlier scratch script and adapting them to the toggle

**Interfaces:**
- Consumes: `find_invite_by_name(p_name)` and `get_invite(p_code)` from Task 1, and `reset_test_guests.sql` from Task 2.
- Produces these DOM ids, which Task 4 and the tests rely on:
  - `#lookup` form, holding:
    - `#name` (text, `autocomplete="name"`) and its submit button `Find me`;
    - `#show-code` button `Have a code? Enter it instead`;
    - `#code-row`, hidden until `#show-code` is clicked, holding the existing `#code` input and the button `Find my invite`.
  - `#confirm` panel, holding:
    - `#confirm-name`;
    - the buttons `[data-action=confirm-yes]` (`Yes, that's me`) and `[data-action=confirm-no]` (`No, search again`).
  - A `?code=` link still looks up immediately, skipping the name step.

- [ ] **Step 1: Write the new browser checks in `tests/rsvp_browser_test.py`**

  The existing checks:
  - Port all 18 from `C:\Users\cusic\AppData\Local\Temp\claude\s\367682890713\scratchpad\rsvp_test.py`.
  - The wrong-code check now clicks `#show-code` first.
  - The "four event cards" check expects the order `Welcome Party, Wedding Day, Beach Day, Friday Event`.

  Add:
  ```python
  check("name lookup shows 'Is this you?' with matched name", confirm_name == "Test Guest")   # typed "  test   GUEST "
  check("confirm yes opens the four event cards", cards.count() == 4)
  check("confirm no returns to an empty name box", page.is_visible("#name") and page.input_value("#name") == "")
  check("unknown name shows not-found copy", status == "We couldn't find that name. Try the name on your invitation, or use your code.")
  check("one-word name shows not-found copy", ...)          # "test"
  check("code row hidden until 'Have a code?'", not page.is_visible("#code") and <visible after click>)
  check("rate-limited code shows wait message", status == "Too many tries. Please wait a few minutes or use the code on your invitation.")
  check("390px: name row has no overflow and Find me is full width", ...)
  ```
  The rate-limit check runs last, after every other check:
  1. Load `?code=NOPE00` through `?code=NOPE09`, which makes 10 misses from this machine.
  2. Load `?code=TEST01` and assert the rate-limited copy appears.

  The suite expects `reset_test_guests.sql` to run before each run, which clears the misses.

- [ ] **Step 2: Run the tests to see the new checks fail**

  Run `reset_test_guests.sql`, start the server, and run the suite.
  Expected: the new name, confirm and toggle checks FAIL (no `#name` element). The existing checks fail where they used `#code` directly. The run exits 1.

- [ ] **Step 3: Implement the lookup in `rsvp.html`, `rsvp.js` and `rsvp.css`**

  In `rsvp.js`:
  - `async function findByName(raw: string): Promise<void>`. Trimmed input under 3 characters shows the not-found copy. Otherwise it calls `db.rpc('find_invite_by_name', { p_name })`.
    - `null` shows the not-found copy.
    - A result stores `code`, fills `#confirm-name`, and shows `#confirm`.
    - `confirm-yes` calls the existing `lookup(code)`.
    - `confirm-no` clears `#name`, shows `#lookup` and focuses `#name`.
  - `function isRateLimited(error): boolean` returns `error?.message === 'rate_limited'`. When true, both `lookup` and `findByName` show the rate-limited copy.
  - `show()` now cycles through `#lookup`, `#confirm`, `#answers` and `#done`.

  In `rsvp.css`, give the name row the same layout as `.code-row`; on phones its button is full width.

- [ ] **Step 4: Run the tests**

  Run `reset_test_guests.sql`, then the suite.
  Expected: every check PASSES and the run exits 0. Look at the 390 px screenshots.

- [ ] **Step 5: Commit**

  ```bash
  git add rsvp.html rsvp.js rsvp.css tests/rsvp_browser_test.py
  git commit -m "RSVP: find your invitation by name, with code as backup"
  ```

---

### Task 4: Page: details fields, summary, and docs

**Files:**
- Modify: `rsvp.html`, `rsvp.js`, `rsvp.css`, `README.md`
- Modify: `tests/rsvp_browser_test.py`

**Interfaces:**
- Consumes: `submit_rsvp(p_code, p_responses, p_details)` and `get_invite(...).details` from Task 2. The `#answers` form comes from Task 3.
- Produces the `#answers` details section, after `#event-list` and before the send button:
  - **How can we reach you?** `#phone` (`type=tel`) and `#email` (`type=email`).
  - **Your trip.** `#arrive` and `#leave`, both `type=date` with `min=2027-10-01 max=2027-10-31`.
  - **Shirt sizes.** `#shirts`, hidden until any event is accepted, holding:
    - `#shirt-size`, a `select` whose first option is `Choose a size` (empty value), followed by the 7 sizes;
    - `#plus-shirt-wrap`, holding `#plus-shirt-size`, shown only when a plus-one box is ticked on an accepted event.
  - **Song.** `#fun-label`, whose text comes from `const FUN_QUESTION = 'What song will get you on the dance floor?'` at the top of `rsvp.js` (the only place the wording lives), and `#fun-answer` (`maxlength=200`).

- [ ] **Step 1: Add browser checks**

  ```python
  check("contact required blocks sending", status == "Please add a phone number or email so we can reach you.")
  check("bad email blocks sending", status == "Please check your email address.")        # "nope"
  check("bad phone blocks sending", status == "Please check your phone number.")         # "123"
  check("reversed dates block sending", status == "Your leave date is before your arrival date.")
  check("shirt sizes hidden until an event is accepted", ...)
  check("plus-one shirt size appears when a plus one is ticked", ...)
  check("song label is the FUN_QUESTION text", page.text_content("#fun-label") == "What song will get you on the dance floor?")
  check("summary lists trip, sizes and song", all(s in summary_text for s in ["Oct 12", "Oct 14", "M", "L", "Golden"]))
  check("details prefill on return", page.input_value("#email") == "a@b.co" and page.input_value("#shirt-size") == "M")
  # Review Focus 3 and 4, with TEST02 (no plus-one option, seeded with an old-wording answer):
  check("no plus-one guest never sees plus-one shirt size", not page.is_visible("#plus-shirt-wrap"))
  check("old-wording song answer is not prefilled", page.input_value("#fun-answer") == "")
  check("390px: details section has no overflow", overflow <= 0)
  ```

- [ ] **Step 2: Run the tests to see the new checks fail**

  Run `reset_test_guests.sql` and the suite.
  Expected: the new checks FAIL (no `#phone`), and sends fail because the 2-argument `submit_rsvp` no longer exists. The run exits 1.

- [ ] **Step 3: Implement the details in `rsvp.html`, `rsvp.js` and `rsvp.css`**

  In `rsvp.js`:
  - `collectDetails(): { details: object|null, problem: string|null }`. It applies the client-side copy rules from Global Constraints in this order: contact, email, phone, dates. It sends `fun_question: FUN_QUESTION` with every send.
  - `submit()` passes `p_details`. It only sends once both `collectAnswers()` and `collectDetails()` report no problem.
  - `renderEvents()` prefills from `invite.details`. The song is prefilled only if `invite.details.fun_question === FUN_QUESTION`. It wires the `change` listeners that show and hide `#shirts` and `#plus-shirt-wrap`.
  - `showSummary()` appends summary rows labelled `Your trip`, `Shirt size` and `Song`, showing only what was given. Dates use the existing `formatDate` style, e.g. `Oct 12 to Oct 14`.

  In `rsvp.css`:
  - The details section uses `.rsvp-details` blocks with the existing input styles.
  - Two-column rows (phone/email, arrive/leave) stack below 600 px.

- [ ] **Step 4: Run the full test set**

  Run `reset_test_guests.sql`, the three SQL tests, and the browser suite.
  Expected: SQL tests `[{"result":"ok"}]` ×3; browser all checks PASS, exit 0.

- [ ] **Step 5: Update `README.md`**

  In the "RSVPs (Supabase)" section:
  - **Name search:** how it works, and that couples add nicknames and maiden names through `guests.alternate_names`.
  - **Guest details:** the history record.
  - **New views:** a row each for `current_guest_details`, `island_by_day` and `shirt_size_counts` in the views table.
  - **Fun question:** change it via `FUN_QUESTION` in `rsvp.js`.
  - **Rate limit:** 10 misses per 10 minutes.
  - **Tests:** how to run `tests/sql/*.sql` and `tests/rsvp_browser_test.py`.
  - **Before launch:** delete `TEST01` and `TEST02`.

  Also add `tests/` to the Pages table's files list.

- [ ] **Step 6: Commit**

  ```bash
  git add rsvp.html rsvp.js rsvp.css README.md tests/rsvp_browser_test.py
  git commit -m "RSVP: collect contact, trip dates, shirt sizes and a song, with history"
  ```
