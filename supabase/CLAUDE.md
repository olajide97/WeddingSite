# supabase/

`setup.sql` is the whole database: tables, security rules, functions, views and seed rows.
It is written so you can run it again safely (`if not exists`, `create or replace`,
`on conflict do nothing`).

- **Later definitions replace earlier ones.** The file grew in layers. The functions that are
  live are the **last** definition of each:
  - `get_invite` is defined three times. Only the last one (dietary and details) is live.
  - `submit_rsvp(text, jsonb, jsonb)` replaces the dropped `submit_rsvp(text, jsonb)`.

  When editing a function, change its last definition. When copying one out to apply
  live, take the last one.
- **Changing the schema:**
  1. Edit `setup.sql`, keeping it safe to re-run. Add columns with `add column if not exists`.
     A view can only gain new columns at the end.
  2. Apply the same SQL to the live project, `bdyrulaypjeuwcimyjjd`.
  3. Before replacing a live function, compare its current body with the repo version.
  4. Check the change in a transaction that ends in an error, so everything is undone and no
     test data is left behind.
  5. Update `README.md` and `docs/architecture.md` if the behaviour changed.
- **Security rules:**
  - `anon` and `authenticated` can only `execute` `find_invite_by_name`, `get_invite` and `submit_rsvp`.
  - Those three functions are `security definer` with `set search_path = ''`.
  - Helpers and the rate-limit table live in the `private` schema, with all access revoked.
  - Every table has row level security on, and every view is `security_invoker = true` with
    access revoked from `anon` and `authenticated`.
  - Keep all of this when you add anything.
- **Guest data is private:** `get_invite` must never return a saved phone or email in full
  (only hints), and never the dietary text (only `has_dietary`). In `submit_rsvp`, a blank phone,
  email or dietary box keeps the saved value. The page can be opened by anyone who knows a guest's name.
- Only the test guests TEST01–TEST03 belong in this file. Real guests are added in the dashboard.
- Tests that cover each area are in `tests/sql/`:
  - `security_test.sql`: grants
  - `name_search_test.sql`
  - `rate_limit_hardening_test.sql`
  - `contact_masking_test.sql`
  - `guest_details_test.sql`
