#!/usr/bin/env bash
# The lessons log of a ticket: docs/lessons/<SLUG>.md in its main repository. Contract: ../references/lessons.md.
# Usage: lessons.sh check [<text>]                       checks the section "Lessons (v1)" of a file or of the standard input
#        lessons.sh commit <ticket.json> [<text>...]     commits the new lessons on the ticket branch (the current one)
#        lessons.sh pr <ticket.json> <base> [<text>...]  opens a PR to <base> with the lessons that are not there yet
# <ticket.json> is the output of tracker.sh read: the lessons come from its trusted comments and from each <text>.
# commit and pr check each lesson first: a refused one never enters the file. A message names the rule, never the value.
# Exit: 0 done, or no lesson · 1 a lesson was refused · 2 wrong use · 3 a setting, git or the git host failed
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
_list=${LESSONS_DENYLIST-unset}
_cfg="${PIPELINE_CONFIG:-$HOME/.config/agentic-dev-pipeline/pipeline.env}"
# shellcheck disable=SC1090
[ -f "$_cfg" ] && . "$_cfg"
[ "$_list" = unset ] || LESSONS_DENYLIST=$_list   # the environment wins

die() { local code=$1; shift; echo "lessons: $*" >&2; exit "$code"; }
usage() { sed -n 's/^# \(Usage: \| \{7\}\)lessons.sh/usage: lessons.sh/p' "${BASH_SOURCE[0]}" >&2; exit 2; }

TERMS='[]'
if [ -n "${LESSONS_DENYLIST:-}" ]; then
  TERMS=$(jq -Rsc 'split("\n") | map(gsub("^\\s+|\\s+$"; "") | select(. != "" and (startswith("#") | not)))' "$LESSONS_DENYLIST" 2> /dev/null) ||
    die 3 "cannot read the file of LESSONS_DENYLIST: $LESSONS_DENYLIST"
fi
parse() { jq -Rs --argjson terms "$TERMS" -f "$DIR/lessons.jq" || die 3 "could not read the text"; }
warn_list() { [ "$TERMS" != '[]' ] || echo "lessons: warning: no LESSONS_DENYLIST, so nobody checked the names of customers and employers" >&2; }
problems() { jq -r '.[] | .problems[], (.lessons | to_entries[] | "lesson \(.key + 1), \(.value.problems[])")'; }


# ---- collect and record --------------------------------------------------------
ONE='def key: [.station, .trigger, .context, .symptom, .decision, .evidence] | join(" ") | ascii_downcase | gsub("[^\\p{L}\\p{N}]"; "");'
FOUND='[]' REFUSED=0
take() { # take <source>: the valid lessons of the text in the standard input go to FOUND
  local found out
  found=$(parse) || exit 3
  SECTIONS=$(jq length <<<"$found")
  out=$(problems <<<"$found")
  [ -z "$out" ] || { sed "s|^|lessons: refused, $1: |" <<<"$out" >&2; REFUSED=1; }
  FOUND=$(jq -c --argjson f "$found" '. + [$f[] | select(.problems == []) | .lessons[] | select(.problems == [])]' <<<"$FOUND")
}
collect() { # collect <text file>...
  local n body f
  n=$(jq '[.comments[]?] | length' <<<"$TICKET")
  for ((i = 0; i < n; i++)); do
    body=$(jq -r --argjson i "$i" '.comments[$i] | select(.trusted == true and (.kind | IN("spec", "devreport") | not)) | .body // ""' <<<"$TICKET")
    [ -z "$body" ] || take "comment $((i + 1))" <<<"$body"
  done
  for f in "$@"; do take "${f##*/}" < "$f"; [ "$SECTIONS" -gt 0 ] || die 2 "no section 'Lessons (v1)' in $f"; done
  [ "$FOUND$REFUSED" = '[]0' ] || warn_list
}
pending() { # pending <text of the lessons file>: the lessons of FOUND that are not in it, one time each
  local old; old=$(parse <<<"$1") || exit 3
  jq -c --argjson old "$old" "$ONE"' ([$old[].lessons[] | key]) as $k
    | reduce .[] as $l ({k: $k, new: []}; ($l | key) as $x | if .k | index([$x]) then . else .k += [$x] | .new += [$l] end) | .new' <<<"$FOUND"
}
record() { # record <folder of the repository>: writes and commits the new lessons. NEW = how many
  local dir=$1 path="$1/$FILE" old='' new
  [ ! -f "$path" ] || old=$(cat "$path")
  new=$(pending "$old") || exit 3
  NEW=$(jq length <<<"$new")
  [ "$NEW" -gt 0 ] || return 0
  mkdir -p "${path%/*}" || die 3 "cannot write $FILE"
  { if [ -n "$old" ]; then printf '%s\n' "$old"; else printf '# Lessons (v1) — %s\n\n' "$ID"; fi
    jq -r '.[] | "- **Lesson:** \(.station) · \(.trigger)\n  - **Context:** \(.context)\n  - **Symptom:** \(.symptom)\n  - **Decision:** \(.decision)\n  - **Evidence:** \(.evidence)"' <<<"$new"
  } > "$path"
  if ! { git -C "$dir" add -- "$FILE" && git -C "$dir" commit -q -m "$MESSAGE" -- "$FILE"; } >&2; then
    git -C "$dir" reset -q -- "$FILE"
    if [ -n "$old" ]; then printf '%s\n' "$old" > "$path"; else rm -f "$path"; rmdir -p "${path%/*}" 2> /dev/null; fi
    die 3 "git refused the commit of $FILE. Nothing was recorded."
  fi
}
ticket() { # ticket <ticket.json>
  [ -f "$1" ] || die 2 "no such file: $1"
  TICKET=$(jq -c 'select([.id, .key, .slug, .tracker] | all(type == "string" and . != ""))' "$1" 2> /dev/null)
  [ -n "$TICKET" ] || die 2 "$1 is not the output of tracker.sh read"
  ID=$(jq -r .id <<<"$TICKET") SLUG=$(jq -r .slug <<<"$TICKET")
  [[ "$SLUG" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]] || die 2 "not a slug: $SLUG"
  FILE="docs/lessons/$SLUG.md"
  # A GitHub number goes at the end: see "GitHub issue" in git-conventions
  MESSAGE=$(jq -r 'if .tracker == "github" then "docs: record the lessons of the ticket (\(.key))" else "docs: \(.key) record the lessons of the ticket" end' <<<"$TICKET")
  ROOT=$(git rev-parse --show-toplevel 2> /dev/null) || die 3 "run it in the main repository of the ticket"
}

open_pr() { # open_pr <base>
  local base=$1 branch="feature/$SLUG-lessons" start slug host pr
  git -C "$ROOT" fetch -q origin "+refs/heads/$base:refs/remotes/origin/$base" >&2 || die 3 "could not read the branch $base of origin"
  start="origin/$base"
  local on_base; on_base=$(pending "$(git -C "$ROOT" show "$start:$FILE" 2> /dev/null)") || exit 3
  if [ "$on_base" = '[]' ]; then echo "no new lesson: no PR"; return; fi
  # The branch of an earlier run: go on from there
  if git -C "$ROOT" fetch -q origin "+refs/heads/$branch:refs/remotes/origin/$branch" 2> /dev/null; then start="origin/$branch"; fi
  TMP=$(mktemp -d); trap 'git -C "$ROOT" worktree remove --force "$TMP/w" 2> /dev/null; rm -rf "${TMP:?}"' EXIT
  git -C "$ROOT" worktree add -q --detach "$TMP/w" "$start" >&2 || die 3 "could not make a temporary worktree"
  record "$TMP/w"
  if [ "$NEW" -gt 0 ]; then
    git -C "$TMP/w" push -q origin "HEAD:refs/heads/$branch" >&2 || die 3 "could not push $branch. Nothing was published: run it again."
  fi
  slug=$(git -C "$ROOT" remote get-url origin | sed -E 's#/*$##; s#\.git$##; s#.*[:/]([^/:]+/[^/]+)$#\1#')
  host=(bash "$DIR/../../devcheck/scripts/githost.sh") slug=(--owner "${slug%/*}" --repo "${slug#*/}")
  pr=$("${host[@]}" find-pr "${slug[@]}" --branch "$branch") || die 3 "$branch is on origin, but the git host did not answer. Run it again."
  if [ -z "$pr" ]; then
    pr=$("${host[@]}" create-pr "${slug[@]}" --source "$branch" --destination "$base" --title "$MESSAGE" --description "Part of $ID

Lessons that came after the merge of the ticket. Before you merge this PR, read each one: a name of a customer, an employer or a person stays in the git history.") ||
      die 3 "$branch is on origin, but its PR was not opened. Run it again."
  fi
  echo "$pr"
}

[ $# -ge 1 ] || usage
cmd=$1; shift
case "$cmd" in
  check)
    [ $# -le 1 ] || usage
    [ $# = 0 ] || [ -f "$1" ] || die 2 "no such file: $1"
    found=$(cat -- "${1:-/dev/stdin}" | parse) || exit 3
    [ "$found" != '[]' ] || exit 0
    warn_list
    out=$(problems <<<"$found"); [ -z "$out" ] || { echo "$out"; exit 1; } ;;
  commit)
    [ $# -ge 1 ] || usage
    ticket "$1"; shift
    branch=$(git symbolic-ref --short -q HEAD) || die 3 "no branch: check out the ticket branch"
    default=$(git symbolic-ref --short -q refs/remotes/origin/HEAD)
    case "$branch" in main|master|develop|release|hotfix|"${default#origin/}") die 3 "$branch is a shared branch: check out the ticket branch" ;; esac
    collect "$@"
    footer=$(git log -1 --format=%s | grep -c RELEASE_FOOTERS_CONFIRMED)
    record "$ROOT"
    if [ "$NEW" = 0 ]; then echo "no new lesson: no commit"
    else
      echo "committed $NEW in $FILE on $branch. Push it."
      [ "$footer" = 0 ] || echo "The release-footer commit is not the last one now: make a new one (git-conventions)."
    fi
    exit "$REFUSED" ;;
  pr)
    [ $# -ge 2 ] || usage
    ticket "$1"; base=$2; shift 2
    collect "$@"
    open_pr "$base"
    exit "$REFUSED" ;;
  *) usage ;;
esac
