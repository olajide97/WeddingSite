---
paths:
  - "**/*.js"
---

# JavaScript on this site

- Plain browser JavaScript, with no libraries, bundler or Node. The one exception is supabase-js,
  imported in `rsvp.js` at a pinned version. Load new scripts with `<script type="module">`.
- **Must be safe to run again.** While music plays, `music.js` re-runs a page's scripts as fresh
  modules on every visit (`ARCHITECTURE.md`, "Page swaps"):
  - Do top-level setup directly. Never wait for `DOMContentLoaded` or `load`.
  - Listeners on `document` or `window`, and timers, outlive the page. Return early when the
    page's own element is gone (`if (!form.isConnected) return;`), or clear the old timer first.
  - Don't rely on globals that another page's script set.
- Values the owner edits go as named constants at the top of the file, with a comment.
  Examples: `budget.js` rates, `FUN_QUESTION` in `rsvp.js`, `VIDEO` in `music.js`.
- Put text from the database or from guests on the page with `textContent`, or the `el()`
  helper in `rsvp.js`. Never with `innerHTML`.
- Dates:
  - Parse `YYYY-MM-DD` as a local date, like `shortDate` in `rsvp.js`.
  - A moment in time needs an explicit offset. Puerto Rico is `-04:00` all year.
- Every behaviour change gets a check in a Playwright test under `tests/`. Then run
  `python tests/run_browser_tests.py`.
