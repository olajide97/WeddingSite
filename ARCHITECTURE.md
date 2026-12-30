# Architecture

Six standalone HTML pages share one stylesheet. There's no templating: each page has its own
copy of the `<head>`, the tab bar and the footer. Changing the tab bar (for example showing
"Our Story") means editing all six pages; see the README.

## Pages and layouts

| Page | Layout | Page-specific code |
|------|--------|--------------------|
| `index.html` | `<header class="cover">`: full-screen photo, tabs inside it | Inline countdown script |
| `details.html`, `travel.html`, `faqs.html`, `rsvp.html`, `story.html` | `<body class="inner">` with a `<header class="pagehead">` band | `travel.html`: `budget.js`. `rsvp.html`: `rsvp.css` and `rsvp.js` |

- The tabs (`<nav class="cover-nav">`) sit in each page's header and scroll away with it.
- `story.html` is finished but not linked: its tab is commented out on every page.
- Details' day dropdowns are switched off by the `closed` class on `.events` (see the comment in `details.html`).

## Styles and fonts

- `styles.css` is shared by every page. Colour and font variables are at the top.
  `html{scroll-behavior:smooth}` is set there.
- `rsvp.css` is linked only from `rsvp.html`.
- Google Fonts are linked per page. `index.html` also loads Montserrat (the home body text);
  the inner pages don't.
- `fonts/Splatink.otf` is self-hosted. `index.html` preloads it, and it uses `font-display:block`.

## Scripts

| Script | Loaded by | Kind | Notes |
|--------|-----------|------|-------|
| inline countdown | `index.html` | classic inline | Target `2027-10-13T15:00:00-04:00` (Puerto Rico time) |
| `budget.js` | `travel.html` | classic | All estimates are constants at the top. Recalculates on `change` of `#budget` |
| `rsvp.js` | `rsvp.html` | ES module | Imports supabase-js `2.120.0` from jsdelivr (slow on first load) |
| `music.js` | every page | ES module | Background music and page swaps (below) |

## Page swaps (`music.js`)

Tapping "Click for a surprise" adds a visible 200x200 YouTube iframe (video id `VIDEO`, `start=40`,
looped) inside `.music`. While that iframe exists, `music.js` intercepts clicks on same-origin
links whose path ends in `.html` or `/`. It ignores modifier keys, `target=`, and `#anchors` on
the current page. For each intercepted click it:

1. fetches the page and parses it with `DOMParser`. If the fetch fails, it does a normal page load instead;
2. adds the new page's `<link rel=stylesheet>`s to `<head>` and waits for them to load;
3. `pushState`s the new address, then removes stylesheets the new page doesn't use;
4. replaces everything in `<body>` except `.music`, and copies over `<title>` and the body class;
5. re-creates each `<script>` as `type="module"`. External scripts get `?v=<time>` so they run
   again. Extra copies of `music.js` are dropped;
6. jumps instantly to the top (or to the `#hash`) and focuses the `<h1>`.

Back and Forward (`popstate`) swap the same way. "Stop music" removes the iframe, and links
load pages normally again.

**What this means for page scripts:**
- Top-level code runs again on every visit, in a fresh module scope. Don't rely on
  `DOMContentLoaded` or `load`, because they've already fired.
- Listeners on `document` or `window`, and timers, stay alive after you leave the page.
  Guard them: `rsvp.js` returns early from its document click handler when
  `!lookupForm.isConnected`. The home countdown's `setInterval` is not cleared, so it piles up.
- A slow module (such as `rsvp.js` waiting for the CDN) can finish after the guest has left
  the page. Its top-level lookups then find `null`.
- Per-page CSS must be a `<link rel=stylesheet>` in `<head>`. An inline `<style>` in `<head>`
  would not be carried over.

## RSVP data flow

```
name typed ─► find_invite_by_name(name) ─► {name, code} for exactly one guest, else null
"Yes, that's me" ─► get_invite(code) ─► events + current answers + details (phone/email as hints, dietary as has_dietary)
Send ─► submit_rsvp(code, responses, details) ─► rows added (0..n), or -1 for an unknown code
```

- The browser uses the publishable key and can only execute these three functions. It
  can't read any table or view.
- Lookups that miss count per visitor (`private.lookup_misses`). After 10 misses in 10 minutes,
  all three functions raise `rate_limited`.
- `rsvp.js` checks the same rules as `submit_rsvp`: at least one contact, an email containing
  `@`, a phone with at least 7 digits, trip dates in October 2027 and in order. `SERVER_COPY`
  maps the database's error messages to the same wording the page uses.
- Rows are only ever added, never updated: the newest `rsvps` row per guest and event, and
  the newest `guest_details` row per guest, are the current answers. A send that changes
  nothing adds nothing.
- Event names and dates come from the `events` table, not the HTML.
