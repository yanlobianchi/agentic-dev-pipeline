#!/usr/bin/env bash
# The skills speak of a ticket, not of Jira: the names of one tracker stay in its contract. See docs/specs/10.md.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }

# placeholders <root>: <KEY> and <SLUG> are the fields of tracker.sh read. A GitHub key (#9) is not a path.
placeholders() { ! grep -rnE '<(TICKET|EPIC)>|#<SLUG>|(/|qa-)<KEY>|<KEY>-SNAPSHOT|cleanup-worktrees\.sh <KEY>|Spec — <SLUG>' "$1/skills" "$1/AGENTS.md"; }

# terms <root>: the text of the skills, with no frontmatter. Permitted: the contract, and qa-core, whose automatic QA is only for Jira.
terms() {
  local f re hits=0
  while IFS= read -r f; do
    re='jira|PROJ-[0-9]'; [[ "$f" != */qa-core/* ]] || re='PROJ-[0-9]'
    awk 'NR == 1 && /^---$/ {h = 1; print ""; next} h {h = !/^---$/; print ""; next} 1' "$f" | grep -niE "$re" | sed "s#^#$f:#" && hits=1
  done < <(find "$1/skills" "$1/AGENTS.md" -name '*.md' ! -path '*/dev-ticket/references/tracker.md')
  [ "$hits" = 0 ]
}

# triggers <root>: a description that has a Jira key has a GitHub issue too, and YAML does not cut it (" #" starts a comment)
triggers() {
  local f d hits=0
  for f in "$1"/skills/*/SKILL.md; do
    d=$(awk '/^---$/ {n++; next} n == 1' "$f" | awk '/^[a-z-]+:/ {p = /^description:/} p')
    if ! grep -qE "^description: *[>|\"']" <<<"$d" && grep -qE '[[:space:]]#' <<<"$d"; then echo "$f: quote the description, or use a block (>)"; hits=1; fi
    if grep -qE 'PROJ-[0-9]' <<<"$d" && ! grep -qE '#[0-9]' <<<"$d"; then echo "$f: PROJ-123 with no GitHub issue"; hits=1; fi
    if [[ "$f" != */qa-core/* ]] && tr -s '\n ' ' ' <<<"$d" | grep -qi 'jira ticket'; then echo "$f: a Jira ticket"; hits=1; fi
  done
  [ "$hits" = 0 ]
}

# mutant <rule> <file> <text>: the rule fails when the text comes back at the end of the file
mutant() {
  rm -rf "${T:?}/r"; mkdir "$T/r"; cp -r skills AGENTS.md "$T/r"
  if [ "$1" = triggers ]; then printf -- '---\nname: x\n%s\n---\n' "$3" > "$T/r/$2"; else echo "$3" >> "$T/r/$2"; fi
  if "$1" "$T/r" > /dev/null; then bad "$1 misses in $2: $3"; else ok "$1 catches in $2: $3"; fi
}

for rule in placeholders terms triggers; do
  if out=$("$rule" .); then ok "$rule"; else bad "$rule: $out"; fi
done
mutant placeholders AGENTS.md 'docs/specs/<TICKET>.md'
mutant placeholders skills/ship-ticket/SKILL.md 'docs/specs/<KEY>.md'
mutant placeholders skills/self-review/SKILL.md 'cleanup-worktrees.sh <KEY>'
mutant terms AGENTS.md 'Post it as a Jira comment'
mutant terms skills/spec-ticket/SKILL.md '# Spec — PROJ-123'
mutant terms skills/qa-core/SKILL.md 'gate.sh PROJ-123'
mutant terms skills/qa-core/references/screen.md 'gate.sh PROJ-123'
mutant terms skills/ship-ticket/references/unusual.md 'Post it as a Jira comment'
mutant triggers skills/ship-ticket/SKILL.md 'description: Ship a ticket (PROJ-123, #9) after QA'
mutant triggers skills/ship-ticket/SKILL.md $'description: Ship a ticket (PROJ-123,\n  #9) after QA'
mutant triggers skills/ship-ticket/SKILL.md $'description:\n  Ship a ticket (PROJ-123, #9) after QA'
mutant triggers skills/ship-ticket/SKILL.md 'description: "Ship PROJ-123"'
mutant triggers skills/ship-ticket/SKILL.md $'description: >\n  Ship a Jira\n  ticket'

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
