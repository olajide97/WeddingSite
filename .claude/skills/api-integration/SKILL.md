---
name: api-integration
description: Change how the wedding site talks to Supabase. That covers the RSVP form's calls (find_invite_by_name, get_invite, submit_rsvp), new data fields, error, loading and rate-limit messages, and what the database returns to the browser. Use whenever rsvp.js network code or supabase/setup.sql functions change.
---

# Supabase integration on the wedding site

The site's only API is Supabase. The browser holds a public publishable key and can only
execute three `security definer` functions. Read `ARCHITECTURE.md` ("RSVP data flow"),
`supabase/CLAUDE.md`, and the security rule first.

## Workflow

1. **Decide where the logic lives.**
   - Anything that must hold for every visitor goes in the SQL function: checks, masking,
     limits, dedupe.
   - The page repeats checks only to give friendly messages. Map the database's error text
     to the page's wording in `SERVER_COPY`.
2. **Shape the data.** A new field means:
   1. an `add column if not exists` with a `check` length limit;
   2. a key in `p_details`, trimmed and length-capped in `submit_rsvp`;
   3. the dedupe comparison updated;
   4. `get_invite` updated, unless the field is sensitive. Contact and health fields come back
      as hints or flags only, never in full;
   5. a column added at the end of `current_guest_details`.
3. **Test first.**
   - Add the assertions to the matching `tests/sql/*_test.sql`.
   - Run a copy against the live project inside a `do` block that ends with
     `raise exception 'ALL_PASSED (rolled back)'`, so nothing persists. Watch it fail.
4. **Apply.**
   1. Edit the **last** definition of the function in `setup.sql`.
   2. Compare the live function body with the repo version.
   3. Apply only the changed functions or columns to project `bdyrulaypjeuwcimyjjd`.
   4. Make sure the change works with the page that's live now: ship database changes first,
      so the old page keeps working.
5. **Page side.**
   - Calls go through `db.rpc(...)`.
   - Disable the form's buttons while waiting (`busy()`), show progress in `#status`, and handle
     `rate_limited` with its fixed message.
   - Treat `null` / `-1` as "not found".
   - Log raw errors with `console.error`, never on the page.
   - No automatic retries.

## Quality standards

- The publishable key stays the only key. There is no table access from the browser.
- Every new field is length-limited in both the HTML (`maxlength`) and the SQL `check`.
- Nothing sensitive is returned to a visitor who only knows a name.

## Validation

- The rolled-back SQL test returns `ALL_PASSED (rolled back)`. Afterwards, no `ZZT%` guests are
  left, and `has_table_privilege('anon', ...)` is still false for the views.
- `python tests/run_browser_tests.py` passes, and the RSVP page loads with no script errors.
- `tests/rsvp_browser_test.py` writes to the live database: run it only with the owner's
  go-ahead, after `reset_test_guests.sql`.
