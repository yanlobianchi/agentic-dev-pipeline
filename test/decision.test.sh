#!/usr/bin/env bash
# Test of skills/spec-ticket/references/decision.md: its search command, and the stations that point to it. See docs/specs/15.md.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
REF="$PWD/skills/spec-ticket/references/decision.md"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
failures=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; failures=$((failures + 1)); }
has() { [[ $out == *"$2"* ]] && ok "$1" || bad "$1: $out"; }
hasnt() { [[ $out != *"$2"* ]] && ok "$1" || bad "$1: $out"; }

# The command comes from the reference, so the test covers what the agent runs
cmd=$(awk '/^```bash$/ { f = 1; next } /^```$/ { if (f) exit } f' "$REF" 2> /dev/null)
[[ $cmd == *'git grep'* && $cmd == *'origin/<base-branch>'* ]] && ok "the reference has the search command" || bad "no search command in $REF"
cmd=${cmd//<base-branch>/trunk}
search() { out=$(cd "$T/clone" && bash -c "$cmd" 2>&1); }
g() { git -C "$T/clone" -c user.name=t -c user.email=t@example.invalid "$@"; }

git init -q --bare -b trunk "$T/origin"
git clone -q "$T/origin" "$T/clone" 2> /dev/null
echo '# The project' > "$T/clone/README.md"; mkdir "$T/clone/docs"; echo '# A guide' > "$T/clone/docs/guide.md"
g checkout -q -b trunk; g add .; g commit -qm base; g push -q origin trunk
search; [ -z "$out" ] && ok "no ADR: prints nothing" || bad "no ADR: $out"

cd "$T/clone" && mkdir -p docs/adr docs/decisions doc/arch mod/docs/adr
# Our format: the template of the reference, with a title
awk '/^```markdown$/ { f = 1; next } /^```$/ { if (f) exit } f' "$REF" | sed 's/^# .*/# Use a queue between the services/' > docs/adr/2026-12-28-queue.md
printf '# Use HTTP between the services\nStatus: superseded by 2026-12-28-queue.md\n' > docs/adr/2026-01-02-http.md
printf -- '---\nstatus: "accepted"\n---\n# Use one database\n' > docs/decisions/0001-database.md
printf '# 1. Record the decisions\n\n## Status\n\nAccepted\n' > doc/arch/adr-001.md
printf '# Use a cache in the module\nStatus: accepted\n' > mod/docs/adr/0001-cache.md
g add .; g commit -qm adrs; g push -q origin trunk
g reset -q --hard HEAD~1; g update-ref refs/remotes/origin/trunk HEAD   # an old clone
mkdir -p docs/adr; echo '# Only in the working tree' > docs/adr/2026-12-29-local.md
search
has "our format: the title" "docs/adr/2026-12-28-queue.md:# Use a queue between the services"
has "our format: the status" "docs/adr/2026-12-28-queue.md:Status: accepted"
has "a replaced ADR says so" "Status: superseded by 2026-12-28-queue.md"
has "MADR: the title" "# Use one database"
has "MADR: the status" 'status: "accepted"'
has "Nygard: the title" "doc/arch/adr-001.md:# 1. Record the decisions"
has "an ADR of a module" "mod/docs/adr/0001-cache.md:# Use a cache in the module"
hasnt "other documents stay out" "guide"
hasnt "the working tree stays out" "Only in the working tree"

cd "$(dirname "$REF")/../../.." || exit 1
scan=$(grep -oE 'bash <skills>/dev-ticket/scripts/lessons\.sh scan' "$REF"); scan=${scan//<skills>/skills}
leaks() { PIPELINE_CONFIG=/dev/null LESSONS_DENYLIST='' bash -c "${scan:-false}" 2>&1; }
awk '/^```/ { f = !f; next } f' "$REF" | leaks > /dev/null && ok "the scan accepts the examples of the reference" || bad "the scan refuses the examples of the reference"
out=$(echo 'Decided by: ana@customer.example' | leaks); rc=$?
[ "$rc" = 1 ] && [[ $out != *ana@* ]] && ok "the scan refuses an e-mail and does not print it" || bad "scan: exit $rc, $out"
for s in spec-ticket plan-ticket; do
  text=$(tr -s ' \n' '  ' < "skills/$s/SKILL.md")
  [[ $text == *'expensive to reverse, or must other tickets follow it?'*'spec-ticket/references/decision.md'*'before the options'* ]] \
    && ok "$s has the trigger before the path" || bad "$s: no trigger with the path"
done
grep -q 'ADR files of the spec' skills/self-review/SKILL.md && ok "self-review: the ADR is in the scope" || bad "self-review: the ADR is out of scope"

[ "$failures" = 0 ] && echo OK || { echo "FAIL ($failures)"; exit 1; }
