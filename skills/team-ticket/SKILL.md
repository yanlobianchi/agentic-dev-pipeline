---
name: team-ticket
description: Use when a ticket plan (`## Plan` in `.handoff.local.md`) has tasks in more than one repository (backend, front-end, library) and the developer wants to implement them in parallel, with one agent per repository — "build the team", "agent teams for ticket X", "parallelize the tasks", "create the teammates".
---

# Team per ticket (coordinator)

`<skills>` is the folder that contains this skill's folder: in a command or a
prompt, replace it with the absolute path.

A variant of station 3 (`implement-ticket`) for a plan with more than one
repository. You are the coordinator: you hand out the tasks, answer contract
questions, review, commit and record status in the plan. One agent per
repository implements, in the clone of that repository.

| Repository | Role |
|---|---|
| JVM service (Grails, Micronaut, Spring Boot) | `backend` |
| Angular app | `frontend-angular` |
| library consumed by other repositories, Angular or JVM (component library, shared helpers, Gradle plugins) | `library` |

The `implement-ticket` rules (preparation, TDD, commit, push, "Stuck",
closing) apply to you; this skill only says what changes with a team.

## 1. Prerequisites (stop if any is missing)
- `## Plan` in the main repository's `.handoff.local.md`, with tasks in more than one repository. No plan → `plan-ticket`.
- The session runs agents in parallel and meets the "Session requirement" in the descriptions of the role agents, when it has them (check it with a command). Not met → tell the developer what the requirement asks for.
- The absolute path of each repository (`ls` each one). Not found → ask the developer.
- The `implement-ticket` preparation done by you in each repository: branch, baseline recorded.

## 2. Brief: one file per repository
An agent gets its tasks and its contract, not the whole plan. Cut them from the files, without retyping, into a temporary folder outside the repositories:

```bash
{ awk '/^## /{p=/^## (Acceptance criteria|Design|Limits)/} p' <spec>
  awk '/^##/{p=/^#### T(2|4) /} p' <plan>; } > <temp>/<TICKET>-<repository>.md
```

Then delete from it what concerns only the other repositories. A contract shared by two repositories stays, with the same text, in both briefs.

## 3. Start the agents
One agent per repository, all in parallel, with the role agent of the table when the session has it. Name: `<role>-<ticket>` (e.g. `library-proj999`). Follow the tasks and their "Depends on" in the session's task list, when it has one. Prompt, in this form and nothing else:

```
Ticket: <TICKET>. Repository: <absolute path>.
Read and follow: <skills>/team-ticket/teammate.md and <skills>/team-ticket/roles/<role>.md
Brief: <absolute path>.
Your tasks, in this order: <T..>. Dependencies: <T.. waits for T.. of <agent>, one per pair> | none.
Other agents: <name> (<repository>), ...
```

An agent whose task waits for another can already work against the contract, with simulated data in the test (endpoint); one that uses a new library API waits for the snapshot. Its commit comes after its dependencies are ✅.

## 4. Review each report
A report outside the `teammate.md` format → send it back asking for the format. With the report:
1. Run the task's Verify yourself in the agent's repository and read the output.
2. Compare the diff (`git -C <repo> diff`) with the plan task and the spec contract; `ponytail:ponytail-review` on the diff.
3. BLOCKED by a contract question → section 5. Any other BLOCKED → it is the "Stuck" of `implement-ticket`: record the blocker in the task and call `plan-ticket`.
4. Approved → commit, push and Evidence per steps 5 to 7 of `implement-ticket`; mark ✅ in the plan, answer the agent `T<n> committed` (that releases its next task) and release the dependent task. An app task that uses the library: publish the library snapshot first ("ticket with a library and a service" paragraph of `implement-ticket`; an npm library: the snapshot command comes from its CLAUDE.md/AGENTS.md, and without it, it is missing infrastructure: tell the developer what is missing).
5. FINDINGS → become a fix task in the plan through `plan-ticket`; every finding leaves with an owner.

## 5. Contract question
1. Decide from the spec. The spec has no answer, or the contract must change → "Stuck": stop the affected agents until the plan (or the spec) is redone, then tell everyone.
2. Write the answer, `Contract answer: <question> → <decision> (<spec section>)`, in the "Plan log" and in the brief of each affected repository.
3. Give the same text to each affected agent, not only to the one that asked: a message when the session has them, or a resume of the agent that ended.

An agent that ended and cannot be resumed: start a new one with the same prompt, plus its last report and the answer (or `T<n> committed`).

## 6. Close
All ✅ → the `implement-ticket` Closing, run by you in each repository. Close the agents, delete the briefs and go on to `self-review`.

## Common mistakes
| Mistake | Fix |
|---|---|
| Two agents in the same repository or file | One agent per repository; tasks of the same repository in sequence |
| An agent committed or touched another repository | Undo it with the developer; reinforce `teammate.md` in the next prompt |
| Accepting DONE without running the Verify | Step 4.1, always |
| Changing a contract only in the conversation | An answer goes to the briefs; a change goes through `plan-ticket` (and `spec-ticket` Step 6 when it changes the spec) before going on |
| A resumed session expecting the agents back | They may not come back; recreate them from the ⬜ and 🔄 tasks of the plan |
| An agent "idle" with a background run and no notice | Check the run's artifacts (`build/test-results`, logs) and ask for the `teammate.md` notice |
