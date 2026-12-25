#!/usr/bin/env bash
# The skills speak of a ticket, not of Jira: the names of one tracker stay in its contract. See docs/specs/10.md.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }

# placeholders <root>: <KEY> and <SLUG> are the fields of tracker.sh read. A GitHub key (#9) is not a path.
placeholders() { ! grep -rnE '<(TICKET|EPIC)>|#<SLUG>|(/|qa-)<KEY>' "$1/skills" "$1/AGENTS.md"; }

# mutant <rule> <file> <text>: the rule fails when the text comes back at the end of the file
mutant() {
  rm -rf "${T:?}/r"; mkdir "$T/r"; cp -r skills AGENTS.md "$T/r"; echo "$3" >> "$T/r/$2"
  if "$1" "$T/r" > /dev/null; then bad "$1 misses in $2: $3"; else ok "$1 catches in $2: $3"; fi
}

for rule in placeholders; do
  if out=$("$rule" .); then ok "$rule"; else bad "$rule: $out"; fi
done
mutant placeholders AGENTS.md 'docs/specs/<TICKET>.md'
mutant placeholders skills/ship-ticket/SKILL.md 'docs/specs/<KEY>.md'

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
