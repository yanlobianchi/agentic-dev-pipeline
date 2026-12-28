#!/usr/bin/env bash
# Test of jira.sh, no network: fake-curl.sh records each call and answers from the ticket in $TICKET_JSON.
# Usage: bash skills/qa-core/scripts/jira.test.sh   → OK or FAIL (n)
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$DIR/../../../test/fake-home.sh"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
mkdir -p "$T/bin"; cp "$DIR/fake-curl.sh" "$T/bin/curl"; chmod +x "$T/bin/curl"
export CALLS="$T/calls" TICKET_JSON="$T/ticket.json" PIPELINE_CONFIG=/dev/null JIRA_QA_FIELD=customfield_10060
export PATH="$T/bin:$PATH" JIRA_EMAIL=qa@example.com JIRA_API_TOKEN=secret-token-123 JIRA_BASE=https://jira.example
failures=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; failures=$((failures + 1)); }
reset() { : > "$CALLS"; : > "$CALLS.cred"; jq -n --arg s "${1:-QA}" '{key: "X-1", fields: {status: {name: $s}, labels: []}}' > "$TICKET_JSON"; }
status() { jq -r .fields.status.name "$TICKET_JSON"; }
run() { bash -c ". '$DIR/jira.sh' && $1" > "$T/out" 2> "$T/err"; }
printf 'h3. Test\n\nline with "quotes" and $(nothing)\n' > "$T/comment.wiki"

reset "Ready for QA"; run 'jira_ticket X-1'; rc=$?
if [ "$rc" = 0 ] && grep -q '^GET https://jira.example/rest/api/2/issue/X-1?fields=.*issuelinks.*customfield_10060' "$CALLS" && grep -q '"Ready for QA"' "$T/out"; then ok "jira_ticket reads through API v2, with links and the QA field"; else bad "jira_ticket (rc=$rc): $(cat "$CALLS")"; fi
if grep -qF "secret-token-123" "$CALLS" "$T/out" "$T/err"; then bad "token in the arguments or output"; else ok "token out of the arguments and output"; fi
grep -qF 'qa@example.com:secret-token-123' "$CALLS.cred" && ok "the credential goes through -K" || bad "the credential did not reach curl"

reset; run "jira_comment X-1 '$T/comment.wiki'"; rc=$?
if [ "$rc" = 0 ] && grep -q '^POST https://jira.example/rest/api/2/issue/X-1/comment ' "$CALLS" && grep -qF '\"quotes\"' "$CALLS" && grep -q '900' "$T/out"; then ok "jira_comment sends the wiki text as JSON and returns the id"; else bad "jira_comment (rc=$rc): $(cat "$CALLS")"; fi

reset; run "jira_attach X-1 '$T/comment.wiki'"; rc=$?
[ "$rc" = 0 ] && grep -q '^POST https://jira.example/rest/api/3/issue/X-1/attachments .*file=@' "$CALLS" && ok "jira_attach through API v3" || bad "jira_attach (rc=$rc): $(cat "$CALLS")"
# Attachment-only credential: whoever comments with a token that has no attachment scope
reset; JIRA_ATTACH_EMAIL=person@example.com JIRA_ATTACH_TOKEN=attach-token-456 JIRA_ATTACH_BASE=https://attach.example run "jira_attach X-1 '$T/comment.wiki' && jira_comment X-1 '$T/comment.wiki'"; rc=$?
[ "$rc" = 0 ] && grep -q '^POST https://attach.example/rest/api/3/issue/X-1/attachments ' "$CALLS" && grep -q '^POST https://jira.example/rest/api/2/issue/X-1/comment ' "$CALLS" &&
  [ "$(sed -n 1p "$CALLS.cred")" = 'user = "person@example.com:attach-token-456"' ] && [ "$(sed -n 2p "$CALLS.cred")" = 'user = "qa@example.com:secret-token-123"' ] &&
  ok "JIRA_ATTACH_*: the attachment uses its own credential; the comment, the main one" || bad "attachment credential (rc=$rc): $(cat "$CALLS" "$CALLS.cred")"

reset; run "jira_move X-1 \"\$PIPE_TO_SHIP\""; rc=$?
[ "$rc" = 0 ] && [ "$(status)" = "Ready for Release" ] && ok "jira_move picks the transition by its target" || bad "jira_move (rc=$rc): $(cat "$CALLS")"
reset; run "jira_move X-1 'done'"; rc=$?
[ "$rc" = 1 ] && ! grep -q '^POST' "$CALLS" && grep -q "no transition" "$T/err" && ok "jira_move with no target: exit 1, no POST" || bad "jira_move with no target (rc=$rc)"

reset; run "jira_label X-1 qa-local-only"; rc=$?
[ "$rc" = 0 ] && grep -q '^PUT .*/rest/api/2/issue/X-1 .*"add":"qa-local-only"' "$CALLS" && ok "jira_label adds the label" || bad "jira_label (rc=$rc): $(cat "$CALLS")"

reset "Ready for QA"; run "jira_move X-1 \"\$PIPE_TO_DEV\""; rc=$?
[ "$rc" = 0 ] && [ "$(status)" = "Ready for Dev" ] && [ "$(grep -c '^POST .*/transitions' "$CALLS")" = 2 ] &&
  ok "Ready for QA → QA → Ready for Dev (workflow rule)" || bad "Ready for QA to Ready for Dev (rc=$rc): $(cat "$CALLS")"
reset "Ready for QA"; run "jira_can_reach X-1 \"\$PIPE_TO_DEV\""; [ $? = 0 ] && ! grep -qE '^(POST|PUT)' "$CALLS" && ok "jira_can_reach only reads and finds the path through QA" || bad "jira_can_reach"
reset; run "jira_can_reach X-1 'done'"; [ $? = 1 ] && ok "jira_can_reach with no path: exit 1" || bad "jira_can_reach with no path"

reset "Ready for QA"; run 'jira_to_qa X-1'; rc=$?
[ "$rc" = 0 ] && [ "$(status)" = QA ] && ok "jira_to_qa moves Ready for QA to QA" || bad "jira_to_qa (rc=$rc): $(cat "$CALLS")"
reset; run 'jira_to_qa X-1'; rc=$?
[ "$rc" = 0 ] && ! grep -q '^POST' "$CALLS" && ok "jira_to_qa in QA: nothing to do" || bad "jira_to_qa in QA (rc=$rc)"

reset "Ready for QA"; run 'jira_take_qa X-1'; rc=$?
[ "$rc" = 0 ] && grep -q '"customfield_10060":{"accountId":"me-1"}' "$CALLS" && [ "$(status)" = QA ] &&
  ok "jira_take_qa with no accountId uses the credential owner" || bad "take with no accountId (rc=$rc): $(cat "$CALLS")"
# The transition to QA may write whoever transitions into the QA field (workflow post-function): transition first, field after.
reset "Ready for QA"; run 'jira_take_qa X-1 account-123'; rc=$?
tr=$(grep -n '^POST .*/transitions' "$CALLS" | head -1 | cut -d: -f1); cq=$(grep -n '"customfield_10060":{"accountId":"account-123"}' "$CALLS" | head -1 | cut -d: -f1)
[ "$rc" = 0 ] && [ -n "$tr" ] && [ -n "$cq" ] && [ "$tr" -lt "$cq" ] && [ "$(status)" = QA ] &&
  ok "jira_take_qa moves to QA before writing the person into the QA field" || bad "take order (rc=$rc, transition at line $tr, field at $cq): $(cat "$CALLS")"
reset "Ready for QA"; NO_PATH=1 run 'jira_take_qa X-1 account-123'; rc=$?
[ "$rc" != 0 ] && ! grep -q '^PUT' "$CALLS" && ok "jira_take_qa with no path to QA: the error shows, the field is not written" || bad "jira_take_qa with no path (rc=$rc): $(cat "$CALLS")"
reset "Ready for QA"; JIRA_QA_FIELD= run 'jira_take_qa X-1'; rc=$?
[ "$rc" = 0 ] && [ "$(status)" = QA ] && ! grep -q '^PUT' "$CALLS" && ! grep -q '/myself' "$CALLS" && ok "jira_take_qa with no QA field: only the transition" || bad "take with no field (rc=$rc): $(cat "$CALLS")"

reset; DRY_RUN=1 run "jira_comment X-1 '$T/comment.wiki'"; grep -qF 'line with "quotes"' "$T/err" && ok "DRY_RUN=1: the log has the full comment text" || bad "dry-run without the text: $(cat "$T/err")"
reset; DRY_RUN=1 run "jira_comment X-1 '$T/comment.wiki' && jira_attach X-1 '$T/comment.wiki' && jira_move X-1 \"\$PIPE_TO_DEV\" && jira_label X-1 x"; rc=$?
if [ "$rc" = 0 ] && ! grep -qE '^(POST|PUT|DELETE)' "$CALLS" && [ "$(grep -c '^\[dry-run\] would' "$T/err")" -ge 4 ]; then ok "DRY_RUN=1: no write, 4 lines in the log"; else bad "dry-run (rc=$rc): $(cat "$CALLS")"; fi

reset; env -u JIRA_EMAIL -u JIRA_API_TOKEN HOME="$T" bash -c ". '$DIR/jira.sh' && jira_ticket X-1" > "$T/out" 2> "$T/err"; rc=$?
[ "$rc" = 2 ] && [ ! -s "$CALLS" ] && grep -qi "ask the person" "$T/err" && ok "no credential: exit 2, no call" || bad "no credential (rc=$rc)"
reset; env -u JIRA_BASE HOME="$T" bash -c ". '$DIR/jira.sh' && jira_ticket X-1" > "$T/out" 2> "$T/err"; rc=$?
[ "$rc" = 2 ] && [ ! -s "$CALLS" ] && grep -q "JIRA_BASE" "$T/err" && ok "no JIRA_BASE: exit 2, no call" || bad "no JIRA_BASE (rc=$rc)"

# Automatic QA queue: JQL search with the attachment credential (a scoped token cannot search), paginated
attach() { JIRA_ATTACH_EMAIL=person@example.com JIRA_ATTACH_TOKEN=attach-token-456 JIRA_ATTACH_BASE=https://attach.example run "$1"; }
echo '{"issues":[{"key":"APP-1"},{"key":"WEB-2"}],"nextPageToken":"p2"}' > "$T/jql1.json"; echo '{"issues":[{"key":"WEB-3"}],"isLast":true}' > "$T/jql2.json"
reset; JQL_RESPONSE="$T/jql1.json" JQL_PAGE2="$T/jql2.json" attach 'jira_queue APP WEB'; rc=$?
[ "$rc" = 0 ] && [ "$(paste -sd, "$T/out")" = APP-1,WEB-2,WEB-3 ] && [ "$(grep -c '^POST https://attach.example/rest/api/3/search/jql ' "$CALLS")" = 2 ] &&
  grep -qF 'project in (APP, WEB) AND status = \"Ready for QA\"' "$CALLS" && grep -q '"nextPageToken":"p2"' "$CALLS" &&
  [ "$(sed -n 1p "$CALLS.cred")" = 'user = "person@example.com:attach-token-456"' ] &&
  ok "jira_queue: Ready for QA tickets of the projects, every page, with the attachment credential" || bad "jira_queue (rc=$rc): $(cat "$T/out" "$CALLS")"
reset; run 'jira_queue "APP) OR (project = X"'; rc=$?
[ "$rc" != 0 ] && [ ! -s "$CALLS" ] && ok "jira_queue: a malformed project never reaches the JQL" || bad "jira_queue with an invalid project (rc=$rc): $(cat "$CALLS")"

# Entry into Ready for QA: the last status change to Ready for QA, as epoch
jq -n '{total: 3, values: [
  {created: "2026-11-10T10:00:00.000-0300", items: [{field: "status", toString: "Ready for QA"}]},
  {created: "2026-11-12T10:00:00.000-0300", items: [{field: "status", toString: "QA"}]},
  {created: "2026-11-17T12:20:21.256-0300", items: [{field: "assignee", toString: "x"}, {field: "status", toString: "Ready for QA"}]}]}' > "$T/changelog.json"
reset; CHANGELOG_JSON="$T/changelog.json" run 'jira_entered_ready_for_qa X-1'; rc=$?
[ "$rc" = 0 ] && [ "$(cat "$T/out")" = "$(date -d 2026-11-17T12:20:21.256-0300 +%s)" ] && grep -q '^GET https://jira.example/rest/api/2/issue/X-1/changelog' "$CALLS" &&
  ok "jira_entered_ready_for_qa: epoch of the last entry into Ready for QA" || bad "entry (rc=$rc): $(cat "$T/out" "$CALLS")"
jq '.total = 150' "$T/changelog.json" > "$T/changelog150.json"; jq '.values = [.values[0]] | .total = 150' "$T/changelog.json" > "$T/last.json"
reset; CHANGELOG_JSON="$T/changelog150.json" CHANGELOG_LAST="$T/last.json" run 'jira_entered_ready_for_qa X-1'; rc=$?
[ "$rc" = 0 ] && grep -q 'changelog?startAt=50&maxResults=100' "$CALLS" && [ "$(cat "$T/out")" = "$(date -d 2026-11-10T10:00:00.000-0300 +%s)" ] &&
  ok "jira_entered_ready_for_qa: with more than 100 changes, reads the last page" || bad "entry with 150 (rc=$rc): $(cat "$T/out" "$CALLS")"
reset; CHANGELOG_JSON="$T/changelog.json" attach 'jira_entered_ready_for_qa X-1'; rc=$?
[ "$rc" = 0 ] && grep -q '^GET https://attach.example/rest/api/2/issue/X-1/changelog' "$CALLS" && [ "$(sed -n 1p "$CALLS.cred")" = 'user = "person@example.com:attach-token-456"' ] &&
  ok "jira_entered_ready_for_qa: history through the attachment credential, like the JQL" || bad "history with attachment (rc=$rc): $(cat "$CALLS")"
jq '.values = [.values[1]]' "$T/changelog.json" > "$T/nor4qa.json"
reset; CHANGELOG_JSON="$T/nor4qa.json" run 'jira_entered_ready_for_qa X-1'; rc=$?
[ "$rc" = 0 ] && [ ! -s "$T/out" ] && ok "jira_entered_ready_for_qa: no entry into Ready for QA, empty output" || bad "no entry (rc=$rc): $(cat "$T/out")"

# jira_me with a fixed account: a scoped token may get 401 on /myself
reset; JIRA_ACCOUNT_ID=fixed-account run 'jira_me'; rc=$?
[ "$rc" = 0 ] && [ "$(cat "$T/out")" = fixed-account ] && [ ! -s "$CALLS" ] && ok "jira_me: JIRA_ACCOUNT_ID works without /myself" || bad "fixed jira_me (rc=$rc): $(cat "$T/out" "$CALLS")"

[ "$failures" = 0 ] && echo "ok: jira.sh" || { echo "FAIL ($failures)"; exit 1; }
