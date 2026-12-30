---
paths:
  - "rsvp.js"
  - "supabase/**"
  - "tests/**"
---

# Security for the RSVP code

The root `CLAUDE.md` covers the public repo, guest data and the publishable key.
`supabase/CLAUDE.md` covers database grants and masking. This rule adds the browser side.

- The browser calls only `db.rpc('find_invite_by_name' | 'get_invite' | 'submit_rsvp')`. Never
  `db.from(...)`: the key has no table access, and the design depends on that staying true.
- Every rule the page checks (contact, email, phone, dates) is checked again in `submit_rsvp`.
  The page check is for helpful messages, not for safety. Change both together, and keep
  `SERVER_COPY` in step.
- Show `rate_limited` and other errors with the fixed copy in `rsvp.js`. Log the raw error to
  the console, never onto the page.
- Never retry `submit_rsvp` automatically. A guest's second tap is safe, because the function
  locks the guest's row and skips unchanged answers.
- Test data uses only `TEST01`–`TEST03`, or `ZZT…` guests that a test file creates and deletes.
