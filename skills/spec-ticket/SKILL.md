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
3. Affected code: a code graph (for example the `codebase-memory` MCP) or
   search — who calls it, what changes.
4. **A well-written ticket** (clear requirements and acceptance criteria in
   the description, common when the ticket was written with an agent): do not
   ask again what is already answered; Step 2 covers only the gaps.

## Step 2 — Refine by type

- **Bug**: `superpowers:systematic-debugging` down to the root cause with
  evidence (`file:line`, log, trace, query). No proven root cause, no spec.
  A fix with a choice that is expensive to reverse: item 2 below.
- **Improvement / Task**: `superpowers:brainstorming` and, when the
  `mattpocock-skills` plugin is installed, `mattpocock-skills:grilling` to
  stress the design before the gate; one question at a time, until no
  ambiguity is left. What only the product owner or the customer can answer
  becomes a question on the ticket, and the item is marked
  `BLOCKED: <question>` in the spec.
- **Complex or technical improvement** (touches more than one service, brings
  a new technology or integration, changes the architecture or the data
  model, or has a rule with many variations) — on top of the item above:
  1. Research how the code already solves a similar problem, and primary
     sources (official docs).
  2. **The choice is expensive to reverse, or other tickets must follow it** →
     read `<skills>/spec-ticket/references/decision.md` and follow it before the
     options: a decision can exist already, and a new one needs a matrix and an
     ADR. Any other choice: do not open that file.
     No decision covers it → build 2-3 options with pros and cons (complexity,
     maintenance, risk, effort) and a recommendation. **Always show them to the developer**,
     even when they already have an approach: theirs joins the comparison.
  3. Design patterns (Strategy, Template Method, Adapter, Chain of
     Responsibility…): consider them when there are many variations or
     integrations; adopt one only if it makes the code simpler to maintain
     than a direct if/else. Then it is the "minimum" rung of the ponytail
     ladder, not speculative abstraction. Record it under "Options considered".
  4. SOLID and DDD shape the structure: ponytail decides **whether** an
     abstraction exists; SOLID and DDD decide **how** it looks once it does.
     One responsibility per class; dependency inversion only at an
     integration boundary (external service, message broker), never "just in
     case"; names and boundaries from the business domain, one context per
     service. With `mattpocock-skills`, also use `domain-modeling` and
     `codebase-design`, with no `CONTEXT.md` in the repository without the
     developer's OK. An ADR comes only from item 2.
- **Epic**: refine the whole solution like a complex improvement and end in
  **deliverables** — child tickets that reach production on their own, each
  with its own acceptance criteria, estimate, order and dependencies. Propose
  the list; **create the children only with the developer's explicit OK**
  ("Writes with no operation" of the contract), each with the approved
  estimate. Each child goes through `spec-ticket` later (lighter), starting
  from the epic spec.

## Step 3 — Write the spec

**REQUIRED SUB-SKILL:** `ste-writing` for the spec text.

Use the template of the type (below). Detail in proportion to complexity. Do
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
3. Epic description: read it, keep everything before the `Spec — <KEY>`
   heading intact and replace only the section from it on (or append it when
   missing); save it per "Writes with no operation" of the contract. Never
   delete the original text.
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

## Template — Improvement / Task

```markdown
# Spec — <KEY> — <title>
Type: Improvement · Ticket: <link> · Updated on: YYYY-MM-DD
## Goal                 — what and why, 1-2 sentences
## Acceptance criteria  — AC1, AC2…; each with "how to prove"
## Out of scope
## Options considered   — complex/technical only: 2-3 options, pros/cons, design pattern (if any), developer decision; with an ADR: only its path and the decision
## Design               — where it changes, approach, discarded alternative and why; why it does not reuse what exists
## Impact               — endpoints/events/database/libraries; BREAKING CHANGE/DOWNTIME/RECREATE?
                          Human review: yes | no (yes = large behavior change or customer impact;
                          Design brings the feature toggle and the plan tests each criterion with the flag on and off)
## Limits               — ticket-specific Ask first / Never
## Done when            — exact command (e.g. ./gradlew test --tests '*XSpec')
## Decision log         — YYYY-MM-DD: what changed in the spec and why
```

## Template — Bug

```markdown
# Spec — <KEY> — <title>
Type: Bug · Ticket: <link> · Updated on: YYYY-MM-DD
## Symptom
## Reproduction         — minimal steps/data
## Root cause           — with evidence (file:line, log, trace, query)
## Fix                  — where and how (root cause, at the point shared by the callers); discarded alternative
## Regression test      — fails before, passes after (test name)
## Impact               — endpoints/events/database/libraries; BREAKING CHANGE/DOWNTIME/RECREATE?
                          Human review: yes | no (same rule as Improvement)
## Limits               — ticket-specific Ask first / Never
## Done when            — exact command
## Decision log         — YYYY-MM-DD: what changed in the spec and why
```

## Template — Epic

```markdown
Spec — <KEY> — <epic title>
Type: Epic · Updated on: YYYY-MM-DD
## Goal                 — expected business result
## Out of scope
## Options considered   — 2-3 approaches, pros/cons, design pattern (if any), developer decision
## Architecture         — services involved, contracts (endpoints/events/database), data
## Deliverables         — each: title, value delivered, acceptance criteria, depends on, estimate; child ticket (after OK)
## Risks and limits     — BREAKING CHANGE/DOWNTIME/RECREATE, migrations, Ask first / Never
## Decision log         — YYYY-MM-DD: what changed in the spec and why
```

## After the spec

Next station: `plan-ticket` (`dev-ticket` calls it when it is the entry).
