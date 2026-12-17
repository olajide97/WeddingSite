---
title: Our Wedding
emoji: 💍
colorFrom: pink
colorTo: yellow
sdk: static
app_file: index.html
pinned: false
---

# Our Wedding Site

A multi-page static wedding website served by a Hugging Face **static Space**
(`sdk: static` serves `index.html` at the root; other `.html` files are reachable
by their path, e.g. `/details.html`). No build step — it's plain HTML/CSS/JS.

Personalized for **The Oloruntimilehins · October 13, 2027 · San Juan, Puerto Rico**.

## Pages

| File | Tab | Notes |
|------|-----|-------|
| `index.html` | **Home** | Full-screen photo cover with the tabs across the top, then welcome + live countdown. |
| `details.html` | **Details** | One colored dropdown tab per day (photo spot, timeline of the day, outfit inspiration), then an RSVP button. The dropdowns are switched off for now (the `closed` class in `details.html` says how to turn them back on). |
| `travel.html` | **Travel** | Flights (SJU), where to stay, with the room block rates, a travel budget with a calculator, and a link to ideas for things to do. |
| `faqs.html` | **FAQs** | Expandable Q&A. |
| `rsvp.html` | **RSVP** | Find your invitation by full name, answer each event, add contact, trip dates, shirt sizes, dietary needs and a song. Saves to Supabase. |
| `story.html` | *(hidden)* | "Our Story" — built but **not linked in the nav yet**. |
| `styles.css` | — | Shared styles for every page. |
| `rsvp.css` | — | Styles for the RSVP form (loaded only by `rsvp.html`). |
| `rsvp.js` | — | RSVP form logic; talks to Supabase. Project URL and publishable key at the top. |
| `music.js` | — | Background music on every page; see [Background music](#background-music). |
| `budget.js` | — | Travel page budget calculator. All its estimates (room rates, airfare, daily spending) are at the top. |
| `supabase/setup.sql` | — | Database setup for the RSVPs (tables, security, functions, views); safe to re-run. |
| `tests/` | — | Checks for the RSVP database (`tests/sql/`), the RSVP page (`rsvp_browser_test.py`), the travel budget calculator (`travel_budget_test.py`) and the background music (`music_test.py`). Not used by the site. |
| `images/cover.jpg` | — | Home page cover photo (resized to 2400px wide, ~1.1 MB). |
| `images/room-*.jpg` | — | The two room-block rooms on the Travel page, taken from the hotel's group quote. |
| `fonts/Splatink.otf` | — | Script font for the names on the home cover and the page names on the other pages. |

## Home page cover

- **Photo:** `images/cover.jpg`, full screen, with a light dark tint so the text reads.
- **Tabs:** HOME | DETAILS | TRAVEL | FAQS | RSVP — spaced capitals in Jost across the
  top of the photo, divided by thin bars; an orange underline slides in on hover.
  On the home page the tabs live inside the cover (`<nav class="cover-nav">`); every
  other page keeps the regular sticky menu bar.
- **Names:** "THE" over "Oloruntimilehins" in **Splatink**, in Vanilla Custard.
- **Date line:** "OCTOBER 13, 2027 • SAN JUAN, PUERTO RICO" in spaced Jost capitals.
- To change the photo, replace `images/cover.jpg` (keep the name). If the names sit
  over the couple in a new photo, adjust `padding:max(20vh,130px)` on `.cover` in
  `styles.css` (smaller = higher).

## Other pages

Details, Travel, FAQs, RSVP (and the hidden Our Story) share one layout (`<body class="inner">`):

- **Header band:** the bottom of `images/cover.jpg`, the deck and its reflection in the
  pond, with the same tabs as the home cover (the current page is underlined in orange),
  the page name in **Splatink**, and one line under it in italic Cormorant.
- **Body:** one reading column on the custard background, in Cormorant Garamond.
- **Details:** one solid colored tab per day (Rose, Orange, Tomato, Olive), then an RSVP button.
  - **Tab:** picture spot, weekday and event, date, "+". Click to open (switched off for now,
    see `closed` in `details.html`). Each day's picture is in `images/events/` and sits in that
    day's `<span class="thumb">` as `<img class="sketch" src="images/events/NAME.jpg" alt="...">`.
    `class="sketch"` makes a white background take the tab's color, for drawings; leave it off
    for real photos. An empty spot shows a dashed square.
  - **Inside each tab:** time and venue (placeholders have class `tba`; remove it once real),
    description, **Timeline of the day** (one `<li>` per moment; replace "Time to come"), and
    **Outfit inspiration** (put photos in `images/inspo/` and add `<img>`s inside that day's
    `<div class="inspo"></div>`; the "coming soon" line hides itself once a photo is in).
- **Travel:** the facts as a two-column list (Fly into, Passports, Where to stay).
- **RSVP:** the name-search form described in [RSVPs (Supabase)](#rsvps-supabase).

## Background music

Every page has a "Play our song" button in the bottom-right corner. It opens a small YouTube
player (YouTube requires it to stay visible and at least 200x200). While the song plays,
links to the site's own pages swap the page in place instead of loading a new one, so the
music keeps going. "Stop music" closes the player, and links then load pages normally.

- **Change the song:** set `VIDEO` (the id after `youtube.com/watch?v=`) at the top of
  `music.js`. `start=40` in the player link starts it 40 seconds in; replays start at 0:00.
- **Testing:** record-label music won't play when the site is opened from `localhost` or
  `127.0.0.1`. Check it on the live site. `tests/music_test.py` maps a test hostname to the
  local server instead.

## Fonts

| Font | Used for | Source |
|------|----------|--------|
| Splatink | Names on the home cover, page names on the other pages | `fonts/Splatink.otf` (self-hosted, preloaded in `index.html`) |
| Jost | Tabs, home date line, small details (times, weekdays), footer on the other pages | Google Fonts |
| Cormorant Garamond | Headings on all pages; body text on the other pages | Google Fonts |
| Montserrat | Body text on the home page | Google Fonts |

Splatink uses `font-display:block` and is preloaded, so the title stays hidden for a
moment while it loads instead of flashing a different font first.

> **License:** Splatink (by Måns Grebäck) is licensed for **personal use only**; a
> commercial license is sold at mansgreback.com. Hosting it on a public Space makes
> the file downloadable — check https://www.mansgreback.com/license if unsure.

## Color palette

All colors are CSS variables at the top of `styles.css`; change them there.

| Name | Hex | Variable | Used for |
|------|-----|----------|----------|
| Blush Rose | `#DC4F7C` | `--rose` | Home section label and divider, countdown numbers, day numbers on Details, link underlines |
| Tomato Jam | `#C42B34` | `--tomato` | Headings and links on the other pages, the wedding-day band, buttons, footer background |
| Vanilla Custard | `#FCE9AB` | `--custard` | Shaded sections, home cover text; a lighter tint (`#FEF7E1`) is the page background |
| Princeton Orange | `#FC8A2D` | `--orange` | Button hover, current-tab and hover underlines, footer top line |
| Olive | `#9E9820` | `--olive` | The fourth day's tab on Details |

Body text uses a deep shade of Tomato Jam (`#4A1A1F`) so paragraphs stay readable.

## RSVPs (Supabase)

Guests type their full name and confirm "Is this you?". Name search is the only way
in: the invite code is used behind the scenes and never typed or shown. Then they
answer **each event separately** (Welcome Party, Wedding Day, Beach Day, Optional activity), add
a plus one per event if allowed, and fill in how to reach them, their trip dates,
shirt sizes, dietary needs or allergies, and the fun question.

**Name search:** the name must match one guest exactly, ignoring case, accents,
punctuation and extra spaces (hyphens, tabs and non-breaking spaces count as spaces), with at least two words
(the database refuses a one-word `full_name`, since nobody could find it). No
partial matches, and if two guests share a name neither is shown, so check the
`duplicate_guest_names` view before launch (see Setup). For nicknames or maiden names, add them to the guest's
`alternate_names` (a list, e.g. `{"Bobby Smith","Robert Smith"}`); the page always
shows the name in `full_name`.

**Too many tries:** after 10 name lookups that find nothing in 10 minutes, the same visitor is asked to wait. Lookups that succeed never count.

**Setup (once):**

1. Create a Supabase project. Open **SQL Editor → New query**, paste
   `supabase/setup.sql`, and run it. This makes the tables, the security rules,
   the functions the site calls, the reporting views, the four events, and two
   test guests, `TEST01` (Test Guest, plus one allowed) and `TEST02` (Second Tester).
2. In Supabase, click **Connect** (or Project Settings → API Keys) and copy the
   project URL and the **publishable** key (or legacy `anon` key) into the top of
   `rsvp.js`. Never use the secret / `service_role` key on the site.
3. Deploy, open `/rsvp.html`, search for *Test Guest*, and try it.
4. After adding guests, check that `duplicate_guest_names` is empty.
5. **Before launch, delete the test guests** (the browser tests' reset script also adds
   `TEST03`, the couple *Pat & Sam Tester*):
   `delete from public.guests where invite_code in ('TEST01', 'TEST02', 'TEST03');`

**Adding guests:** add rows to `guests` in the Table Editor (leave `invite_code`
blank to get a random 6-character code; tick `plus_one_allowed` for anyone who gets
a plus one). Then re-run the "invite every guest to every event" insert at the
bottom of the setup script. To leave someone off an event, delete their row in
`invitations`.

**Couples** share one invitation. Example: `full_name` *Cristi & Jerrel Light*,
`alternate_names` `{"Cristi Light","Jerrel Light"}` so either name finds it,
`partner_name` *Jerrel Light*, and `plus_one_allowed` ticked. The page says
"Hello, Cristi & Jerrel" and has Jerrel ticked and filled in as the plus one
("We're both coming"), so the couple is counted once. The database refuses a couple with
`plus_one_allowed` unticked or the partner missing from `alternate_names`.

**How answers are stored:** every change adds a new row to `rsvps` (nothing is
overwritten), so the newest row per guest and event is the current answer and the
older rows show day-by-day history. Guest details (phone, email, trip dates, shirt
sizes, song) work the same way in `guest_details`: a send that changes anything adds
a row, so the newest row is current and earlier ones are kept. Phone or email is
required on every send, but for a returning guest a blank box keeps what's saved.
Because anyone who knows a guest's name can open their form, the page never gets a
saved phone or email back in full, only a hint (`•••• 1234`, `j•••@example.com`), and
never gets saved dietary needs back at all, only that some are saved (the box says
"Saved. Leave blank to keep it"; a guest with nothing to note any more can type "None").
The full values are in `guest_details` and `current_guest_details`. The website's key can't read any table; it can only call
`find_invite_by_name`, `get_invite` and `submit_rsvp`.

**Changing the fun question:** edit `FUN_QUESTION` at the top of `rsvp.js`. Each
answer is saved with the question it answered, and a returning guest's old answer
only shows in the box if the wording still matches.

**Seeing who's coming** — views to open in the Table Editor, SQL Editor, or Superset:

| View | Shows |
|------|-------|
| `event_headcount` | Per event: invited, attending, plus ones, total headcount, declined, no response |
| `current_rsvps` | Every guest's current answer for each event, with plus-one names |
| `daily_rsvp_activity` | Yes / no / plus-one responses per day per event (Central time) |
| `current_guest_details` | Every guest's newest phone, email, trip dates, shirt sizes, song and dietary needs |
| `island_by_day` | Per day in October 2027: guests and plus ones in Puerto Rico (only guests who gave both dates), with names |
| `shirt_size_counts` | Shirts needed per size, guests and plus ones together |
| `duplicate_guest_names` | Names that match more than one guest. Those guests can't find themselves; make each name unique until this is empty |

**Superset (optional):** the bottom of `setup.sql` has a commented-out block that
creates a read-only `superset_reader` login. Set a password, run it, then add a
PostgreSQL database in Superset using Supabase's **Session pooler** connection
string with that user.

**Tests:**

- Database: run each file in `tests/sql/` (whole file) in the SQL Editor. Each
  returns `result = ok`; a failed check stops with its message and undoes itself.
- Page: run `tests/sql/reset_test_guests.sql`, serve the folder with
  `python -m http.server 8000 --bind 127.0.0.1`, then, with Playwright for Python
  installed, `python tests/rsvp_browser_test.py http://127.0.0.1:8000 <screenshot folder>`.
  It prints `N/N passed`. Its last check uses up this computer's lookups, so run the
  reset script again before using the form.

## Showing the hidden "Our Story" page

`story.html` is complete but intentionally kept out of the navigation. To make it
visible, uncomment the Our Story link in the nav of each page
(`index.html`, `details.html`, `travel.html`, `faqs.html`, `rsvp.html`, and
`story.html` itself):

```html
<!-- <a href="story.html">Our Story</a> -->   ->   <a href="story.html">Our Story</a>
```

## Filling in the placeholders

Items currently reading "To be announced / coming soon" can be edited directly in
the relevant `.html` file — venues/times/dress code and each celebration day in
`details.html`, travel specifics in `travel.html`, and answers in `faqs.html`.
Event names and dates on the RSVP form come from the `events` table in Supabase,
so a renamed event must be changed there too, e.g.
`update public.events set name = 'Optional activity' where id = 'friday';`

## Deploy

This is the `TheJuiceman/Site` static Space. Changes go in through pull requests:

1. Open a PR (Space → **Community** → **New pull request**, or `hf` CLI), which
   gives a ref like `refs/pr/5`.
2. `git fetch origin refs/pr/5:pr/5` → `git checkout pr/5` → make changes → commit.
3. `git push origin pr/5:refs/pr/5`, then hit **Publish** on the PR to merge it.

**Binary files** (images, fonts) must be stored with Git LFS/Xet or Hugging Face
rejects the push. `.gitattributes` already tracks `*.jpg *.jpeg *.png *.webp` and
`*.otf *.ttf *.woff *.woff2`; for other types run `git lfs track "*.ext"` first.

### History

| PR | Name | Changes |
|----|------|---------|
| #1 | HomePage_v1 | Full-screen photo cover with outlined tab buttons |
| #2 | Homepage_v1.1 | Tabs moved to the top of the cover |
| #3 | Homepage_v1.2 | Plain-text tabs with dividers, Splatink names, wedding color palette, styled multi-day celebration |
| #4 | Homepage_v1.3 | Fixed the title font flashing on reload (preload + `font-display:block`) |
