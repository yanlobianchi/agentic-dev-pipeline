---
name: spec-ticket
description: >
  Use when refining or writing the spec of a ticket (PROJ-123, #9) before
  any code — "refine the ticket", "write the spec for X", "refine the epic"
  —, when a ticket with no spec reaches implementation, or when the spec
  must change because the design, the plan or the implementation diverged
  from it. A brand-new ticket enters through `dev-ticket`, which calls this
  skill.
---

# Ticket spec (before code)

`<skills>` is the folder that contains this skill's folder: in a command,
replace it with the absolute path.

`<tracker>` is `bash <skills>/dev-ticket/scripts/tracker.sh`; its contract is
in `<skills>/dev-ticket/references/tracker.md`.

Output: a spec approved by the developer, saved in the destinations of the
ticket type, with a "Done when" that holds an executable command.
**No code before that.**

## Step 1 — Read

1. The whole ticket: description, criteria, comments, links
   (`<tracker> read <ref>`). If there already is a trusted `# Spec — <KEY>`
   comment (in an epic, the `Spec —` section of the description), a
   `docs/specs/<SLUG>.md` or a `## Spec` section in `.handoff.local.md`,
   start from it (it is an update: go to Step 6).
2. Repositories: find the local clone of each repository the ticket cites (ask
   where it is when you cannot find it); read the project `CLAUDE.md`
   and `AGENTS.md`, whichever exist, and the profile's `## Domain rules`
   (`git-conventions`, "Profile").
3. **Run the search of decisions and lessons**, in each repository and in every
   ticket. The words: the main ones of the request, only letters and digits, in
   the language of the documents (two languages: in both).
   ```bash
   git fetch -q origin
   python3 <skills>/spec-ticket/scripts/memory.py origin/<base-branch> <word> <word>
   ```
   The fetch fails → search anyway. Exit 1: no result. Any other error of the search → `git grep --full-name -ilE '<word>|<word>' origin/<base-branch> -- :/docs`.
   A result is not an answer: open the document before you cite it. The spec
   follows what it finds, or says why not, with the path.
4. Affected code: a code graph (for example the `codebase-memory` MCP) or
   search — who calls it, what changes.
5. **A well-written ticket** (clear requirements and acceptance criteria in
   the description, common when the ticket was written with an agent): do not
   ask again what is already answered; Step 2 covers only the gaps.

## Step 2 — Refine by type

- **Bug**: `superpowers:systematic-debugging` down to the root cause with
  evidence (`file:line`, log, trace, query). No proven root cause, no spec.
- **Improvement / Task**: `superpowers:brainstorming` and, when the
  `mattpocock-skills` plugin is installed, `mattpocock-skills:grilling` to
  stress the design before the gate; one question at a time, until no
  ambiguity is left. What only the product owner or the customer can answer
  becomes a question on the ticket, and the item is marked
  `BLOCKED: <question>` in the spec.
- **Complex or technical improvement** (touches more than one service, brings
  a new technology or integration, changes the architecture or the data
  model, or has a rule with many variations) → on top of the item above, read
  `<skills>/spec-ticket/references/complex-improvement.md` and follow it. With
  neither this case nor the next one: do not open that file.
- **The choice is expensive to reverse, or other tickets must follow it**, in
  any type → read `<skills>/spec-ticket/references/decision.md` and follow it
  before the options: a decision can exist already, and a new one needs a
  matrix and an ADR. No decision covers it → read
  `<skills>/spec-ticket/references/complex-improvement.md` too, and show the
  options as its item 2 says. Any other choice: do not open that file.
- **Epic** → read `<skills>/spec-ticket/references/epic.md` and
  `<skills>/spec-ticket/references/complex-improvement.md`, and follow both.

## Step 3 — Write the spec

**REQUIRED SUB-SKILL:** `ste-writing` for the spec text.

Read the file of the type, only that one, and use its template: a bug →
`<skills>/spec-ticket/references/bug.md`; an improvement or a task →
`<skills>/spec-ticket/references/improvement.md`; an epic → `epic.md`, from
Step 2. `Human review: yes` = large behavior change or customer impact: the
Design or the Fix brings the feature toggle, and the plan tests each criterion
with the flag on and off. Detail in proportion to complexity. Do
not repeat what the project `CLAUDE.md` or `AGENTS.md` says (commands, style,
git) **nor what the ticket description says**: Goal and Acceptance criteria
are "see description" plus only what the spec adds; the new content is Design,
Limits and Done when. Each acceptance criterion has an id `AC<n>` and says how
to prove it. Tasks and their order belong to the plan (`plan-ticket`), not to
the spec.

Design and fix go through the `ponytail:ponytail` ladder, stopping at the
first rung that solves it: does it need to exist? → does the repository
already have it? → standard library or platform feature? → an installed
library? → only then the minimum. The Design/Fix section says why the
existing code could not be reused.

**DRY comes first in every ticket type**: before writing, look for the logic
that already exists and reuse it; if the change would copy logic from
elsewhere, extract it to a common place and make both use it — in a bug, fix
it at the point shared by every caller, not in each one. The spec says where
the shared logic lives.

## Step 4 — Gate

Show the spec to the developer and wait for explicit approval. Adjust and
repeat until approved.

## Step 5 — Save

| Destination | Improvement | Bug | Task | Epic |
|---|---|---|---|---|
| `.handoff.local.md`, section `## Spec` | always | always | always | always |
| Ticket comment `# Spec — <KEY>` | always | always | always | no |
| Epic description, section `Spec — <KEY>` | — | — | — | always |
| `docs/specs/<SLUG>.md` on the ticket branch | always | no | only with service code; config, alerts and observability scripts stay in the ticket | no (each child versions its own) |

Source of truth: `docs/specs/<SLUG>.md` when it exists; in an epic, its
description; otherwise `.handoff.local.md`. The other destinations mirror it.

1. `.handoff.local.md` (in the ticket's main repository):
   `git check-ignore -q .handoff.local.md || echo .handoff.local.md >> .git/info/exclude`
   — never change the team `.gitignore`. Write or replace the `## Spec`
   section with the whole spec.
2. Ticket comment (not for an epic):
   `<tracker> comment <id> <spec file> --spec`. It edits the comment that
   starts with `# Spec — <KEY>`, or creates it. Never create a second spec
   comment.
3. Epic description → read `<skills>/spec-ticket/references/epic.md` and save
   as its "Save" says. Never delete the original text.
4. `docs/specs/<SLUG>.md` (Improvement; Task with service code): on the
   ticket branch (`git-conventions`), commit
   `docs: <KEY> spec for <short description>` (GitHub issue:
   `docs: spec for <short description> (#<number>)`).

## Step 6 — Update when it changes

Any change to the spec (design, diverging implementation, product owner
answer):

1. Stop the implementation.
2. Edit the source of truth and add a line to "Decision log"
   (`YYYY-MM-DD: what changed and why`); update `Updated on`.
3. Save the other Step 5 destinations again (ticket comment: edit, never create
   another; epic: only the Spec section of the description). A relevant
   change → show it to the developer before going on.
4. The code or the tests forced the change → a possible lesson:
   `<skills>/dev-ticket/references/lessons.md`.

## After the spec

Next station: `plan-ticket` (`dev-ticket` calls it when it is the entry).
