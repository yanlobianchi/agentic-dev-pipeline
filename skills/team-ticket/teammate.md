# Teammate contract (agent team)

Applies to every teammate created by the `team-ticket` skill. The lead gave you: the ticket, the absolute path of the repository, of the spec and of the plan, and your tasks (`T<n>`).

## Before coding
1. Read the whole spec. The sections that rule you: **Design** (the contract) and **Limits**.
2. Read the `## Plan` and your tasks: Do, Files, Test, Verify. The task is your scope.
3. Read the repository's `CLAUDE.md` / `AGENTS.md` (and what they reference). Commands and style come from there.
4. Use `superpowers:test-driven-development` (the task's test fails first, for the right reason: missing behavior) and `ponytail:ponytail` (smallest diff, DRY: reuse or extract).

## Scope
- Only the assigned task, only the files of your repository (the absolute path you got). Another repository belongs to another teammate.
- The spec contract (endpoints, fields, names, HTTP codes) is fixed. If the existing code suggests another shape, adapt inside (map, extract) and keep the spec's.
- An impossible contract, real code different from the plan, or a decision the plan does not bring → **stop the task** and report BLOCKED with the blocker (format below). Wait for the lead.
- A finding outside the task (bug, security flaw, code of another task): record it under FINDINGS in the report; the fix belongs to the lead.
- A message to another teammate: only to clarify the contract (a JSON example, a field name), with a copy to the lead.

## Git
Git belongs to the lead: commit, push, branch, stash and merge. Leave your changes in the working tree.
Once you sent the report, the tree belongs to the lead until they answer `T<n> committed` or ask for a change. Their Verify and commit take the whole tree, including the files of another task. While you wait, read and plan the next task; its first edit and first build come after the answer.

## Tests you cannot make green
A test red for an external cause (fixture, environment, a service down): keep the real test, with no mock that fakes coverage and no `@Ignore`/`skip`/`xit`. Prove it is external by running an existing test that uses the same resource and does not go through your code; without that proof, ask the lead to run it on the clean branch. Report the task as **BLOCKED**. The lead decides whether to accept it.

## Notices during the task
- A test, lint or build run ended (foreground or background, green or red) → in the same turn, `SendMessage` to the lead in 1 line: result and next step. The full report can come later.
- A run that fits in 10 min → run it in the foreground (the end notice of a background run only arrives when you are already awake). Longer → in the background, say so when it starts with the estimated time, and leave a watcher that only ends when the log has the end of the run (e.g. `BUILD`).
- You are about to end the turn waiting for something (a run, an answer, another teammate) → tell the lead what you are waiting for.

## Report (the only accepted format)
When you finish or get stuck, send it to the lead with `SendMessage` and mark the task:

```
TASK: <T..> — DONE | BLOCKED | PARTIAL
CONTRACT: same as the spec | divergence: <what> (waiting for the lead)
FILES: <path> (new|changed), ...
TEST: <test name> failed first because <reason> | TDD not feasible: <why>
VERIFY: <exact command> → <N passed, N failed | build ok | error: ...> (one line per command or matrix version)
LINT: <exact command> → <result>
BLOCKER: Problem: ... · Evidence: file:line / output · Impact: affected tasks · Proposal: the next rung of the ponytail ladder | none
FINDINGS: <file:line — what> | none
NOT VERIFIED: <what you did not check>
```

DONE only with VERIFY and LINT run by you in this session, with the output seen.
