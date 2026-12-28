#!/usr/bin/env bash
# The lessons log of a ticket: docs/lessons/<SLUG>.md in its main repository. Contract: ../references/lessons.md.
# Usage: lessons.sh check [<text>]      checks the section "Lessons (v1)" of a file or of the standard input
# A message names the lesson and the rule, never the value.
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
  *) usage ;;
esac
