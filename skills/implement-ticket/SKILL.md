---
name: implement-ticket
description: >
  Use when a ticket (PROJ-123, #9) has an implementation plan (`## Plan` in
  `.handoff.local.md`) with a pending or in-progress task — implementing the
  ticket, resuming the implementation or closing the last task.
---

# Ticket implementation

`<skills>` is the folder that contains this skill's folder: in a command,
replace it with the absolute path.

Station 3 of the pipeline (`CLAUDE.md` or `AGENTS.md`): `plan-ticket` →
**implement** → `self-review`. Input: the `## Plan` of `.handoff.local.md` in
the ticket's main repository (not the worktree one, which may disappear); task
status is saved there. It follows the plan to the letter, task by task, and
**asks the developer nothing**: what the plan does not decide goes back to
`plan-ticket` (section "Stuck").

## Preparation

1. `git status` in each repository of the plan: separate what was already
   changed from what belongs to the ticket. Someone else's change never goes
   into the commit.
2. The branch of each repository per `git-conventions`, with the plan's name
   and base (create it when missing).
3. **Baseline**: run the plan's baseline command and record the result in the
   repository table, with the failures that already existed. `self-review`
   uses that line to tell a new failure from an old one.
4. **Resume** (there is a 🔄 or ✅ task): read the plan and the `git log`
   again — the conversation's memory is not proof. Run the check of the last
   ✅ again if anything after it may have invalidated it.

## Per task, in plan order

1. Mark 🔄 in the plan.
2. **TDD** (`superpowers:test-driven-development`): the plan's test comes
   first and fails **for the right reason** — missing behavior, not a
   compilation or fixture error. TDD not feasible → one line in the Evidence
   saying why.
3. **The smallest code that passes** (`ponytail:ponytail`), only in the
   task's files. A local, reversible choice that follows the repository's
   pattern: decide it and record it in the Evidence.
4. **Verify** with the task's command. Only the output you saw counts: the
   tests were discovered and ran (exit 0 is not enough), with no skip and no
   hidden filter; a count only when read in the output.
5. **Commit**: tests and linters first; `git add <task paths>`, never `-A`;
   check `git diff --cached`; message per `git-conventions`; no `--no-verify`.
6. **Push** the ticket branch, after
   `bash <skills>/devcheck/scripts/scan-credentials.sh origin/<plan base>`
   with no finding (exit 0, or each candidate read and accepted as a safe
   form: read `<skills>/review-rubric/references/security.md` first). A green
   test means commit and push: the worktree may disappear, and the
   release-footer commit needs an upstream.
7. Write the Evidence in the task (command, output read, hash) and mark ✅.

An assumption-validation task: run its Verify, write the result in the
Evidence and in the assumption Status. Confirmed → ✅; fallen → "Stuck".

A ticket with a library and a service: the service task publishes the library
snapshot, without asking. Only a snapshot, never a release. Before you publish,
and when it fails, read `<skills>/self-review/references/library-snapshot.md`.

## Stuck

Any of these blocks the task:

- 3 attempts with no change in the evidence seen (on the 2nd, narrow the
  hypothesis);
- a plan assumption fell;
- the real code does not match the plan (file, contract, behavior);
- the path needs a business rule, contract, security, data or architecture
  decision the plan does not bring;
- passing would need removing a test, weakening an assert or adding a linter
  or coverage exclusion;
- the next step is an "Ask first" item of `CLAUDE.md` or `AGENTS.md` the plan
  does not bring, or a destructive action;
- the credential scan found something.

Action, in this order:

1. Mark ⛔ and write in the task:
   ```
   Blocker — Problem: ... · Evidence: file:line / output (no secret) ·
   Impact: affected tasks · Proposal: the next rung of the ponytail ladder
   (not the jump to the heavy solution)
   ```
2. Call `plan-ticket` to replan. It decides whether the case goes back to
   the developer (a technology or architecture choice, or a spec change
   through `spec-ticket` Step 6).

A task that depends on the stuck one waits for the new plan. **Missing
infrastructure** (Docker, database, network, VPN, registry credential) is not
a reasoning failure: stop and tell the developer what is missing.

| Thought | Reality |
|---|---|
| "Just this once I weaken the assert" | Stuck. The assert is the acceptance criterion. |
| "I ask the developer real quick" / "I leave the question ready for them" | Record the blocker and call `plan-ticket`; it takes it to the developer when needed. |
| "Exit 0, it passed" | Only the output read counts: tests discovered and run. |
| "I commit everything with `-A`" | Only the task paths. |
| "I move to the next one and come back later" | The dependent task waits for the new plan. |

## Closing

1. All ✅ → run the "Done when" of each repository.
2. Check the AC → evidence matrix against what was seen. A failing AC reopens
   its task; stuck again → "Stuck".
3. Release-footer commit per `git-conventions`, as the last commit of each
   service repository (libraries and infrastructure repositories do not take
   one). A fix round with new commits → a new release-footer commit at the end.
4. A short report: tasks, evidence per AC, commits. Allowed sentence: "no new
   failure compared to the baseline, within the validated scope" — never
   "zero regressions".

Next station: `self-review`.
