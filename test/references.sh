#!/usr/bin/env bash
# Fails when a skill cites a file of references/ that does not exist, or when a text is over its limit. Usage: test/references.sh [root]
# Every skill costs tokens. At a limit, text goes in only when other text goes out. See docs/specs/14.md.
set -uo pipefail
cd "${1:-$(dirname "${BASH_SOURCE[0]}")/..}" || exit 1
MAX_SKILLS=134000 MAX_REFERENCE=6000
fails=0
fail() { echo "     $*"; fails=1; }
ls skills/*/SKILL.md > /dev/null 2>&1 || { fail "no skill found: fix test/references.sh"; exit 1; }

# <skills>/x/references/f is a path of skill x; references/f is a path of the skill that cites it
cited=$(grep -rnoE --include='*.md' '[A-Za-z0-9_<>./-]*references/[A-Za-z0-9_./-]*[A-Za-z0-9]' skills)
[ $? -le 1 ] || fail "grep failed: fix test/references.sh"
while IFS=: read -r file line path; do
  case $path in
    '<skills>/'*) target=skills/${path#<skills>/} ;;
    references/*) target=skills/$(cut -d/ -f2 <<<"$file")/$path ;;
    '') continue ;;
    *) fail "$file:$line cites $path: write <skills>/<skill>/references/<file>, or references/<file> in its own skill"; continue ;;
  esac
  [ -f "$target" ] || fail "$file:$line cites $target, which does not exist"
done <<< "$cited"

n=$(cat skills/*/SKILL.md | wc -c)
[ "$n" -le $MAX_SKILLS ] || fail "skills/*/SKILL.md have $((n)) bytes: $MAX_SKILLS at most"
while IFS= read -r f; do
  n=$(wc -c < "$f")
  [ "$n" -le $MAX_REFERENCE ] || fail "$f has $((n)) bytes: $MAX_REFERENCE at most"
done < <(find skills -path '*/references/*.md')
exit $fails
