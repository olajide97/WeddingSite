# Wedding site

Static wedding website: plain HTML/CSS/JS, no build step, no package manager. It is live on
GitHub Pages (https://olajide97.github.io/WeddingSite/), published from `main` of the
**public** repo `olajide97/WeddingSite`. RSVPs are saved in Supabase (project
`bdyrulaypjeuwcimyjjd`) through three database functions.

## Commands

- Serve locally: `python -m http.server 8000 --bind 127.0.0.1` (repo root), then open http://127.0.0.1:8000
- Browser tests (Playwright for Python and the installed Google Chrome), no database, safe to run:
  - `python tests/travel_budget_test.py http://127.0.0.1:8000`
  - `python tests/music_test.py http://127.0.0.1:8000`
- `tests/rsvp_browser_test.py` and `tests/sql/*.sql` use the **live** database: read `tests/CLAUDE.md` first.

## Rules

- The repo is public: never commit guest names, phone numbers, emails or other guest data.
  Only the test guests TEST01–TEST03 may appear.
- `rsvp.js` holds the Supabase **publishable** key on purpose. Never add the secret / `service_role` key.
- A database change goes in `supabase/setup.sql` and is also applied to the live project (`supabase/CLAUDE.md`).
- Every page loads `music.js`, which can swap pages in place. Page scripts must keep working when
  re-run (`docs/architecture.md`, "Page swaps").
- Work on a branch and push. The owner merges PRs on GitHub, which publishes the site.
- When behaviour the owner relies on changes, update the matching section of `README.md`.

## Style

- No frameworks, libraries or build tools. The only outside code is supabase-js, pinned in `rsvp.js`.
- Colours and fonts come from the variables at the top of `styles.css`. Don't use raw hex values.
- Comments say why, not what. Keep the owner's how-to notes (HTML comments in the pages) accurate.
- Accessibility: every input has a visible label, keyboard focus stays visible, tap targets are at least 44px.

## Where to look

- `README.md`: the owner's manual (pages, editing content, fonts, colours, RSVP setup, reports).
- `docs/architecture.md`: how the pages, scripts, music swaps and the RSVP data flow fit together.
- `docs/development.md`: setup, tests, deploy, known traps.
- `supabase/CLAUDE.md` and `tests/CLAUDE.md`: these load when you work in those folders.
