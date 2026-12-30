#!/usr/bin/env bash
# Test of gate.sh and send-back.sh, no network: fake-curl.sh answers the ticket in $TICKET_JSON and records the writes.
# Usage: bash skills/qa-core/scripts/gate.test.sh   → OK or FAIL (n)
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
mkdir -p "$T/bin"; cp "$DIR/fake-curl.sh" "$T/bin/curl"; chmod +x "$T/bin/curl"
export CALLS="$T/calls" TICKET_JSON="$T/ticket.json" PIPELINE_CONFIG=/dev/null JIRA_QA_FIELD=customfield_10060
export PATH="$T/bin:$PATH" JIRA_EMAIL=qa@example.com JIRA_API_TOKEN=t JIRA_BASE=https://jira.example
failures=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; failures=$((failures + 1)); }
# ticket <status> <labels JSON> <DevReport body in wiki, or ""> [extra jq filter]
ticket() { jq -n --arg s "$1" --argjson l "$2" --arg d "$3" '{key: "X-1", fields: {status: {name: $s}, labels: $l, issuelinks: [],
  customfield_10060: null, comment: {comments: ([{body: "h3. Devcheck: APPROVED"}] + (if $d == "" then [] else [{body: $d}] end))}}}' |
  jq "${4:-.}" > "$TICKET_JSON"; }
gate() { : > "$CALLS"; bash "$DIR/gate.sh" X-1 "$@" 2> "$T/err"; }

DR='h1. DevReport
h2. QA
*Manual QA:* needed
*Automated QA:* yes
*Environment:* qa
*Services:* billing-api (billing)
*User:* qa.bot
*Test data:* BATCH=Q1 bash scripts/end-to-end-batch.sh
*TC1 — Batch*
# POST /api/batches/1/submit
Expected: SUBMITTED'

ticket "Ready for QA" '[]' "$DR"; [ "$(gate)" = GO ] && ok "complete in Ready for QA: GO" || bad "complete: $(gate)"
ticket "QA" '[]' "$DR"; [ "$(gate)" = GO ] && ok "complete in QA, manual run: GO" || bad "in QA: $(gate)"
ticket "In Progress" '[]' "$DR"; [[ "$(gate)" == "STOP status In Progress" ]] && ok "outside Ready for QA: STOP" || bad "status: $(gate)"
ticket "Ready for QA" '["qa-local-only"]' "$DR"; [[ "$(gate)" == "STOP local-only"* ]] && ok "label qa-local-only: STOP" || bad "label: $(gate)"
ticket "Ready for QA" '[]' ""; [[ "$(gate)" == "SEND_BACK no DevReport" ]] && ok "no DevReport: SEND_BACK" || bad "no DevReport: $(gate)"
ticket "Ready for QA" '[]' "$(grep -v '^\*Environment' <<<"$DR")"; [[ "$(gate)" == "SEND_BACK Environment" ]] && ok "incomplete section: SEND_BACK with the gap" || bad "incomplete: $(gate)"
ticket "Ready for QA" '[]' "$(sed 's/^\*Automated QA:\* yes/*Automated QA:* no — takes down the shared Redis/' <<<"$DR")"
[[ "$(gate)" == "LOCAL_ONLY takes down the shared Redis" ]] && ok "Automated QA no: LOCAL_ONLY with the reason" || bad "local only: $(gate)"
ticket "Ready for QA" '[]' "$(sed 's/^\*Automated QA:\* yes/*Automated QA:* no “共有 Redis”/' <<<"$DR")"
[ "$(LC_ALL=C gate)" = "LOCAL_ONLY “共有 Redis”" ] && ok "LC_ALL=C: the reason keeps its first character" || bad "reason with LC_ALL=C: $(LC_ALL=C gate)"
ticket "Ready for QA" '[]' 'h1. DevReport
h2. QA
*Manual QA:* not needed — refactor covered by the tests'
[[ "$(gate)" == "STOP qa-not-needed"* ]] && ok "manual QA not needed: STOP" || bad "not needed: $(gate)"
ticket "Ready for QA" '[]' "$DR"; gate > /dev/null; grep -qE '^(POST|PUT)' "$CALLS" && bad "the gate wrote to Jira" || ok "the gate only reads"

ticket "Ready for QA" '[]' "$DR" '.fields.comment = null'; out=$(gate); rc=$?
[ "$rc" = 3 ] && [[ "$out" == "ERROR "* ]] && ok "unreadable comments: ERROR, not \"no DevReport\"" || bad "null comments (rc=$rc): $out"
# Checker or read failure: ERROR (exit 3), never SEND_BACK with an empty list
printf '#!/usr/bin/env bash\nexit 2\n' > "$T/checker-broken"; printf '#!/usr/bin/env bash\nexit 1\n' > "$T/checker-mute"
ticket "Ready for QA" '[]' "$DR"
out=$(CHECKER="$T/checker-broken" gate); rc=$?
[ "$rc" = 3 ] && [[ "$out" == "ERROR "* ]] && ok "broken checker: ERROR, exit 3" || bad "broken checker (rc=$rc): $out"
out=$(CHECKER="$T/checker-mute" gate); rc=$?
[ "$rc" = 3 ] && [[ "$out" == "ERROR "* ]] && ok "checker exit 1 with no gaps: ERROR" || bad "mute checker (rc=$rc): $out"
out=$(NET_DOWN=1 gate); rc=$?
[ "$rc" = 3 ] && [[ "$out" == "ERROR "* ]] && ok "Jira down: ERROR, exit 3" || bad "Jira down (rc=$rc): $out"

# Automatic mode: only Ready for QA; the QA field with another person and an open blocker stop
ticket "QA" '[]' "$DR"; [ "$(gate --auto)" = "STOP status QA" ] && ok "auto in QA: STOP (QA in progress)" || bad "auto in QA: $(gate --auto)"
OTHER='.fields.customfield_10060 = {accountId: "other", displayName: "Alex"}'
ticket "Ready for QA" '[]' "$DR" "$OTHER"; [[ "$(gate --auto)" == "STOP qa-taken"*Alex* ]] && ok "auto with another person in the QA field: STOP" || bad "qa-taken: $(gate --auto)"
ticket "Ready for QA" '[]' "$DR" "$OTHER"; [ "$(gate)" = GO ] && ok "manual with another person in the QA field: GO" || bad "manual with another person: $(gate)"
ticket "Ready for QA" '[]' "$DR" '.fields.customfield_10060 = {accountId: "me-1"}'; [ "$(gate --auto)" = GO ] && ok "auto with the credential owner in the QA field: GO" || bad "my QA field: $(gate --auto)"
ticket "Ready for QA" '[]' "$DR" "$OTHER"; [ "$(JIRA_QA_FIELD= gate --auto)" = GO ] && ok "auto with no QA field configured: the field is ignored" || bad "no QA field: $(JIRA_QA_FIELD= gate --auto)"
blk() { echo ".fields.issuelinks = [{type: {name: \"Blocks\", inward: \"is blocked by\", outward: \"blocks\"}, $1: {key: \"X-9\", fields: {status: {statusCategory: {key: \"$2\"}}}}}]"; }
ticket "Ready for QA" '[]' "$DR" "$(blk inwardIssue indeterminate)"; [ "$(gate --auto)" = "STOP blocked by X-9" ] && ok "auto blocked by an open ticket: STOP" || bad "blocked: $(gate --auto)"
ticket "Ready for QA" '[]' "$DR" "$(blk inwardIssue done)"; [ "$(gate --auto)" = GO ] && ok "blocker already done: GO" || bad "done blocker: $(gate --auto)"
ticket "Ready for QA" '[]' "$DR" "$(blk outwardIssue indeterminate)"; [ "$(gate --auto)" = GO ] && ok "the ticket blocks another: GO" || bad "blocks another: $(gate --auto)"

# --- send-back.sh ---
send_back() { : > "$CALLS"; ticket "Ready for QA" '[]' "$DR"; bash "$DIR/send-back.sh" X-1 "$@" > /dev/null 2> "$T/err"; }
state() { jq -r .fields.status.name "$TICKET_JSON"; }
line() { grep -n "$1" "$CALLS" | head -1 | cut -d: -f1; }
send_back devreport "Environment; step-by-step"; rc=$?
if [ "$rc" = 0 ] && grep -q '^POST .*/comment .*Environment.*step-by-step' "$CALLS" && [ "$(grep '^POST .*/transitions' "$CALLS" | grep -o '"[0-9]*"' | paste -sd' ' -)" = '"12" "5"' ] && [ "$(state)" = "Ready for Dev" ]; then ok "send-back devreport: comments the gaps and goes Ready for QA → QA → Ready for Dev"; else bad "send-back devreport (rc=$rc): $(cat "$CALLS")"; fi
[ "$(line '^POST .*/transitions .*"12"')" -lt "$(line '^POST .*/comment')" ] && ok "send-back moves to QA before commenting (a later failure does not repeat the comment)" || bad "send-back order: $(cat "$CALLS")"
send_back test-data "org 1001 has no provider contract"; rc=$?
if [ "$rc" = 0 ] && grep -q '^POST .*/comment .*provider contract.*explain' "$CALLS" && [ "$(state)" = "Ready for Dev" ]; then ok "send-back test-data: asks for guidance and moves to Ready for Dev"; else bad "send-back test-data (rc=$rc): $(cat "$CALLS")"; fi
send_back local-only "takes down the shared Redis"; rc=$?
if [ "$rc" = 0 ] && grep -q '^POST .*/comment .*developer machine' "$CALLS" && grep -q '^PUT .*"add":"qa-local-only"' "$CALLS" && ! grep -q '/transitions' "$CALLS" &&
  [ "$(line '^PUT .*qa-local-only')" -lt "$(line '^POST .*/comment')" ]; then ok "send-back local-only: label before the comment, no move"; else bad "send-back local-only (rc=$rc): $(cat "$CALLS")"; fi
send_back devreport "no DevReport"; grep -q '^POST .*/comment .*has no DevReport' "$CALLS" && ! grep -q '^POST .*/comment .*incomplete' "$CALLS" && ok "send-back with no DevReport: its own title" || bad "send-back with no DevReport: $(grep comment "$CALLS")"
NO_PATH=1 send_back devreport "Environment"; rc=$?
[ "$rc" = 1 ] && ! grep -qE '^(POST|PUT)' "$CALLS" && ok "send-back with no path to Ready for Dev: exit 1, nothing written" || bad "no path (rc=$rc): $(cat "$CALLS")"
NET_DOWN=1 send_back test-data "x"; rc=$?
[ "$rc" = 3 ] && ! grep -qE '^(POST|PUT)' "$CALLS" && grep -qi 'could not read' "$T/err" && ok "send-back with Jira down: exit 3, nothing written" || bad "Jira down (rc=$rc): $(cat "$T/err")"
FAIL_TRANSITIONS=1 send_back test-data "x"; rc=$?
[ "$rc" = 3 ] && ! grep -qE '^(POST|PUT)' "$CALLS" && ok "send-back with no network on transitions: exit 3, not \"no path\"" || bad "transitions network (rc=$rc): $(cat "$T/err")"
FAIL_TRANSITION=1 send_back test-data "x"; rc=$?
[ "$rc" = 3 ] && ! grep -q '^POST .*/comment' "$CALLS" && grep -qi 'run it again' "$T/err" && ok "send-back unable to move to QA: nothing written, can run again" || bad "move to QA (rc=$rc): $(cat "$T/err")"
FAIL_COMMENT=1 send_back test-data "x"; rc=$?
[ "$rc" = 3 ] && grep -q 'QA' "$T/err" && grep -qi 'do not run it again' "$T/err" && ok "send-back with the comment refused: exit 3, says the ticket stayed in QA" || bad "comment refused (rc=$rc): $(cat "$T/err")"
send_back other "x"; [ $? = 2 ] && [ ! -s "$CALLS" ] && ok "send-back with an unknown type: exit 2, no call" || bad "unknown type accepted"
: > "$CALLS"; DRY_RUN=1 bash "$DIR/send-back.sh" X-1 test-data "x" > /dev/null 2> "$T/err"
grep -qE '^(POST|PUT)' "$CALLS" && bad "send-back wrote in dry-run" || ok "send-back with DRY_RUN=1 does not write"

[ "$failures" = 0 ] && echo "ok: gate.sh and send-back.sh" || { echo "FAIL ($failures)"; exit 1; }
