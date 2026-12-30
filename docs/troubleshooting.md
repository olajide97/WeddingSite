# Troubleshooting

Problems seen while working on this site, and what to do about them.

- **YouTube on localhost:** label music won't play when the page comes from `localhost` or
  `127.0.0.1` ("This video is unavailable"). Check the song on the live site, or map a
  hostname the way `tests/music_test.py` does.
- **Slow `rsvp.js`:** its supabase-js import from jsdelivr can take seconds. Wait for
  `#fun-label` to have text before treating the RSVP page as ready.
- **Smooth scrolling:** `html{scroll-behavior:smooth}` makes `scrollTo()` animate. Pass
  `behavior:'instant'` when you measure positions or jump.
- **Line endings:** git prints "LF will be replaced by CRLF" warnings on this Windows checkout. They're harmless.
- **Shell:** the Bash tool's working directory sometimes resets to the parent folder, so use
  absolute paths in scripts.
- **RSVP says "Too many tries":** this visitor (IP address) has had 10 name lookups that
  found nothing in 10 minutes. Wait 10 minutes. `tests/sql/reset_test_guests.sql` clears
  the counter for every visitor, so only run it when that's acceptable.
- **RSVP page unstyled, or the wrong font after clicking around with music on:** the page swap
  only carries `<link rel=stylesheet>` tags from `<head>`. Put new page CSS in a linked file
  (`ARCHITECTURE.md`, "Page swaps").
- **A change to the site isn't live:** GitHub Pages publishes `main` only, a minute or two after
  the merge. Database changes are never deployed by a merge; apply them in Supabase.
