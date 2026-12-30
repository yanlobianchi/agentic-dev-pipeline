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
`merge-pr`, `ci`). It says that a credential, an owner, a login or a token
scope is missing → read `<skills>/devcheck/references/git-host-setup.md` and tell the
person what to set. Any other error: do not open that file. Ticket:
`<tracker>` is `bash <skills>/dev-ticket/scripts/tracker.sh` (contract in
`<skills>/dev-ticket/references/tracker.md`).

The branch names come from "Profile" of `git-conventions`.

## 1. Inventory

1. Read the ticket (`<tracker> read <ref>`): the stage is
   `ready-for-release`. In the comments,
   read the **DevReport** (the PRs and the `Human review:` line) and the **devcheck** report (the medium findings).
2. For each repository, `find-pr --repo <repo> --branch <ticket branch>`. The
   PR is open and the destination is the expected one.
3. Classify each repository:
   - **library**: anything another repository of the ticket consumes by
     version (generated API client, plugin, `*-common`);
   - **service**: the rest.
   - For each service, `git grep -n -e '-SNAPSHOT' origin/<branch> -- :/`
     lists the pending **bump** in the build files, also of the modules.
4. PR approval only blocks when the DevReport says `Human review: needed`.
   Then each PR needs an approval from someone who is not the author.

Done when: there is a table repo → PR → destination → library/service →
bumps, and no PR is closed, missing or aimed at the wrong destination.

## 2 and 3. Libraries, and the bump in the dependents

The inventory has a library or a pending bump → read
`<skills>/ship-ticket/references/libraries.md` and do its steps 2 and 3 before
the merge of a service that uses the library or has the bump. Only services with no bump: do not open that file,
and go to step 4.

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

## Unusual cases

`merge-pr` or a build fails, a hotfix, a merge with no version, or a request
to ask before the deploy → read
`<skills>/ship-ticket/references/unusual.md`.
