#!/usr/bin/env bash
# Removes the worktrees of a ticket at the end of self-review and devcheck.
# Usage: cleanup-worktrees.sh <SLUG> <repo>...  (repo = the main clone or one of its worktrees)
# Takes the worktree whose branch or folder has the ticket key (PROJ-1 does not take PROJ-10) and prunes the entry of
# a folder that is already gone. A GitHub issue is only a number (9), so the match is strict: the branch <type>/9 or
# <type>/9-..., with a type of git-conventions, or the folder <repo>-9 or <repo>-9-... when the branch has no type.
# Keeps, and exits 1, a worktree with uncommitted changes, commits not on the remote or
# a .handoff.local.md (handoff). Never deletes a branch and never uses --force.
set -uo pipefail
[ $# -ge 2 ] || { echo "usage: $0 <SLUG> <repo>..." >&2; exit 2; }
TICKET="$1"; shift
RE="(^|[^[:alnum:]])${TICKET}([^0-9]|$)"
rc=0

# ours <branch> <folder> <repo folder>
ours() {
  if [[ ! "$TICKET" =~ ^[0-9]+$ ]]; then printf '%s %s\n' "$1" "$2" | grep -qiE "$RE"; return; fi
  [[ "$1" != */* ]] || { [[ "$1" =~ ^(feature|hotfix|bugfix|refactor)/$TICKET(-|$) ]]; return; }
  # a repository BILL: BILL-9-qa can belong to the Jira ticket BILL-9, so it stays
  [[ ! "$3" =~ ^[A-Z][A-Z0-9_]*$ ]] && [[ "$2" == "$3-$TICKET" || "$2" == "$3-$TICKET-"* ]]
}

for repo in "$@"; do
  git -C "$repo" worktree prune
  main="" found=0 wt="" br=""
  while IFS= read -r line; do
    case "$line" in
      "worktree "*) wt="${line#worktree }"; br="" ;;
      "branch "*) br="${line#branch refs/heads/}" ;;
      "")
        if [ -z "$main" ]; then main="$wt"; continue; fi
        ours "$br" "${wt##*/}" "${main##*/}" || continue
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
[ "$rc" = 0 ] || echo "to do: put each kept line, with its reason, in the summary to the developer. Then the cleanup is done."
exit "$rc"
