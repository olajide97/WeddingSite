# RSVP Name-Only Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Guests find their invitation by name only. The couple can see any names that would lock a guest out, and a send to a deleted guest shows a message instead of crashing.

**Architecture:** The database is unchanged except for one new reporting view. `find_invite_by_name` still returns the guest's code to the page, and the page still calls `get_invite(code)` and `submit_rsvp(code, …)` with it. The code is now internal and never typed or shown. All code-entry UI and `?code=` link handling come out of the page.

**Tech Stack:** Plain HTML/CSS/JS (ES module, supabase-js 2.120.0 from CDN), Supabase Postgres, Playwright for Python (browser test), SQL `do $$ … assert … $$` tests.

**Spec:** the 2026-12-15 repo audit, findings 1–3 (this conversation). The decisions are copied below under Global Constraints.

## Global Constraints

- Name search is the only way in. No code box, no "Have a code?" link, no `?code=` link handling.
- `get_invite(p_code)`, `submit_rsvp(p_code, p_responses, p_details)` and `find_invite_by_name(p_name)` keep their signatures. No migration to the existing functions.
- Not-found copy: `We couldn't find that name. Try it exactly as it is on your invitation.`
- Rate-limited copy: `Too many tries. Please wait a few minutes and try again.`
- Generic send failure copy (unchanged): `Your RSVP did not go through. Please try again.`
- New view `public.duplicate_guest_names` (columns `name text`, `guest_ids bigint[]`, `guests text[]`), `security_invoker = true`, revoked from `anon, authenticated`.
- No attribution lines in commits.

## Review Focus

1. A guest whose row is deleted while their form is open presses Send. They expect the generic failure message, with no script error and no stuck "Sending…" status (Task 1 test).
2. A guest's `alternate_names` entry equals another guest's `full_name`. Neither can be found, so the view must list it (Task 2 test).
3. An old invite link `rsvp.html?code=TEST01` is opened. The guest expects the plain name search, not a broken or half-filled page (Task 1 test).
4. Two guests whose names differ only by case, accent or hyphen (`José García-Lopez` and `Jose Garcia Lopez`) count as the same name (Task 2 test).
5. A guest confirms "Yes, that's me", but `get_invite` returns null because the guest was deleted between steps. They expect the not-found copy, not "couldn't find that code" (Task 1, covered by the copy change; no test, since this needs a mid-flow delete).

---

### Task 1: Name-only page, and the send crash fix

**Files:**
- Modify: `rsvp.html` (lines 41–56: intro copy, show-code link, `#code-row`)
- Modify: `rsvp.js` (copy at 42–43; `lookup()` not-found copy at ~123; crash at 373; `showCodeRow` 180–183; submit wiring 434–441; `?code=` block 457–463; `restart`/`confirm-no` handler clearing `#code`)
- Modify: `rsvp.css` (lines 25–36, 100: drop `.code-row`, `.code-section` rules)
- Modify: `README.md` (pages table row 27, RSVP section 101–115, test notes)
- Test: `tests/rsvp_browser_test.py`

**Interfaces:**
- Consumes: none.
- Produces: `open_invite(page, name="Test Guest")` in the browser test opens the answers form through the name flow (fill `#name`, submit, click `[data-action=confirm-yes]`, wait for `#answers:not([hidden]) .rsvp-event`).

- [ ] **Step 1: Update the browser test to the name-only behavior**

Make these changes in `tests/rsvp_browser_test.py`:
- Set `NOT_FOUND` and `RATE_LIMITED` to the Global Constraints copy.
- Change `open_invite(page, name="Test Guest")` to the name flow. The TEST02 call becomes `open_invite(page, "Second Tester")`.
- Delete lines 52–59, the code-row and wrong-code checks. Replace them with:
  ```python
  check("no code entry on the page",
        page.locator("#code, #show-code, #code-row").count() == 0)
  page.goto(f"{BASE}/rsvp.html?code=TEST01")
  page.wait_for_load_state("networkidle")
  check("?code= link shows the plain name search",
        page.is_visible("#name") and not page.is_visible("#answers"))
  ```
- Add the crash check after "returning guest can send with contact boxes blank":
  ```python
  open_invite(page)
  page.route("**/rest/v1/rpc/submit_rsvp", lambda r: r.fulfill(
      status=200, content_type="application/json", body="-1"))
  before = len(errors)
  page.click("#answers button[type=submit]")
  status = wait_status(page, "did not go through")
  check("send to a deleted guest shows the failure message, no script error",
        status == "Your RSVP did not go through. Please try again." and len(errors) == before,
        f"{status} {errors[before:]}")
  page.unroute("**/rest/v1/rpc/submit_rsvp")
  ```
- Delete the 390px code-row checks (lines 234–236 and 239). Keep the `overflow` check at 237–238. Replace `m.goto(...?code=TEST01)` plus its wait with `open_invite(m)`.
- In the rate-limit loop, replace the `?code=NOPE{i:02d}` lookups with name misses. Go to `rsvp.html`, fill `#name` with `f"Nobody Number {i:02d}"`, submit, and keep the same wait. Then look up `Test Guest` by name and check `status == RATE_LIMITED` ("rate-limited name lookup shows wait message").

- [ ] **Step 2: Run it to make sure it fails**

Run `tests/sql/reset_test_guests.sql` in Supabase. Then run `python -m http.server 8000 --bind 127.0.0.1` and `python tests/rsvp_browser_test.py http://127.0.0.1:8000 <shots>`.
Expected: FAIL on "no code entry on the page", "?code= link shows the plain name search", "send to a deleted guest…" (status stays `Sending your RSVP…`, with a `TypeError` in errors), and the two copy checks.

- [ ] **Step 3: Implement in `rsvp.html`, `rsvp.js`, `rsvp.css`**

- `rsvp.html`: delete the `#show-code` paragraph and the `#code-row` div. Keep the `data-find="name"` button, which is now the form's only submit button.
- `rsvp.js`:
  - Change `SERVER_COPY[error.message]` to `SERVER_COPY[error?.message]`.
  - Set `NOT_FOUND` and `RATE_LIMITED` to the new copy.
  - In `lookup()`, the `!data` branch uses `NOT_FOUND` and calls `show(lookupForm)`.
  - Delete `showCodeRow`, the `#show-code` listener and the `linkCode` block.
  - The lookup form's submit handler becomes `findByName($('name').value)`.
  - Drop `$('code').value = ''` from the restart handler.
  - Update the header comment so it no longer lists code entry.
- `rsvp.css`: remove `.code-row` and `.code-section` from the rules at 25–36 and from the 600px rule at 100. Keep the `.name-row` rules.

- [ ] **Step 4: Run the test and make sure it passes**

Run the reset script, then the same command as Step 2.
Expected: `N/N passed`, exit 0.

- [ ] **Step 5: Update `README.md`**

- Pages table: "Find your invitation by full name, answer each event, …".
- RSVP section: remove "or use the code on their invitation instead" and the `rsvp.html?code=` sentence.
- In **Name search**, replace "so those guests use their code" with "so check the `duplicate_guest_names` view before launch (see Setup)".
- Setup step 3 becomes "open `/rsvp.html` and search for *Test Guest*".

- [ ] **Step 6: Commit**

```bash
git add rsvp.html rsvp.js rsvp.css README.md tests/rsvp_browser_test.py
git commit -m "RSVP: find your invitation by name only; fix crash when sending to a deleted guest"
```

### Task 2: `duplicate_guest_names` view

**Files:**
- Modify: `supabase/setup.sql` (append after the planning views, before the TEST02 insert at line 810)
- Modify: `README.md` (views table; Setup gets a "before launch" step)
- Test: `tests/sql/name_search_test.sql`

**Interfaces:**
- Consumes: `private.normalize_name(text) -> text` (existing, `setup.sql:335`).
- Produces: view `public.duplicate_guest_names(name text, guest_ids bigint[], guests text[])`. There is one row per normalized name that belongs to more than one guest, counting `full_name` and every `alternate_names` entry. `guests` holds those guests' `full_name`s, sorted.

- [ ] **Step 1: Write the failing test**

In `tests/sql/name_search_test.sql`, after the name assertions (after line 24, `'no partial matches'`), so they still run against unique names:
- Insert `('Jose Garcia Lopez', 'ZZT006', '{}')` and `('Robert Smith', 'ZZT007', '{}')`. ZZT007's full name clashes with Bob Smith's alternate name.
- Add these assertions:
  - `(select guests from public.duplicate_guest_names where name = 'jose garcia lopez') = '{"Jose Garcia Lopez","José García-Lopez"}'`, labeled `'accent/hyphen variants are duplicates'`
  - `(select guests from public.duplicate_guest_names where name = 'robert smith') = '{"Bob Smith","Robert Smith"}'`, labeled `'alternate name clashing with a full name'`
  - `(select array_length(guest_ids,1) from public.duplicate_guest_names where name = 'sam twin') = 2`, labeled `'same full name'`
  - `not exists (select 1 from public.duplicate_guest_names where name = 'dara obrien')`, labeled `'unique names not listed'`
- The cleanup `like 'ZZT00%'` already covers ZZT006–007.

- [ ] **Step 2: Run it to make sure it fails**

Run the whole file in the Supabase SQL Editor.
Expected: ERROR `relation "public.duplicate_guest_names" does not exist`.

- [ ] **Step 3: Add the view to `supabase/setup.sql`**

`create or replace view public.duplicate_guest_names with (security_invoker = true)`. Build it as a `union` of (`id`, `private.normalize_name(full_name)`) and (`id`, `private.normalize_name(unnest(alternate_names))`) from `public.guests`. Group by name `having count(distinct id) > 1`. Select `array_agg(distinct id)` and the guests' `full_name`s sorted (join back to `public.guests`). Then `revoke all … from anon, authenticated`. Add a one-line comment: guests in a row can't find themselves by name; change a `full_name` or alternate name until the view is empty.

- [ ] **Step 4: Apply and run the test**

Run the new view block in the SQL Editor, then the whole `name_search_test.sql`.
Expected: `result = ok`.

- [ ] **Step 5: Update `README.md`**

- Add a views table row: `duplicate_guest_names | Names that match more than one guest. Those guests can't find themselves; make each name unique until this is empty`.
- Add Setup step 4, before the delete-test-guests step: "Check `duplicate_guest_names` is empty after adding guests."

- [ ] **Step 6: Commit**

```bash
git add supabase/setup.sql tests/sql/name_search_test.sql README.md
git commit -m "RSVP: add duplicate_guest_names view so no guest is locked out of name search"
```
