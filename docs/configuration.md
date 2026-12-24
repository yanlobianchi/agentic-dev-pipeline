# Configuration

## Files

| File | What | Committed? |
|---|---|---|
| `~/.config/agentic-dev-pipeline/pipeline.env` | machine settings (sites, statuses, branches, QA environment) | no; created by `install.sh` from `pipeline.env.example` |
| `~/.config/jira/credentials.env` | `JIRA_EMAIL`, `JIRA_API_TOKEN` (and optionally `JIRA_ATTACH_EMAIL`, `JIRA_ATTACH_TOKEN`) | never |
| `~/.config/bitbucket/credentials.env` | `BITBUCKET_EMAIL`, `BITBUCKET_API_TOKEN` (only with `GIT_HOST=bitbucket`) | never |
| `~/.pgpass` | password of the QA database in `PG_QA` | never |
| `QA_PROFILES_DIR/<team>.md` | one QA profile per team | your choice (a private repo is a good home) |

Every setting can also come from the environment, which wins over the file.
`PIPELINE_CONFIG=<path>` points the scripts to another file (the tests use
`/dev/null`). Keep credential files at mode 600.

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
| `PIPE_QUEUE_STATUS` | `Ready for QA` | exact status name for the automatic QA queue JQL |
| `PIPE_LABEL_QA_LOCAL_ONLY` | `qa-local-only` | label that takes a ticket out of the automatic queue |

Regexes are matched case-insensitively against a transition's target status
name. Check yours with the transitions of a ticket:
`GET /rest/api/2/issue/<KEY>/transitions`.

### Git host

| Setting | Default | Meaning |
|---|---|---|
| `GIT_HOST` | `github` | `github` (the `gh` CLI, already logged in) or `bitbucket` (REST API) |
| `GIT_HOST_OWNER` | empty | GitHub org/user or Bitbucket workspace; `--owner` overrides |
| `BITBUCKET_CREDENTIALS_FILE` | `~/.config/bitbucket/credentials.env` | Atlassian API token with `read/write:pullrequest:bitbucket` and `read:repository:bitbucket` |
| `QA_BRANCH` | `qa` | the branch devcheck merges into to build the QA version |
| `IMAGE_TAG_RULES` | `*-$QA_BRANCH.*=$QA_BRANCH` | `"<glob>=<branch>"` pairs: which branch an image tag was built from |

### QA environment

| Setting | Default | Meaning |
|---|---|---|
| `QA_URL` | empty | QA base URL; preflight checks `QA_URL$QA_HEALTH_PATH` |
| `QA_HEALTH_PATH` | `/` | health path |
| `PG_QA` | empty | `psql` connection string of the QA database (empty: preflight skips it) |
| `KUBE_CONTEXT` | empty | kubectl context of the QA cluster; `-` uses the in-cluster kubeconfig |
| `QA_KUBECONFIG` | empty | kubeconfig used when `KUBECONFIG` is empty |
| `PROD_DOMAIN` | empty | production domain blocked by the browser hook (empty: the hook allows all) |
| `QA_HOST_PREFIXES` | `qa` | first-label prefixes that mark a host as QA, space-separated |
| `QA_PROFILES_DIR` | `skills/qa-ticket/profiles` | folder of the team QA profiles |

## Claude Code plugins

The skills call these plugins when installed; each skill says what it does
without them:

- `superpowers` (TDD, systematic debugging, brainstorming, code review)
- `ponytail` (simplicity ladder and review)
- `mattpocock-skills` (optional: grilling, code review, writing for agents)

## Production host guard

`skills/qa-ticket/hooks/block-production-hosts.py` is a `PreToolUse` hook. It
blocks any browser tool call, or a Bash command that runs a browser
(`playwright-cli`, `playwright`, `chromium`, `google-chrome`, `firefox`), whose input cites a host under `PROD_DOMAIN` that does not start with a
`QA_HOST_PREFIXES` label. It fails open (a broken hook never blocks work).
`install.sh` prints the `settings.json` snippet.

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

## Dry run

`DRY_RUN=1 claude` (or the variable in a pod's environment) runs a whole QA
session without writing to Jira: every write becomes a `[dry-run]` line on
stderr and the report stays in a file.
