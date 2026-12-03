#!/usr/bin/env bash
# Fake curl for the qa-core tests: records each call in $CALLS and answers from the ticket in $TICKET_JSON.
# The tests copy it as "curl" into their own PATH. Transitions: from "Ready for QA", only QA (12); from any other status,
# "Ready for Dev" (5) and "Ready for Release" (31). NO_PATH=1: no transition. NET_DOWN=1: exits like curl with no
# connection. COMMENT_V3: file with the comment in API v3. Failures (HTTP 4xx, exit 22): FAIL_PUT_V3=1 on the width
# fix, FAIL_COMMENT=1 on the comment POST, FAIL_TRANSITION=1 on the transition POST. FAIL_TRANSITIONS=1: transition GET
# with no network. Queue: JQL_RESPONSE (1st search page), JQL_PAGE2 (request with nextPageToken), CHANGELOG_JSON
# (history) and CHANGELOG_LAST (request with startAt).
method=GET url= body=
while [ $# -gt 0 ]; do
  case "$1" in
    -X) method=$2; shift ;;
    -d) body=$2; [ "$body" = @- ] && body=$(cat); shift ;;
    -F) body="$body $2"; shift ;;
    -K) cat "$2" >> "$CALLS.cred"; shift ;;
    -H|-o|-w) shift ;;
    http*) url=$1 ;;
  esac
  shift
done
echo "$method $url $body" >> "$CALLS"
[ -z "${NET_DOWN:-}" ] || { echo "curl: (7) Failed to connect" >&2; exit 7; }
status=$(jq -r .fields.status.name "$TICKET_JSON")
case "$method $url" in
  "GET "*/myself) echo '{"accountId":"me-1"}' ;;
  "GET "*/transitions)
    [ -z "${FAIL_TRANSITIONS:-}" ] || { echo "curl: (7) Failed to connect" >&2; exit 7; }
    if [ -n "${NO_PATH:-}" ]; then echo '{"transitions":[]}'
    elif [ "$status" = "Ready for QA" ]; then echo '{"transitions":[{"id":"12","to":{"name":"QA"}}]}'
    else echo '{"transitions":[{"id":"5","to":{"name":"Ready for Dev"}},{"id":"31","to":{"name":"Ready for Release"}}]}'; fi ;;
  "POST "*/transitions)
    [ -z "${FAIL_TRANSITION:-}" ] || { echo '{"errorMessages":["required field"]}'; exit 22; }
    new=$(case "$body" in *'"12"'*) echo QA ;; *'"5"'*) echo "Ready for Dev" ;; *'"31"'*) echo "Ready for Release" ;; esac)
    jq --arg s "$new" '.fields.status.name = $s' "$TICKET_JSON" > "$TICKET_JSON.n" && mv "$TICKET_JSON.n" "$TICKET_JSON" ;;
  "GET "*/api/3/issue/*/comment/*) cat "${COMMENT_V3:-/dev/null}" ;;
  "PUT "*/api/3/issue/*/comment/*) [ -z "${FAIL_PUT_V3:-}" ] || { echo '{"errorMessages":["failure"]}'; exit 22; } ;;
  "POST "*/comment) [ -z "${FAIL_COMMENT:-}" ] || { echo '{"errorMessages":["403 security filter"]}'; exit 22; }
    echo '{"id":"900"}' ;;
  "POST "*/attachments) echo '[{"id":"700"}]' ;;
  "POST "*/search/jql) case "$body" in *nextPageToken*) cat "$JQL_PAGE2" ;; *) cat "${JQL_RESPONSE:-/dev/null}" ;; esac ;;
  "GET "*/changelog*startAt=*) cat "$CHANGELOG_LAST" ;;
  "GET "*/changelog*) cat "${CHANGELOG_JSON:-/dev/null}" ;;
  "GET "*/issue/*) cat "$TICKET_JSON" ;;
  *) echo '{}' ;;
esac
