# Decisions

Why the site is built the way it is. Add a line when you make a choice the next person
might undo by accident.

| Decision | Why | Cost we accept |
|----------|-----|----------------|
| Plain HTML/CSS/JS, no framework, no build step, no Node | A small brochure site plus one form. Anyone can edit a page in a text editor, and GitHub Pages serves the files as they are | Each page has its own copy of the head, tabs and footer |
| Hosted on GitHub Pages from `main` (moved from a Hugging Face static Space) | A merge to `main` publishes the site. It works from the sub-path (`/WeddingSite/`) because every link is relative: keep them that way | Nothing runs on a server: all logic is in the browser or the database |
| The website only executes three database functions (`find_invite_by_name`, `get_invite`, `submit_rsvp`) | The publishable key in `rsvp.js` is public. With no table access, the functions are the only way in, and they check everything | Every new piece of data means changing a function, not just a table |
| Guests find their invitation by full name only. The invite code is used behind the scenes and never shown | Guests don't have to keep a code. Exact, normalised matching, plus a duplicate-name check, keeps it unambiguous | Anyone who knows a guest's name can open their form, hence the next row |
| Phone and email come back only as hints (`•••• 1234`); dietary needs only as "saved" | Because of name-only access, the page must not reveal contact or health details | A guest can't see what they saved. A blank box keeps it, and clearing dietary means typing "None" |
| Lookups that find nothing are rate-limited per visitor (10 in 10 minutes) | Stops guessing names or codes | Someone mistyping a lot waits 10 minutes |
| Answers are only ever added (`rsvps`, `guest_details`), never updated | Full history for free, and nothing a guest does can destroy earlier data | Reports must take the newest row (the views do this) |
| `supabase/setup.sql` is one re-runnable script, not migration files | One file to paste into the SQL Editor to set up or repair the database | Old function versions stay in the file above the live ones; edit the last definition |
| Music plays through YouTube's own player, visible and at least 200x200 | YouTube's terms; no audio files to host or license | The player covers part of a phone screen while music is on, and label music won't play from localhost |
| While music plays, links swap the page in place (`music.js`) instead of loading it | A full page load would stop the music | Page scripts must be safe to run again (`ARCHITECTURE.md`, "Page swaps") |
| Browser tests use Playwright for Python with the installed Chrome | Python was already on the machine; no Node toolchain to maintain | Each test file has a little boilerplate of its own |
