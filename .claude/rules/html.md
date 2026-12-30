---
paths:
  - "**/*.html"
---

# HTML on this site

- Every page has its own copy of the `<head>`, the tabs (`<nav class="cover-nav">`) and the footer.
  A change to the tabs or the footer goes into all six pages, `story.html` included. The Our Story
  tab stays commented out until the owner asks to show it.
- To make a new inner page, copy `faqs.html`, the simplest one. Keep `<body class="inner">`, the
  `<header class="pagehead">` band, `aria-current="page"` on its own tab, the footer, and
  `<script type="module" src="music.js"></script>` just before `</body>`.
- Links and asset paths stay relative (`details.html`, `images/x.jpg`), with no leading `/`.
  The site is served from the `/WeddingSite/` sub-path.
- Page-specific CSS is a `<link rel="stylesheet">` in `<head>`. Never use an inline `<style>`
  there: the music page swap only carries linked stylesheets.
- Keep the owner's how-to comments, such as `<!-- ... -->` in `details.html`, true after every change.
  Placeholder text has class `tba`.
- Images live in `images/`:
  - Give each one `alt` text that describes it.
  - Give it a known size, either `width`/`height` attributes or a fixed CSS box like `.thumb`.
  - Use `loading="lazy"` below the fold.
  - Drawings on the Details tabs take `class="sketch"`.
- Use one `<h1>` per page. `music.js` focuses it after a swap.
