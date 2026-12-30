#!/usr/bin/env bash
# Test of check-devreport-qa.sh and of the DevReport QA section contract. No network.
# Usage: bash skills/devcheck/scripts/check-devreport-qa.test.sh   → OK or FAIL (n)
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECKER="$DIR/check-devreport-qa.sh"
CONTRACT="$DIR/../../self-review/references/devreport-qa.fields"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
failures=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; failures=$((failures + 1)); }
# expect <code> <expected missing line or ""> <name> <text>: runs the checker and compares the code and "missing:" line
expect() {
  local out rc good=false
  out=$(bash "$CHECKER" <<<"$4"); rc=$?
  if [ -z "$2" ]; then [ "$rc" = "$1" ] && [ -z "$out" ] && good=true
  else [ "$rc" = "$1" ] && grep -qx "missing: $2" <<<"$out" && good=true; fi
  if $good; then ok "$3"; else bad "$3 (rc=$rc): $out"; fi
}
labels=$(grep -v -e '^#' -e '^$' "$CONTRACT" | wc -l)
[ "$labels" -ge 1 ] && ok "contract with $labels labels" || bad "empty contract"

MD='# DevReport
## Proof
1. ./gradlew test: 120 tests, 0 failures
## QA
**Manual QA:** needed
**Automated QA:** yes
**Environment:** qa
**Services:** billing-api (billing)
**User:** `qa.bot` (org 1001)
**Test data:** BATCH=QA801 bash scripts/end-to-end-batch.sh

**TC1 — Batch submitted**
Given: batch in APPROVED
1. POST /api/batches/1/submit
Expected: batch in SUBMITTED
## Reviewer focus
1. The new rule'

WIKI='h1. DevReport
h2. Risk
# No impact on other services
h2. QA
*Manual QA:* needed
*Automated QA:* no — runs only on the developer machine
*Environment:* local
*Services:* jobs-service (jobs)
*User:*
* not needed
*Test data:*
* flow 13521 with the provider mock
* Redis key {{mock.delivery.success=true}}

*TC1 — Scheduled flow*
Given: flow 13521
# Trigger the flow through the jobs API
Expected:
* execution FINISHED'

expect 0 "" "complete in markdown" "$MD"
expect 0 "" "complete in wiki markup, with values in lists" "$WIKI"
expect 0 "" "complete with CRLF" "$(sed 's/$/\r/' <<<"$MD")"
expect 1 "Environment" "no Environment in the QA section (only in another section)" "$(sed 's/^\*\*Environment:\*\* qa$//; s/^## Proof$/## Proof\n**Environment:** qa/' <<<"$MD")"
expect 1 "Environment" "Environment with a placeholder" "$(sed 's/^\*\*Environment:\*\* qa/**Environment:** <qa | local>/' <<<"$MD")"
expect 1 "Test data" "empty Test data, no list below" "$(sed 's/^\*\*Test data:\*\* .*/**Test data:**/' <<<"$MD")"
expect 1 "step-by-step" "no Expected" "$(grep -v '^Expected' <<<"$MD")"
expect 1 "step-by-step" "unnumbered steps, numbered only outside the QA section" "$(sed 's/^1\. POST/- POST/' <<<"$MD")"
expect 1 "step-by-step" "step with the template placeholder" "$(sed 's/^1\. POST .*/1. <executable action>/' <<<"$MD")"
expect 0 "" "manual QA not needed: no gate" '## QA
**Manual QA:** not needed — refactor covered by the tests'
expect 1 "Test data" "no Manual QA line: checked as needed" "$(grep -v -e '^\*\*Manual QA' -e '^\*\*Test data' <<<"$MD")"
out=$(bash "$CHECKER" <<<'# DevReport
## Developer report
**Environment:** qa'); rc=$?
[ "$rc" = 1 ] && [ "$(grep -c '^missing:' <<<"$out")" = $((labels + 1)) ] && ok "no QA section: everything missing" || bad "no QA section (rc=$rc): $out"

# Contract with no trailing newline: the last label is still checked
printf '%s' "$(cat "$CONTRACT")" > "$T/fields"
out=$(FIELDS="$T/fields" bash "$CHECKER" <<<"$(grep -v '^\*\*Test data' <<<"$MD")"); rc=$?
[ "$rc" = 1 ] && grep -qx "missing: Test data" <<<"$out" && ok "contract with no trailing newline" || bad "last label lost (rc=$rc): $out"

# The DevReport template (self-review/SKILL.md, and references/manual-qa.md for the QA section) has every contract label and fails the checker as a whole
template=$(for f in SKILL.md references/manual-qa.md; do awk '/^```markdown$/ { b = 1; next } b && /^```$/ { exit } b' "$DIR/../../self-review/$f"; done)
grep -q '^# DevReport' <<<"$template" && ok "found the DevReport template" || bad "template block not found"
while IFS= read -r field || [ -n "$field" ]; do
  [[ -z "$field" || "$field" == \#* ]] && continue
  grep -qF -- "**$field:**" <<<"$template" && ok "template has $field" || bad "template without **$field:**"
done < "$CONTRACT"
out=$(sed 's/^\*\*Manual QA:\*\* <needed | not needed — short reason>/**Manual QA:** needed/' <<<"$template" | bash "$CHECKER"); rc=$?
[ "$rc" = 1 ] && [ "$(grep -c '^missing:' <<<"$out")" = $((labels + 1)) ] && ok "template with placeholders: everything missing" || bad "the template passed the checker (rc=$rc): $out"

# devcheck calls the checker before the merge and treats an incomplete section as a blocker
PR="$DIR/../SKILL.md"
grep -qF "scripts/check-devreport-qa.sh" "$PR" && ok "devcheck calls the checker" || bad "devcheck does not call check-devreport-qa.sh"
grep -qE "incomplete DevReport QA section" "$PR" && ok "devcheck: incomplete QA section is a blocker" || bad "devcheck does not list the QA section among the blockers"

[ "$failures" = 0 ] && echo "ok: check-devreport-qa.sh" || { echo "FAIL ($failures)"; exit 1; }
