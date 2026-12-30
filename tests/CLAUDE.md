# tests/

Commands and what each test touches: see the table in `docs/development.md`. Serve the repo first:
`python -m http.server 8000 --bind 127.0.0.1`.

- **Live database:** `rsvp_browser_test.py` and every `sql/*.sql` run against the live Supabase
  project. Don't run them without the owner's go-ahead.
  - `reset_test_guests.sql` (re)creates TEST01–TEST03 in a known state, and clears **every**
    visitor's lookup misses, which also resets real guests' "too many tries" wait.
  - `rsvp_browser_test.py` saves answers for those test guests, and its last check uses up
    this machine's name lookups for 10 minutes.
  - Each `sql/*_test.sql` file runs in one `do` block: it adds temporary `ZZT…` guests, deletes
    them at the end, and on a failed check raises an error, which undoes everything.
- **Browser tests** follow one pattern (copy `travel_budget_test.py` for a new one):
  - take the base URL as `argv[1]`;
  - launch `channel='chrome'`;
  - collect `check(name, ok, detail)` results;
  - print `PASS`/`FAIL` lines and `N/N passed`;
  - exit 1 on any failure.

  A new test that doesn't touch the database also goes into `TESTS` in `run_browser_tests.py`.
- `music_test.py` launches Chrome with `--host-resolver-rules=MAP wedding-test.example 127.0.0.1`
  and browses `http://wedding-test.example:<port>`, because YouTube refuses label music on localhost.
- After an in-place swap, wait for real readiness, not a fixed sleep:
  - for the RSVP page, `#fun-label` has text;
  - for the travel page, `#b-total` starts with `$`.
- Scroll with `behavior:'instant'` before measuring positions. The site uses smooth scrolling.
- No real guest names in fixtures. The repo is public.
