---
name: project-documentation
description: Create, update or check the wedding site's documentation and Claude instructions (README.md, ARCHITECTURE.md, docs/, CLAUDE.md files, .claude/rules and skills) so they match the code. Use after a change in behaviour or structure, or for "update the docs", "is the README right", or "document this".
---

# Documentation for the wedding site

Each fact lives in exactly one place. Link to it; don't copy it.

| Doc | Owns | Reader |
|-----|------|--------|
| `README.md` | How to edit content, add guests, read reports, set up Supabase; fonts and colours | The owner |
| `ARCHITECTURE.md` | How pages, styles, scripts, page swaps and the RSVP data flow work | Developers, Claude |
| `docs/development.md` | Setup, run, tests, deploy | Developers, Claude |
| `docs/troubleshooting.md` | Known traps and their fixes | Developers, Claude |
| `docs/decisions.md` | Why things are built this way, and the cost accepted | Developers, Claude |
| `CLAUDE.md` (root) | Facts and rules needed in every session, kept short | Claude, always loaded |
| `supabase/CLAUDE.md`, `tests/CLAUDE.md` | Folder-specific rules | Claude, loaded in that folder |
| `.claude/rules/*.md` | Coding rules per file type | Claude, loaded for matching files |

## Workflow

1. Find what changed: `git diff main...HEAD --stat`, then read the changed code.
2. For each change, update the doc that owns that fact (see the table). Grep the other docs for
   the old wording and replace any copy with a link.
3. Write only what the code actually does. Before writing a command, run it. Before naming a
   file, function or class, grep for it.
4. Keep the root `CLAUDE.md` under about 40 lines. Move detail into the docs.
5. In the README, write for the owner: plain words, what to click or edit, with an example.

## Quality standards

- No invented commands, dependencies or behaviour.
- No guest data in docs or examples. Use the test guests or made-up names, like the couple
  example in the README.
- Dates in docs are absolute (2026-12-18), not "today".

## Validation

- Every command in a changed doc has been run, or is marked as not run with the reason
  (for example, it touches the live database).
- Every path and name in the changed docs exists. Check with grep or `git ls-files`.
- Rule and skill files start with valid YAML frontmatter, between `---` lines.
