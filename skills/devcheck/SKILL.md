---
name: devcheck
description: >
  Use when doing the devcheck of someone else's ticket (PROJ-123, #9), the
  complete review before QA (also called peer review) — "devcheck this
  ticket", "peer review", "start the review", "validate the ticket before
  QA", "merge into the QA branch", "review the PR before QA", or "what is
  the devcheck process". Checks the implementation against the request, the
  impact on other services, the commit convention and the quality gates,
  merges into the QA branch, deploys the QA version and moves the ticket.
---

# Devcheck

`<skills>` is the folder that contains this skill's folder: in a command,
replace it with the absolute path.

The step each ticket goes through before QA. The reviewer is normally not
the author of the code: it is a complete review — implementation, impact on
other services, quality, and the merge into the QA branch (`<qa-branch>` in
"Profile" of `git-conventions`).

Always follow the 5 steps below, in order. Any blocker found in steps 1–3
stops the flow: report it on the ticket and send the status back, with no
merge.

## Step 1 — Preparation

1. Read the ticket and take the review, without asking:
   `<tracker> read <ref>`, then `<tracker> status <id> peer-review`
   (`<tracker>` is `bash <skills>/dev-ticket/scripts/tracker.sh`; contract in
   `<skills>/dev-ticket/references/tracker.md`). When the project has a
   reviewer field, put the requester in it ("Writes with no operation" of the
   contract). The `assignee` stays the code's author.
2. Read and understand what the ticket asked, and find the **DevReport**
   comment left by `self-review`. Note the `**Manual QA:**` line (`needed` /
   `not needed`) — it sets the final status in Step 5 — and the
   `**Human review:**` line (`needed` / `not needed`), which turns on Step
   2.5. Read the profile of each repository (`git-conventions`, "Profile"):
   `qa: off` in all of them wins over the line, and the ticket has no QA.
   Otherwise, with manual QA needed (or no such line), check the QA section now,
   before the merge: write the whole latest DevReport comment, unedited, to a
   file (with the session's file tool) and run
   `bash <skills>/devcheck/scripts/check-devreport-qa.sh < <file>`. Exit 1,
   or a ticket with no DevReport, is a blocker (Step 5): the report carries
   each `missing:` line.
3. Read the ticket's branches and check that **every one** has an open pull
   request:
   `bash <skills>/devcheck/scripts/githost.sh find-pr --repo <repo> --branch <ticket branch>`
   (see "Setup" below) — never assume a PR exists without checking.
4. Update each branch against the PR origin and destination.
   - **A conflict that breaks business logic** → do not resolve it alone: add
     a report on the ticket and send the status back to **Ready for Dev**.
   - **A simple conflict** (no logic impact) → resolve it during the review
     and go on (with `mattpocock-skills`, `mattpocock-skills:resolving-merge-conflicts`).

## Step 2 — Validate the implementation

1. Review the code of every branch of the ticket with `review-rubric`
   (**REQUIRED SUB-SKILL**). It is the rule for findings, facts and what
   blocks — the same one an automated reviewer can use: a review rule change
   goes there, not here. This step only adds what needs access the rubric
   does not have:
   - **Spec**: with no `docs/specs/<SLUG>.md` on the branch, use the
     trusted comment with `kind: spec`.
   - **Credentials**: at the root of the ticket repository,
     `bash <skills>/devcheck/scripts/scan-credentials.sh origin/<PR destination>`
     (the branch diff and history). It prints a line → read
     `<skills>/review-rubric/references/security.md` and judge each one
     with the rubric.
   - **Simplicity**: `ponytail:ponytail-review` on the ticket diff.
   - **Complexity**: the `n` measured in production comes from a read-only
     production query, when you have that access.
2. Record the findings in the report with the rubric's facts. The rubric's
   "What blocks" table decides:
   - **Critical** → goes on the ticket and sends the status back to **Ready
     for Dev**. Blocks the review.
   - **Doubt** → goes in the report for a person to check.
   - **Medium** → report only. Does not block.
3. A broken contract with another service (endpoint, event) is critical per
   the rubric: send the ticket back and record the impact points in the report.
4. For a GitHub issue, a closing keyword before the number in a commit, in the
   PR title or in the description is **critical**: the merge closes the ticket
   before QA. Check that the commits follow `git-conventions`, including the
   release-footer commit (BREAKING CHANGE / DOWNTIME) as the last commit of
   each service branch.
5. **Human review** — applies when the DevReport says `**Human review:**
   needed`, or when the diff brings a large behavior change or customer impact
   the DevReport did not mark (treat it as needed and say so in the report). A
   missing toggle or test is **critical**:
   - **Feature toggle**: per `review-rubric` ("Toggle, when the DevReport says
     human review is needed").
   - **Automated tests**: each acceptance criterion of the spec has a test
     that exercises it, with the flag on and off.
   - **A person's approval**: each PR of the ticket approved by someone other
     than the author —
     `bash <skills>/devcheck/scripts/githost.sh get-pr --repo <repo> --id <id>`
     (GitHub: `reviewDecision`; Bitbucket: `participants[].approved`). No
     approval: stop before Step 4, keep the status in **Peer Review** and ask
     for the review on the ticket; resume when the PR is approved.

## Step 3 — Quality gates

**Before running someone else's build**, read the diff hunks of the build
files (`build.gradle`, `settings.gradle`, `gradle.properties`,
`gradle/wrapper/*`, `buildSrc/`, `package.json` scripts), the CI config and
the test scripts. A download and execution, reading a credential, a changed
`distributionUrl` or an obfuscated blob → **critical**, and the build does
not run.

For each service or repository of the ticket, run:

1. Unit tests.
2. Integration tests (only those affected by the ticket: the full suite is slow).
3. Linters.
4. Coverage verification (only when the project enforces it).

Any failure goes back to the Step 2 classification (critical/medium) and
follows the same blocking rule.

## Step 4 — Merge into QA

Only reached when steps 1–3 passed with no blocking finding. Skip this step,
with its deploy, for a repository with `qa: off`.

- Merge each ticket branch **directly** into the QA branch — **no** pull
  request and **without deleting** the original branch.
- The QA branch builds the QA version: CI builds from it and deploys the QA
  environment. Every ticket must be merged into it. Check that the CI run
  after the merge passed
  (`bash <skills>/devcheck/scripts/githost.sh ci --repo <repo>`, or the CI
  tool's API) before deploying.
- **Library branches**: also merge into the QA branch.
  - If the library publishes a version from the QA branch, update that
    version in the dependent projects.
  - If it does not, read
    `<skills>/self-review/references/library-snapshot.md` and publish a
    snapshot by hand.
  - **Watch out**: a library version built from the QA branch is updated on
    the dependents' QA branch — **never** on the ticket's original branch.
- Commit and push those changes directly on the QA branch.
- A worktree the review creates (e.g. `--detach` on the QA branch for the
  merge) carries the `slug` in its folder name (`<repo>-<SLUG>-qa`):
  that is how Step 5's cleanup finds it. `<repo>` is the folder name of the
  main clone.

### Deploy to the QA environment

After CI publishes the QA version, make sure each app of the ticket runs it:
the CD system (Argo CD, Flux, a deploy job) does not always apply the new tag
by itself, and QA tests what is deployed. No gate: it is the QA environment.
A library has no deploy.

- Apps of the ticket = the apps built from a ticket repository, or from a
  dependent that got the library bump on the QA branch.
- For each app,
  `QA_BRANCH=<qa-branch> bash <skills>/qa-core/scripts/deployed-version.sh <context> <namespace> <deployment> <clone> <merge commit>`:
  - `DEPLOYED` → done.
  - `OUT` → the new version is not running yet: wait for the CD sync (or
    trigger it with the team's command, e.g. `argocd app sync <app>`) and
    check again every ~1 min. After 10 min, the reason goes in the report.
  - `NOT_CHECKED` → the reason goes in the report.
- A failed rollout (pods crash-looping, stuck rollout): read the pod events
  and logs and diagnose in 3–5 lines. No rollback: a rolling update keeps the
  old pods running. Cause in the ticket diff → **critical** (Step 2.2);
  another cause (cluster without resources) → **medium**. The merge stays on
  the QA branch: the fix goes on top, as with a QA rejection.

**Done when:** each app of the ticket runs a version with the ticket's merge,
or the report says why it does not.

## Step 5 — Finish

**REQUIRED SUB-SKILL:** `ste-writing` for the report comment.

- **No blockers**: add a report comment with the review result and move the
  status by the DevReport's manual QA decision (Step 1.2):
  - **`qa: off` in every repository** → **Ready for Release**. A doubt that
    only QA could answer goes in the report.
  - **Manual QA needed** (QA section checked in Step 1.2) → **Ready for QA**.
  - **Manual QA not needed** → **Ready for Release**, skipping manual QA. The
    merge into the QA branch (Step 4) is still required — it puts the change
    in the version.
  - **No `**Manual QA:**` line** → treat it as needed.
  - With QA on, if during the review you find the ticket **needs** manual QA although the
    developer marked "not needed" (an impact the tests do not cover, a change
    bigger than the DevReport suggests), explain why in the report and send it
    back to **Ready for Dev**, asking for the DevReport QA section with
    `**Manual QA:** needed`: without the step-by-step, QA does not run.

  Post the report first (`<tracker> comment <id> <file>`), then move the
  ticket (`<tracker> status <id> ready-for-qa`, `ready-for-release` or
  `ready-for-dev`). If CI changes the
  ticket status after a build, check the final status once the build ends.
- **With blockers**: send the status back to **Ready for Dev** and add a
  report comment with the review result, detailing what must be fixed (logic
  conflicts, critical points, impact on other services, failing tests or
  linters, a missing release-footer commit, a missing toggle or test on a
  human-review ticket, an incomplete DevReport QA section or a missing
  DevReport (the `missing:` lines of `check-devreport-qa.sh`), or a QA deploy
  failure caused by the ticket).
- The report says the version of each app of the ticket in the QA
  environment, or why it did not go up.
- A human-review ticket: the report says the flag, its default value and who
  approved each PR.
- A trigger of `<skills>/dev-ticket/references/lessons.md` → the
  lesson goes in the report.
- In both cases, last, remove the ticket worktrees:
  `bash <skills>/devcheck/scripts/cleanup-worktrees.sh <SLUG> <clone of each repository>`.
  Done when the script exits 0, or each `kept` line is in the summary to the
  developer, with its reason.

## Git host access (reading and opening PRs)

`<skills>/devcheck/scripts/githost.sh` gives the pipeline one PR
interface for two hosts:

- **GitHub** (`GIT_HOST=github`): uses the `gh` CLI, already logged in
  (`gh auth status`).
- **Bitbucket Cloud** (`GIT_HOST=bitbucket`): uses the REST API with an
  Atlassian API token.

### Setup (once per person)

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

### Usage

```bash
bash <skills>/devcheck/scripts/githost.sh find-pr   --repo billing-api --branch feature/<SLUG>     # Step 1.3
bash <skills>/devcheck/scripts/githost.sh list-prs  --repo billing-api --state open
bash <skills>/devcheck/scripts/githost.sh get-pr    --repo billing-api --id 2459                   # raw JSON
bash <skills>/devcheck/scripts/githost.sh create-pr --repo billing-api --source feature/<SLUG> --destination <base-branch> \
  --title "<title, per git-conventions>" --description "PR details"
bash <skills>/devcheck/scripts/githost.sh merge-pr  --repo billing-client --id 287                 # merge commit (ship-ticket)
bash <skills>/devcheck/scripts/githost.sh ci        --repo billing-client                          # last 5 CI runs
```

## References

- Commit convention and the release-footer commit: `git-conventions`.
- The review rule: `review-rubric`.
- PR access: `<skills>/devcheck/scripts/githost.sh` (section above).
