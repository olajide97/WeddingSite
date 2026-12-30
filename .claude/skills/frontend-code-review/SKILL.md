---
name: frontend-code-review
description: Review a change to the wedding site (a diff, branch, PR or files) for bugs, security and privacy problems, accessibility, needless complexity and duplication, using this site's known traps. Use for "review this", "check my change", or before asking the owner to merge.
---

# Code review for the wedding site

Report findings; don't change code unless asked. Each finding needs a concrete case
("doing X shows Y"). No case, no finding.

## Workflow

1. Read the diff (`git diff main...HEAD`, or the files named), then the code it touches:
   every page that shares the changed tabs, styles or scripts, and the matching tests and docs.
2. Check this site's traps first:
   - **Page swaps:** does new JS still work when `music.js` re-runs it? Look for
     `document`/`window` listeners, timers, `DOMContentLoaded`, and inline `<style>` in `<head>`.
   - **Copies:** did a tab, footer or head change reach all six pages?
   - **Privacy:** does `get_invite` or the page now reveal contact or health details, or does
     any committed file contain real guest data?
   - **Database:** was the **last** function definition in `setup.sql` edited? Was the live
     database updated too? Is the change safe to run again?
   - **Rules kept in step:** were the page checks and the `submit_rsvp` checks changed together?
   - **Links:** are they relative? Is the page served from the `/WeddingSite/` sub-path?
   - **Dates:** are moments given with an explicit offset (`-04:00`)?
3. Then go through the general checklist, in this order: correctness, security, accessibility
   (rule file), tests (a failing-first test for each behaviour change), duplication, size.
4. Run `python tests/run_browser_tests.py`, and say whether it passed.

## Quality standards

- Most severe first, numbered: **Must fix** (bug, security, privacy, data loss), **Should fix**,
  **Nice to have**.
- For each finding give: the file and line, what it is, the problem, the smallest fix, and what
  happens if it's skipped.
- Prefer fixes that delete code. Don't comment on taste.

## Validation

- Every finding was re-checked against the actual lines before reporting.
- End with a verdict (ship, or fix N first) and what you could not check.
