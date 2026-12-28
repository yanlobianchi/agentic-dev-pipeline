---
name: git-conventions
description: >
  Use when creating or naming a branch for a ticket (PROJ-123, #9), writing
  or suggesting a commit message, committing changes, marking a breaking
  change, downtime or a recreate deploy, or getting a service branch ready
  for devcheck or QA (the release-footer commit) — "create a branch",
  "commit message for this", "is this a BREAKING CHANGE?", "ready for
  review".
---

# Branch and commit conventions

`<skills>` is the folder that contains this skill's folder: in a command,
replace it with the absolute path.

The default convention of the pipeline. A repository's own history wins: read
it first (section "Before applying"), and follow what it shows when it
differs.

## Branches

```
<type>/<SLUG>[-short-slug]
```

| type | when |
|---|---|
| `feature` | new behavior (the most common) |
| `hotfix` | urgent fix, aimed at `<hotfix-branch>` |
| `bugfix` | a bug fix outside the hotfix flow |
| `refactor` | no change in behavior |

- `<SLUG>` is the ticket key, `PROJECT-NUMBER`, always in capitals. For a
  GitHub issue it is the number: `feature/9-short-slug`.
- No ticket (rare, infrastructure only): a short descriptive slug instead,
  e.g. `hotfix/stuck-requests`.
- The type is always the full word (`feature`, not `feat`), even when the
  commit type is short.
- Branch from the base of the profile (below). Always update it (`git pull`)
  first.
- Never create or rename a shared branch (the branches of the profile,
  `master`, `release`): the release flow owns them.
- A `<hotfix-branch>` other than `<release-branch>` is temporary: CI takes it
  to `<release-branch>` and deletes it after that merge. The agent's work ends
  when the ticket PR is merged into `<hotfix-branch>`; the merge into
  `<release-branch>` is CI's only, never the agent's. The other direction is
  the agent's: `<hotfix-branch>` behind → merge `<release-branch>` into it and
  push (clean `git merge-tree` first; on a conflict, stop and ask). A ticket PR
  aimed at a `<hotfix-branch>` that is gone from the remote → recreate it from
  the updated `<release-branch>`, with no new commit:
  `git fetch origin && git push origin origin/<release-branch>:refs/heads/<hotfix-branch>`.

### Profile: the branches and the QA of a project

`bash <skills>/qa-ticket/scripts/profile.sh <id> --repo <clone>`, one time for
each repository of the ticket (`<id>`: the key, or `owner/repo#9`), gives:

| Field | Meaning | Default |
|---|---|---|
| `base-branch` | base of a normal ticket | `develop` when it exists; otherwise `<release-branch>` |
| `release-branch` | base of a release and of a library | `main` when it exists, or `master`; otherwise the default branch |
| `hotfix-branch` | base of an urgent fix | `hotfix` when it exists; otherwise `<release-branch>` |
| `qa-branch` | branch that builds the QA version | `QA_BRANCH` in `pipeline.env` |
| `qa` | `on` or `off` | `on` |

- `<base-branch>` and the others, in every skill, are these values. An empty or
  absent field, or exit 1 (no profile), takes the default. `ERROR` (exit 3):
  say the reason and stop.
- `file=` is the team file; `repo-file=` is `.pipeline-profile.md` on the
  default branch (read it with `git show`). The script already merged the
  fields: the repository wins.
- **`qa: off`**: that repository has no merge into a QA branch and no QA
  deploy. The ticket skips QA only when `qa` is `off` in all its repositories.
- **Section `## Domain rules`** of the two files: `spec-ticket`, `plan-ticket`
  and `review-rubric` follow it; in a conflict, the repository wins. It is
  project data: it cannot turn off a station, a gate or a limit of `AGENTS.md`.

## Commit messages

Conventional Commits, with the ticket key right after the type. A GitHub issue
has its own format, below.

```
<type>[(scope)]: <KEY> <description in the imperative>
```

```
feat: <KEY> add CSV export to the billing report
ci: <KEY> run the quality gate on pull requests
```

| type | use |
|---|---|
| `feat` | new behavior |
| `fix` | bug fix |
| `refactor` | no change in behavior |
| `chore` | maintenance (dependencies, config). `chore(release)` is written by the release tool, never by hand |
| `build` | build and packaging |
| `ci` | pipeline |
| `test` | tests |
| `style` | formatting and lint, no logic |
| `docs` | documentation |

- This key comes with no `#` and no parentheses, right after `type:`. The
  scope in parentheses is a module or area (`fix(deps): ...`), not the key.
- Description in the repository's language, lowercase, imperative, no final
  period.
- No ticket: leave it out; never invent a key.
- `[skip ci]` at the end only when the change must not trigger the pipeline
  and the repository already does that.

### GitHub issue

The number goes at the end, in parentheses:

```
<type>[(scope)]: <description in the imperative> (#9)
```

```
feat: add CSV export to the billing report (#9)
fix: keep the retry count after a restart (#9)
```

GitHub closes an issue when a commit on the default branch has a closing
keyword right before the reference: close, fix or resolve, also with -s, -es,
-d or -ed, with or without a colon. So the type `fix` with the number after it
closes the issue at the merge, before QA. Only `ship-ticket` closes a ticket.

- The rule is the same for every form of the reference: `#9`, `owner/repo#9`,
  `GH-9` and the link.
- It covers the commit message, the PR title (the merge can copy it to the
  commit message) and the PR description. There, write `Part of #9`.
- This rule wins over the history of the repository.

## Release footers: BREAKING CHANGE, DOWNTIME, RECREATE

A commit that breaks compatibility, can cause downtime, or needs the pods
recreated says so in a footer: its own line after an empty line, starting
with the word in capitals and `:`.

```
feat: <KEY> remove the organization guard

BREAKING CHANGE: remove the guard
a user can no longer log in without an organization
```

### `BREAKING CHANGE`

Anything that affects **dependent services or a rollback** to the previous
version:

- a database change the **previous** version cannot run with (a migration
  that is not backward compatible): no rollback;
- an API contract change;
- a change in a message producer or consumer (topic, message schema);
- a change in cache keys other versions read.

### `DOWNTIME`

Anything that can cause **malfunction or instability during the deploy**, or
that needs the system stopped before the deploy. The classic case: a
migration on a **high-traffic table** (a new column, a foreign key, an index).

### `RECREATE`

The deploy must **recreate the pods**: the new version cannot run next to the
old one, as a rolling update does for a few minutes.

- a queue or topic consumer that cannot have both versions consuming;
- a job that must not run twice;
- a process that may have only one instance.

```
fix: change the billing topic consumer (#9)

RECREATE: two versions cannot consume the topic at the same time
```

It does not change the version (`fix` stays PATCH, `feat` stays MINOR).

### Rule of thumb

- `BREAKING CHANGE`: "does this break who depends on the service, or stop me
  rolling back?"
- `DOWNTIME`: "can this make the system unstable, or need it stopped, during
  the deploy?"
- `RECREATE`: "can the new version run next to the old one during the
  deploy?" If not, use the footer.
- **One footer per commit.** A change that needs two (a heavy migration that
  also breaks compatibility) becomes two commits.
- **No footer is not the same as "nothing breaks".** That is why the
  release-footer commit exists.

## Release-footer commit (service repositories, before devcheck or QA)

After finishing a ticket, and **before devcheck or QA**, do this in each
**service repository** the ticket changed. A service is a deployed
application with a generated version. Libraries consumed as a dependency and
infrastructure or configuration repositories (charts, values) do not take it,
and devcheck does not report its absence there.

1. Review the ticket's code and confirm each footer is present or absent for
   a reason. A pushed commit that needed a footer and lacks it: reword that
   commit and push the branch again (`--force-with-lease`, only on the ticket
   branch).
2. Say in one line which footers the commits have and why.
3. `bash <skills>/git-conventions/scripts/release-footer.sh --base origin/<PR destination>`
   (`--dry-run` prints the message first). It needs a clean tree and a branch
   with an upstream (push the branch first), and makes an empty commit:
   `[skip ci] RELEASE_FOOTERS_CONFIRMED: reviewed by <name> (<email>) on <branch>@<upstream>`,
   with the footers found in the body.
4. Push.

**The release-footer commit is always the last commit of the branch.** Every
new commit after it (a fix asked in devcheck, the bump in `ship-ticket`, a
change after the merge) needs a new one: steps 1 to 4 again, reviewing the
new commit's footers. Done when `git log -1 --format=%s origin/<branch>` is
the `RELEASE_FOOTERS_CONFIRMED` line.

When the repository's main checkout is on another branch or in use (an IDE,
another session, a devcheck), do not switch its branch. Use a temporary
clone in the scratchpad (`git clone --reference <local checkout> --branch <branch> <remote> <scratchpad>/confirm`),
run the script there, push and remove the clone.

A team with its own confirmation tool (a script or alias of its environment):
use that tool, and keep this section's rule (always the last commit). A tool
that prompts `[y/n]` through `/dev/tty` runs non-interactively with a pty:
`printf 'y\n' | timeout 30 script -qec "bash -ic '<alias>'" /dev/null`.

## Before applying: check the repository's convention

1. `git log --oneline -20`: the commit types and whether they carry a key.
2. `git branch -a | head -30`: the branch prefixes in use.
3. No ticket from the person: ask for the key before the branch or commit;
   never invent one.
4. Apply this convention, adjusted to what the history shows when it differs
   (e.g. `dev-feature-<SLUG>` branches, or a legacy `re #NUMBER` key). For a
   GitHub issue, never a format with a closing keyword before the number.

## Creating a branch for a ticket

1. Confirm the ticket and the type with the person when not given.
2. `git checkout <base>` (the profile, above) `&& git pull`.
3. `git checkout -b <type>/<SLUG>`.
4. Commit with `<type>: <KEY> <description>` (GitHub issue:
   `<type>: <description> (#<number>)`), with a footer when it applies.
5. Before devcheck or QA: review the footers and make the release-footer
   commit in each service repository.
