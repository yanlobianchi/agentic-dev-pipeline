#!/usr/bin/env bash
# Profile of a ticket, with no LLM: the team file (<profiles>/<team>.md) and, over it, the file of the repository.
# The only place that makes this link: the stations use it, and so does an automatic queue dispatcher.
# Usage: bash profile.sh <KEY|PROJECT|owner/repo#9> [--repo <clone>]
# Output: file=<path> and one key=value per field of the team frontmatter (exit 0).
#   --repo: also repo-file=<ref>:<path> (git show reads it) and its fields, which replace those of the team. With only this
#   file there is no file=. No profiles folder is then the same as no team file.
#   No file at all: exit 1. Project in two profiles, no profiles folder, a repository that cannot be read, or an invalid
#   field: ERROR (exit 3). Wrong arguments: exit 2.
# Usage: bash profile.sh --all   → the team block for each profile, with an empty line between them; no profile: exit 1.
# Profiles folder: QA_PROFILES_DIR (environment or pipeline.env), default ../profiles next to this script.
# Repository file: .pipeline-profile.md on the default branch of origin. The ticket branch and the working tree do not
# count, so a ticket cannot turn off its own QA.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
_cfg="${PIPELINE_CONFIG:-$HOME/.config/agentic-dev-pipeline/pipeline.env}"
# shellcheck disable=SC1090
[ -z "${QA_PROFILES_DIR:-}" ] && [ -f "$_cfg" ] && QA_PROFILES_DIR=$(. "$_cfg"; echo "${QA_PROFILES_DIR:-}")
error() { echo "ERROR $1"; exit 3; }
usage() { echo "usage: profile.sh <KEY|PROJECT|owner/repo#9> [--repo <clone>] | --all" >&2; exit 2; }
clone=
if [ $# -gt 1 ]; then
  [ $# = 3 ] && [ "$1" != --all ] && [ "$2" = --repo ] && [ -n "$3" ] || usage
  clone=$3
fi
PROFILES="$(cd "${QA_PROFILES_DIR:-$DIR/../profiles}" 2>/dev/null && pwd -P)" || {
  [ -n "$clone" ] || error "no profiles folder"
  echo "warning: no profiles folder" >&2; PROFILES=/dev/null
}
nocase=
case "${1:-}" in
  ''|'#'*) usage ;;
  */*) project="${1%%#*}" nocase=-i ;;
  *) project="${1%%-*}" ;;
esac

# Only the block between the two leading "---"; the profile body does not count. Strips the CR (Windows file), a comment
# after a space ("value  # note") and trailing spaces.
frontmatter() {
  awk '{ sub(/\r$/, "") } NR == 1 && $0 == "---" { f = 1; next } f && $0 == "---" { exit }
       f { sub(/[ \t]+#.*$/, ""); sub(/[ \t]+$/, ""); print }' "$1"
}

fields() { sed -nE 's/^([A-Za-z0-9_-]+):[[:space:]]*/\1=/p'; }
block() { echo "file=$1"; frontmatter "$1" | fields; }

# The branch names go into the commands of the stations: only a plain name passes.
check() { # check <file>, key=value on stdin
  local line k v
  while read -r line; do
    k=${line%%=*} v=${line#*=}   # not IFS='=': read drops an "=" at the end
    [ -n "$v" ] || continue
    case "$k" in
      qa) [[ "$v" =~ ^(on|off)$ ]] ;;
      base-branch|release-branch|hotfix-branch|qa-branch) [[ "$v" =~ ^[A-Za-z0-9_][A-Za-z0-9._/-]*$ ]] && git check-ref-format "refs/heads/$v" ;;
    esac || error "$1: invalid value of $k: $v"
  done
}

# Sets repo_file and repo_fields. Asks origin for its default branch: origin/HEAD of the clone can be missing or old.
read_repo_file() {
  local head base text fm bad
  git -C "$clone" rev-parse --git-dir > /dev/null 2>&1 || error "$clone is not a git repository"
  head=$(git -C "$clone" ls-remote --symref origin HEAD 2> /dev/null | awk '$1 == "ref:" { sub("^refs/heads/", "", $2); print $2 }')
  if [ -z "$head" ] || ! git -C "$clone" fetch -q --no-tags origin "+refs/heads/$head:refs/remotes/origin/$head" 2> /dev/null; then
    head=$(git -C "$clone" symbolic-ref -q refs/remotes/origin/HEAD) || error "no default branch of origin in $clone"
    head=${head#refs/remotes/origin/}
    echo "warning: origin did not answer; the profile comes from the local origin/$head, which can be old" >&2
  fi
  base=refs/remotes/origin/$head
  git -C "$clone" rev-parse -q --verify "$base^{commit}" > /dev/null || error "no origin/$head in $clone"
  git -C "$clone" cat-file -e "$base:.pipeline-profile.md" 2> /dev/null || return 0
  repo_file="$base:.pipeline-profile.md"
  text=$(git -C "$clone" show "$repo_file") || error "cannot read $repo_file"
  [[ "$text" == ---?($'\r')$'\n'* ]] || error "$repo_file has no frontmatter"
  fm=$(frontmatter - <<< "$text")
  bad=$(grep -vE '^((base|release|hotfix|qa)-branch|qa):|^[[:space:]]*(#|$)' <<< "$fm" | head -1)
  [ -z "$bad" ] || error "$repo_file: field not permitted: $bad"
  repo_fields=$(fields <<< "$fm")
  bad=$(cut -d= -f1 <<< "$repo_fields" | sort | uniq -d | head -1)
  [ -z "$bad" ] || error "$repo_file: more than one $bad"
  check "$repo_file" <<< "$repo_fields"
}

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
[ ${#found[@]} -le 1 ] || error "$project in ${found[*]}"
out='' repo_file='' repo_fields=''
if [ ${#found[@]} = 1 ]; then out=$(block "${found[0]}"); check "${found[0]}" <<< "$out"; fi
[ -z "$clone" ] || read_repo_file
[ -n "$out$repo_file" ] || { echo "no profile for $project" >&2; exit 1; }
if [ -n "$repo_file" ]; then
  while IFS='=' read -r k v; do
    [ -n "$v" ] || { repo_fields=$(grep -vxF "$k=" <<< "$repo_fields"); continue; }
    out=$(grep -v "^$k=" <<< "$out")
  done <<< "$repo_fields"
fi
printf '%s\n' "$out" ${repo_file:+"repo-file=$repo_file"} "$repo_fields" | sed '/^$/d'
