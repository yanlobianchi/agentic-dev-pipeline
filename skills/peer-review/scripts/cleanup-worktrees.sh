#!/usr/bin/env bash
# Removes the worktrees of a ticket at the end of self-review and peer review.
# Usage: cleanup-worktrees.sh <TICKET> <repo>...  (repo = the main clone or one of its worktrees)
# Takes the worktree whose branch or folder has the ticket key (PROJ-1 does not take PROJ-10) and prunes the entry of
# a folder that is already gone. Keeps, and exits 1, a worktree with uncommitted changes, commits not on the remote or
# a .handoff.local.md (handoff). Never deletes a branch and never uses --force.
set -uo pipefail
[ $# -ge 2 ] || { echo "usage: $0 <TICKET> <repo>..." >&2; exit 2; }
TICKET="$1"; shift
RE="(^|[^[:alnum:]])${TICKET}([^0-9]|$)"
rc=0

for repo in "$@"; do
  git -C "$repo" worktree prune
  main="" found=0 wt="" br=""
  while IFS= read -r line; do
    case "$line" in
      "worktree "*) wt="${line#worktree }"; br="" ;;
      "branch "*) br="${line#branch refs/heads/}" ;;
      "")
        if [ -z "$main" ]; then main="$wt"; continue; fi
        printf '%s %s\n' "$br" "${wt##*/}" | grep -qiE "$RE" || continue
        found=1 reason=""
        if [ -n "$(git -C "$wt" status --porcelain)" ]; then
          reason="uncommitted changes"
        elif [ -n "$(git -C "$wt" rev-list -1 HEAD --not --remotes)" ]; then
          reason="commits not on the remote (push missing)"
        elif [ -e "$wt/.handoff.local.md" ]; then
          reason=".handoff.local.md in the worktree (move it to the main clone)"
        elif ! err="$(git -C "$main" worktree remove "$wt" 2>&1)"; then
          reason="git refused: $err"
        fi
        if [ -z "$reason" ]; then echo "removed $wt"; else echo "kept $wt — $reason"; rc=1; fi
        ;;
    esac
  done < <(git -C "$repo" worktree list --porcelain)  # each block ends with an empty line
  [ "$found" = 1 ] || echo "no worktree of $TICKET in $main"
done
exit "$rc"
