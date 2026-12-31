# Design

Why the pipeline is shaped the way it is.

## The problems it attacks

1. The agent delivers something that does not match the ticket.
2. Every developer drives the agent differently; a team needs one flow.
3. Quality drops and technical debt grows in generated code.
4. Tokens are wasted: no complete refinement before implementing, and an
   implementation that drifts from the design.

## Principles

Taken from agentic-engineering practice (spec-driven development, separated
generator and verifier, small always-loaded rules):

- **Spec before code, with a gate.** Specify → plan → tasks → implement. The
  developer approves the spec; nothing is implemented outside it. When the
  implementation diverges, it stops, the spec is updated (with a decision log
  line), and only then does it go on.
- **Verifiable acceptance criteria and a stop condition.** Each criterion says
  how it is proven; each task has a "done when" command.
- **Always / Ask first / Never limits**, in a short `AGENTS.md` that loads in
  every session. Short is a requirement, not a preference: the file costs
  tokens in every turn. New lines only after a real failure (the ratchet
  rule).
- **The generator is not the verifier.** `self-review` runs a separate
  verifier against the spec; `devcheck` is another person (or another
  agent with the same rubric).
- **A PR contract**: the DevReport states intent, proof, risk, the reviewer's
  focus and the QA script. Devcheck and QA consume it mechanically.
- **Review sized by criticality, merge by a human.** One rubric
  (`review-rubric`) decides what is a finding and what blocks, for people and
  for automated review alike.
- **Few tools, no overlap.** Each station has one skill; shared behavior lives
  in scripts, not in prose repeated across skills.
- **A neutral core, thin adapters.** `skills/` names actions ("ask the
  developer"), not the tools of one agent. What only one provider has lives in
  `adapters/<provider>/`: today, the role agents of Claude Code. Codex,
  Copilot and OpenCode read the same skills, so they have no adapter: `install.sh --target`
  changes only the folders, the way it installs the rules and the final text.
  `test/coupling.sh` enforces it.

## Stations

```
dev-ticket ─┬─ 1 spec-ticket      spec approved by the developer (gate)
            ├─ 2 plan-ticket      riskiest assumption first; tasks of ~1 commit
            ├─ 3 implement-ticket TDD, the plan to the letter; stuck → back to plan
            │    team-ticket      same, with one agent per repository
            ├─ 4 self-review      separate verifier; PRs + DevReport
            ├─ 5 devcheck         rubric; human merge into the QA branch
            ├─ 6 qa-ticket        team profile on top of qa-core
            └─ 7 ship-ticket      merges, releases, bumps, done
```

`dev-ticket` is the only entry a person needs: it reads the ticket status,
the comments and the local handoff file (`.handoff.local.md`) and calls the
right station. A ticket sent back by devcheck or QA returns to
`plan-ticket` in fix mode; two returns for the same reason send it back to
the spec.

## Where the agent stops

- **Spec**: interviews only on the gaps; the developer approves.
- **Plan**: stops only on a technology or architecture choice, or an "Ask
  first" item the spec does not cover.
- **Implement**: never asks. A stuck task is marked ⛔ and goes back to the
  plan with the next rung proposed. Missing infrastructure (Docker, database,
  VPN) stops and tells the developer.
- **Self-review**: asks each PR's destination and whether manual QA is needed.

## Deterministic scripts around the LLM

Every decision that does not need judgment is a script with no LLM, a fixed
one-line output and documented exit codes:

| Decision | Script |
|---|---|
| Does QA run, stop, or send back? | `qa-core/scripts/gate.sh` → `GO` / `STOP` / `SEND_BACK` / `LOCAL_ONLY` / `ERROR` |
| Is the ticket's commit deployed in QA? | `qa-core/scripts/deployed-version.sh` → `DEPLOYED` / `OUT` / `NOT_CHECKED` |
| Is the DevReport QA section complete? | `devcheck/scripts/check-devreport-qa.sh` |
| Any credential in the diff or the branch history? | `devcheck/scripts/scan-credentials.sh` |
| Which profile, branches and QA does this project have? | `qa-ticket/scripts/profile.sh` |
| Can this lesson enter the git history? | `dev-ticket/scripts/lessons.sh` |
| Publish the QA report and move the ticket | `qa-core/scripts/publish-report.sh` |

Why: the same input always gives the same answer, the scripts are tested
with fake binaries and no network, an automatic queue can call them without a
model, and the skill text only says what to do with each output.

Writes are guarded the same way: `DRY_RUN=1` turns every ticket write into a
`[dry-run]` line; a script that fails half-way says exactly what it already
wrote, so it is never blindly re-run (no duplicated comments or
attachments).

## Workflow rules encoded once

- Leaving Ready for QA always goes through QA (Ready for QA → QA → target):
  `jira.sh` does both moves, so no skill has to remember it.
- Status names differ between Jira sites, so they are regexes in
  `pipeline.env`, not strings in skills.
- The git host (GitHub or Bitbucket) is behind one interface,
  `githost.sh`.
- The tracker (Jira or GitHub Issues) is behind one interface, `tracker.sh`.
  The format of the ticket selects it. GitHub has no workflow, so labels hold
  the status and the estimate. In a public repository anyone can comment, so
  only a trusted author can write a spec or a DevReport.
- QA knowledge that differs per product (login, test data, external systems
  never to touch) lives in one profile per team; the QA skills do not change
  when a team joins.

## Lessons

A station records a failure or an unusual case only when a trigger of a closed
list occurs and the lesson changes another ticket. So a normal ticket spends no
tokens on it.

The lesson is a file in the project's repository, not a comment: a ticket can be
lost when the project changes its tracker or git host. Devcheck and QA do not
have the branch, so their report carries the lesson to the next station that
does. After the merge, `ship-ticket` opens one small PR, and a person merges it,
because a leak in the git history is permanent.

`retro-ticket` turns lessons into changes of the skills, on request. A retro at
each ship costs tokens and decides from one case, so `ship-ticket` only says
when 5 lessons are pending. The change is one PR in the toolkit, and a person
merges it. The ledger `docs/retro-ledger.tsv` goes in the same PR, so to merge
is to mark a lesson as handled. It has a hash and no text of the project.
Each change has a proof: agents with no context fail before it and pass after
it. `test/run-all.sh` limits the size of the skills, so a rule must earn its
place.

## References on demand

A `SKILL.md` is read in every ticket that goes through its station. **The
criterion for a file is the case, not the subject**: text that serves only one
case goes to a file in `references/` of the skill that owns it, and the skill
keeps only the case, and "read" with the path. Examples: a ticket that came back
from QA (`qa-core`), an epic (`spec-ticket`), a library (`ship-ticket`).

Text that a normal ticket reads stays in the skill, also when it is long: in
another file it costs the same tokens and one more read, and the agent can
forget to open it. A text of a few lines stays too, because its pointer costs
almost the same. `review-rubric` stays whole: an automated reviewer reads only
that file.

`retro-ticket` adds a row with its proof, and takes out a row that is obsolete.
The version is the commit of the toolkit. `test/references.sh` checks the paths
and the size of each skill, of their sum and of each reference, so a move cannot
hide growth.

## Decisions

A choice that is expensive to reverse, or that other tickets must follow, gets a
matrix and an ADR. The same trigger is for both, so a normal ticket reads and
writes nothing. The matrix has facts with a source and no scores: a weight can
change the winner, and a sum looks measured when it is not.

The ADR is in the repository, with the date in the name: two parallel branches
never take the same number, and the name keeps its meaning after a change of
tracker. `docs/adr/context.md` has the cost, the team and the business of the
project, so the developer answers one time.

Before a spec proposes, `spec-ticket` runs `memory.py`: a BM25 search in the
specs, the lessons, the ADRs and `docs/design.md` of the base branch. It prints
3 paths with an extract, so the agent opens one document and not all of them.
The index is in memory and lives for one search: there is nothing to maintain,
and nothing gets old. The search compares words, so the agent writes them in the
language of the documents. With no Python 3 or no FTS5, the agent uses
`git grep`. `plan-ticket` does not search: it uses what the spec cites. The
measurement is in `docs/adr/2026-12-30-bm25-memory-search.md`. When a choice
needs an ADR, one `git grep` still lists the status of each ADR.

## Safety

- Production is read-only; QA is shared, so test data is marked
  `qa-<SLUG>` and removed at the end.
- The QA browser is always a separate headless session, never the person's
  own browser (often logged in to production). A `PreToolUse` hook, which the
  person registers, blocks production hosts for browser tools.
- Personal data is masked before it reaches the model context or a report.
- Tokens reach `curl` through `-K` from a process substitution, never on the
  command line or in output.
