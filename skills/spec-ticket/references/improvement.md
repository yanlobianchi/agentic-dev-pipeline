# Spec template: improvement or task

`Earlier decisions` comes from the output of the search in Step 1 (`memory.py`).
Not run yet → run it now, before you write. Never write `none` with no search.

```markdown
# Spec — <KEY> — <title>
Type: Improvement · Ticket: <link> · Updated on: YYYY-MM-DD
Earlier decisions: <paths from `memory.py` that you opened and that decide something about this ticket | none>
## Goal                 — what and why, 1-2 sentences
## Acceptance criteria  — AC1, AC2…; each with "how to prove"
## Out of scope
## Options considered   — complex/technical only: 2-3 options, pros/cons, design pattern (if any), developer decision; with an ADR: only its path and the decision
## Design               — where it changes, approach, discarded alternative and why; why it does not reuse what exists
## Impact               — endpoints/events/database/libraries; BREAKING CHANGE/DOWNTIME/RECREATE?
                          Human review: yes | no
## Limits               — ticket-specific Ask first / Never
## Done when            — exact command (e.g. ./gradlew test --tests '*XSpec')
## Decision log         — YYYY-MM-DD: what changed in the spec and why
```
