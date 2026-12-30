#!/usr/bin/env bash
# Test of references.sh: mutates a small clean core in a temporary folder. It also checks that the forms of a credential have one place.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
CHECK="$HERE/references.sh"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
failures=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; failures=$((failures + 1)); }
bytes() { head -c "$1" /dev/zero | tr '\0' x; }
clean() {
  rm -rf "${T:?}/core"; mkdir -p "$T/core/skills/x/references" "$T/core/skills/y"
  echo 'Read `references/a.md`.' > "$T/core/skills/x/SKILL.md"
  echo 'Read `<skills>/x/references/a.md`.' > "$T/core/skills/y/SKILL.md"
  echo 'text' > "$T/core/skills/x/references/a.md"
}
passes() { if out=$(bash "$CHECK" "$T/core" 2>&1); then ok "$1"; else bad "$1: $out"; fi; }
refuses() { # refuses <name> <text of the message>
  if out=$(bash "$CHECK" "$T/core" 2>&1); then bad "not caught: $1"
  elif [[ $out == *"$2"* ]]; then ok "caught: $1"
  else bad "$1, wrong message: $out"; fi
}

clean; passes "a clean core"
clean; echo 'Read `<skills>/x/references/gone.md`.' >> "$T/core/skills/y/SKILL.md"
refuses "a path of another skill that does not exist" "skills/x/references/gone.md"
clean; echo 'Read `references/a.md`.' >> "$T/core/skills/y/SKILL.md"
refuses "a relative path that exists only in another skill" "skills/y/references/a.md"
clean; echo 'Read `<skills>/x/references/gone.md`.' >> "$T/core/skills/x/references/a.md"
refuses "a wrong path in a reference" "skills/x/references/gone.md"
while IFS= read -r p; do
  clean; echo "Read \`$p\`." >> "$T/core/skills/y/SKILL.md"; refuses "a path in another form: $p" "skills/y/SKILL.md:2"
done <<'S'
skills/x/references/a.md
../x/references/a.md
./references/a.md
x/references/a.md
<skills>/x/references/sub/gone.md
S
clean; echo 'Read `<skills>/x/references/a.b.md`.' >> "$T/core/skills/y/SKILL.md"; echo text > "$T/core/skills/x/references/a.b.md"
passes "a name with two dots"
mkdir "$T/bin"; printf '#!/bin/sh\nexit 2\n' > "$T/bin/grep"; chmod +x "$T/bin/grep"
clean; PATH="$T/bin:$PATH" refuses "a grep that fails" "grep failed"
clean; rm -r "$T/core/skills"; refuses "no skills" "no skill"

# The limits: the last size that passes and the first that does not
clean; bytes 6000 > "$T/core/skills/x/references/a.md"; passes "a reference of 6000 bytes"
bytes 6001 > "$T/core/skills/x/references/a.md"; refuses "a reference of 6001 bytes" "6001 bytes"
clean; bytes $((18000 - $(wc -c < "$T/core/skills/x/SKILL.md"))) >> "$T/core/skills/x/SKILL.md"; passes "a skill of 18000 bytes"
printf x >> "$T/core/skills/x/SKILL.md"; refuses "a skill of 18001 bytes" "skills/x/SKILL.md has 18001 bytes"
clean; for i in 1 2 3 4 5 6; do mkdir "$T/core/skills/s$i"; bytes 18000 > "$T/core/skills/s$i/SKILL.md"; done
bytes $((115000 - $(cat "$T"/core/skills/*/SKILL.md | wc -c))) >> "$T/core/skills/x/SKILL.md"; passes "skills of 115000 bytes"
printf x >> "$T/core/skills/x/SKILL.md"; refuses "skills of 115001 bytes" "115001 bytes"

# One place for the forms of a credential, and each station that judges a candidate points to it
cd "$HERE/.." || exit 1
S=skills/review-rubric/references/security.md
for form in 'System.getenv' 'getenv(' 'JAAS' 'Testcontainers, docker-compose' 'Base64'; do
  got=$(grep -rlF --include="*.md" -- "$form" skills)
  [ "$got" = "$S" ] && ok "only $S has: $form" || bad "$form is in: ${got:-no file}"
done
for s in review-rubric self-review devcheck implement-ticket; do
  grep -qE '(review-rubric/)?references/security\.md' "skills/$s/SKILL.md" && ok "$s points to $S" || bad "$s does not point to $S"
done

[ "$failures" = 0 ] && echo OK || { echo "FAIL ($failures)"; exit 1; }
