# RSVP form: name search and guest details

Status: draft for approval · 2026-12-11 · builds on branch `feature/rsvp-supabase`

## Why

The RSVP form works today, but guests need the code printed on their invitation to use it.
The couple want guests to find their invitation by typing their name. They also want each
reply to collect what they need to plan the trip: how to reach the guest, when they're in
San Juan, shirt sizes for possible matching shirts, and one fun question ("What song will
get you on the dance floor?").

Success: a guest can RSVP with only their name. The couple can see, without asking anyone,
who is coming to each event, who is on the island each day, how many shirts of each size to
order, and everyone's song.

## What exists today

- `rsvp.html`, `rsvp.css` and `rsvp.js`. The guest enters an invite code, gets one card per
  event, accepts or declines each, and adds a plus one where allowed.
- `supabase/setup.sql`, applied to Supabase project `wedding-rsvp` (ref `bdyrulaypjeuwcimyjjd`).
  - Tables `events`, `guests`, `invitations` and `rsvps`. RLS is on and there are no policies,
    so the website's publishable key can't read any table.
  - The site calls exactly two security-definer functions, `get_invite(code)` and
    `submit_rsvp(code, responses)`.
  - `rsvps` only ever gets new rows: the newest row per guest and event is the current
    answer, and a re-send that changes nothing adds no rows.
  - Views `current_rsvps`, `event_headcount` and `daily_rsvp_activity`.
- Events: Welcome Party (Tue Oct 12), Wedding Day (Wed Oct 13), Beach Day (Thu Oct 14),
  Friday event (Fri Oct 15, 2027).
- One invite is one person. The couple choose which guests may bring a plus one, and a plus
  one is chosen separately for each event. There are no households or family invites.

## Goals

1. **Find the invitation by name.** The guest types their full name. The form shows
   "Is this you?" with a single matched name, and the guest confirms. The invite code still
   works as a backup, both in the form and through `rsvp.html?code=…` links.
2. **RSVP per event.** Unchanged from today.
3. **Contact details.** A phone field and an email field. The guest must fill in at least one.
4. **Trip dates.** "When do you arrive in San Juan?" and "When do you leave?", one date each.
   Both are optional and can be changed later.
5. **Shirt size.** One size for the guest, and one for their plus one if they bring a plus one
   to any event. Sizes are XS, S, M, L, XL, 2XL and 3XL, unisex. The question appears only
   once the guest accepts at least one event, and it's optional.
6. **Fun question.** "What song will get you on the dance floor?" asks for one free-text
   answer per guest. It's optional and private to the couple. The wording lives in one
   obvious place in the code so the couple can change it.
7. **History.** Every change to these details is kept, as with RSVP answers. The newest
   entry is current.
8. **Reports for the couple.** Views showing current details per guest, who is on the
   island each day, and shirt counts by size.

## Non-goals

- Households, family invites, or one person answering for several invited guests.
- Showing songs or any guest answers on the public site.
- Sending emails or texts, such as confirmations or reminders.
- Loading the real guest list or printing invitations (a separate task).
- A women's-fit shirt option (easy to add later if wanted).

## Anti-goals: these would make it a failure even if it works

- **Leaking the guest list.** Anyone could list or browse guest names, or learn who is
  invited, by trying partial or similar names.
- **One guest opening another's RSVP.** For example, two guests share a name and the form
  picks one.
- **Guests overwriting the couple's own data.** A guest's typed email must never replace the
  guest list the couple entered.
- **Extras blocking the RSVP.** Trip dates, sizes and the song must never stop someone from
  answering the events.
- **Putting the secret key on the site, or letting the website's key read any table.**

## Constraints

- **Hosting:** plain static HTML, CSS and JS with no build step, hosted on GitHub Pages.
  The Hugging Face Space may get the same files later.
- **Supabase:** the website uses only the publishable key, and all reads and writes go
  through security-definer functions with `set search_path = ''`. Views use
  `security_invoker`. Every foreign key is indexed, and `setup.sql` stays safe to re-run.
- **supabase-js:** stays pinned to 2.120.0.
- **Page code:** user-visible text is built with DOM methods, never `innerHTML`.
  Styles go in `rsvp.css`; `styles.css` is not edited.
- **Design:** use only the existing palette and fonts (Cormorant Garamond, Jost, Splatink).
  The page must work at 390 px wide.

## Approaches considered

1. **A new append-only guest-details record (chosen).** Each send saves contact, trip dates,
   sizes and song as a new row in a new table, the same way `rsvps` works. It keeps history,
   leaves the couple's `guests` table untouched, and fits the existing reports.
2. **New columns on `guests`, updated in place.** This is simpler, but there's no history,
   and a guest's typed email could overwrite the couple's.
3. **A separate form, such as a Google Form, for the extras.** It's quick to set up, but
   guests fill out two forms and the answers live in two places.

The couple chose approach 1.

## Design

### Guest flow

```
Find your invitation
[ First and last name        ] [ Find me ]
Have a code? Enter it instead

  match      -> Is this you? Ada Oloruntimilehin   [Yes, that's me] [No, search again]
  no match   -> We couldn't find that name. Try the name on your invitation, or use your code.
  (several matches, or input too short, show the same message as no match)

Hello, Ada
  [ event cards, as today: accept or decline, plus one ]
  How can we reach you?   Phone [      ]  Email [      ]     (at least one)
  Your trip               Arrive [date]  Leave [date]       (optional)
  Shirt size (shown once any event is accepted)
                          You [size v]   Your plus one [size v]   (plus one only if bringing one)
  What song will get you on the dance floor?  [            ]   (optional)
  [ Send my RSVP ]
Thank you: the summary lists events, plus ones, dates, sizes and song.
```

### Name search

- **Matching:** the name is normalized before comparing: lower case, accents removed,
  punctuation (hyphens, apostrophes, periods) removed, and spaces collapsed. It's compared
  against the guest's full name and against any alternate names the couple add to a new
  `guests.alternate_names` list, for nicknames, maiden names or spelling variants.
  Matches are exact after normalization. There are no partial or "starts with" matches.
- **Results:** a new security-definer function returns the single match, or nothing if there
  are zero or several matches, or the input has fewer than two words.
  A single match returns the guest's display name for "Is this you?" and the invite's code,
  which the rest of the flow already uses. *Builder's call (minor): returning the code is fine,
  because the name alone already grants access to that one invite.*
- **Rate limit:** the database refuses a visitor after a set number of name lookups in a time
  window, using the client address the API passes through. Code lookups are limited the same
  way. The visitor sees "Too many tries. Please wait a few minutes or use the code on your
  invitation." Exact limits are the builder's call; the starting suggestion is 10 lookups per
  10 minutes per visitor.

### Guest details storage

- **New table `guest_details`:** append-only, with `guest_id`, `phone`, `email`,
  `arrival_date`, `departure_date`, `shirt_size`, `plus_one_shirt_size`, `fun_question`
  (the wording shown), `fun_answer`, and `created_at`.
  - The newest row per guest is current.
  - Sizes are checked against the seven allowed values.
  - Departure must be on or after arrival. Both dates must fall between Oct 1 and
    Oct 31, 2027 (builder's call; the window can widen).
  - Text lengths are capped.
- **Saving:** the existing send is extended so events and details save together in one
  transaction. A send whose details haven't changed adds no details row, just as `rsvps`
  works today.
- **Prefill:** when an invite opens, the current details come back with the events, so
  "Change my answers" and repeat visits start from the guest's last answers.
- **Server checks:** at least one of phone or email is required. The plus-one shirt size is
  kept only if the guest brings a plus one to at least one event; otherwise it's cleared.
- **Reports:**
  - `current_guest_details`: newest details per guest, with the guest's name.
  - `island_by_day`: for each date, the attending guests and plus ones whose stay covers it.
  - `shirt_size_counts`: shirt counts by size for guests and plus ones attending at least one
    event.

### Fun question wording

The question text lives in a single constant near the top of `rsvp.js`. It's sent with
each answer and stored next to it, so changing the wording later doesn't blur which question
older answers responded to.

## Builder's calls (decided here; correct me if any matter to you)

- Contact is required for every reply, including guests who decline every event.
- A plus one gets a single shirt size even if their name differs between events.
- If a guest returns after the couple change the fun question, their old answer stays
  stored with the old wording, and the field starts empty under the new wording.
- Phone and email formats are checked lightly: an email needs an `@`, and a phone needs
  at least 7 digits. They are not verified.

## Left to the builder

- Exact SQL names, the rate-limit table and its cleanup, and whether to use the `unaccent`
  extension or a hand-written normalization.
- Whether `get_invite` and `submit_rsvp` are extended or replaced by new versions; either
  way, existing invite links keep working.
- Form layout details within the existing inner-page design.
- The tests. These must cover:
  - name normalization (case, accents, hyphens, spaces), alternate names, ambiguous names,
    and the rate limit;
  - details history: no row when nothing changed, and a row when it did;
  - the at-least-one-contact rule;
  - plus-one size clearing;
  - the website's key still being denied on every table and view;
  - the existing 18 browser checks, plus new ones for the name flow and the new fields
    at 390 px.
