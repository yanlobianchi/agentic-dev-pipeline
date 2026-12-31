#!/usr/bin/env bash
# Self-check of cleanup-worktrees.sh: a repo with a bare remote and one worktree per case.
set -euo pipefail
SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/cleanup-worktrees.sh"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
R="$T/repo"
fail() { echo "FAIL: $1"; echo "--- output:"; echo "$OUT"; echo "--- worktrees:"; git -C "$R" worktree list; exit 1; }
g() { git -C "$R" "$@"; }
exists() { g worktree list --porcelain | grep -qx "worktree $T/$1"; }

git init -q --bare "$T/origin.git"
git init -q -b main "$R"
g config user.email t@t && g config user.name t
printf '.handoff.local.md\nbuild/\n' > "$R/.gitignore"
echo base > "$R/README" && g add -A && g commit -qm base
g remote add origin "$T/origin.git" && g push -q origin main

new() { # new <folder> <branch>: worktree with the branch published on the remote
  g worktree add -q --no-track -b "$2" "$T/$1" origin/main
  git -C "$T/$1" -c user.email=t@t -c user.name=t push -q origin "$2"
}
new clean-PROJ-1       feature/PROJ-1
mkdir "$T/clean-PROJ-1/build" && touch "$T/clean-PROJ-1/build/junk"   # ignored: goes with it
new dirty              hotfix/PROJ-1-dirty
echo changed >> "$T/dirty/README"
new no-push            feature/PROJ-1-local
echo x > "$T/no-push/x" && git -C "$T/no-push" add x && git -C "$T/no-push" commit -qm x
new handoff            feature/PROJ-1-handoff
echo plan > "$T/handoff/.handoff.local.md"
g worktree add -q --detach "$T/repo-proj-1-qa" origin/main                  # key only in the folder name
new neighbor           feature/PROJ-10
new other-ticket       feature/PROJ-2
new gone               feature/PROJ-1-gone && rm -rf "${T:?}/gone"             # folder deleted by hand
new zz-last            feature/PROJ-1-last                                  # last in the list

OUT="$(bash "$SCRIPT" PROJ-1 "$T/neighbor")" && fail "exit 0 with a kept worktree"
grep -q "git refused" <<<"$OUT" && fail "processed a worktree twice"
exists zz-last        && fail "the last worktree in the list was not removed"

exists clean-PROJ-1   && fail "a clean, published worktree was not removed"
exists repo-proj-1-qa && fail "a --detach worktree with the key in the folder was not removed"
exists gone           && fail "the entry of a deleted folder was not pruned"
exists dirty          || fail "removed a worktree with uncommitted changes"
exists no-push        || fail "removed a worktree with commits not on the remote"
exists handoff        || fail "removed a worktree with .handoff.local.md"
exists neighbor       || fail "PROJ-1 took the PROJ-10 worktree"
exists other-ticket   || fail "removed another ticket's worktree"
g rev-parse -q --verify feature/PROJ-1 >/dev/null || fail "deleted the branch"
for m in "kept $T/dirty" "kept $T/no-push" "kept $T/handoff" "removed $T/clean-PROJ-1"; do
  grep -qF "$m" <<<"$OUT" || fail "output without '$m'"
done
TODO='to do: put each kept line, with its reason, in the summary to the developer. Then the cleanup is done.'
[ "$(tail -1 <<<"$OUT")" = "$TODO" ] || fail "the last line does not say what to do with each kept line"
[ "$(grep -c '^kept .* — ..*' <<<"$OUT")" = "$(grep -c '^kept ' <<<"$OUT")" ] || fail "a kept line has no reason"

rm "$T/handoff/.handoff.local.md"; git -C "$T/dirty" checkout -q README
git -C "$T/no-push" push -q origin feature/PROJ-1-local
OUT="$(bash "$SCRIPT" PROJ-1 "$R")" || fail "exit != 0 with everything resolved"
grep -q "to do:" <<<"$OUT" && fail "there is something to do, and nothing was kept"
exists dirty || exists no-push || exists handoff && fail "a resolved worktree was left"
exists neighbor || fail "the second run took PROJ-10"

OUT="$(bash "$SCRIPT" PROJ-1 "$R")" || fail "exit != 0 with no worktree of the ticket"
grep -qF "no worktree of PROJ-1" <<<"$OUT" || fail "did not say there was nothing to remove"
# A GitHub issue is only a number: it matches its own branch or folder, not the number inside another name
mine="n1:feature/9 n2:bugfix/9-mine"
others="n3:feature/BILL-9-other n4:hotfix/2.9 n5:feature/19 n6:feature/90-x n7:feature/2.9-x n8:release/9 n9:feature/x-9 repo-9-old:feature/12-y"
for w in $mine $others; do new "${w%%:*}" "${w#*:}"; done
gone="repo-9-qa repo-9"
kept="m-BILL-9 BILL-9-qa repo-19-qa repo-90-qa repo-2.9-qa repo-BILL-9-qa other-9-qa"
for d in $gone $kept; do g worktree add -q --detach "$T/$d" origin/main; done
OUT="$(bash "$SCRIPT" 9 "$R")" || fail "exit != 0 for a numeric ticket"
for w in $mine; do exists "${w%%:*}" && fail "ticket 9 left ${w#*:}"; done
for d in $gone; do exists "$d" && fail "ticket 9 left the folder $d"; done
for w in $others; do exists "${w%%:*}" || fail "ticket 9 took ${w#*:}"; done
for d in $kept; do exists "$d" || fail "ticket 9 took the folder $d"; done

# A repository with the name of a Jira project: BILL-9-qa can belong to the ticket BILL-9, so it stays
git clone -q "$T/origin.git" "$T/BILL"; git -C "$T/BILL" worktree add -q --detach "$T/BILL-9-qa2" origin/main
OUT="$(bash "$SCRIPT" 9 "$T/BILL")" || fail "exit != 0 in the repository BILL"
[ -d "$T/BILL-9-qa2" ] || fail "ticket 9 took a folder with an ambiguous name"
echo "ok: cleanup-worktrees.sh"
