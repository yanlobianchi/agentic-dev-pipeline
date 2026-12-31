# Spec of an epic

Refine the whole solution like a complex improvement and end in
**deliverables** — child tickets that reach production on their own, each
with its own acceptance criteria, estimate, order and dependencies. Propose
the list; **create the children only with the developer's explicit OK**
("Writes with no operation" of the contract), each with the approved
estimate. Each child goes through `spec-ticket` later (lighter), starting
from the epic spec.

**Save** in the description of the epic (Step 5): read it, keep everything
before the `Spec — <KEY>` heading intact and replace only the section from it
on (or append it when missing); save it per "Writes with no operation" of the contract. Never
delete the original text.

## Template

`Earlier decisions` comes from the output of the search in Step 1 (`memory.py`).
Not run yet → run it now, before you write. Never write `none` with no search.

```markdown
Spec — <KEY> — <epic title>
Type: Epic · Updated on: YYYY-MM-DD
Earlier decisions: <paths from `memory.py` that you opened and that decide something about this ticket | none>
## Goal                 — expected business result
## Out of scope
## Options considered   — 2-3 approaches, pros/cons, design pattern (if any), developer decision
## Architecture         — services involved, contracts (endpoints/events/database), data
## Deliverables         — each: title, value delivered, acceptance criteria, depends on, estimate; child ticket (after OK)
## Risks and limits     — BREAKING CHANGE/DOWNTIME/RECREATE, migrations, Ask first / Never
## Decision log         — YYYY-MM-DD: what changed in the spec and why
```
