---
paths:
  - "**/*.html"
  - "**/*.css"
  - "**/*.js"
---

# Accessibility on this site

- Every form control has a visible `<label>`. Hints are linked with `aria-describedby`, as on
  `#dietary` in `rsvp.html`.
- Status messages go into a live region: `#status` (`role="status" aria-live="polite"`) on RSVP,
  and the budget total on Travel. Errors say what to fix, and focus moves to the field.
- Keyboard:
  - Every control is reachable by keyboard and shows a visible focus ring. Use the existing
    `:focus-visible` outlines, and never remove an outline without a replacement.
  - When a panel changes, move focus to it the way `rsvp.js` does.
- Tap targets are at least 44px high.
- Text contrast: body text uses `--ink` on `--bg`. Check any new colour pair reaches 4.5:1.
- Images get meaningful `alt` text. Purely decorative images use `alt=""`.
- Motion: every animation has a `prefers-reduced-motion` opt-out.
