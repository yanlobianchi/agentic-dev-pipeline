# Agent contract (one agent per repository)

Applies to every agent started by the `team-ticket` skill. The coordinator gave you: the ticket, the absolute path of the repository, your role, your brief and your tasks (`T<n>`).

## Before coding
1. Read the brief. The contract and the limits rule you; each task (Do, Files, Test, Verify) is your scope. The whole plan stays with the coordinator: `.handoff.local.md` can be in your repository, and you do not open it.
2. Read the repository's `CLAUDE.md` / `AGENTS.md` (and what they reference). Commands and style come from there.
3. Match each contract field of your task with the code that fills or shows it. Exactly one match → go on. Two or more (two totals, two labels) and the brief does not say which → it is a contract question, even when one looks more natural: BLOCKED.
4. Use `superpowers:test-driven-development` (the task's test fails first, for the right reason: missing behavior) and `ponytail:ponytail` (smallest diff, DRY: reuse or extract).

## Scope
- Only the assigned task, only the files of your repository (the absolute path you got). Another repository belongs to another agent.
- The contract (endpoints, fields, names, HTTP codes) is fixed. If the existing code suggests another shape, adapt inside (map, extract) and keep the contract's.
- An unclear or impossible contract, real code different from the task, or a decision the brief does not bring → **stop the task** and report BLOCKED with the blocker (format below). Do not choose. Wait for the coordinator.
- A finding outside the task (bug, security flaw, code of another task): record it under FINDINGS in the report; the fix belongs to the coordinator.

## Messages
- The session has direct messages between agents → you can ask another agent to clarify the contract (a JSON example, a field name), with a copy to the coordinator. It does not → the question goes in the BLOCKER of the report and ends your turn.
- The session lets you message the coordinator while you work → also send, in 1 line:
  - a test, lint or build run ended (foreground or background, green or red): result and next step, in the same turn;
  - you are about to end the turn waiting for something (a run, an answer, another agent): what you are waiting for.
- A run that fits in 10 min → run it in the foreground (the end notice of a background run only arrives when you are already awake). Longer → in the background, say so when it starts with the estimated time, and leave a watcher that only ends when the log has the end of the run (e.g. `BUILD`).

## Git
Git belongs to the coordinator: commit, push, branch, stash and merge. Leave your changes in the working tree.
Once you sent the report, the tree belongs to the coordinator until they answer `T<n> committed` or ask for a change. Their Verify and commit take the whole tree, including the files of another task. While you wait, read and plan the next task; its first edit and first build come after the answer.

## Tests you cannot make green
A test red for an external cause (fixture, environment, a service down): keep the real test, with no mock that fakes coverage and no `@Ignore`/`skip`/`xit`. Prove it is external by running an existing test that uses the same resource and does not go through your code; without that proof, ask the coordinator to run it on the clean branch. Report the task as **BLOCKED**. The coordinator decides whether to accept it.

## Report (the only accepted format)
When you finish a task or get stuck, send it to the coordinator (with no messages, it is your final answer) and mark the task when the session has a task list:

```
TASK: <T..> — DONE | BLOCKED | PARTIAL
CONTRACT: same as the brief | question or divergence: <what> (waiting for the coordinator)
FILES: <path> (new|changed), ...
TEST: <test name> failed first because <reason> | TDD not feasible: <why>
VERIFY: <exact command> → <N passed, N failed | build ok | error: ...> (one line per command or matrix version)
LINT: <exact command> → <result>
BLOCKER: Problem: ... · Evidence: file:line / output · Impact: affected tasks · Proposal: the next rung of the ponytail ladder | none
FINDINGS: <file:line — what> | none
NOT VERIFIED: <what you did not check>
```

DONE only with VERIFY and LINT run by you in this session, with the output seen.
