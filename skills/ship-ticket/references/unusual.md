# Unusual cases of a ship

Read this file only when one of these cases occurs.

| Situation | Do |
|---|---|
| `merge-pr` returns 400/403 "requires write access to the destination branch" | The developer cannot merge in that repository. Leave the PR open, name in the report who merges it, and go on with the rest of the ticket. |
| Expecting a service version from the merge into a `<base-branch>` other than `<release-branch>` | That merge makes no version. The service version comes from the `<release-branch>` release. |
| Hotfix PR whose `<hotfix-branch>` was deleted after an earlier merge, now aimed at `<release-branch>` | It is the hotfix flow: merge there; that build makes the version. |
| Hotfix PR aimed at a `<hotfix-branch>` behind `<release-branch>` | Read `<skills>/git-conventions/references/hotfix.md`, update it from `<release-branch>` as that file says, and merge into it. Follow by ancestry: `git tag --contains <PR merge commit>`. |
| The destination build fails before compiling (a CI credential or shared library) | Not the ticket's failure. Retry once; if it repeats, tell the owner and ask the developer whether the transition waits for a green build. |
| The `<release-branch>` build passes the tests and fails pushing the image (registry 5xx) | The CI may revert the release by itself and the tag does not stay. Retry once; if it repeats, wait for the registry. |
| The spec or DevReport says to ask before the deploy | The `<release-branch>` release may write the tag to the deploy repository (GitOps); the deploy happens on the next CD sync. Ask the developer before the merge and say so in the question. |
| `merge-pr` returns 400 "already closed" | Someone else merged it. Read `closed_by` and the merge commit in `get-pr` and go on to the destination build. |
