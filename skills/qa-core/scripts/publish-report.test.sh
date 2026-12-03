#!/usr/bin/env bash
# Test of publish-report.sh, no network: fake-curl.sh answers from the ticket in $TICKET_JSON and records the writes.
# Usage: bash skills/qa-core/scripts/publish-report.test.sh   → OK or FAIL (n)
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
mkdir -p "$T/bin" "$T/shots"; cp "$DIR/fake-curl.sh" "$T/bin/curl"; chmod +x "$T/bin/curl"
export CALLS="$T/calls" TICKET_JSON="$T/ticket.json" COMMENT_V3="$T/comment-v3.json" PIPELINE_CONFIG=/dev/null
export PATH="$T/bin:$PATH" JIRA_EMAIL=qa@example.com JIRA_API_TOKEN=t JIRA_BASE=https://jira.example
failures=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; failures=$((failures + 1)); }
png() { python3 -I -c 'import zlib,struct,sys
w,h=int(sys.argv[2]),int(sys.argv[3])
def c(t,d): return struct.pack(">I",len(d))+t+d+struct.pack(">I",zlib.crc32(t+d)&0xffffffff)
raw=b"".join(b"\x00"+b"\x00\x00\x00"*w for _ in range(h))
open(sys.argv[1],"wb").write(b"\x89PNG\r\n\x1a\n"+c(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+c(b"IDAT",zlib.compress(raw))+c(b"IEND",b""))' "$@"; }
png "$T/shots/qa-X-1-01-batch.png" 1200 20
png "$T/shots/qa-X-1-02-screen.png" 10 5
printf 'h1. QA finished\n\nh3. TC1\n\n!qa-X-1-01-batch.png!\n\nh3. TC2\n\n!qa-X-1-02-screen.png!\n' > "$T/report.wiki"
# Jira returns the comment in ADF with one mediaSingle per cited image, in order
media() { jq -n --argjson n "$1" '{body: {type: "doc", version: 1, content: ([{type: "paragraph"}] +
  [range($n) | {type: "mediaSingle", attrs: {layout: "center"}, content: [{type: "media", attrs: {type: "file", width: 200, height: 183}}]}])}}' > "$COMMENT_V3"; }
media 2
publish() { : > "$CALLS"; jq -n --arg s "$1" '{key: "X-1", fields: {status: {name: $s}}}' > "$TICKET_JSON"
  bash "$DIR/publish-report.sh" X-1 "$T/report.wiki" "$T/shots" "$2" > "$T/out" 2> "$T/err"; }
state() { jq -r .fields.status.name "$TICKET_JSON"; }
writes() { grep -oE '^(POST|PUT) [^ ]+' "$CALLS" | sed -E 's#https://jira.example/rest/api/##; s#issue/X-1/?##' | paste -sd ' ' -; }

publish QA APPROVED; rc=$?
[ "$rc" = 0 ] && [ "$(state)" = "Ready for Release" ] && ok "APPROVED in QA: Ready for Release" || bad "approved (rc=$rc): $(writes) $(cat "$T/err")"
[ "$(writes)" = "POST 3/attachments POST 2/comment PUT 3/comment/900 POST 2/transitions" ] && ok "order: attachments, comment, width, transition" || bad "order: $(writes)"
grep -q '^POST .*/attachments .*qa-X-1-01-batch.png.*qa-X-1-02-screen.png' "$CALLS" && ok "attaches both cited screenshots" || bad "attachments: $(grep attachments "$CALLS")"
put=$(grep '^PUT ' "$CALLS")
jq -e '[.body.content[] | select(.type == "mediaSingle")] | (.[0].attrs == {layout: "center", width: 100, widthType: "percentage"})
  and (.[1].attrs == {layout: "center", width: 10, widthType: "pixel"})
  and (.[0].content[0].attrs | .width == 1200 and .height == 20) and (.[1].content[0].attrs | .width == 10 and .height == 5)' \
  <<<"${put#* * }" > /dev/null && ok "a PNG of 1000 px or more at 100%; a smaller one at its real width, not stretched" || bad "width PUT: $put"

publish "Ready for QA" REJECTED; rc=$?
[ "$rc" = 0 ] && [ "$(state)" = "Ready for Dev" ] && ok "REJECTED in Ready for QA: goes through QA to Ready for Dev" || bad "rejected (rc=$rc): $(writes) $(cat "$T/err")"
[ "$(writes)" = "POST 2/transitions POST 3/attachments POST 2/comment PUT 3/comment/900 POST 2/transitions" ] && ok "from Ready for QA, moves to QA before attaching and commenting" || bad "order from Ready for QA: $(writes)"

publish QA INCONCLUSIVE; rc=$?
[ "$rc" = 0 ] && ! grep -q '^POST .*/transitions' "$CALLS" && grep -q '^POST .*/comment' "$CALLS" && [ "$(state)" = QA ] && ok "INCONCLUSIVE: comments and stays in QA" || bad "inconclusive (rc=$rc): $(writes)"

NO_PATH=1 publish QA APPROVED; rc=$?
[ "$rc" = 1 ] && ! grep -qE '^(POST|PUT)' "$CALLS" && ok "no path to the target: exit 1, nothing written" || bad "no path (rc=$rc): $(writes)"

FAIL_PUT_V3=1 publish QA APPROVED; rc=$?
[ "$rc" = 0 ] && [ "$(state)" = "Ready for Release" ] && grep -qi 'width' "$T/err" && ok "width fix failed: warns and moves anyway" || bad "width failed (rc=$rc): $(writes) $(cat "$T/err")"

FAIL_COMMENT=1 publish QA APPROVED; rc=$?
[ "$rc" = 3 ] && ! grep -q '^POST .*/transitions' "$CALLS" && grep -q 'attachments' "$T/err" && grep -qi 'do not run it again' "$T/err" && grep -q '403' "$T/err" &&
  ok "comment refused after the attachment: exit 3, says what was done and the Jira error" || bad "comment refused (rc=$rc): $(cat "$T/err")"
FAIL_TRANSITION=1 publish QA APPROVED; rc=$?
[ "$rc" = 3 ] && grep -q 'comment' "$T/err" && grep -q 'required field' "$T/err" && ok "transition refused at the end: exit 3, with the Jira error" || bad "transition refused (rc=$rc): $(cat "$T/err")"
for ext in jpg PNG svg; do
  printf '\n!qa-X-1-09-photo.%s!\n' "$ext" >> "$T/report.wiki"
  publish QA APPROVED; rc=$?
  [ "$rc" = 1 ] && [ ! -s "$CALLS" ] && grep -q "qa-X-1-09-photo.$ext" "$T/err" && ok "screenshot .$ext: exit 1, no call" || bad ".$ext (rc=$rc): $(cat "$T/err")"
  sed -i '/09-photo/d' "$T/report.wiki"
done
FAIL_TRANSITION=1 publish "Ready for QA" APPROVED; rc=$?
[ "$rc" = 3 ] && ! grep -q '^POST .*/attachments' "$CALLS" && grep -qi 'nothing was written' "$T/err" && grep -qi 'run it again' "$T/err" &&
  ok "failure before any write: says it can run again" || bad "move to QA failed (rc=$rc): $(cat "$T/err")"

printf '\nh3. TC3\n\n!qa-X-1-01-batch.png!\n' >> "$T/report.wiki"; media 3
publish QA APPROVED; rc=$?
[ "$rc" = 0 ] && [ "$(grep -o 'qa-X-1-01-batch.png' <<<"$(grep '^POST .*/attachments' "$CALLS")" | wc -l)" = 1 ] &&
  jq -e '[.body.content[] | select(.type == "mediaSingle")][2].content[0].attrs.width == 1200' <<<"$(grep '^PUT ' "$CALLS" | sed 's/^[^ ]* [^ ]* //')" > /dev/null &&
  ok "screenshot cited twice: one attachment, and the 3rd image gets its dimensions" || bad "repeated screenshot (rc=$rc): $(grep -E '^(POST .*attachments|PUT)' "$CALLS")"
sed -i '/TC3/,$d' "$T/report.wiki"; media 2

printf '\n!qa-X-1-03-missing.png!\n' >> "$T/report.wiki"
publish QA APPROVED; rc=$?
[ "$rc" = 1 ] && ! grep -qE '^(POST|PUT)' "$CALLS" && grep -q "qa-X-1-03-missing.png" "$T/err" && ok "cited and missing screenshot: exit 1, no write" || bad "missing screenshot (rc=$rc): $(writes)"
sed -i '/03-missing/d' "$T/report.wiki"

publish QA OTHER; rc=$?
[ "$rc" = 2 ] && [ ! -s "$CALLS" ] && ok "unknown verdict: exit 2, no call" || bad "unknown verdict (rc=$rc)"

: > "$CALLS"; DRY_RUN=1 bash "$DIR/publish-report.sh" X-1 "$T/report.wiki" "$T/shots" APPROVED > /dev/null 2> "$T/err"; rc=$?
[ "$rc" = 0 ] && ! grep -qE '^(POST|PUT)' "$CALLS" && grep -q '^\[dry-run\]' "$T/err" && ok "DRY_RUN=1: nothing written, the log says what it would do" || bad "dry-run (rc=$rc): $(writes)"

[ "$failures" = 0 ] && echo "ok: publish-report.sh" || { echo "FAIL ($failures)"; exit 1; }
