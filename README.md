# agentic-dev-pipeline

[![tests](https://github.com/yanlobianchi/agentic-dev-pipeline/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/yanlobianchi/agentic-dev-pipeline/actions/workflows/tests.yml?query=branch%3Amain)

English | [Português](README.pt-BR.md)

A ticket-to-release development pipeline for [Claude Code](https://claude.com/claude-code),
with install targets for Codex CLI, GitHub Copilot CLI and OpenCode. Agents do the work of
each station, from the spec to the merge, and stop where a person has to decide.

![Terminal recording of Claude Code. A person types: work on #7. The dev-ticket skill reads the ticket and calls spec-ticket. The agent shows two acceptance criteria and the design, asks for the approval and stops. The person types: approved. The agent saves the spec on the ticket and in a commit, and calls plan-ticket, the next station.](docs/images/demo.gif)

A real run on an invented ticket. The waiting time is cut. [How to record it again](docs/demo/record.py).

## A real ticket, from start to end

This repository is developed with its own pipeline. In [ticket #15](https://github.com/yanlobianchi/agentic-dev-pipeline/issues/15),
the pipeline got a rule: when a technology choice is expensive to reverse, the agent
compares the options with facts and records the decision. "The owner" is the owner of
this repository.

1. **Request.** [The issue](https://github.com/yanlobianchi/agentic-dev-pipeline/issues/15) asks for five criteria and a record of each decision.
2. **Spec.** [The spec](docs/specs/15.md#options-considered) compares three forms of the comparison.
   **The owner decided**: facts with a source, and no scores. The owner also chose the file
   that holds the context of a project, and [approved the spec](docs/specs/15.md#decision-log).
3. **Plan.** The plan is a working file, so it is not public.
   [The skill](skills/plan-ticket/SKILL.md) says what a plan must have.
4. **Implementation.** [The commits](https://github.com/yanlobianchi/agentic-dev-pipeline/pull/33/commits) have the change and its test.
   In the first runs that needed the new instructions, Codex did not open them
   ([decision log](docs/specs/15.md#decision-log)), so
   [a commit](https://github.com/yanlobianchi/agentic-dev-pipeline/commit/a729577) put the pointer to them in an earlier place.
5. **Self-review.** A [separate agent](skills/self-review/SKILL.md) checked the work against the spec
   ([DevReport](https://github.com/yanlobianchi/agentic-dev-pipeline/issues/15#issuecomment-8168890621)). From a subfolder, the new search
   found nothing and gave no error. [A commit](https://github.com/yanlobianchi/agentic-dev-pipeline/commit/e8fc6f1) corrected it.
6. **Devcheck.** [The review](https://github.com/yanlobianchi/agentic-dev-pipeline/issues/15#issuecomment-8169143838) asked for more runs, and one failed:
   the agent opened a file that a normal ticket does not need.
   [A commit](https://github.com/yanlobianchi/agentic-dev-pipeline/commit/3eb0dfe) corrected the text, and the second round approved it.
7. **QA.** It did not run. This repository has no QA environment, and
   [its profile](.pipeline-profile.md) turns QA off.
8. **Ship.** [The pull request](https://github.com/yanlobianchi/agentic-dev-pipeline/pull/33) is merged into `main`, and the issue is closed.
   [Two lessons](docs/lessons/15.md) stay in the repository for the next tickets.

In another ticket, #16, the owner did not accept the first proposal and chose a different search
([decision log, in Portuguese](https://github.com/yanlobianchi/agentic-dev-pipeline/issues/16#issuecomment-8239491693)).

## How it works

The ticket is in Jira or in GitHub Issues, and each station has its own skill.
Say "work on PROJ-123" or "work on #9" in Claude Code. `dev-ticket` reads the ticket's state
and calls the right station: spec, plan, implement, self-review, devcheck,
QA or ship. The devcheck is the complete review of a ticket before QA. Each
station has a gate, an evidence rule and an exit criterion, so the agent
builds what the ticket asks for, proves it, and stops where a person has to
decide.

[![Ticket flow in seven stations: spec-ticket, plan-ticket, implement-ticket or team-ticket, self-review, devcheck, qa-ticket and ship-ticket, with dev-ticket as the entry and retro-ticket on request. For each station: what it does, when the ticket goes on, what a person decides and the output. The spec starts with a search of the earlier decisions and lessons, and a choice that is expensive to reverse gets an ADR. A blocker, a critical finding or a QA rejection takes the ticket back to the plan.](docs/images/flow.en.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538551940)

Click the diagram to open it in Miro, or see the [full-size SVG](docs/images/flow.en.svg).

The pipeline works in any language: it talks to you and writes its reports in
the one that you ask for, or in the one that you write in. Only the headings
and labels that the scripts read stay in English.

## Known limits

- In #15, the tests with agents are few, and they prove the new rule only in Claude. Two of the four
  scenarios did not run again with the final text. In Codex, with the one model tested, the agent
  compared the options and did not record the decision. Nobody tested Copilot
  ([devcheck, "Medium"](https://github.com/yanlobianchi/agentic-dev-pipeline/issues/15#issuecomment-8169143838)).
- In OpenCode, two free models ran only `dev-ticket` and `spec-ticket`, on an invented ticket. The
  production host guard is [not available there](docs/configuration.md#production-host-guard).
- No ticket of this repository shows the QA station or Jira: [QA is off](.pipeline-profile.md),
  and the tickets are [GitHub issues](https://github.com/yanlobianchi/agentic-dev-pipeline/issues?q=is%3Aissue).
- One GitHub account published all the records of #15. AI generated all of the change
  ([DevReport, "Risk"](https://github.com/yanlobianchi/agentic-dev-pipeline/issues/15#issuecomment-8168890621)), and
  [the pull request](https://github.com/yanlobianchi/agentic-dev-pipeline/pull/33) has no approval from a second account.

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
- **Short always-loaded rules.** `AGENTS.md` gets a new line only after a real
  failure.

More in [docs/design.md](docs/design.md).

## Quick start

Requirements: Claude Code, Codex CLI, Copilot CLI or OpenCode; `bash`, `git`, `jq`, `curl`; Python 3 with SQLite FTS5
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
./install.sh --target opencode --rules  # OpenCode, with the model you choose
```

Then fill in `~/.config/agentic-dev-pipeline/pipeline.env` (Jira site,
status names, git host, QA environment) and put your Jira token in
`~/.config/jira/credentials.env`. Every setting is described in
[docs/configuration.md](docs/configuration.md).

The [reference](docs/reference.md#install-targets) says what each target installs and how to update it.

## Documentation

- [Reference](docs/reference.md): the stations, the status of a ticket, the scripts, the install targets and the layout.
- [Configuration](docs/configuration.md): each setting, and the `block-production-hosts.py` hook, which keeps browser tools out of production.
- [Design](docs/design.md): the reasons for the form of the pipeline.
- [Specs](docs/specs), [lessons](docs/lessons) and [decisions](docs/adr) of the tickets of this repository, in English or in Portuguese.

## Tests

```bash
test/run-all.sh
```

Runs every `*.test.sh` (fake `curl`, `kubectl`, `gh` and throwaway git
repositories, no network) and static checks on the skills. One of them,
`test/coupling.sh`, fails when the core names something only one provider has.
GitHub Actions runs the same command on each pull request and on `main`.

## License

[MIT](LICENSE)
