# Setup of the git host access (reading and opening PRs)

`<skills>/devcheck/scripts/githost.sh` gives the pipeline one PR
interface for two hosts:

- **GitHub** (`GIT_HOST=github`): uses the `gh` CLI, already logged in
  (`gh auth status`).
- **Bitbucket Cloud** (`GIT_HOST=bitbucket`): uses the REST API with an
  Atlassian API token.

## Setup (once per person)

1. In `~/.config/agentic-dev-pipeline/pipeline.env`: `GIT_HOST` and
   `GIT_HOST_OWNER` (the GitHub org/user or the Bitbucket workspace).
2. Bitbucket only: create an Atlassian API token for the **Bitbucket**
   product with the scopes `read:pullrequest:bitbucket`,
   `write:pullrequest:bitbucket` and `read:repository:bitbucket` (a token
   without them fails with "API Token provided has no Bitbucket scopes."),
   then create `~/.config/bitbucket/credentials.env` (outside any repository,
   never committed):
   ```
   BITBUCKET_EMAIL="you@example.com"
   BITBUCKET_API_TOKEN="<token>"
   ```
   and `chmod 600` it. The token reaches curl through `-K`, never in the
   process arguments.
