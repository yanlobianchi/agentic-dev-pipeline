#!/usr/bin/env bash
# Runs the SNAPSHOT check of ship-ticket for a GitHub issue: it finds the ticket 9, and not a version or a key that ends in 9.
set -uo pipefail
S="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)/skills/ship-ticket/SKILL.md"
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT
fails=0
re=$(grep -oE "git grep -E '[^']+'" "$S" | sed -E "s/.*'(.*)'/\\1/; s/<number>/9/")
[ -n "$re" ] || { echo "FAIL ship-ticket has no SNAPSHOT check for a number"; exit 1; }
git init -q "$T"; cd "$T" || exit 1
try() { # try <found|none> <text>
  local got=none; echo "$2" > build.gradle; git add build.gradle
  git grep -qE "$re" && got=found
  if [ "$got" = "$1" ]; then echo "ok   $2: $1"; else echo "FAIL $2: $got"; fails=$((fails + 1)); fi
}
for v in 9-SNAPSHOT '"lib:9-SNAPSHOT"' 1.2.0-9-SNAPSHOT feature-9-SNAPSHOT; do try found "$v"; done
for v in 1.0.9-SNAPSHOT 19-SNAPSHOT 1.0-19-SNAPSHOT 90-SNAPSHOT BILL-9-SNAPSHOT; do try none "$v"; done
[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
