#!/usr/bin/env bash
# Runs every *.test.sh of the repository and the static checks. No network.
# Exit 0 when everything passes.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1
export PIPELINE_CONFIG=/dev/null   # never read the machine's pipeline.env
fails=0
while IFS= read -r t; do
  if out=$(bash "$t" 2>&1); then echo "ok   $t"
  else echo "FAIL $t"; sed 's/^/     /' <<<"$out" | tail -20; fails=$((fails + 1)); fi
done < <(find skills adapters test -name '*.test.sh' | sort)

# Static checks
static() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
static "no absolute home paths in skills" '[ -d skills ] && [ -d adapters ] && [ -f AGENTS.md ] &&
  ! grep -rnE "(/home/[a-z]|/Users/[A-Za-z]|/media/)" skills adapters AGENTS.md'
static "AGENTS.md holds the rules and CLAUDE.md only imports it" '
  [ -s AGENTS.md ] && [ ! -L AGENTS.md ] && [ "$(cat CLAUDE.md)" = "@AGENTS.md" ] ||
  { echo "     Move the rules to AGENTS.md and leave only the line @AGENTS.md in CLAUDE.md."; false; }'
static "no provider coupling in the core" test/coupling.sh
static "every skill has a name matching its folder" '
  ok=1; for s in skills/*/SKILL.md; do d=$(basename "$(dirname "$s")")
    grep -qx "name: $d" "$s" || { echo "     $s: name is not $d"; ok=0; }; done; [ $ok = 1 ]'
static "every skill has a description" '! grep -L "^description:" skills/*/SKILL.md | grep .'
# Every skill costs tokens. At the limit, text goes in only when other text goes out. See docs/specs/13.md.
static "the skills have 140000 bytes at most" 'n=$(cat skills/*/SKILL.md | wc -c); [ "$n" -le 140000 ] || { echo "     skills/*/SKILL.md have $n bytes"; false; }'
static "the lessons of this repository are valid" '
  ok=1; for f in docs/lessons/*.md; do [ ! -e "$f" ] || bash skills/dev-ticket/scripts/lessons.sh check "$f" 2> /dev/null || ok=0; done; [ $ok = 1 ]'
static "a test that replaces HOME sources test/fake-home.sh" '
  ! grep -rlE --include="*.test.sh" "(^|[^_A-Z])HOME=" skills adapters test | xargs grep -LE "^\. .*test/fake-home\.sh" | grep .'
static "scripts are executable" '! find skills adapters -name "*.sh" ! -perm -u+x | grep .'
if command -v shellcheck > /dev/null; then
  static "shellcheck (errors)" 'find skills adapters test install.sh -name "*.sh" -print0 | xargs -0 shellcheck -S error'
fi

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
