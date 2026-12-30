---
name: frontend-development
description: Build or change anything guests see on the wedding site, such as a page, section, form field, style or script, in plain HTML, CSS and JavaScript. Use for "add a section", "change the layout", "new page", "fix this on mobile", or any edit to *.html, *.css or *.js outside supabase/ and tests/.
---

# Frontend development on the wedding site

Plain HTML/CSS/JS with no build step. The `.claude/rules/` files for HTML, CSS, JavaScript and
accessibility load automatically for the files you touch. Follow them; this skill is the workflow.

## Workflow

1. **Locate.** Read the page and `ARCHITECTURE.md`, then find everything the change touches:
   - Tabs and footer: all six pages, because each has its own copy.
   - Colours: the variables in `styles.css`.
   - RSVP: `rsvp.html`, `rsvp.css` and `rsvp.js`, plus `supabase/` if data changes. Use the
     `api-integration` skill for that part.
   - Owner-facing behaviour: the matching README section.
2. **Reuse what's there.** Before writing anything new, use:
   - an existing class (`.btn`, `.eyebrow`, `.section-title`, `.events`, `.faq`, `.calc`);
   - a CSS variable;
   - a helper (`el()` and `setStatus()` in `rsvp.js`).
3. **Test first** for any behaviour change. Add a failing check to a Playwright test in `tests/`,
   following the pattern in `tests/CLAUDE.md`, and run it.
4. **Make the smallest change** that passes. Keep links relative. Keep scripts safe to run again
   (`music.js` swaps). Keep the owner's how-to comments true.
5. **Validate** (below), then update the README or `ARCHITECTURE.md` if the behaviour or the
   structure changed.

## Quality standards

- Works at 390px and on desktop, with no sideways scrolling.
- Works with the keyboard, labelled, and readable (see the accessibility rule).
- Still works after a music page swap: start the music, click to the page, use it, then press Back.
- No new dependency, framework or build step without the owner's approval.

## Validation

- `python tests/run_browser_tests.py` passes.
- For visual changes, take a Playwright screenshot at 390x844 and at 1280x800, and look at it
  before saying it's done.
- Report what you didn't check, such as iPhone Safari or the live-database RSVP test.
