---
name: dev-ticket
description: >
  Use when the user wants to develop, analyze, implement, start, pick up or
  continue a Jira ticket by its key or link (PROJ-123, https://…/browse/PROJ-123).
---

# Develop a ticket (pipeline entry point)

Router of the pipeline in `CLAUDE.md` or `AGENTS.md`. It reads the ticket
state, invokes the station skill in this session, reads the state again and
goes on. The rules of each station live in its own skill.

## Read the state

1. **Jira** (wins over local): status and Original Estimate (`timetracking`);
   the `# Spec — <TICKET>` comment, the DevReport and the devcheck and QA
   reports (`getJiraIssue` with comments, paging until the last one).
2. **Local**: `.handoff.local.md` of the ticket's main repository (the main
   clone, not a worktree), sections `## Spec` and `## Plan`;
   `docs/specs/<TICKET>.md` on the branch. A saved spec is an approved spec
   (`spec-ticket` only saves after its gate).

## Take the ticket

A ticket (not an epic) in **Backlog**, **Ready for Dev** or **In Progress**
with an empty **Original Estimate**: before routing, propose a value to the
developer, with one sentence of justification from the description, and save
what they decide with `editJiraIssue`: `{"timetracking": {"originalEstimate": "4h"}}`
(format `30m`, `4h`, `1d 4h`). Many workflows refuse the move to review
without it.

A ticket (not an epic) in **Backlog** or **Ready for Dev**: before routing,
without asking,
1. put the requester (`atlassianUserInfo`) in the `assignee` field;
2. take the status to **In Progress**: list the transitions
   (`getTransitionsForJiraIssue`) and apply one at a time. Read the status
   again at the end.

A refused transition (required field) or no path to In Progress: follow the
routing and tell the developer what was missing.

## Route: the first row that matches

| State | Station |
|---|---|
| Status Released, Done or Invalid | stop: the ticket left the dev pipeline |
| Status Peer Review | stop: the devcheck belongs to someone else. A devcheck request from someone who did not author the commits → `devcheck` |
| Status Ready for QA or QA | `qa-ticket` (the team profile comes from the ticket's project) |
| Status Ready for Release | `ship-ticket` |
| A devcheck or QA report newer than the DevReport and missing from the "Plan log" (ticket sent back) | `plan-ticket`, fix mode |
| `self-review` in this session ended with blockers | `plan-ticket`, fix mode |
| No spec in any destination | `spec-ticket` |
| Spec, no `## Plan` | `plan-ticket` |
| A ⛔ task in the plan | `plan-ticket`, replanning |
| ⬜ or 🔄 tasks in 3 or more repositories, or in 2 repositories with 2 or more each, and the session can open the team (below) | `team-ticket` |
| ⬜ or 🔄 tasks, or all ✅ and a service repository still lacks its release-footer commit | `implement-ticket` |
| All ✅ and the release-footer commit in each service repository (libraries and infrastructure repositories do not take one) | `self-review` |

The session can open the team when it runs agents in parallel and meets the
"Session requirement" in the descriptions of its role agents (`backend`,
`frontend-angular`, `library`): check it with a command. With no such agents
there is no requirement. A plan for a team in a session that cannot open it:
continue with `implement-ticket` and tell the developer, in one line, that the
plan fits a team and what the requirement asks for.

Epic: `spec-ticket` ends in child tickets; stop there. Each child enters
later through `dev-ticket`.

## Go on

After each station, read the state again and run the next row, without
asking permission between stations. The stops are the empty Original
Estimate when taking the ticket and the stations' own stops: the spec gate,
a technology or architecture choice in the plan, the `self-review` questions
(manual QA, human review, PR destination).

Stop after a `self-review` with no blockers and tell the developer: the next
step is the devcheck, done by another person.
