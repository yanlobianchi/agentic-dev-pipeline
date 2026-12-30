# A temporary hotfix branch

A `<hotfix-branch>` other than `<release-branch>` is temporary: CI takes it
to `<release-branch>` and deletes it after that merge. The agent's work ends
when the ticket PR is merged into `<hotfix-branch>`; the merge into
`<release-branch>` is CI's only, never the agent's. The other direction is
the agent's: `<hotfix-branch>` behind → merge `<release-branch>` into it and
push (clean `git merge-tree` first; on a conflict, stop and ask). A ticket PR
aimed at a `<hotfix-branch>` that is gone from the remote → recreate it from
the updated `<release-branch>`, with no new commit:
`git fetch origin && git push origin origin/<release-branch>:refs/heads/<hotfix-branch>`.
