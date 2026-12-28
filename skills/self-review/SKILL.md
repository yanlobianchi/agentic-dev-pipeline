---
name: self-review
description: >
  Use when the author finishes implementing a ticket (PROJ-123, #9) and
  wants to check it before the devcheck queue — "run the self-review", "is
  this ticket ready for review?", "validate before devcheck", "write the
  DevReport". Checks the spec's requirements with a separate reviewer, the
  impact on other services, tests, scope, credentials and quality gates;
  with no blockers it opens the PRs and posts the DevReport on the ticket,
  without changing its status; with blockers it writes a local report and
  posts nothing.
---

# Self-review (the author's check)

`<skills>` is the folder that contains this skill's folder: in a command,
replace it with the absolute path.

The author of the implementation runs it when development ends, **before**
the ticket enters the devcheck queue (`devcheck`, done by another
person). The goal: when the devcheck happens, there is no obvious gap in
requirements, impact or quality.

Unlike `devcheck`, this skill does **not** change the ticket status and
does **not** merge into the QA branch. It only validates and reports.

Follow the steps in order.

## Step 1 — Validate the implementation

1. Find the spec (`spec-ticket`), in this order: `docs/specs/<SLUG>.md` on
   the branch → the trusted comment of the ticket that starts with
   `# Spec — <KEY>` (`kind: spec` in
   `bash <skills>/dev-ticket/scripts/tracker.sh read <ref>`; contract in
   `<skills>/dev-ticket/references/tracker.md`) → the
   ticket itself (no spec: list the ticket's requirements and acceptance
   criteria).
2. **Whoever implemented does not validate.** The review runs in a clean
   context subagent, with the spec and the branch base
   (`git merge-base <PR destination> HEAD`) as the fixed point. Repeat for
   each branch and repository of the ticket.
   - **Always**: `superpowers:requesting-code-review`, passing the spec as the
     requirement and asking for a verdict per acceptance criterion.
   - **Together, when `mattpocock-skills` is installed**:
     `mattpocock-skills:code-review` (not a built-in review command with the
     same name), with the spec path or content as its argument (never run
     `setup-matt-pocock-skills`). It runs the Standards and Spec axes in
     parallel.
   - Merge both reports without duplicates: a finding from either one counts.
3. Result per acceptance criterion: **met**, **partially met** or **not met**,
   with evidence (`file:line` or the test name). Anything other than "met" is
   a blocker. Standards findings are blockers when they break the project's or
   the pipeline's `CLAUDE.md` or `AGENTS.md`.

## Step 2 — Impact analysis

1. Check whether the implementation changes a communication point with
   another service: HTTP endpoint, event or message, shared database
   contract, and so on.
2. If it does, assess whether it can break a dependent service (contract
   version, a removed or renamed field, a change in expected behavior).
3. Impact not assessed, or a breaking risk with no mitigation, is a blocker.

## Step 2b — Tests, scope and spec

Each finding below is a blocker unless the spec's "Decision log" justifies
it. `<base>` = `git merge-base <PR destination> HEAD`.

1. **Tests first** — a removed or disabled test:
   `git diff <base>...HEAD -- 'src/test*' 'src/integration-test*' 'test/*' | grep -nE "^-.*(def ['\"]|void test|@Test|it\\(|test\\()|^\+.*(@Ignore|@Disabled|@PendingFeature|\\.skip\\(|xit\\()"`.
   Read the changed asserts too (an assert weakened to pass) and the build
   and linter config diff (a new linter or coverage exclusion, a lowered
   threshold).
2. **Scope** — `git diff --name-only <base>...HEAD` against the files of the
   `## Plan` tasks in `.handoff.local.md`: a file outside them needs a reason
   (except `docs/specs/<SLUG>.md` and `docs/lessons/<SLUG>.md`).
3. **Spec in sync** — the final implementation matches the spec, and
   `docs/specs/<SLUG>.md`, the ticket comment and `.handoff.local.md` hold the
   same content. A divergence → update through `spec-ticket` (Step 6).
4. **Simplicity** — `ponytail:ponytail-review` on the diff
   (`<base>...HEAD`): an unused abstraction, code that reimplements something
   the repository or the standard library has, a new dependency, scaffolding
   "for later". **DRY**: duplicated logic (copied from another place or
   repeated inside the diff) is a blocker — extract it to a common place.
5. **Credentials** —
   `bash <skills>/devcheck/scripts/scan-credentials.sh <base>` lists
   candidates in the added lines of the diff and of the branch history (a
   secret added and then removed is still published by the push). Read each
   one. A `restricted <file>` line is a changed `.aiignore` file: the agent
   does not read it; the developer checks it and says so in the DevReport
   (Reviewer focus). Accepted forms: `${VAR}`, `System.getenv`, a vault, a
   Kubernetes Secret, a value encrypted with a key outside the repository, the
   conventional credential of a local test database (H2, Testcontainers,
   docker-compose), an obvious placeholder. Still a finding: a literal
   fallback (`${X:password}`, `getenv('X') ?: 'password'`), Base64 or other
   obfuscation, a URL with `user:password@`, a literal `Authorization` header,
   JAAS with `password=`, a private key. A finding is a blocker; a secret only
   in the history needs a history rewrite (a destructive action): ask the
   developer first.

With no spec, only items 1, 4 and 5 apply.

## Step 3 — Quality gates

For each service or repository of the ticket, run what its `CLAUDE.md` and
`AGENTS.md`, whichever exist, and CI define:

1. Unit tests.
2. Integration tests.
3. Linters (CodeNarc, ESLint, …).
4. Coverage verification (only when the project enforces it).

In many Gradle projects one `./gradlew check` covers it, but read the build
file and `CLAUDE.md` or `AGENTS.md`: some have separate tasks.

**Heavy suites: run only what relates to the ticket.** A large integration
suite with no filter can take many minutes and is not what this step needs.
Find the relevant tests by grepping the changed class or service names
(`git diff --name-only <base>...HEAD`, then
`grep -rln "ClassName" src/test src/integration-test`) and run only them
(`--tests 'pkg.ClassNameSpec'`). List the tests that ran in the DevReport. Run
the whole suite only when asked or when no test can be tied to the changed
area. A project whose `CLAUDE.md` or `AGENTS.md` forbids the unfiltered suite
(it freezes the machine) is never run unfiltered.

Any failure here is a blocker — but before reporting, check with `git blame`
and `git diff <base>...<branch>` whether the failure comes from a commit in the
branch diff (a real blocker, even without the ticket prefix) or is
pre-existing or incidental (a date-sensitive test that breaks by calendar
coincidence). Report both, clearly separating what belongs to this ticket. A
failure already in the plan's "Baseline" (recorded by `implement-ticket`) is
pre-existing.

### Ticket that changes a library and the service that uses it (snapshot)

The service is tested and goes to its PR with the library built from the
ticket branch, published as a snapshot. Do not wait for the library merge.

1. In the library, on the ticket branch with everything committed, publish the
   snapshot with the command from its `CLAUDE.md` or `AGENTS.md` (e.g.
   `./gradlew publish` or `uploadArchives`; for npm, the library's snapshot
   script). Read the version it publishes first
   (`./gradlew -q properties | grep ^version`): versioning plugins often
   derive it from the branch and ignore `-Pversion`.
2. Check what reached the registry through its search API (for Nexus:
   `GET /service/rest/v1/search/assets?repository=<snapshots>&name=<artifact>&maven.baseVersion=<version>`).
   A registry directory listing always answers 200 and proves nothing.
3. In the service, change the version in the build file and run Step 3 with
   `--refresh-dependencies` (otherwise Gradle uses the cached jar).
4. If publishing fails with **500 on `maven-metadata.xml`**, the jar and the
   pom may still be uploaded while `-SNAPSHOT` does not resolve. Use the
   timestamped version of the published jar in the service
   (`<version without -SNAPSHOT>-<yyyyMMdd.HHmmss>-<n>`, from the jar name in
   the search of item 2) and comment in the build file why it is there.
   Publishing again only creates another timestamp. With no snapshot command
   or no registry credential, it is missing infrastructure: tell the
   developer what is missing.
5. In the DevReport (Risk), say the service is on the snapshot and that the
   library's final version (from its merge) enters the service before the
   service's own merge.

## Step 4 — Result

**REQUIRED SUB-SKILL:** `ste-writing` for the local report and the DevReport.

- **With blockers** (a requirement not met or partial, impact not assessed or
  unmitigated, a failing test, linter or coverage gate): **post nothing on the
  ticket**. Write a local report (in the conversation) listing each blocker
  grouped by step (implementation / impact / tests-scope-spec / quality),
  with what must be fixed before the next self-review. The ticket status does
  not change. Next: `plan-ticket`, fix mode.

- **No blockers**: first decide with the developer **manual QA** and **human
  review** (see the decisions below). Then open the PRs
  (below) and post a comment identified as the **DevReport** — the PR
  contract (template below), as markdown, with
  `bash <skills>/dev-ticket/scripts/tracker.sh comment <id> <file>`. Whoever cannot fill in Intent and
  Proof does not understand their own change: back to implementation.
  - **Intent**: link to the spec and what changed relative to it (or "no
    deviation from the spec"). Do not repeat the spec — the DevReport covers
    what only exists after the code.
  - **Proof**: the commands run in this skill and their result (not a
    generic "ok").
  - **Risk**: the real impact seen in the code (and its mitigation) and what
    was AI-generated.
  - **Reviewer focus**: 1-2 points where the devcheck must look closely.
  - The manual QA decision (the `**Manual QA:**` line of the template) — the
    devcheck uses it to pick the ticket's final status.
  - With QA: the test cases (see "DevReport QA section").

  The ticket status does not change — the developer decides when it enters
  the devcheck queue.

  Last, with the DevReport posted, the implementation is over: remove the
  ticket worktrees with
  `bash <skills>/devcheck/scripts/cleanup-worktrees.sh <SLUG> <clone of each repository>`.
  Done when the script exits 0, or each `kept` line is in the summary to the
  developer, with its reason.

### Opening the PRs

Only with no blockers. First, a `Workaround:` line in `.handoff.local.md` or a
trigger of `<skills>/dev-ticket/references/lessons.md` with no lesson yet →
record it, so it goes in this PR.

For each repository and branch of the ticket, with
`<skills>/devcheck/scripts/githost.sh` (GitHub through `gh`, or Bitbucket
through its REST API; see "Setup" in `devcheck`):

1. `git push -u origin <ticket branch>` — commits only on the ticket branch,
   never on a shared branch (`git-conventions`).
2. `bash <skills>/devcheck/scripts/githost.sh find-pr --repo <repo> --branch <branch>`.
   An open PR already exists → do not open another; use its link.
3. Destination: **always ask the developer**, with the session's question tool
   when it has one, because it varies per project. Options = the branches on
   the remote among `<base-branch>`, `<release-branch>` and `<hotfix-branch>`
   (`git-conventions`, "Profile"), with the suggestion from the base in
   `## Plan`; otherwise by type, as in Step 4 of `plan-ticket`.
   Repositories of the same ticket may have different destinations — ask once,
   listing each repository.
4. `bash <skills>/devcheck/scripts/githost.sh create-pr --repo <repo> --source <branch> --destination <destination>
   --title "<type>: <KEY> <ticket title>" --description "<DevReport + ticket link>"`.
   GitHub issue: the title is `<type>: <ticket title> (#<number>)`, and the
   description has `Part of #<number>`. No closing keyword before the number
   ("GitHub issue" in `git-conventions`): it closes the ticket at the merge.
5. The PR links go into the DevReport (Intent section). Link each PR to the
   ticket: `bash <skills>/dev-ticket/scripts/tracker.sh link-pr <id> <PR URL>`.
   If it fails, tell the developer and go on: the DevReport has the link.

No git host credential or an API error: do not stop the self-review — tell
the developer, show the `create-pr` command ready to run and go on with the
DevReport.

### Manual QA decision

`qa: off` in every repository of the ticket (`git-conventions`, "Profile") →
do not ask: write `**Manual QA:** not needed — qa: off in the profile`.

Otherwise, before posting the DevReport, ask the developer, with the session's question
tool when it has one, whether the ticket needs manual QA. The decision is
theirs, but recommend based on what the earlier steps saw:

- **No manual QA** usually fits a simple, small ticket whose changed behavior
  the automated tests already cover (a one-off rule adjustment with a test for
  the case, a refactor with no behavior change, a log or message fix, a
  configuration adjustment).
- **Manual QA** when there is a visible screen or flow change, an integration
  with another service or external system, a data migration, an impact from
  Step 2, or behavior the tests do not exercise end to end.

When in doubt, recommend **manual QA**. If the developer picks **no manual
QA**, ask for (or propose) a short reason — it goes into the DevReport so the
devcheck reviewer can agree or disagree.

Effect on the flow: in the devcheck, a ticket with **no manual QA** goes
straight to **Ready for Release** after the merge into the QA branch (none
with `qa: off`), instead of **Ready for QA**.

### Human review decision

In the same question round, decide with the developer whether the ticket needs
**human review**. Recommend **needed** when there is a large behavior change
or customer impact: a rule or flow the customer notices, billing or data sent
to third parties, a data migration, or the spec marked `Human review: yes`
under Impact. When in doubt, needed.

Needed → before the DevReport, check in the diff:

- **A feature toggle** that turns the new behavior on and off without a
  deploy (a config key, a flag service); off = the previous behavior.
- **An automated test** for each acceptance criterion, with the flag on and
  off.

Either missing → a blocker. In the devcheck, the ticket only goes to the
merge with each PR approved by another person.

### DevReport comment template

```markdown
# DevReport

## Intent
Spec: <docs/specs link or ticket comment> · Deviations from the spec: <none | what changed and why>
PRs: <link to each PR opened or found>

## Proof
<commands run and their result: unit tests, integration tests, linters,
coverage (or "not applicable"); spec reviewer: N/N criteria met>

## Risk
<impact on other services: none | description + mitigation>
<AI-generated: what and how it was checked>
**Human review:** <needed — toggle `<flag>`, default <value> | not needed — short reason>

## Reviewer focus
<1-2 points: a debatable design decision, the riskiest area>

## QA
**Manual QA:** <needed | not needed — short reason>

<if not needed: which automated tests cover the change; end of section>

**Automated QA:** <yes | no — reason, e.g. only runs on the developer machine>
**Environment:** <qa | local | another named environment>
**Services:** <app (namespace)>, ...
**User:** <the product's QA user | not needed>
**Test data:** <recipe + parameters | none>

| TC | Criterion | How | Environment |
|---|---|---|---|
| TC1 | AC1 <summary> | API / database / screen | qa / local |
| TC-R | Regression: <main flow> | ... | qa |

**TC1 — <title>**
Given: <initial state / test data of the TC>
1. <executable action>
Expected: <observable>
```

Keep the `**Manual QA:**` (`needed` / `not needed`) and `**Human review:**`
(`needed` / `not needed`) lines exactly in this format — `devcheck` looks
for them. The required labels of the QA section are in the contract
`references/devreport-qa.fields`: `devcheck` checks the section with
`<skills>/devcheck/scripts/check-devreport-qa.sh` and sends a ticket with
QA and an incomplete section back to **Ready for Dev**.

### DevReport QA section

The section holds for every product. Its reader is the QA skill
(`qa-ticket` with the team profile), which runs each TC with no human (API,
SQL, browser driven by the agent). Write commands and observables, in short
lines.

- **TCs**: every acceptance criterion covered by at least one TC (the error
  path of a criterion is its own TC) + **TC-R**, the regression of the main
  flow touched.
- **Automated QA**: `yes` when QA runs in the QA environment, without the
  developer machine. `no`, with the reason, when it only runs locally (e.g.
  it takes a shared service down).
- **Environment**: where QA runs.
- **Services**: each app QA checks as deployed, with its namespace.
- **Test data**: how to build the scenario of each TC: the recipe call with
  its parameters (a seed script, a mock flag plus a config key). With no
  recipe, the steps or the minimal SQL marked `qa-<SLUG>`.
- **User**: the product's QA user. A password never goes into the DevReport.
- **Step** = one action: `METHOD /path` + body, SQL with the database,
  triggering a job or flow, or a screen (URL + element + action). Up to ~5
  per TC.
- **Expected** = a checkable observable: a column or status in the database,
  HTTP code + field, an event on a topic, text on the screen.

## References

- Devcheck (the next step, done by another person): `devcheck`.
- Commit convention: `git-conventions`.
- Opening PRs: `<skills>/devcheck/scripts/githost.sh`.
