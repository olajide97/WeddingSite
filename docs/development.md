# Development

## Setup

- Python 3, for the local server and the browser tests.
- Playwright for Python (`pip install -r tests/requirements.txt`) and Google Chrome installed on the
  machine. The tests launch `channel='chrome'`, so `playwright install` isn't needed.
- Supabase access (the dashboard's SQL Editor, or the Supabase MCP) is needed only for database work.

## Run locally

```
python -m http.server 8000 --bind 127.0.0.1
```

Then open http://127.0.0.1:8000. The RSVP form talks to the live Supabase project even
when you run the site locally.

## Tests

| Test | Command | Touches live DB | Notes |
|------|---------|-----------------|-------|
| Travel budget | `python tests/travel_budget_test.py http://127.0.0.1:8000` | No | |
| Background music | `python tests/music_test.py http://127.0.0.1:8000` | No | Maps `wedding-test.example` to 127.0.0.1 |
| RSVP page | `python tests/rsvp_browser_test.py http://127.0.0.1:8000 <screenshot dir>` | **Yes**: run `tests/sql/reset_test_guests.sql` first | Its last check uses up this machine's lookups |
| Database | each `tests/sql/*.sql`, whole file, in the SQL Editor | **Yes**: changes are undone at the end | Each returns `result = ok` |

Each browser test needs the local server running, prints `N/N passed`, and exits non-zero
on any failure. `python tests/run_browser_tests.py` starts the server, runs the two tests
that don't touch the database, and stops the server. Install the pinned Playwright with
`pip install -r tests/requirements.txt`. See `tests/CLAUDE.md` for the traps.

## Deploy

GitHub Pages publishes `main` of `olajide97/WeddingSite` to
https://olajide97.github.io/WeddingSite/. `.nojekyll` makes Pages serve the files as they
are, with no Jekyll processing.

1. Branch, commit, then `git push -u origin <branch>`.
2. Open the PR at `https://github.com/olajide97/WeddingSite/compare/main...<branch>?expand=1`.
   The `gh` CLI isn't installed on this machine.
3. The owner merges it, and Pages publishes `main`.

Database changes don't deploy with the site. Apply them separately (`supabase/CLAUDE.md`).

## When something goes wrong

See `docs/troubleshooting.md`.
