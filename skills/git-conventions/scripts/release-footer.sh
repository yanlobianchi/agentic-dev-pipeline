#!/usr/bin/env bash
# Release-footer commit: the last commit of a service branch, saying a person reviewed the BREAKING CHANGE / DOWNTIME /
# RECREATE footers of the branch. Without it, CI cannot tell "no footer because nothing breaks" from "forgot the footer".
# Usage: bash release-footer.sh [--base <ref>] [--dry-run]
#   --base     the branch the ticket branch came from (default: origin/develop when it exists, else origin/main)
#   --dry-run  print the message and commit nothing
# Exit: 0 committed (or printed); 1 a precondition failed (message says which); 2 usage.
# The commit is empty and its subject is fixed, so CI and the pipeline skills can find it:
#   [skip ci] RELEASE_FOOTERS_CONFIRMED: reviewed by <name> (<email>) on <local>@<upstream>
set -uo pipefail
base= dry=0
while [ $# -gt 0 ]; do
  case $1 in
    --base) base=${2:-}; shift 2 ;;
    --dry-run) dry=1; shift ;;
    *) echo "usage: release-footer.sh [--base <ref>] [--dry-run]" >&2; exit 2 ;;
  esac
done
fail() { echo "release-footer: $*" >&2; exit 1; }

git rev-parse --git-dir > /dev/null 2>&1 || fail "not a git repository"
git diff --quiet && git diff --cached --quiet || fail "uncommitted changes: commit or stash them first"
branch=$(git symbolic-ref --short -q HEAD) || fail "detached HEAD: check out the ticket branch"
upstream=$(git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null) || fail "branch $branch has no upstream: push it first (git push -u origin $branch)"
if [ -z "$base" ]; then
  for b in origin/develop origin/main origin/master; do git rev-parse -q --verify "$b" > /dev/null && { base=$b; break; }; done
  [ -n "$base" ] || fail "no origin/develop, origin/main or origin/master: pass --base"
fi
git rev-parse -q --verify "$base" > /dev/null || fail "unknown base $base"
name=$(git config user.name) || fail "git user.name is not set"
email=$(git config user.email) || fail "git user.email is not set"

footers=$(git log --format=%B "$base..HEAD" | grep -E '^(BREAKING CHANGE|DOWNTIME|RECREATE):' | sort -u)
subject="[skip ci] RELEASE_FOOTERS_CONFIRMED: reviewed by $name ($email) on $branch@$upstream"
body=${footers:-"No BREAKING CHANGE, DOWNTIME or RECREATE footer on this branch."}

if [ "$dry" = 1 ]; then printf '%s\n\n%s\n' "$subject" "$body"; exit 0; fi
git commit -q --allow-empty -m "$subject" -m "$body" || fail "git commit failed"
git log -1 --format=%s
