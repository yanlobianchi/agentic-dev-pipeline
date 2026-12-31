# agentic-dev-pipeline

[![tests](https://github.com/yanlobianchi/agentic-dev-pipeline/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/yanlobianchi/agentic-dev-pipeline/actions/workflows/tests.yml?query=branch%3Amain)

English | [Português](README.pt-BR.md)

A ticket-to-release development pipeline for [Claude Code](https://claude.com/claude-code),
with install targets for Codex CLI and GitHub Copilot CLI:
one skill per station, from the ticket (Jira or GitHub Issues) to the merged release, with the
decisions that need no judgment moved into small, tested shell scripts.

Say "work on PROJ-123" or "work on #9" in Claude Code. `dev-ticket` reads the ticket's state
and calls the right station: spec, plan, implement, self-review, devcheck,
QA or ship. The devcheck is the complete review of a ticket before QA. Each
station has a gate, an evidence rule and an exit criterion, so the agent
builds what the ticket asks for, proves it, and stops where a person has to
decide.

The pipeline works in any language: it talks to you and writes its reports in
the one that you ask for, or in the one that you write in. Only the headings
and labels that the scripts read stay in English.

[![Ticket flow in seven stations: spec-ticket, plan-ticket, implement-ticket or team-ticket, self-review, devcheck, qa-ticket and ship-ticket, with dev-ticket as the entry and retro-ticket on request. For each station: what it does, when the ticket goes on, what a person decides and the output. A blocker, a critical finding or a QA rejection takes the ticket back to the plan.](docs/images/flow.en.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538551940)

Click the diagram to open it in Miro, or see the [full-size SVG](docs/images/flow.en.svg).

## Why

Coding agents tend to drift from the ticket, every developer drives them
differently, generated code accumulates debt, and tokens go into rework.
The pipeline applies spec-driven, agentic-engineering practices to that:

- **Spec before code, with a gate.** Acceptance criteria say how each one is
  proven; nothing is built outside the approved spec.
- **The generator is not the verifier.** A separate verifier checks the work
  against the spec; devcheck uses one shared rubric.
- **A PR contract.** The DevReport (intent, proof, risk, reviewer focus, QA
  script) is what devcheck and QA consume.
- **Deterministic where possible.** Gates, version checks, credential scans
  and report publishing are scripts with one-line outputs and exit codes,
  tested with no network.
- **Short always-loaded rules.** `AGENTS.md` stays near 60 lines; a line is
  added only after a real failure.

More in [docs/design.md](docs/design.md).

## What is inside

| Station | Skill | What it does |
|---|---|---|
| Entry | [`dev-ticket`](skills/dev-ticket/SKILL.md) | Reads status, comments and the local handoff; routes to the station. |
| 1 | [`spec-ticket`](skills/spec-ticket/SKILL.md) | Root cause for bugs, researched options for complex work, testable acceptance criteria. |
| 2 | [`plan-ticket`](skills/plan-ticket/SKILL.md) | Tasks of about one commit, each with a test and a "done when" command; riskiest assumption first. |
| 3 | [`implement-ticket`](skills/implement-ticket/SKILL.md) | Baseline, TDD, evidence only from seen output, commit and push per task, credential scan. |
| 3 | [`team-ticket`](skills/team-ticket/SKILL.md) | The same with one agent per repository, in parallel; a coordinator reviews, commits and answers contract questions. |
| 4 | [`self-review`](skills/self-review/SKILL.md) | Separate verifier against spec and plan; opens the PRs and posts the DevReport. |
| 5 | [`devcheck`](skills/devcheck/SKILL.md) | Reviews PRs, impact and quality; merges into the QA branch. |
| 5 | [`review-rubric`](skills/review-rubric/SKILL.md) | What counts as a finding, with which facts, and what blocks. |
| 6 | [`qa-ticket`](skills/qa-ticket/SKILL.md) on [`qa-core`](skills/qa-core/SKILL.md) | Gate, test script from the DevReport, deployed-version check, test data, execution, verdict, report with screenshots. Per-team knowledge lives in a [profile](skills/qa-ticket/profiles/example.md). |
| 7 | [`ship-ticket`](skills/ship-ticket/SKILL.md) | Merges, library releases, dependency bumps, done status. |
| — | [`retro-ticket`](skills/retro-ticket/SKILL.md) | On request: turns the recorded lessons of a project into one PR here, with a proof for each change. A person approves it. |
| — | [`git-conventions`](skills/git-conventions/SKILL.md) | Branches, Conventional Commits with the ticket key, BREAKING CHANGE / DOWNTIME / RECREATE footers, release-footer commit. |
| — | [`ste-writing`](skills/ste-writing/SKILL.md) | Simplified Technical English for reports and comments people read. |

QA runs in three modes: manual (asks before writing to the ticket), automatic
(`--auto`, for a chat agent or a CI queue) and dry run (`DRY_RUN=1`, no
writes at all). Automatic QA and screenshots in the report are for Jira only.

The ticket changes status as it goes through the stations:

[![Ticket status: Backlog, Ready for Dev, In Progress, Peer Review, Ready for QA, QA, Ready for Release and Done. dev-ticket takes the ticket from Backlog or from Ready for Dev to In Progress. With no manual QA, the ticket goes from Peer Review to Ready for Release. A critical finding in Peer Review or a rejection in QA takes it back to Ready for Dev.](docs/images/status.en.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538551941)

## Scripts

Each script answers one question with a fixed set of outputs:

[![Eight questions, the script that answers each one and its output: preflight.sh, gate.sh, deployed-version.sh, check-devreport-qa.sh, scan-credentials.sh, profile.sh, lessons.sh and publish-report.sh.](docs/images/scripts.en.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538551943)

| Script | Output |
|---|---|
| `qa-core/scripts/preflight.sh` | `OK` / `MISSING` / `SKIP` per tool and access |
| `qa-core/scripts/gate.sh <KEY> [--auto]` | `GO` · `STOP <reason>` · `SEND_BACK <gaps>` · `LOCAL_ONLY <reason>` · `ERROR` |
| `qa-core/scripts/deployed-version.sh` | `DEPLOYED` · `OUT` · `NOT_CHECKED` for the ticket's commit in the QA cluster |
| `qa-core/scripts/send-back.sh` | comments the gaps and moves the ticket back to development |
| `qa-core/scripts/publish-report.sh` | attaches screenshots, posts the QA report, fixes image widths, moves the ticket |
| `dev-ticket/scripts/tracker.sh` | one ticket interface for Jira (REST) and GitHub Issues (`gh`): read, take, comment, status, link a PR ([contract](skills/dev-ticket/references/tracker.md)) |
| `dev-ticket/scripts/lessons.sh` | checks the lessons of a ticket and records them in `docs/lessons/` of the project: in the ticket's PR, or in a small PR after the merge ([contract](skills/dev-ticket/references/lessons.md)) |
| `retro-ticket/scripts/retro.sh` | the lessons that no retro handled, and the checked PR of a retro in this repository |
| `spec-ticket/scripts/memory.py <ref> <word>...` | the 3 decisions or lessons of the project that best match the words, with an extract |
| `qa-core/scripts/jira.sh` | sourced helpers: comment, attach, transitions (Ready for QA → QA → target), queue |
| `devcheck/scripts/githost.sh` | one PR interface for GitHub (`gh`) and Bitbucket (REST) |
| `devcheck/scripts/scan-credentials.sh <base>` | credential candidates in the diff **and** the branch history |
| `devcheck/scripts/check-devreport-qa.sh` | missing fields of the DevReport QA section |
| `devcheck/scripts/cleanup-worktrees.sh` | removes review worktrees whose branches are gone |
| `qa-ticket/scripts/profile.sh <id> [--repo <clone>]` | the profile of a ticket: branches, QA on or off, and the fields of the team |
| `qa-ticket/hooks/block-production-hosts.py` | `PreToolUse` hook: browser tools never open production |
| `git-conventions/scripts/release-footer.sh` | the release-footer commit, last on a service branch |

## Quick start

Requirements: Claude Code, Codex CLI or Copilot CLI; `bash`, `git`, `jq`, `curl`; Python 3 with SQLite FTS5
for the search of decisions (without it, `git grep`); `gh` for GitHub,
`kubectl`, `psql` and `playwright-cli`
for QA. Recommended plugins: `superpowers`, `ponytail`; optional:
`mattpocock-skills`.

```bash
git clone https://github.com/yanlobianchi/agentic-dev-pipeline.git
cd agentic-dev-pipeline
./install.sh --rules                    # Claude Code (default)
./install.sh --target codex --rules     # Codex CLI
./install.sh --target copilot --rules   # Copilot CLI
```

Each run installs one provider and touches only its folders:

| | Skills | Rules (`--rules`) | Role agents |
|---|---|---|---|
| `claude` | `~/.claude/skills` | import line in `~/.claude/CLAUDE.md` | `~/.claude/agents` |
| `codex` | `~/.agents/skills` | block in `~/.codex/AGENTS.md` | none |
| `copilot` | `~/.copilot/skills` | block in `~/.copilot/copilot-instructions.md` | none |

Codex can need the name of the skill: start with `$dev-ticket PROJ-123`.
The `copilot` target is tested on its folders and files only, not in a Copilot
CLI session.

Then fill in `~/.config/agentic-dev-pipeline/pipeline.env` (Jira site,
status names, git host, QA environment) and put your Jira token in
`~/.config/jira/credentials.env`. Every setting is described in
[docs/configuration.md](docs/configuration.md).

`install.sh` links the skills, so `git pull` updates them. Run it again when a
pull adds or moves a skill or an agent. For Codex and Copilot, the rules are a
copy: run it again with `--rules` after each pull. It is idempotent and never
replaces a skill it did not create. `--uninstall` removes only what it
installed for the target.

## Tests

```bash
test/run-all.sh
```

Runs every `*.test.sh` (fake `curl`, `kubectl`, `gh` and throwaway git
repositories, no network) and static checks on the skills. One of them,
`test/coupling.sh`, fails when the core names something only one provider has.

## Layout

The skills are the same for the three agents, and scripts connect them to the
tracker, the git host and the QA cluster:

[![Architecture: install.sh installs the skills and the rules of the repository into Claude Code, Codex CLI and Copilot CLI. The same stations run in the three agents, with the settings of pipeline.env and the team profile. They use tracker.sh for Jira and GitHub Issues, githost.sh for GitHub and Bitbucket PRs, and deployed-version.sh for the QA cluster in Kubernetes.](docs/images/architecture.en.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538551942)

```
skills/<name>/SKILL.md     one skill per folder, scripts next to it
adapters/claude/           what only Claude Code has: the team-ticket role agents
AGENTS.md                  pipeline rules: the only file to edit
CLAUDE.md                  one line that imports AGENTS.md; --rules imports it into ~/.claude/CLAUDE.md
pipeline.env.example       machine settings template
install.sh                 installs into Claude Code, Codex CLI or Copilot CLI
docs/                      design, configuration and the diagrams of the README (images/)
README.pt-BR.md            this file in Portuguese: change the two together
test/                      test runner and install tests
```

## License

[MIT](LICENSE)
