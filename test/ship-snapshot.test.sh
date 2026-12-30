#!/usr/bin/env bash
# Runs the SNAPSHOT checks of ship-ticket. For a GitHub issue: it finds the ticket 9, and not a version or a key that ends in 9.
# From the root and from a subfolder, each check finds a SNAPSHOT of a module: an empty output means that no bump is pending.
set -uo pipefail
S="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)/skills/ship-ticket"
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT
fails=0
re=$(grep -oE "git grep -E '[^']+'" "$S/references/libraries.md" | sed -E "s/.*'(.*)'/\\1/; s/<number>/9/")
[ -n "$re" ] || { echo "FAIL ship-ticket has no SNAPSHOT check for a number"; exit 1; }
git init -q "$T"; cd "$T" || exit 1
try() { # try <found|none> <text>
  local got=none; echo "$2" > build.gradle; git add build.gradle
  git grep -qE "$re" && got=found
  if [ "$got" = "$1" ]; then echo "ok   $2: $1"; else echo "FAIL $2: $got"; fails=$((fails + 1)); fi
}
for v in 9-SNAPSHOT '"lib:9-SNAPSHOT"' 1.2.0-9-SNAPSHOT feature-9-SNAPSHOT; do try found "$v"; done
for v in 1.0.9-SNAPSHOT 19-SNAPSHOT 1.0-19-SNAPSHOT 90-SNAPSHOT BILL-9-SNAPSHOT; do try none "$v"; done
mkdir -p mod/src web; echo 'version=1' > build.gradle; echo 'api("x:lib:1.0-PROJ-9-SNAPSHOT")' > mod/build.gradle.kts; echo '"lib": "1.0-9-SNAPSHOT"' > web/package.json
touch mod/src/a; git add .; git -c user.name=t -c user.email=t@example.invalid commit -qm a; git update-ref refs/remotes/origin/b HEAD
n=0
while IFS= read -r cmd; do
  n=$((n + 1)); cmd=${cmd//<SLUG>/PROJ-9}; cmd=${cmd//<number>/9}; cmd=${cmd//<branch>/b}
  want=1; [[ $cmd == *origin/b* ]] && want=2
  for d in . mod/src; do
    got=$(cd "$d" && bash -c "$cmd" 2> /dev/null | wc -l)
    if [ "$got" = "$want" ]; then echo "ok   $cmd in $d"; else echo "FAIL $cmd in $d: $got lines, not $want"; fails=$((fails + 1)); fi
  done
done < <(grep -hoE '`git grep [^`]*`' "$S/SKILL.md" "$S/references/libraries.md" | tr -d '`')
[ "$n" = 3 ] || { echo "FAIL $n SNAPSHOT checks in ship-ticket, not 3"; fails=$((fails + 1)); }
[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
