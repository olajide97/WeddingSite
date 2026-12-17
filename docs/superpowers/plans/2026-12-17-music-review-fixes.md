# Background Music Review Fixes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the two music-review findings (RSVP page unstyled after an in-place swap; player covering content on phones), then land the dietary question and the background music as two separate commits.

**Architecture:** `music.js` swaps page content in place while the YouTube player is on. The swap currently copies only `<body>`; it will also sync the stylesheet `<link>`s from the new page's `<head>`, and wait for new ones to load before swapping. A CSS rule gives the footer extra bottom padding while the player box exists, so the page can scroll clear of it.

**Tech Stack:** Static HTML/CSS/JS (no build). Playwright for Python, using the installed Chrome, for browser tests. Served with `python -m http.server 8000 --bind 127.0.0.1`.

**Spec:** No separate spec document. This plan implements the user's request "fix the RSVP styling and phone overlap, then commit separately", using findings 1 and 2 of the code review of the uncommitted work on `feature/background-music` (base 46ee138).

## Global Constraints

- Branch: `feature/background-music`. Do not push, and do not touch the live Supabase database.
- Commit messages carry no Co-Authored-By or "Generated with" lines.
- No guest names in any committed file (the repo is public).
- If music is never started, links must still do normal page loads.
- The YouTube player stays visible and at least 200x200px.
- Tests follow the repo pattern: `python tests/<name>_test.py http://127.0.0.1:8000`. A test prints `PASS`/`FAIL` lines, ends with `N/N passed`, and exits non-zero on any failure (see `tests/travel_budget_test.py`).
- Tests launch Chrome with `--host-resolver-rules=MAP wedding-test.example 127.0.0.1` and browse `http://wedding-test.example:8000`. YouTube blocks label music embeds on localhost. The tests only need the iframe to exist, not to play.

## Review Focus

1. Arriving at RSVP from Home with music on: the form must look the same as on a fresh load (rsvp.css applied). Task 2 test.
2. Leaving RSVP for another page: rsvp.css must not stay behind, and Home's Montserrat font link must not leak onto inner pages. Task 2 test: the head stylesheet set equals the target page's set.
3. Phone at 390x844 with music on, scrolled to the bottom: the footer text must end above the player box. Task 3 test.
4. The same check with only the button showing (music off, box still present). Task 3 test.
5. Back button after the swaps: the stylesheets follow the page you return to. Task 2 test (go_back step).

---

### Task 1: Commit the dietary question on its own

**Files (stage only the dietary hunks):**
- `README.md`, `supabase/setup.sql`, `tests/sql/guest_details_test.sql`: whole-file diffs, all dietary.
- `rsvp.html`: only the `#dietary` block. Leave the `music.js` `<script>` line unstaged.
- `rsvp.js`: only the `fillDetails` / `collectDetails` / `showSummary` dietary lines. Leave the `lookupForm.isConnected` guard unstaged.

- [ ] **Step 1: Stage the partial files with filtered patches** (interactive `git add -p` is unavailable). Run `git diff -U0 rsvp.html` and `git diff -U0 rsvp.js` into scratch files, delete the music hunks, then `git apply --cached --unidiff-zero <patch>`. Stage the three whole files with `git add`.
- [ ] **Step 2: Verify the split.**
  Run: `git diff --cached --stat` and `git diff --stat`.
  Expected: staged = README.md, rsvp.html, rsvp.js, supabase/setup.sql, tests/sql/guest_details_test.sql. Unstaged = one-line script additions in the 6 pages, styles.css, and the rsvp.js guard. `git diff --cached | grep -c music` prints 0.
- [ ] **Step 3: Commit.** Message: `Ask for dietary needs and allergies on the RSVP`.

### Task 2: Swap the page's stylesheets along with its body

**Files:**
- Modify: `music.js`, function `go(href, push)`
- Create: `tests/music_test.py`

**Interfaces:**
- Produces: `tests/music_test.py` with helpers `launch(p)` (returns a browser using the Chrome args above) and `check(name, ok, detail="")`. Task 3 adds its checks to this file.

- [ ] **Step 1: Write the failing test** `tests/music_test.py`. It starts at `index.html`, clicks `.music button`, waits for `.music iframe`, and marks the iframe (`dataset.mark='same'`). It then checks:
  - `no music, normal load`: in a fresh page, clicking FAQs gives `performance.getEntriesByType('navigation').length == 1` and no `.music iframe`.
  - `Home->RSVP rsvp.css applied`: after clicking the RSVP nav link, `getComputedStyle(document.querySelector('.rsvp')).textAlign == 'left'`.
  - `RSVP head stylesheets match`: the sorted hrefs of `document.head` `link[rel=stylesheet]` equal those of `rsvp.html` fetched and parsed in-page.
  - `RSVP->Details stylesheets match`: the same comparison against `details.html` (so rsvp.css and Montserrat are gone).
  - `back restores RSVP styles`: after `go_back()`, the `.rsvp` textAlign is `left` again.
  - `player kept`: the iframe still has `dataset.mark == 'same'`, and there is exactly one `.music`.
  - `no page errors`.
- [ ] **Step 2: Run it to verify it fails.**
  Run: `python tests/music_test.py http://127.0.0.1:8000`, with the server running.
  Expected: `FAIL Home->RSVP rsvp.css applied` and `FAIL RSVP head stylesheets match`. Exit 1.
- [ ] **Step 3: Implement in `go()`, after parsing and before the body swap.** Compare `doc.head`'s `link[rel=stylesheet]` hrefs with `document.head`'s:
  - For each href the page doesn't have yet: append a new `<link>` to `document.head` and await its `load` (or `error`) event.
  - Then do the body swap.
  - Then remove the links whose href isn't in the new page.
  - Compare resolved `.href` values, not attributes.
- [ ] **Step 4: Run the test to verify it passes.**
  Run: `python tests/music_test.py http://127.0.0.1:8000`
  Expected: all PASS, `N/N passed`, exit 0.
- [ ] **Step 5: Regression check.** Run `python tests/travel_budget_test.py http://127.0.0.1:8000`. Expected: all PASS.

### Task 3: Keep the footer clear of the player on phones

**Files:**
- Modify: `styles.css`, the `.music` block at the end
- Modify: `tests/music_test.py`

- [ ] **Step 1: Add the failing checks** to `tests/music_test.py`. Use viewport 390x844 on `rsvp.html` scrolled to the bottom, and let `gap = .music.getBoundingClientRect().top - footer's last <p>.getBoundingClientRect().bottom`.
  - `phone, button only: footer clear`: `gap >= 0`.
  - `phone, player on: footer clear`: `gap >= 0`.
- [ ] **Step 2: Run it.** Expected: `FAIL phone, player on: footer clear`. Exit 1.
- [ ] **Step 3: Implement.** Add these two rules after the `.music` rules. The values come from the box geometry: a 12px offset + 44px button = 56px; + 6px gap + 200px player = 262px.
  - `body:has(.music) footer{padding-bottom:68px}`
  - `body:has(.music iframe) footer{padding-bottom:280px}`

  The existing footer padding is 48px (`styles.css:333`).
- [ ] **Step 4: Run it.** Expected: all PASS, exit 0. Take a 390x844 screenshot of the bottom of rsvp.html with the player on, and look at it.

### Task 4: Commit the background music

- [ ] **Step 0: Document.** Add a short README entry saying the song is set by `VIDEO` and `start=` in `music.js`, and that label music won't play when the site is opened from localhost/127.0.0.1. Add `tests/music_test.py` to the README's test list, next to `travel_budget_test.py`.
- [ ] **Step 1: Stage** `music.js`, `styles.css`, `rsvp.js`, `README.md`, `tests/music_test.py`, this plan, `index.html`, `details.html`, `travel.html`, `faqs.html`, `rsvp.html` and `story.html`.
- [ ] **Step 2: Verify.** Run `git status --short`. Expected: clean working tree.
- [ ] **Step 3: Commit.** Message: `Play background music that keeps going across pages`.
