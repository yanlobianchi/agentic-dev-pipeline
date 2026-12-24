---
name: team-ticket
description: Use when a ticket plan (`## Plan` in `.claude.local.md`) has tasks in more than one repository (backend, front-end, library) and the developer wants to implement them in parallel with Claude Code agent teams (requires `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` in the session, and one `--add-dir <repo>` per repository) — "build the team", "agent teams for ticket X", "parallelize the tasks", "create the teammates".
---

# Team per ticket (lead)

A variant of station 3 (`implement-ticket`) for a plan with more than one
repository. You are the lead: you hand out the plan's tasks, review, commit
and record status in the plan. The teammates implement and follow
`teammate.md` (in this folder), each with the agent of its repository:

| Repository | Agent |
|---|---|
| JVM service (Grails, Micronaut, Spring Boot) | `backend` |
| Angular app | `frontend-angular` |
| library consumed by other repositories, Angular or JVM (component library, shared helpers, Gradle plugins) | `library` |

The `implement-ticket` rules (preparation, TDD, commit, push, "Stuck",
closing) apply to you; this skill only says what changes with a team.

## 1. Prerequisites (stop if any is missing)
- `## Plan` in the main repository's `.claude.local.md`, with tasks in more than one repository. No plan → `plan-ticket`.
- `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` in the session (`env | grep AGENT_TEAMS`). Missing → ask the developer to reopen with the variable and with `--add-dir <repo>` for each repository of the plan.
- The absolute path of each repository (`ls` each one). Not found → ask the developer.
- The `implement-ticket` preparation done by you in each repository: branch, baseline recorded.

## 2. Tasks
One task (`TaskCreate`) per plan task, with `T<n>` in the title and the plan's "Depends on" as the dependency.

## 3. Create the teammates
One teammate per repository, with the agent from the table. Creation prompt, in this form and nothing else:

```
Ticket: <TICKET>. Repository: <absolute path>. Spec: <absolute path of the spec>.
Plan: <absolute path of the main repository's .claude.local.md>, section ## Plan.
Your tasks, in this order: <T..>. Start with <T..>. Dependencies: <T.. waits for T.. of <teammate>, one per pair> | none.
Teammates: <name> (<repository>), ...
```

The spec and the plan are the source; the contract lives in them, out of the prompt. Teammate name: `<role>-<ticket>` (e.g. `lib-proj999`). A teammate whose task waits for another can already work against the spec contract, with simulated data in the test (endpoint); one that uses a new library API waits for the snapshot. Its commit comes after its dependencies are ✅.

## 4. Review each report
A report outside the `teammate.md` format → send it back asking for the format. With the report:
1. Run the task's Verify yourself in the teammate's repository and read the output.
2. Compare the diff (`git -C <repo> diff`) with the plan task and the spec contract; `ponytail:ponytail-review` on the diff.
3. BLOCKED → it is the "Stuck" of `implement-ticket`: record the blocker in the task and call `plan-ticket`. A contract change: stop the affected teammates until the plan (or the spec) is redone and tell everyone.
4. Approved → commit, push and Evidence per steps 5 to 7 of `implement-ticket`; mark ✅ in the plan, answer the teammate `T<n> committed` (that releases its next task) and release the dependent task. An app task that uses the library: publish the library snapshot first ("ticket with a library and a service" paragraph of `implement-ticket`; an npm library: the snapshot command comes from its CLAUDE.md/AGENTS.md, and without it, it is missing infrastructure: tell the developer what is missing).
5. FINDINGS → become a fix task in the plan through `plan-ticket`; every finding leaves with an owner.

## 5. Close
All ✅ → the `implement-ticket` Closing, run by you in each repository. Shut the teammates down and go on to `self-review`.

## Common mistakes
| Mistake | Fix |
|---|---|
| Two teammates in the same repository or file | One teammate per repository; tasks of the same repository in sequence |
| A teammate committed or touched another repository | Undo it with the developer; reinforce `teammate.md` in the next prompt |
| Accepting DONE without running the Verify | Step 4.1, always |
| Changing a contract only in the conversation | Every change goes through `plan-ticket` (and `spec-ticket` Step 6 when it changes the spec) before going on |
| `/resume` expecting the teammates back | They do not come back; recreate them from the ⬜ and 🔄 tasks of the plan |
| A teammate "idle" with a background run and no notice | Check the run's artifacts (`build/test-results`, logs) and ask for the `teammate.md` notice |
