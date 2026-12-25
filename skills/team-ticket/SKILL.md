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
- The rules of the agents open by path: `ls <skills>/team-ticket/teammate.md <skills>/team-ticket/roles/*.md` (the skill folder can be a link, which `find` does not follow). The agents read them, not you.
- The `implement-ticket` preparation done by you in each repository: branch, baseline recorded.

## 2. Write the briefs, before any agent starts
One file per repository, in a temporary folder outside the repositories. A brief has the acceptance criteria, the contract and the limits of the spec (for a bug: the root cause, the fix and the regression test), and the tasks of that repository; the rest of the spec and of the plan stays with you. Run this for each one, with its task numbers:

```bash
{ awk '/^## /{p=/^## (Acceptance criteria|Design|Root cause|Fix|Regression test|Limits)/} p' <spec>
  awk '/^##/{p=/^#### T(2|4) /} p' <plan>; } > <temp>/<SLUG>-<repository>.md
```

Then delete from it what concerns only the other repositories. A contract shared by two repositories stays, with the same text, in both briefs.

## 3. Start the agents
One agent per repository, all in parallel, with the role agent of the table when the session has it. Name: `<role>-<SLUG>`, in lowercase. Each one starts with an empty context: it must not inherit this conversation, which holds the whole plan and is paid again by every agent. A start tool that copies the conversation by default has an option to turn the copy off: use it. Follow the tasks and their "Depends on" in the session's task list, when it has one. Prompt, in this form and nothing else:

```
Ticket: <id of tracker.sh read>. Repository: <absolute path>.
Read and follow: <skills>/team-ticket/teammate.md and <skills>/team-ticket/roles/<role>.md
Brief: <absolute path>.
Your tasks, in this order: <T..>. Dependencies: <T.. waits for T.. of <agent>, one per pair> | none.
Other agents: <name> (<repository>), ...
```

An agent whose task waits for another can already work against the contract, with simulated data in the test (endpoint); one that uses a new library API waits for the snapshot. Its commit comes after its dependencies are ✅.

Your next action is to wait for a report, with the session's wait tool for agents. Take the report through section 4 or 5, then call the wait tool again, until every task is ✅ or ⛔: an agent with no report yet is still working. A session with no wait tool wakes you on each report.

## 4. Review each report
A report outside the `teammate.md` format → send it back asking for the format. With the report:
1. Run the task's Verify yourself in the agent's repository and read the output.
2. Compare the diff (`git -C <repo> diff`) with the plan task and the spec contract; `ponytail:ponytail-review` on the diff.
3. BLOCKED by a contract question → section 5. Any other BLOCKED → it is the "Stuck" of `implement-ticket`: record the blocker in the task and call `plan-ticket`.
4. Approved → commit, push and Evidence per steps 5 to 7 of `implement-ticket`; mark ✅ in the plan, answer the agent `T<n> committed` (that releases its next task) and release the dependent task. An app task that uses the library: publish the library snapshot first ("ticket with a library and a service" paragraph of `implement-ticket`; an npm library: the snapshot command comes from its CLAUDE.md/AGENTS.md, and without it, it is missing infrastructure: tell the developer what is missing).
5. FINDINGS → become a fix task in the plan through `plan-ticket`; every finding leaves with an owner.

## 5. Contract question
1. The decision is yours, and the work goes on: print the whole spec again (`cat <spec>`) and look for the sentence that answers, also in the parts the brief left out (Goal, Decision log). "The spec leaves it open" is valid only after this reading, with no sentence found; then, or when the contract must change → "Stuck": stop the affected agents until the plan (or the spec) is redone, then tell everyone.
2. Write the answer, `Contract answer: <question> → <decision> ("<sentence of the spec>")`, in the "Plan log" and in the brief of each affected repository.
3. Give the same text to every agent that reads or writes that field, not only to the one that asked: a message when the session has them, or a resume of the agent that ended (a message may not wake it). One that already reported DONE: compare its diff with the answer, and resume it only when they differ.

An agent that ended and cannot be resumed: start a new one with the same prompt, plus its last report and the answer (or `T<n> committed`).

## 6. Close
All ✅ → the `implement-ticket` Closing, run by you in each repository. Close the agents, delete the briefs and go on to `self-review`.

## Common mistakes
| Mistake | Fix |
|---|---|
| Two agents in the same repository or file | One agent per repository; tasks of the same repository in sequence |
| An agent committed or touched another repository | Undo it with the developer; reinforce `teammate.md` in the next prompt |
| Agents started before the briefs exist, or a brief with the whole spec or plan | Section 2 first, with its command |
| An agent that inherited the conversation of the coordinator | Start it again with an empty context: section 3 |
| Closing the work after the first report, with another agent still working | Wait again: section 3, last paragraph |
| Accepting DONE without running the Verify | Step 4.1, always |
| Changing a contract only in the conversation | An answer goes to the briefs; a change goes through `plan-ticket` (and `spec-ticket` Step 6 when it changes the spec) before going on |
| A resumed session expecting the agents back | They may not come back; recreate them from the ⬜ and 🔄 tasks of the plan |
| An agent "idle" with a background run and no notice | Check the run's artifacts (`build/test-results`, logs) and ask for the `teammate.md` notice |
