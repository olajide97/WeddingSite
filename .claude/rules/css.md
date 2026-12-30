---
paths:
  - "**/*.css"
---

# CSS on this site

- Use the variables at the top of `styles.css`:
  - colours: `--rose`, `--tomato`, `--custard`, `--orange`, `--olive`, `--bg`, `--ink`, `--muted`, `--line`, `--card`;
  - fonts: `--serif` and `--sans`.

  Raw hex belongs only in `:root`. A new colour becomes a variable there, and goes in the README's palette table.
- `styles.css` is shared by every page. `rsvp.css` is RSVP-only, and its rules are scoped under `.rsvp`.
  Add page-only styles to the page's own linked file, or scope them under a page class.
- Match the existing style: compact one-line rules, grouped under a short comment that says what
  the block is for.
- Phones first: check 390px wide, with no sideways scrolling. `tests/travel_budget_test.py` checks the Travel page.
- `html{scroll-behavior:smooth}` is global. Anything that measures or jumps scroll position uses
  `behavior:'instant'`.
- The bottom-right corner belongs to the fixed `.music` box (`z-index:50`). Don't put other fixed UI there.
- Anything that animates also gets a `@media (prefers-reduced-motion:reduce)` rule that switches it
  off, like the existing ones.
