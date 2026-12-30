---
name: dev-ticket
description: >
  Use when the user wants to develop, analyze, implement, start, pick up or
  continue a ticket by its key or link: Jira (PROJ-123, https://…/browse/PROJ-123)
  or GitHub Issues (#9, owner/repo#9, https://github.com/…/issues/9).
---

# Develop a ticket (pipeline entry point)

Router of the pipeline in `CLAUDE.md` or `AGENTS.md`. It reads the ticket
state, invokes the station skill in this session, reads the state again and
goes on. The rules of each station live in its own skill.

`<skills>` is the folder that contains this skill's folder: in a command,
replace it with the absolute path.

Every read and write of the ticket goes through
`bash <skills>/dev-ticket/scripts/tracker.sh`, below `<tracker>`. Read
`<skills>/dev-ticket/references/tracker.md` first: operations, stages, exit
codes, and what to do with no credential.

Before your first answer, read "Language" in `ste-writing`: the language to
talk to the person in, and to write in.

## Read the state

1. **Tracker** (wins over local): `<tracker> read <ref>` gives the `stage`,
   the `estimate`, the spec comment, the DevReport and the devcheck and QA
   reports. Only a comment with `trusted: true` counts.
2. **Local**: `.handoff.local.md` of the ticket's main repository (the main
   clone, not a worktree), sections `## Spec` and `## Plan`;
   `docs/specs/<SLUG>.md` on the branch. A saved spec is an approved spec
   (`spec-ticket` only saves after its gate).

## Take the ticket

A ticket (not an epic) in `backlog`, `ready-for-dev` or `in-progress` with an
empty `estimate`: before routing, propose a value to the developer, with one
sentence of justification from the description (format `30m`, `4h`, `1d 4h`).
Many workflows refuse the move to review without it.

Then, before routing, without asking, run `<tracker> take <id> [estimate]`
for a ticket (not an epic) in `backlog` or `ready-for-dev`, or in
`in-progress` with a new estimate. It saves the estimate, assigns the ticket
to the requester and moves it to In Progress.

A refused transition (required field) or no path to In Progress: follow the
routing and tell the developer what was missing.

## Route: the first row that matches

| State | Station |
|---|---|
| Stage `ambiguous` | stop: show the status labels and ask which one is right. `<tracker> status <id> <stage>` leaves only that one |
| Stage `unknown` | decide from the name in `status`, and tell the developer which `PIPE_*` setting can hold it |
| Stage `done` | stop: the ticket left the dev pipeline |
| Stage `peer-review` | stop: the devcheck belongs to someone else. A devcheck request from someone who did not author the commits → `devcheck` |
| Stage `ready-for-qa` or `qa` | `qa-ticket` (the team profile comes from the ticket's project) |
| Stage `ready-for-release` | `ship-ticket` |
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
asking permission between stations. The stops are the empty estimate when
taking the ticket and the stations' own stops: the spec gate, a technology
or architecture choice in the plan, the `self-review` questions (manual QA,
human review, PR destination).

The text or the script of a station did not fit the case → add a line
`Workaround: <what did not fit>` to `.handoff.local.md`.

Stop after a `self-review` with no blockers and tell the developer: the next
step is the devcheck, done by another person.
