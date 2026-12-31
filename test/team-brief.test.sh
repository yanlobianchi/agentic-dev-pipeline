#!/usr/bin/env bash
# Runs the brief command of team-ticket on the spec and plan templates: a section renamed in a template fails here.
set -uo pipefail
S="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)/skills"
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT
fails=0
# template <file> <heading>: the markdown block under that heading
template() { awk -v h="$2" '$0 == h {f=1} f && /^```$/ {exit} p {print} f && /^```markdown$/ {p=1}' "$1"; }
template "$S/spec-ticket/references/bug.md" "# Spec template: bug" > "$T/Bug.md"
template "$S/spec-ticket/references/improvement.md" "# Spec template: improvement or task" > "$T/Improvement.md"
template "$S/plan-ticket/SKILL.md" "## Template" > "$T/plan.md"
printf '\n#### T2 — task of another repository\n' >> "$T/plan.md"
sed -i 's/<KEY>/X-1/' "$T"/*.md
cmd=$(awk '/^## 2\. /{f=1} f && /^```$/ {exit} p {print} f && /^```bash$/ {p=1}' "$S/team-ticket/SKILL.md")

brief() { # <type> <expected headings, one per line>
  local run=$cmd got
  run=${run//<spec>/${3:-$T/$1.md}}; run=${run//<plan>/${3:-$T/plan.md}}; run=${run//<KEY>/${4:-X-1}}
  run=${run//<temp>\/<SLUG>-<repository>.md/$T/brief.md}; run=${run//T(2|4)/T(1)}
  rm -f "$T/brief.md"; bash -c "$run"
  got=$(sed -nE 's/^##+ (.*)/\1/p' "$T/brief.md" | sed -E 's/ +—.*//')
  if [ "$got" = "$2" ] && grep -q '^- Verify:' "$T/brief.md"; then echo "ok   $1 brief"
  else echo "FAIL $1 brief has: $(paste -sd, <<<"$got")"; fails=$((fails + 1)); fi
}
brief Improvement $'Acceptance criteria\nDesign\nLimits\nT1'
brief Bug $'Root cause\nFix\nRegression test\nLimits\nT1'

# Two tickets in parallel: the handoff file of the main clone has the spec and the plan of both, with the same task numbers
for f in Improvement plan; do sed "s/X-1/#90/; s/^- Do:.*/- Do: OTHER/; s/^## Design.*/&\nOTHER/" "$T/$f.md"; echo; done > "$T/two.md"
{ echo '## Spec'; sed 's/X-1/#9/' "$T/Bug.md"; echo; sed 's/X-1/#9/' "$T/plan.md"; } >> "$T/two.md"
brief Bug $'Root cause\nFix\nRegression test\nLimits\nT1' "$T/two.md" '#9'
if grep -q OTHER "$T/brief.md"; then echo "FAIL the brief has text of the other ticket"; fails=$((fails + 1)); else echo "ok   the brief has only its ticket"; fi
brief Improvement $'Acceptance criteria\nDesign\nLimits\nT1' "$T/two.md" '#90'

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
