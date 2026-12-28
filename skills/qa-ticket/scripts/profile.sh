#!/usr/bin/env bash
# QA profile of the ticket's team: links the Jira project to a profile in <profiles>/<team>.md, with no LLM.
# The only place that makes this link: the qa-ticket skill uses it, and so does an automatic queue dispatcher.
# Usage: bash profile.sh <KEY|PROJECT>
# Output: file=<path> and one key=value per field of the profile frontmatter (exit 0).
#   No profile for the project: exit 1. Project in two profiles or no profiles folder: ERROR (exit 3).
#   No argument: exit 2.
# Usage: bash profile.sh --all   → the same block for each profile, with an empty line between them; no profile: exit 1.
# Profiles folder: QA_PROFILES_DIR (environment or pipeline.env), default ../profiles next to this script.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
_cfg="${PIPELINE_CONFIG:-$HOME/.config/agentic-dev-pipeline/pipeline.env}"
# shellcheck disable=SC1090
[ -z "${QA_PROFILES_DIR:-}" ] && [ -f "$_cfg" ] && QA_PROFILES_DIR=$(. "$_cfg"; echo "${QA_PROFILES_DIR:-}")
PROFILES="$(cd "${QA_PROFILES_DIR:-$DIR/../profiles}" 2>/dev/null && pwd -P)" || { echo "ERROR no profiles folder"; exit 3; }
nocase=
case "${1:-}" in
  ''|'#'*) echo "usage: profile.sh <KEY|PROJECT|owner/repo#9|--all>" >&2; exit 2 ;;
  */*) project="${1%%#*}" nocase=-i ;;
  *) project="${1%%-*}" ;;
esac

# Only the block between the two leading "---"; the profile body does not count. Strips the CR (Windows file), a comment
# after a space ("value  # note") and trailing spaces.
frontmatter() {
  awk '{ sub(/\r$/, "") } NR == 1 && $0 == "---" { f = 1; next } f && $0 == "---" { exit }
       f { sub(/[ \t]+#.*$/, ""); sub(/[ \t]+$/, ""); print }' "$1"
}

block() { echo "file=$1"; frontmatter "$1" | sed -nE 's/^([A-Za-z0-9_-]+):[[:space:]]*/\1=/p'; }

if [ "$1" = --all ]; then
  n=0
  for p in "$PROFILES"/*.md; do
    [ -f "$p" ] || continue
    [ "$n" = 0 ] || echo
    block "$p"; n=$((n + 1))
  done
  [ "$n" -gt 0 ] || { echo "no profile in $PROFILES" >&2; exit 1; }
  exit 0
fi

found=()
for p in "$PROFILES"/*.md; do
  [ -f "$p" ] || continue
  frontmatter "$p" | sed -n 's/^projects:[[:space:]]*//p' | tr -s '[:space:]' '\n' | grep -qxF $nocase -- "$project" && found+=("$p")
done
case ${#found[@]} in
  0) echo "no profile for $project" >&2; exit 1 ;;
  1) ;;
  *) echo "ERROR $project in ${found[*]}"; exit 3 ;;
esac
block "${found[0]}"
