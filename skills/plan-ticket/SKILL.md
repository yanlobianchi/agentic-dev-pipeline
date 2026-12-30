---
name: plan-ticket
description: >
  Use when a ticket (PROJ-123, #9) has an approved spec and no
  implementation plan yet, when the implementation got stuck on a task (⛔)
  and the plan must be redone, or when the ticket came back from
  self-review, devcheck or QA with blockers to fix.
---

# Ticket implementation plan

`<skills>` is the folder that contains this skill's folder: in a command,
replace it with the absolute path.

Station 2 of the pipeline (`CLAUDE.md` or `AGENTS.md`): `spec-ticket` →
**plan** → `implement-ticket`. Input: the approved spec. Output: a `## Plan`
section in `.handoff.local.md` that `implement-ticket` follows to the letter
without asking anything — everything it would need to ask is decided here.

**Only one stop**: a technology or architecture choice the spec did not make
(Step 3). Outside it, the plan asks nothing and waits for no approval.

## Step 1 — Read and classify

1. The spec, in the source-of-truth order of `spec-ticket` (its Step 5).
   Bug: the "Regression test" is AC1. A `BLOCKED:` item of the spec stays out
   of the tasks until it is answered.
2. The `CLAUDE.md` and `AGENTS.md` of each repository of the ticket, whichever
   exist, the profile's `## Domain rules` (`git-conventions`, "Profile") and
   the affected code.
3. Each statement of the plan is a **fact** (path and symbol opened now), an
   **assumption** (with the basis that supports it) or a **gap** (could not
   find out). A file, command, API or library you did not open is not a fact.

## Step 2 — Assumptions that break the design come first

List what, if false, invalidates the design of the spec: data volume (a big
table, a filter with no index, pagination, N+1), the behavior of a library or
external service, the real shape of production data, an architecture limit
(transaction, tenant, queue, timeout). For each one, the cheapest
validation: a read-only query in production, a measurement, reading code, a
throwaway prototype.

An assumption with real risk → **T1 validates it**, before any task that
depends on it, with the expected result and what changes if it falls (the
next rung of the `ponytail:ponytail` ladder). A validation task has no test
and no commit: its Verify is the query or the measurement.

## Step 3 — Stop: technology or architecture

The plan needs a choice the spec did not make (technology, library,
integration pattern, data model) or an "Ask first" item of `CLAUDE.md` or
`AGENTS.md` the spec does not name (new dependency or upgrade, renaming a
column or table, changing the persistence mapping, a destructive action such
as rewriting history or force-pushing) → stop and show the developer 2-3
options with pros, cons and a recommendation, as in Step 2 of `spec-ticket`.
The choice is expensive to reverse, or other tickets must follow it → read
`<skills>/spec-ticket/references/decision.md` and follow it before the options.
Any other choice: do not open that file.
The decision enters the spec through Step 6 of `spec-ticket`.

A local, reversible choice that follows the repository's pattern is not a
stop: decide it and record it in the task.

## Step 4 — Tasks

From 1 to 7, in execution order, each about one commit:

- **Do**: what changes (ponytail ladder; DRY at the place the spec names).
- **Files**: `[change]` with a checked path; `[create]` with a checked folder
  and naming pattern.
- **Test** `(planned)`: test name and why it fails before.
- **Verify**: confirmed command → expected result.
- **ACs** the task covers.

A task depends only on earlier ones, ends with a green build and tests and
brings its own test — there is no "final tests" task. Nothing outside the
spec. Human review `yes` → the test of each AC runs with the flag on and off.
It does not fit in 7 → the spec is too big: `spec-ticket` Step 6 to split it.

**Per repository**: branch and type from `git-conventions`; base = the PR
destination (urgent bug → `<hotfix-branch>`; library → `<release-branch>`; the
rest → `<base-branch>`; the project `CLAUDE.md` and `AGENTS.md`, whichever
exist, win over a default); the baseline command on the touched
modules; the "Done when" of the spec. Commands come from the same files, the
build files and the CI config; an unconfirmed command is a gap. A ticket with
a library and a service: one plan, with the repository on each task.

## Step 5 — Matrix and self-review

Matrix AC → tasks → expected evidence. Before saving, fix what fails in
three passes: **requirements** (every AC covered, nothing outside the spec),
**engineering** (checked paths, dependencies only backwards),
**quality** (each task with a confirmed test and command).

## Step 6 — Save and go on

A `## Plan` section in the same `.handoff.local.md` as `## Spec` (the
ticket's main repository, not the worktree). It is working state: it does
not go to the ticket nor to `docs/specs/`. Its language: "Language" in
`ste-writing`. Show the developer a 3-5 line summary
and go on to `implement-ticket`, without waiting for approval.

## Replan and fix

- **Replanning** (a ⛔ task with a blocker from `implement-ticket`): keep the
  ✅ tasks and rewrite from the stuck one. The blocker's Proposal is the
  starting point; the fallen assumption stays marked; one line in the "Plan
  log". A technology or architecture choice → Step 3. A change to an AC, the
  design or the scope → `spec-ticket` Step 6.
- **Fix** (a `self-review` blocker, a devcheck or QA report): each blocker
  or finding becomes a task at the end of the plan, numbered from the last
  one, with the report as evidence; up to 7 per round. The "Plan log" line
  names the source and the date ("fix from the devcheck report of
  2026-10-22") — that is how `dev-ticket` knows the report was handled.
- **Both**: before the first task, record the lessons, also those of the
  reports: `<skills>/dev-ticket/references/lessons.md`.
- **Leaving the loop**: the "Plan log" already has 2 lines for the same reason
  (same task, assumption or blocker) → `spec-ticket` Step 6, which shows the
  developer that the spec's bet is wrong.

## Template

```markdown
## Plan — <KEY>
Spec: <source> · Updated on: YYYY-MM-DD

| Repository | Branch | Base | Baseline | Done when |
|---|---|---|---|---|
| billing-api | feature/<SLUG> | <base-branch> | `<cmd>` → <filled in by the implementation> | `<cmd from the spec>` |

### Assumptions
| # | Assumption | Basis | How to validate | Status |
|---|---|---|---|---|
| A1 | ... | file:line / query | T1: ... | to validate · confirmed · fallen |

### Tasks
| T | Repository | Title | Status | Depends on | ACs |
|---|---|---|---|---|---|
| T1 | billing-api | ... | ⬜ | — | AC1 |

#### T1 — <title>
- Do: ...
- Files: [change] `path` — what · [create] `path` — what
- Test: `XSpec` "<case>" (planned) — fails before because ...
- Verify: `<cmd>` → <expected>
- Evidence: <filled in by the implementation>

### Matrix
| AC | Tasks | Expected evidence |
|---|---|---|

### Plan log
YYYY-MM-DD: <replanned from Tn — reason>
```

States: ⬜ pending · 🔄 in progress · ✅ done · ⛔ stuck.
