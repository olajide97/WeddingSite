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
| `details.html` | **Details** | One colored dropdown tab per day (photo spot, timeline of the day, outfit inspiration), then an RSVP button. |
| `travel.html` | **Travel** | Flights (SJU), getting around, where to stay. |
| `faqs.html` | **FAQs** | Expandable Q&A. |
| `rsvp.html` | **RSVP** | RSVP call-to-action (form link to be added). |
| `story.html` | *(hidden)* | "Our Story" — built but **not linked in the nav yet**. |
| `styles.css` | — | Shared styles for every page. |
| `images/cover.jpg` | — | Home page cover photo (resized to 2400px wide, ~1.1 MB). |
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
  - **Tab:** photo spot (dashed square), weekday and event, date, "+". Click to open. The
    wedding day starts open. For a photo, put it in `images/events/` and put
    `<img src="images/events/NAME.jpg" alt="...">` inside that day's `<span class="thumb"></span>`.
  - **Inside each tab:** time and venue (placeholders have class `tba`; remove it once real),
    description, **Timeline of the day** (one `<li>` per moment; replace "Time to come"), and
    **Outfit inspiration** (put photos in `images/inspo/` and add `<img>`s inside that day's
    `<div class="inspo"></div>`; the "coming soon" line hides itself once a photo is in).
- **Travel:** the facts as a two-column list (Fly into, Passports, Getting around, Where to stay).
- **RSVP:** the dashed button is a placeholder; replace it with `<a class="btn" href="FORM-LINK">RSVP</a>`.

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
`details.html`, travel specifics in `travel.html`, answers in `faqs.html`, and the
RSVP form link in `rsvp.html` (replace `href="#"`).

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
