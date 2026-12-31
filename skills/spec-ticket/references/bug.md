# Spec template: bug

`Earlier decisions` comes from the output of the search in Step 1 (`memory.py`).
Not run yet → run it now, before you write. Never write `none` with no search.

```markdown
# Spec — <KEY> — <title>
Type: Bug · Ticket: <link> · Updated on: YYYY-MM-DD
Earlier decisions: <paths from `memory.py` that you opened and that decide something about this ticket | none>
## Symptom
## Reproduction         — minimal steps/data
## Root cause           — with evidence (file:line, log, trace, query)
## Fix                  — where and how (root cause, at the point shared by the callers); discarded alternative
## Regression test      — fails before, passes after (test name)
## Impact               — endpoints/events/database/libraries; BREAKING CHANGE/DOWNTIME/RECREATE?
                          Human review: yes | no
## Limits               — ticket-specific Ask first / Never
## Done when            — exact command
## Decision log         — YYYY-MM-DD: what changed in the spec and why
```
