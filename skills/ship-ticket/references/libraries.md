# Libraries of a ship, and the bump in the dependents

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
   | CI config with a release job on `<release-branch>` (`.github/workflows`, `bitbucket-pipelines.yml`, `.gitlab-ci.yml`) | automatic on merge | `ci --repo <library>` until it succeeds, in the background (step 4.4 of `ship-ticket`) |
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
it can go to step 4 of `ship-ticket` while the release runs.

## 3. Bump in the dependents

In a temporary clone of the ticket branch
(`git clone --reference <local clone> --branch <branch>`), without touching
the developer's clone. Never on `<base-branch>` or the QA branch, which keeps
the QA version from devcheck:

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

Done when: `git grep '<SLUG>-SNAPSHOT' -- :/` on the branch finds nothing and the
last commit of the branch is the release-footer commit. For a GitHub issue, use
`git grep -E '(^|[^0-9A-Za-z.-]|[^A-Z]-)<number>-SNAPSHOT' -- :/`: it does not take
`1.0.9-SNAPSHOT` or `BILL-9-SNAPSHOT` for the issue 9.
