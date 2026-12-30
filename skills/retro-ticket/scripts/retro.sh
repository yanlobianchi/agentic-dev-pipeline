#!/usr/bin/env bash
# From the lessons of a project to one PR in the toolkit. Run it in the project. Text: ../SKILL.md. Lessons: ../../dev-ticket/references/lessons.md.
# Usage: retro.sh pending <base>    prints the lessons on the base branch of the project that no retro handled, as JSON with an id
#        retro.sh due <base>        prints one line when 5 or more lessons are pending
#        retro.sh start             makes a temporary worktree of the toolkit and prints its path
#        retro.sh open <base> <worktree> <outcomes> <PR text>    checks the change and opens the PR. It never merges
# <outcomes>: one line for each lesson: <id> changed <file of the toolkit>, or <id> covered|project|not-reproduced|rejected
# A message names the rule and the file, never the value: the text of a private project does not go to the toolkit or to a log.
# Exit: 0 done · 1 refused: nothing was published · 2 wrong use · 3 a setting, git or the git host failed
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"   # -P: the installed skill is a link to the clone
LEDGER=docs/retro-ledger.tsv PREFIX=feature/retro- MAX_FILES=3 DUE=5
die() { local code=$1; shift; echo "retro: $*" >&2; exit "$code"; }
usage() { sed -n 's/^# \(Usage: \| \{7\}\)retro.sh/usage: retro.sh/p' "${BASH_SOURCE[0]}" >&2; exit 2; }
lessons() { bash "$DIR/../../dev-ticket/scripts/lessons.sh" "$@"; }
host() { GIT_HOST=$HOST bash "$DIR/../../devcheck/scripts/githost.sh" "$1" --owner "${SLUG%/*}" --repo "${SLUG#*/}" "${@:2}"; }
remote() { git -C "$1" remote get-url origin 2> /dev/null | sed -E 's#^[a-z+]+://##; s#^[^/@]*@##; s#:#/#; s#/*$##; s#\.git$##'; }   # host/owner/repo
slug() { sed -E 's#.*/([^/]+/[^/]+)$#\1#' <<<"$1"; }

setup() {
  TOOLKIT="$(cd "$DIR/../../.." && pwd -P)"
  [ "$(git -C "$TOOLKIT" rev-parse --show-toplevel 2> /dev/null)" = "$TOOLKIT" ] && [ -f "$TOOLKIT/install.sh" ] ||
    die 3 "this skill is a copy, not a link to a clone of the toolkit. Clone the toolkit and run its install.sh"
  PROJECT=$(git rev-parse --show-toplevel 2> /dev/null) || die 3 "run it in the repository that has the lessons"
  local kit project; kit=$(remote "$TOOLKIT") project=$(remote "$PROJECT")
  [ -n "$kit" ] && [ -n "$project" ] || die 3 "the toolkit and the project need a remote with the name origin"
  SLUG=$(slug "$kit") FOREIGN=()   # FOREIGN: the name of the project, when it is not the toolkit
  [ "$kit" = "$project" ] || FOREIGN=("$(slug "$project")")
  case $kit in *bitbucket*) HOST=bitbucket ;; *) HOST=github ;; esac
  KIT_BASE=$(git -C "$TOOLKIT" ls-remote --symref origin HEAD 2> /dev/null | sed -n 's#^ref: refs/heads/\(.*\)[[:space:]]HEAD$#\1#p')
  [ -n "$KIT_BASE" ] && fetch "$TOOLKIT" "$KIT_BASE" || die 3 "could not read the origin of the toolkit"
  TMP=$(mktemp -d); trap 'rm -rf "${TMP:?}"' EXIT
  git -C "$TOOLKIT" show "origin/$KIT_BASE:$LEDGER" > "$TMP/ledger" 2> /dev/null || : > "$TMP/ledger"
}
fetch() { git -C "$1" fetch -q origin "+refs/heads/$2:refs/remotes/origin/$2" >&2; }
read_lessons() { # read_lessons <base>: the raw text of the lessons in $TMP/files, the pending ones in $TMP/pending
  local f
  fetch "$PROJECT" "$1" || die 3 "could not read the branch $1 of the project"
  while IFS= read -r f; do git -C "$PROJECT" show "origin/$1:$f"; echo; done < <(git -C "$PROJECT" ls-tree -r --name-only "origin/$1" -- "$PROJECT/docs/lessons" | grep '\.md$') > "$TMP/files"
  lessons list < "$TMP/files" > "$TMP/all"; [ $? -le 1 ] || exit 3   # 1: it refused a lesson, and it said so
  jq -cn --rawfile ledger "$TMP/ledger" '($ledger | split("\n") | map(split("\t")[0])) as $done
    | foreach inputs as $l ({}; .new = ((.seen[$l.id] or ($done | index([$l.id]))) | not) | .seen[$l.id] = true; if .new then $l else empty end)' "$TMP/all" > "$TMP/pending" || exit 3
}
one_pr() { # stops when a retro is open: two of them would handle the same lessons
  local open; open=$(host list-prs --state open) || die 3 "the git host of the toolkit did not answer"
  open=$(awk -F '\t' -v p="$PREFIX" 'index($3, p) == 1 {print $NF; exit}' <<<"$open")
  [ -z "$open" ] || die 1 "a retro PR is open. Finish it first: $open"
}

REFUSED=0
refuse() { echo "retro: refused: $*" >&2; REFUSED=1; }
scan() { # scan <name of the text>: the leak check of the standard input
  local out rc
  if [ ${#FOREIGN[@]} = 0 ]; then out=$(lessons scan); else out=$(lessons scan "${FOREIGN[@]}" "$TMP/files"); fi; rc=$?
  [ $rc -le 1 ] || exit 3
  [ $rc = 0 ] || refuse "$1 has: $(paste -sd, - <<<"$out")"
}
size() { git -C "$w" ls-tree -r -l "$1" | awk '$5 ~ /^skills\/[^\/]+\/SKILL\.md$/ {s += $4} END {print s + 0}'; }   # size <commit>
check_outcomes() { # check_outcomes <file>: writes the new lines of the ledger to $TMP/new
  local id outcome path rest
  : > "$TMP/new"
  while read -r id outcome path rest || [ -n "$id" ]; do
    [ -n "$id" ] || continue
    jq -se --arg i "$id" 'any(.[]; .id == $i)' "$TMP/pending" > /dev/null || refuse "$id is not a pending lesson"
    ! cut -f1 "$TMP/new" | grep -qxF -- "$id" || refuse "$id is there two times"
    case "$outcome:${path:+file}:$rest" in
      changed:file:) grep -qxF -- "$path" "$TMP/changed" || refuse "$path is in the outcomes, but it did not change" ;;
      covered:: | project:: | not-reproduced:: | rejected::) ;;
      *) refuse "$id: unknown outcome, or a file in the wrong place" ;;
    esac
    printf '%s\t%s\t%s\n' "$id" "$outcome" "$path" >> "$TMP/new"
  done < "$1"
  [ -s "$TMP/new" ] || refuse "no outcome"
}
rule_text() { # rule_text <commit, or nothing for the index> <file>: the text with a mark in the place of each `code` and of each bash block
  # In doubt, a line is a rule: only ```bash alone in its line starts a block, any line with ``` ends it, and a block with no end is text
  git -C "$w" show "$1:$2" 2> /dev/null | awk '
    block != "" { if (/^ *```/) { print "bash block"; block = "" } else block = block "\n" $0; next }
    /^ *```bash$/ { print p; p = ""; block = "open"; next }
    /^ *```/ { print p; p = ""; gsub(/`/, "~"); print; next }
    /^ *$/ { print p; p = ""; next }
    { p = p " " $0 }
    END { print p; gsub(/`/, "~", block); print block }' | sed 's/`[^`]*`/`code`/g' | tr -s ' '
}
check_files() { # check_files <PR text>: each changed file has an outcome and a proof
  local f line n=0
  : > "$TMP/commands"
  while IFS= read -r f; do
    n=$((n + 1))
    cut -f3 "$TMP/new" | grep -qxF -- "$f" || refuse "$f changed, but no outcome has it"
    line=$(grep -F -- "- **Proof:** \`$f\` · " "$1" | head -1)
    if [[ $f == *.md && "$line" =~ \·\ test:\ .+ ]]; then   # a test proves a command, never a rule
      if ! grep -qE '\.test\.sh$' "$TMP/changed"; then refuse "$f: change the test of the command too"
      elif [ "$(rule_text "$start" "$f")" != "$(rule_text '' "$f")" ]; then refuse "$f changed outside its commands, and a test does not prove a rule: it needs the runs of agents, before and after"
      else echo "- \`$f\`: only a test is the proof, with no run of an agent. The script cannot tell a command from a rule inside \`code\`: check that only commands changed." >> "$TMP/commands"; fi
      continue
    fi
    case $f in
      *.md) [[ "$line" =~ \·\ before:\ ([2-5])\ of\ ([2-5])\ failed\ \·\ after:\ 5\ of\ 5\ correct$ ]] && [ "${BASH_REMATCH[1]}" -le "${BASH_REMATCH[2]}" ] ||
        refuse "$f: the PR text needs the line - **Proof:** \`$f\` · before: <2 or more> of <5 or less> failed · after: 5 of 5 correct" ;;
      *) [[ "$line" =~ \·\ test:\ .+ ]] && grep -qE '\.test\.sh$' "$TMP/changed" ||
        refuse "$f: change its test too, and put in the PR text the line - **Proof:** \`$f\` · test: <the case that fails before and passes after>" ;;
    esac
  done < <(grep -vE '^docs/|^README(\.pt-BR)?\.md$|\.test\.sh$' "$TMP/changed")
  [ "$n" -le "$MAX_FILES" ] || refuse "$n files changed, and a retro has $MAX_FILES files at most. Leave the other lessons pending"
}
open_pr() { # open_pr <worktree> <outcomes> <PR text>
  local w=$1 start f out n title branch pr tree
  [ -f "$2" ] && [ -f "$3" ] || usage
  # The clone itself is never the place of the change: the installed skills are links to it
  [ "$(git -C "$w" rev-parse --path-format=absolute --git-common-dir 2> /dev/null)" = "$(git -C "$TOOLKIT" rev-parse --path-format=absolute --git-common-dir)" ] &&
    [[ "$(git -C "$w" rev-parse --path-format=absolute --git-dir)" == */worktrees/* ]] && [ -z "$(git -C "$w" branch --show-current)" ] || die 2 "not a worktree of retro.sh start: $w"
  w=$(git -C "$w" rev-parse --show-toplevel)
  start=$(git -C "$w" merge-base HEAD "origin/$KIT_BASE") || die 3 "the worktree has no common commit with $KIT_BASE"
  git -C "$w" add -A && git -C "$w" diff --cached --no-renames --name-only "$start" -- . ":!$LEDGER" > "$TMP/changed" || die 3 "git could not read the worktree"

  # git quotes other names, and a pattern matches other files: the leak check would read nothing
  ! grep -qvE '^[A-Za-z0-9._/-]+$' "$TMP/changed" || die 1 "refused: a changed file name has characters other than letters, digits, . _ / and -"

  cp "$3" "$TMP/pr" || die 3 "could not read $3"
  check_outcomes "$2"; check_files "$TMP/pr"
  scan "the PR text" < "$TMP/pr"
  while IFS= read -r f; do
    [ "$(git -C "$w" diff --cached --no-renames --numstat "$start" -- "$f" | cut -c1)" != - ] || refuse "$f is a binary file"
    { echo "$f"; git -C "$w" diff --cached --no-renames --no-color --no-ext-diff -U0 "$start" -- "$f" | sed '1,/^@@/d' | sed -n 's/^+//p'; } > "$TMP/text"
    scan "$f" < "$TMP/text"   # not in a pipe: scan sets REFUSED
  done < "$TMP/changed"
  [ "$REFUSED" = 0 ] || exit 1

  # From here, only the index that the check read goes to the commit, with the ledger. What the tests write stays out
  { cat "$TMP/ledger"; cat "$TMP/new"; } > "$w/$LEDGER"
  git -C "$w" add -- "$LEDGER" && tree=$(git -C "$w" write-tree) || die 3 "git could not write the ledger"
  out=$(cd "$w" && bash test/run-all.sh 2>&1) || { grep -A5 FAIL <<<"$out" | head -40 >&2; die 1 "test/run-all.sh fails in the worktree"; }
  n=$(wc -l < "$TMP/new" | tr -d ' ')
  if [ -s "$TMP/changed" ]; then title="fix: correct the pipeline from its lessons ($n handled)"; else title="docs: record $n lessons that need no change"; fi
  [ "$(git -C "$w" write-tree)" = "$tree" ] || die 1 "test/run-all.sh changed the index of the worktree"
  # Already committed: an earlier run could not publish it
  if [ "$tree" != "$(git -C "$w" rev-parse 'HEAD^{tree}')" ]; then
    git -C "$w" reset -q --soft "$start" && git -C "$w" commit -q -m "$title" >&2 || die 3 "git refused the commit. The worktree stays: $w"
  fi
  branch=$PREFIX$(git -C "$w" rev-parse HEAD | cut -c1-8)
  git -C "$w" push -q origin "HEAD:refs/heads/$branch" >&2 || die 3 "could not push $branch to the toolkit. The worktree stays: $w"
  pr=$(host create-pr --source "$branch" --destination "$KIT_BASE" --title "$title" --description "$(cat "$TMP/pr" "$TMP/commands")

## Outcomes
| Lesson | Outcome | File |
|---|---|---|
$(awk -F '\t' '{print "| `" $1 "` | " $2 " | " $3 " |"}' "$TMP/new")

\`skills/*/SKILL.md\`: $(size "$start") bytes before, $(size HEAD) after.
To refuse a change: take it out, write \`rejected\` in its line of \`$LEDGER\`, and merge. A PR that is only closed leaves its lessons pending.") ||
    die 3 "$branch is on origin, but its PR was not opened. Run it again. The worktree stays: $w"
  git -C "$TOOLKIT" worktree remove --force "$w" && rmdir "${w%/*}" 2> /dev/null
  echo "$pr"
}

[ $# -ge 1 ] || usage
cmd=$1; shift
case "$cmd:$#" in
  pending:1) setup; read_lessons "$1"; cat "$TMP/pending" ;;
  due:1) setup; read_lessons "$1"; n=$(wc -l < "$TMP/pending" | tr -d ' ')
    [ "$n" -lt "$DUE" ] || echo "$n lessons of this project are pending: run retro-ticket" ;;
  start:0) setup
    [ ${#FOREIGN[@]} = 0 ] || lessons scan "${FOREIGN[@]}" < /dev/null || exit 3
    one_pr
    w="$(mktemp -d)/toolkit"
    git -C "$TOOLKIT" worktree add -q --detach "$w" "origin/$KIT_BASE" >&2 || die 3 "could not make the worktree"
    echo "$w" ;;
  open:4) setup; one_pr; read_lessons "$1"; open_pr "$2" "$3" "$4" ;;
  *) usage ;;
esac
