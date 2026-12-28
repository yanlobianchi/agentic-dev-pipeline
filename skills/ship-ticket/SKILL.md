---
name: ship-ticket
description: >
  Use when a ticket (PROJ-123, #9) is in Ready for Release (ready to merge)
  and its pull requests must go to the base branches — "ship the ticket", "merge the
  ticket's PRs", "release the library and bump the services", "drop the
  ticket's SNAPSHOT".
---

# Ship a ticket

`<skills>` is the folder that contains this skill's folder: in a command,
replace it with the absolute path.

The last station of the pipeline, after devcheck and QA: the ticket's pull
requests go into their bases (library → `<release-branch>`, service →
`<base-branch>`, hotfix → `<hotfix-branch>`), every dependency on a ticket
SNAPSHOT becomes a release version, and the ticket moves to its done status.
The developer's request to ship already authorizes the merges, the bump and
the transition.

PRs: `bash <skills>/devcheck/scripts/githost.sh` (`find-pr`, `get-pr`,
`merge-pr`, `ci`; setup in `devcheck`). Ticket:
`<tracker>` is `bash <skills>/dev-ticket/scripts/tracker.sh` (contract in
`<skills>/dev-ticket/references/tracker.md`).

The branch names come from "Profile" of `git-conventions`.

## 1. Inventory

1. Read the ticket (`<tracker> read <ref>`): the stage is
   `ready-for-release`. In the comments,
   read the **DevReport** (the PRs, the Release section and the
   `Human review:` line) and the **devcheck** report (the medium findings).
2. For each repository, `find-pr --repo <repo> --branch <ticket branch>`. The
   PR is open and the destination is the expected one.
3. Classify each repository:
   - **library**: anything another repository of the ticket consumes by
     version (generated API client, plugin, `*-common`);
   - **service**: the rest.
   - For each service, `git grep -n '<SLUG>-SNAPSHOT\|-SNAPSHOT'` in
     `build.gradle`, `package.json`, `pom.xml` and `gradle.properties` of the
     branch lists the pending **bump**.
4. PR approval only blocks when the DevReport says `Human review: needed`.
   Then each PR needs an approval from someone who is not the author.

Done when: there is a table repo → PR → destination → library/service →
bumps, and no PR is closed, missing or aimed at the wrong destination.

## 2. Libraries: merge and version

Per library:

1. Check the branch is up to date with the destination
   (`git rev-list --count origin/<branch>..origin/<destination>`) and that
   `git merge-tree --write-tree` comes out clean. On a logic conflict, stop
   and report.
2. `merge-pr --repo <library> --id <n>`.
3. Find how the library makes a version **by looking at the repository**:

   | In the repository | Release | Follow |
   |---|---|---|
   | CI config with a release job on `<release-branch>` (`.github/workflows`, `bitbucket-pipelines.yml`, `.gitlab-ci.yml`) | automatic on merge | `ci --repo <library>` until it succeeds |
   | `Jenkinsfile` | the `<release-branch>` job | the CI tool or its API |
   | only the build file with a release plugin (e.g. `net.researchgate.release`) | manual, in a clean clone in the scratchpad: `./gradlew release -Prelease.useAutomaticVersion=true -Prelease.releaseVersion=<version without -SNAPSHOT> -Prelease.newVersion=<next patch>-SNAPSHOT` (pass both: without them the plugin bumps the last number of a suffixed version, e.g. `1.2.3-X` → `1.2.3-Y-SNAPSHOT`) | `[Gradle Release Plugin]` commits + tag; `gradle.properties` of the base with the next patch |

   If you cannot tell, ask the developer before the merge.
4. Record `$VERSION` and prove it is published:
   - npm: `npm view <package>@<version> version`;
   - Maven: the artifact repository's search API (e.g. Nexus
     `GET <repo>/service/rest/v1/search/assets?name=<artifact>&version=<version>`),
     with the credentials of `~/.gradle/gradle.properties` or `~/.m2/settings.xml`.
5. Check the tag: `git ls-remote --tags origin | grep <version>`. A release
   plugin can log "Pushing … vX.Y.Z" without the tag arriving. If the tag is
   missing, create an annotated tag on the commit the CI built and push it.
   Without it, the next release computes the same version and the publish
   conflicts.

Done when: each library has the PR MERGED, a green release, the package
published and the tag on the remote.

A service that consumes no library of the ticket does not wait for this step:
it can go to step 4 while the release runs.

## 3. Bump in the dependents

In a temporary clone of the ticket branch
(`git clone --reference <local clone> --branch <branch>`), without touching
the developer's clone:

- npm: `npm install --package-lock-only --ignore-scripts <package>@<version> --save-exact`.
  The diff stays in `package.json` and `package-lock.json`.
- Gradle or Maven: change the version in the build file and compile with
  refreshed dependencies (`./gradlew compileJava --refresh-dependencies`,
  `mvn -U compile`).
- Check the release artifact has what the ticket uses: grep the new operation
  in the `.d.ts` of `npm pack`, or compile.
- Commit `build: <KEY> bump <library> to <version>` (GitHub issue:
  `build: bump <library> to <version> (#<number>)`), then a new
  release-footer commit at the end of the branch (the non-interactive recipe
  of `git-conventions`) and push.

Done when: `git grep '<SLUG>-SNAPSHOT'` on the branch finds nothing and the
last commit of the branch is the release-footer commit. For a GitHub issue, use
`git grep -E '(^|[^0-9A-Za-z.-]|[^A-Z]-)<number>-SNAPSHOT'`: it does not take
`1.0.9-SNAPSHOT` or `BILL-9-SNAPSHOT` for the issue 9.

## 4. Services: merge

Per service:

1. Up to date with the destination. If behind: a clean `merge-tree`, and
   `comm -12` of the files changed on both sides. For a file in common, read
   the merge result in that file.
2. `git log -1 --format=%s origin/<branch>` is the release-footer commit. If a
   commit came after it, make a new release-footer commit (non-interactive
   recipe of `git-conventions`) and push before the merge.
3. `merge-pr --repo <service> --id <n>`.
4. Follow the destination's CI until it ends. Do it in the background, one
   poll per minute, for every service at once (an `until` loop), never a long
   foreground `sleep`.

Done when: each PR is MERGED and each destination build is green.

## 5. Close

1. Move the ticket to the done status: `<tracker> status <id> done`
   (`PIPE_TO_DONE` in `pipeline.env`; on GitHub, it closes the issue). Check
   the stage after.
2. Record the lessons of the reports and of this station, a new gotcha
   included: `<skills>/dev-ticket/references/lessons.md` ("Record"). Then
   `bash <skills>/retro-ticket/scripts/retro.sh due <base-branch>`, in the
   ticket's main repository. An error there does not delay the ship.
3. Report to the developer (**REQUIRED SUB-SKILL:** `ste-writing` for the
   text):
   - version made per library;
   - merge commit and build of each PR;
   - bump commit;
   - deviations, such as a tag created by hand or an unexpected version;
   - devcheck medium findings that are still open. They belong to the
     developer: list them, without fixing;
   - the PR of the lessons, which a person merges;
   - the notice of pending lessons, when the script prints one. Do not start
     the retro.

## Common mistakes

| Situation | Do |
|---|---|
| PR with no approval on a ticket with no human review | Merge. Approval is only required for human review. |
| `merge-pr` returns 400/403 "requires write access to the destination branch" | The developer cannot merge in that repository. Leave the PR open, name in the report who merges it, and go on with the rest of the ticket. |
| Bump on `<base-branch>` or on the QA branch | The bump goes on the ticket branch. The QA branch keeps the QA version from devcheck. |
| Expecting a service version from the merge into a `<base-branch>` other than `<release-branch>` | That merge makes no version. The service version comes from the `<release-branch>` release. |
| Library release green and "done" | Done only with the package published and the tag on the remote (steps 2.4 and 2.5). |
| Long `sleep` in the foreground | A background poll loop, and wait for the notification. |
| Hotfix PR whose `<hotfix-branch>` was deleted after an earlier merge, now aimed at `<release-branch>` | It is the hotfix flow: merge there; that build makes the version. |
| Hotfix PR aimed at a `<hotfix-branch>` behind `<release-branch>` | Merge into it and update it from `<release-branch>` (`git-conventions`). Follow by ancestry: `git tag --contains <PR merge commit>`. |
| The destination build fails before compiling (a CI credential or shared library) | Not the ticket's failure. Retry once; if it repeats, tell the owner and ask the developer whether the transition waits for a green build. |
| The `<release-branch>` build passes the tests and fails pushing the image (registry 5xx) | The CI may revert the release by itself and the tag does not stay. Retry once; if it repeats, wait for the registry. |
| The spec or DevReport says to ask before the deploy | The `<release-branch>` release may write the tag to the deploy repository (GitOps); the deploy happens on the next CD sync. Ask the developer before the merge and say so in the question. |
| `merge-pr` returns 400 "already closed" | Someone else merged it. Read `closed_by` and the merge commit in `get-pr` and go on to the destination build. |
