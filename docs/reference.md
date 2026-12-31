# Reference

English | [Português](reference.pt-BR.md)

The stations, the scripts, the install targets and the layout. The [README](../README.md) shows what the pipeline does.

## Stations

| Station | Skill | What it does |
|---|---|---|
| Entry | [`dev-ticket`](../skills/dev-ticket/SKILL.md) | Reads status, comments and the local handoff; routes to the station. |
| 1 | [`spec-ticket`](../skills/spec-ticket/SKILL.md) | Searches the earlier decisions and lessons first. Root cause for bugs, researched options for complex work, testable acceptance criteria. A choice that is expensive to reverse gets a matrix of facts and an ADR. |
| 2 | [`plan-ticket`](../skills/plan-ticket/SKILL.md) | Tasks of about one commit, each with a test and a "done when" command; riskiest assumption first. |
| 3 | [`implement-ticket`](../skills/implement-ticket/SKILL.md) | Baseline, TDD, evidence only from seen output, commit and push per task, credential scan. |
| 3 | [`team-ticket`](../skills/team-ticket/SKILL.md) | The same with one agent per repository, in parallel; a coordinator reviews, commits and answers contract questions. |
| 4 | [`self-review`](../skills/self-review/SKILL.md) | Separate verifier against spec and plan; opens the PRs and posts the DevReport. |
| 5 | [`devcheck`](../skills/devcheck/SKILL.md) | Reviews PRs, impact and quality; merges into the QA branch. |
| 5 | [`review-rubric`](../skills/review-rubric/SKILL.md) | What counts as a finding, with which facts, and what blocks. |
| 6 | [`qa-ticket`](../skills/qa-ticket/SKILL.md) on [`qa-core`](../skills/qa-core/SKILL.md) | Gate, test script from the DevReport, deployed-version check, test data, execution, verdict, report with screenshots. Per-team knowledge lives in a [profile](../skills/qa-ticket/profiles/example.md). |
| 7 | [`ship-ticket`](../skills/ship-ticket/SKILL.md) | Merges, library releases, dependency bumps, done status. |
| — | [`retro-ticket`](../skills/retro-ticket/SKILL.md) | On request: turns the recorded lessons of a project into one PR here, with a proof for each change. A person approves it. |
| — | [`git-conventions`](../skills/git-conventions/SKILL.md) | Branches, Conventional Commits with the ticket key, BREAKING CHANGE / DOWNTIME / RECREATE footers, release-footer commit. |
| — | [`ste-writing`](../skills/ste-writing/SKILL.md) | Simplified Technical English for reports and comments people read. It also has the rule of the language: the one that the person asks for. |

QA runs in three modes: manual (asks before writing to the ticket), automatic
(`--auto`, for a chat agent or a CI queue) and dry run (`DRY_RUN=1`, no
writes at all). Automatic QA and screenshots in the report are for Jira only.
`QA_LANGUAGE` sets the language of the automatic reports.

The ticket changes status as it goes through the stations:

[![Ticket status: Backlog, Ready for Dev, In Progress, Peer Review, Ready for QA, QA, Ready for Release and Done. dev-ticket takes the ticket from Backlog or from Ready for Dev to In Progress. With no manual QA, the ticket goes from Peer Review to Ready for Release. A critical finding in Peer Review or a rejection in QA takes it back to Ready for Dev.](images/status.en.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538551941)

## Scripts

Each script answers one question with a fixed set of outputs:

[![Nine questions, the script that answers each one and its output: preflight.sh, gate.sh, deployed-version.sh, check-devreport-qa.sh, scan-credentials.sh, profile.sh, lessons.sh, publish-report.sh and memory.py.](images/scripts.en.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538551943)

| Script | Output |
|---|---|
| `qa-core/scripts/preflight.sh` | `OK` / `MISSING` / `SKIP` per tool and access |
| `qa-core/scripts/gate.sh <KEY> [--auto]` | `GO` · `STOP <reason>` · `SEND_BACK <gaps>` · `LOCAL_ONLY <reason>` · `ERROR` |
| `qa-core/scripts/deployed-version.sh` | `DEPLOYED` · `OUT` · `NOT_CHECKED` for the ticket's commit in the QA cluster |
| `qa-core/scripts/send-back.sh` | comments the gaps and moves the ticket back to development |
| `qa-core/scripts/publish-report.sh` | attaches screenshots, posts the QA report, fixes image widths, moves the ticket |
| `dev-ticket/scripts/tracker.sh` | one ticket interface for Jira (REST) and GitHub Issues (`gh`): read, take, comment, status, link a PR ([contract](../skills/dev-ticket/references/tracker.md)) |
| `dev-ticket/scripts/lessons.sh` | checks the lessons of a ticket and records them in `docs/lessons/` of the project: in the ticket's PR, or in a small PR after the merge ([contract](../skills/dev-ticket/references/lessons.md)) |
| `retro-ticket/scripts/retro.sh` | the lessons that no retro handled, and the checked PR of a retro in this repository |
| `spec-ticket/scripts/memory.py <ref> <word>...` | the 3 decisions or lessons of the project that best match the words, with an extract |
| `qa-core/scripts/jira.sh` | sourced helpers: comment, attach, transitions (Ready for QA → QA → target), queue |
| `devcheck/scripts/githost.sh` | one PR interface for GitHub (`gh`) and Bitbucket (REST). With no credential or login, the error names the file with the setup |
| `devcheck/scripts/scan-credentials.sh <base>` | credential candidates in the diff **and** the branch history |
| `devcheck/scripts/check-devreport-qa.sh` | missing fields of the DevReport QA section |
| `devcheck/scripts/cleanup-worktrees.sh <SLUG> <repo>...` | removes the worktrees of a ticket; says which ones it keeps, with the reason |
| `qa-ticket/scripts/profile.sh <id> [--repo <clone>]` | the profile of a ticket: branches, QA on or off, and the fields of the team |
| `qa-ticket/hooks/block-production-hosts.py` | `PreToolUse` hook: browser tools never open production |
| `git-conventions/scripts/release-footer.sh` | the release-footer commit, last on a service branch |

## Install targets

Each run installs one provider and touches only its folders:

| | Skills | Rules (`--rules`) | Role agents |
|---|---|---|---|
| `claude` | `~/.claude/skills` | import line in `~/.claude/CLAUDE.md` | `~/.claude/agents` |
| `codex` | `~/.agents/skills` | block in `~/.codex/AGENTS.md` | none |
| `copilot` | `~/.copilot/skills` | block in `~/.copilot/copilot-instructions.md` | none |
| `opencode` | `~/.config/opencode/skills` | block in `~/.config/opencode/AGENTS.md` | none |

Codex can need the name of the skill: start with `$dev-ticket PROJ-123`.
The `copilot` target is tested on its folders and files only, not in a Copilot
CLI session. In OpenCode, a new `AGENTS.md` takes the place of
`~/.claude/CLAUDE.md`: follow the warning of `install.sh` to keep your own rules
([details](configuration.md#install-targets)).

`install.sh` links the skills, so `git pull` updates them. Run it again when a
pull adds or moves a skill or an agent. For Codex, Copilot and OpenCode, the rules
are a copy: run it again with `--rules` after each pull. It is idempotent and never
replaces a skill it did not create. `--uninstall` removes only what it
installed for the target.

## Layout

The skills are the same for the four agents, and scripts connect them to the
tracker, the git host and the QA cluster:

[![Architecture: install.sh installs the skills and the rules of the repository into Claude Code, Codex CLI, Copilot CLI and OpenCode. The same stations run in the four agents, with the settings of pipeline.env and the team profile. They use tracker.sh for Jira and GitHub Issues, githost.sh for GitHub and Bitbucket PRs, and deployed-version.sh for the QA cluster in Kubernetes.](images/architecture.en.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538551942)

```
skills/<name>/SKILL.md     one skill per folder, scripts next to it
skills/<name>/references/   text for one case: the agent reads it only in that case
adapters/claude/           what only Claude Code has: the team-ticket role agents
AGENTS.md                  pipeline rules: the only file to edit
CLAUDE.md                  one line that imports AGENTS.md; --rules imports it into ~/.claude/CLAUDE.md
pipeline.env.example       machine settings template
install.sh                 installs into Claude Code, Codex CLI, Copilot CLI or OpenCode
docs/                      design, configuration, reference and the diagrams (images/)
docs/specs, lessons, adr   the records of the tickets of this repository
*.pt-BR.md                 the README and the reference in Portuguese: change the two languages together
test/                      test runner, install tests and the scenarios for other models (models/)
.github/workflows/         the CI: test/run-all.sh on each pull request and on main
```
