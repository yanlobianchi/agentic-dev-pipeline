# Configuration

## Files

| File | What | Committed? |
|---|---|---|
| `~/.config/agentic-dev-pipeline/pipeline.env` | machine settings (sites, statuses, branches, QA environment) | no; created by `install.sh` from `pipeline.env.example` |
| `~/.config/jira/credentials.env` | `JIRA_EMAIL`, `JIRA_API_TOKEN` (and optionally `JIRA_ATTACH_EMAIL`, `JIRA_ATTACH_TOKEN`) | never |
| `~/.config/bitbucket/credentials.env` | `BITBUCKET_EMAIL`, `BITBUCKET_API_TOKEN` (only with `GIT_HOST=bitbucket`) | never |
| `~/.pgpass` | password of the QA database in `PG_QA` | never |
| `QA_PROFILES_DIR/<team>.md` | one profile per team | your choice (a private repo is a good home) |
| `.pipeline-profile.md` at the root of a repository | the exceptions of that repository | yes, on its default branch |

Every setting can also come from the environment, which wins over the file.
`PIPELINE_CONFIG=<path>` points the scripts to another file (the tests use
`/dev/null`). Keep credential files at mode 600.

## Install targets

`./install.sh --target claude|codex|copilot|opencode` installs one provider for each
run. The default is `claude`. `--rules`, `--dry-run` and `--uninstall` act only
on that target. All targets share `pipeline.env`.

| | `claude` | `codex` | `copilot` | `opencode` |
|---|---|---|---|---|
| Skills | `~/.claude/skills` | `~/.agents/skills` | `~/.copilot/skills` | `~/.config/opencode/skills` |
| Rules | `~/.claude/CLAUDE.md`, one import line | `~/.codex/AGENTS.md`, a block | `~/.copilot/copilot-instructions.md`, a block | `~/.config/opencode/AGENTS.md`, a block |
| Role agents | `~/.claude/agents` | none | none | none |
| Variable that moves the folder | `CLAUDE_HOME` (only `install.sh` reads it) | `CODEX_HOME` (rules and hook, not the skills) | `COPILOT_HOME` | `OPENCODE_CONFIG_DIR`, or `XDG_CONFIG_HOME` for its parent |
| Call a skill by name | `/dev-ticket` | `$dev-ticket` | `/dev-ticket` | `/dev-ticket` |

- **The block is a copy** of `AGENTS.md`. Run the same command again after each
  `git pull`. Do not edit the text between the two markers: the next run
  replaces it. The text around the block does not change.
- **Broken block**: if one of the two markers is missing, `install.sh` leaves
  the file as it is and prints a warning. Remove the rest of the block, then
  run it again.
- **Codex, override**: when `~/.codex/AGENTS.override.md` has text, Codex reads
  it and ignores `AGENTS.md`. `install.sh --rules` prints a warning.
- **Codex, skills**: since version 0.176.0, Codex CLI gives the model only the
  names of the skills, not their descriptions. "Work on PROJ-123" can miss the
  skill, so call `$dev-ticket PROJ-123`. The setting
  `omit_skill_descriptions = false` under `[features]` in
  `~/.codex/config.toml` brings the descriptions back.
- **Codex and Copilot together**: Copilot also reads `~/.agents/skills`. It
  uses the first skill it finds with each name, and `~/.copilot/skills` comes
  first. There is no conflict.
- **OpenCode, your own rules**: OpenCode reads `~/.claude/CLAUDE.md` only while
  `~/.config/opencode/AGENTS.md` does not exist. When `--rules` creates that
  file, `install.sh` prints a warning. To keep both texts, add
  `"~/.claude/CLAUDE.md"` to the `"instructions"` list of the file that the
  warning names. With no list yet, add the line
  `"instructions": ["~/.claude/CLAUDE.md"]`. Do not make a second list: the one
  of `opencode.jsonc` replaces the one of `opencode.json`.
- **OpenCode, imports**: it does not open the `@path` lines of a rules file. The
  `claude` target gives it the skills, but not the rules: use
  `--target opencode --rules`.
- **OpenCode with another target**: it also reads `~/.claude/skills` and
  `~/.agents/skills`. Each skill appears one time. The links open the same
  files, so it does not matter which folder wins. Its log can have
  `duplicate skill name` lines.
- **OpenCode, models**: only the models of [models.md](models.md) ran the pipeline
  there. A free model can reach the limit of the provider and wait with no message:
  look for `Free usage limit reached` in `~/.local/share/opencode/log`.
- **OpenCode, variables**: with `OPENCODE_CONFIG_DIR`, give the same value to
  `install.sh` and to OpenCode.

## Settings

### Jira

| Setting | Default | Meaning |
|---|---|---|
| `JIRA_BASE` | none (required) | `https://<site>.atlassian.net` |
| `JIRA_CREDENTIALS_FILE` | `~/.config/jira/credentials.env` | where the token lives |
| `JIRA_QA_FIELD` | empty | a user field that records who runs QA (e.g. `customfield_10060`); empty: not used |
| `JIRA_ACCOUNT_ID` | empty | the credential owner's accountId, for tokens that cannot read `/myself` |
| `JIRA_ATTACH_BASE` | `JIRA_BASE` | site for the attachment/JQL credential |
| `PIPE_STATUS_READY_FOR_QA` | `^(ready ?(4\|for\|to) ?qa)$` | regex of the Ready for QA status |
| `PIPE_STATUS_QA` | `^(qa\|in qa\|testing)$` | regex of the QA status |
| `PIPE_TO_DEV` | `ready ?(4\|for\|to) ?dev\|to ?do\|reopened` | target of a send-back or a rejected QA |
| `PIPE_TO_SHIP` | `ready ?(4\|for\|to) ?(ship\|showcase\|release\|merge)` | target of an approved QA |
| `PIPE_TO_DONE` | `done\|shipped\|showcase` | target after `ship-ticket` |
| `PIPE_STATUS_BACKLOG` | `^(backlog\|open\|new)$` | regex of the Backlog status |
| `PIPE_STATUS_IN_PROGRESS` | `^(in progress\|in development\|doing)$` | regex of the In Progress status |
| `PIPE_STATUS_PEER_REVIEW` | `^(peer review\|code review\|in review\|devcheck)$` | regex of the Peer Review status |
| `PIPE_STATUS_CLOSED` | `^(released\|closed\|invalid\|cancell?ed\|won.?t (do\|fix))$` | other statuses that end the ticket |
| `PIPE_QUEUE_STATUS` | `Ready for QA` | exact status name for the automatic QA queue JQL |
| `PIPE_LABEL_QA_LOCAL_ONLY` | `qa-local-only` | label that takes a ticket out of the automatic queue |

Regexes are matched case-insensitively against a transition's target status
name. Check yours with the transitions of a ticket:
`GET /rest/api/2/issue/<KEY>/transitions`.

With no match, a status of the category "done" ends the ticket. For any other
name, `dev-ticket` decides from the name and says which setting can hold it.

With no Jira credential, the stations use the Atlassian MCP server of the
session, as before.

### GitHub Issues

A ticket such as `#9` or `owner/repo#9` uses the `gh` CLI, already logged in,
with write access to the repository.

| Setting | Default | Meaning |
|---|---|---|
| `GITHUB_STATUS_LABELS` | `ready-for-dev=status:ready-for-dev, …` | label of each stage, as `"<stage>=<label>, <stage>=<label>"`. A stage you do not name keeps its default. A label cannot have a comma |

The stages with a label are `ready-for-dev`, `in-progress`, `peer-review`,
`ready-for-qa`, `qa` and `ready-for-release`. An open issue with no status
label is in the backlog, and a closed issue is done. The estimate is a label
too, such as `estimate:4h`. GitHub creates a missing label at its first use.

### Git host

| Setting | Default | Meaning |
|---|---|---|
| `GIT_HOST` | `github` | `github` (the `gh` CLI, already logged in) or `bitbucket` (REST API) |
| `GIT_HOST_OWNER` | empty | GitHub org/user or Bitbucket workspace; `--owner` overrides |
| `BITBUCKET_CREDENTIALS_FILE` | `~/.config/bitbucket/credentials.env` | Atlassian API token with `read/write:pullrequest:bitbucket` and `read:repository:bitbucket` |
| `QA_BRANCH` | `qa` | the branch devcheck merges into to build the QA version, when the profile has no `qa-branch` |
| `IMAGE_TAG_RULES` | `*-$QA_BRANCH.*=$QA_BRANCH` | `"<glob>=<branch>"` pairs: which branch an image tag was built from |

### Lessons log

A station records a lesson in `docs/lessons/` of the project
([contract](../skills/dev-ticket/references/lessons.md)). The git history is
permanent, so `lessons.sh` checks each lesson before the commit.

| Setting | Default | Meaning |
|---|---|---|
| `LESSONS_DENYLIST` | empty | path of a file with the names of customers and employers, one on each line. A line that starts with `#` is a comment. Keep the file out of git |

- A term with 4 or more characters matches inside a word, in capitals or not. A
  shorter one matches only a whole word, but not in Japanese, Chinese or Thai,
  which have no space between words, or in Korean, which joins a particle to the
  name. Write each form of a name, with and
  without accents.
- With no list, the script gives a warning and goes on. A path that does not
  exist is an error.
- `retro-ticket` needs the list. Its PR goes to the repository of the toolkit,
  which can be public. With no list, it runs only on the lessons of the toolkit.
- The script does not know a name that is not in the list. Read each lesson
  before you merge it.

### Profiles

A profile gives the branches of a project, turns off its QA and holds its
domain rules. "Profile" in `skills/git-conventions/SKILL.md` has the fields and
their defaults. The order is: repository file, team file, `pipeline.env`,
default.

- **Team file**: start from `skills/qa-ticket/profiles/example.md`. `projects`
  has Jira projects and GitHub repositories (`PROJ my-org/my-repo`).
- **Repository file**: only `base-branch`, `release-branch`, `hotfix-branch`,
  `qa-branch`, `qa` and the section `## Domain rules`. Another field is an
  error. The pipeline reads it from the default branch of `origin`, so a change
  takes effect after its merge.

```markdown
---
base-branch: main
qa: off
---

## Domain rules

- A paid invoice never changes: a correction is a new invoice.
```

`IMAGE_TAG_RULES` in `pipeline.env` wins over the rule that comes from
`qa-branch`: add the pair of each QA branch there, or leave it empty.

### QA environment

| Setting | Default | Meaning |
|---|---|---|
| `QA_URL` | empty | QA base URL; preflight checks `QA_URL$QA_HEALTH_PATH` |
| `QA_HEALTH_PATH` | `/` | health path |
| `PG_QA` | empty | `psql` connection string of the QA database (empty: preflight skips it) |
| `KUBE_CONTEXT` | empty | kubectl context of the QA cluster; `-` uses the in-cluster kubeconfig |
| `QA_KUBECONFIG` | empty | kubeconfig used when `KUBECONFIG` is empty |
| `QA_LANGUAGE` | empty | language of the text that automatic QA writes, such as `Portuguese`; empty: the language of the ticket. With a person, it has no effect |
| `PROD_DOMAIN` | empty | production domain blocked by the browser hook (empty: the hook allows all) |
| `QA_HOST_PREFIXES` | `qa` | first-label prefixes that mark a host as QA, space-separated |
| `QA_PROFILES_DIR` | `skills/qa-ticket/profiles` | folder of the team profiles |

## Plugins

The skills call these plugins when installed; each skill says what it does
without them. `install.sh` does not install them: use the instructions of each
plugin for your provider.

- `superpowers` (TDD, systematic debugging, brainstorming, code review)
- `ponytail` (simplicity ladder and review)
- `mattpocock-skills` (optional: grilling, code review, writing for agents)

## Production host guard

`skills/qa-ticket/hooks/block-production-hosts.py` is a `PreToolUse` hook. It
blocks any browser tool call, or a Bash command that runs a browser
(`playwright-cli`, `playwright`, `chromium`, `google-chrome`, `firefox`), whose input cites a host under `PROD_DOMAIN` that does not start with a
`QA_HOST_PREFIXES` label. It allows the call when it cannot read the event.

`install.sh` prints the registration of the target and never writes it:

| Target | File | Note |
|---|---|---|
| `claude` | `~/.claude/settings.json` | |
| `codex` | `~/.codex/hooks.json` | Codex skips the hook until you approve it in `/hooks`. |
| `copilot` | `~/.copilot/hooks/block-production-hosts.json` | It covers browsers run from the shell. The Copilot docs do not say the names of MCP tools, so the matcher `mcp__playwright__.*` is not confirmed. Test it before you trust it. |

OpenCode has no command hooks, only plugins, so **the guard is not available**
there. In a QA session, this pipeline does not stop a browser that opens a
production host.

Remove the registration before you run `--uninstall`. Without the script,
`python3` exits with 2, and the provider blocks every call that the matcher
selects.

## Agent teams

`team-ticket` runs one agent per repository. The rules of each role are in
`skills/team-ticket/roles/` (`backend`, `frontend-angular`, `library`); add
one per stack you use.

- **Claude Code**: the team needs `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` in
  the session and `--add-dir <repo>` for each repository of the plan. Without
  the variable, the plan runs in sequence. Each role also needs an agent in
  `adapters/claude/agents/`, with the requirement in its description.
- **Other providers**: the parallel subagents they already have, with no extra
  file. The sandbox must allow writes in every repository of the plan.
  In Codex CLI, use high reasoning effort: with the default model, only high
  completed the flow with a contract question; medium was not reliable.
  In OpenCode, the `task` tool starts the agents in parallel, each one with an
  empty context, and can continue an agent that ended. A session asks for
  permission to use a folder outside its project, so allow each repository of
  the plan in `permission.external_directory`. Nobody ran a whole `team-ticket`
  there yet.

## Dry run

`DRY_RUN=1 claude` (or the variable in a pod's environment) runs a whole QA
session without writing to the ticket: every write becomes a `[dry-run]` line on
stderr and the report stays in a file.
