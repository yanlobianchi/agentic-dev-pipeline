#!/usr/bin/env bash
# Test of tracker.sh with no external network: fake-gh.py is "gh", and fake-jira.py is a local server that the real curl calls.
# shellcheck disable=SC2016
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
if [ $# = 0 ]; then   # the two halves are independent: run them at the same time
  O="$(mktemp -d)"; trap 'rm -rf "${O:?}"' EXIT
  bash "$0" github > "$O/github" 2>&1 & a=$!; bash "$0" jira > "$O/jira" 2>&1 & b=$!
  wait $a; ra=$?; wait $b; rb=$?; cat "$O/github" "$O/jira"
  [ $ra$rb = 00 ] && { echo "ok: tracker.sh"; exit 0; } || { echo "FAIL"; exit 1; }
fi
T="$(mktemp -d)"; server='' rc=0
trap '[ -z "$server" ] || kill "$server" 2> /dev/null; rm -rf "${T:?}"' EXIT
mkdir "$T/bin"; cp "$DIR/fake-gh.py" "$T/bin/gh"
unset GH_HOST GH_REPO GITHUB_STATUS_LABELS JIRA_ACCOUNT_ID JIRA_CREDENTIALS_FILE DRY_RUN
unset "${!PIPE_@}" "${!http_proxy@}" "${!HTTP_PROXY@}"
. "$DIR/../../../test/fake-home.sh"
export PATH="$T/bin:$PATH" HOME="$T" PIPELINE_CONFIG=/dev/null GH_STATE="$T/gh.json" GH_CALLS="$T/gh.calls"
export JIRA_EMAIL=me@example.com JIRA_API_TOKEN=secret-token-123
failures=0
check() { if (eval "$2"); then echo "ok - $1"; else echo "FAIL - $1 (rc=$rc)"; sed 's/^/     /' "$T/out" "$T/err" | head -8; failures=$((failures + 1)); fi; }
t() { bash "$DIR/tracker.sh" "$@" > "$T/out" 2> "$T/err"; rc=$?; }
j() { jq -r "$1" "$T/out"; }
same() { [ "$(jq -S . "$1")" = "$(jq -S . "$2")" ]; }
wrote() { grep -cE '^(POST|PUT|PATCH|DELETE)' "$1"; }

# ---------------------------------------------------------------- GitHub
gh_new() { # gh_new [jq filter on the state]
  : > "$GH_CALLS"
  jq -n '{me: "dev", assoc: "OWNER", cwd: "acme/app", comments: [], pulls: {},
    issues: {"acme/app#9": {number: 9, title: "T", body: "B", state: "open", html_url: "https://github.com/acme/app/issues/9", labels: [], assignees: []}}}
    | def c($id; $by; $assoc; $body): {id: $id, body: $body, user: {login: $by}, author_association: $assoc, created_at: "2026-01-01T00:00:00Z", updated_at: "2026-01-01T00:00:00Z"};
    def tag(f): .issues["acme/app#9"].labels = [f | {name: .}]; '"${1:-.}" > "$GH_STATE"
}
ghs() { jq -r "$1" "$GH_STATE"; }
labels() { ghs '[.issues["acme/app#9"].labels[].name] | sort | join(",")'; }
printf '# Spec — #9 — title\n\nnew text\n' > "$T/spec.md"
printf '# DevReport\n\n## QA\n**Manual QA:** not needed\n' > "$T/report.md"

if [ "$1" = github ]; then
for ref in '#9' 'acme/app#9' 'https://github.com/acme/app/issues/9' 'https://github.com/acme/app/issues/9#issuecomment-1'; do
  gh_new; t read "$ref"
  check "github ref $ref" '[ $rc = 0 ] && [ "$(j ".tracker + .id + .key + .slug + .stage")" = "githubacme/app#9#99backlog" ]'
done
for ref in 9 '#' 'https://github.com/acme/app/pull/9' 'https://gitlab.com/acme/app/issues/9' 'PROJ' 'a/b/c#9' '' $'#9\nx'; do
  gh_new; t read "$ref"; check "bad ref '${ref//$'\n'/ }' exits 2 with no call" '[ $rc = 2 ] && [ ! -s "$GH_CALLS" ]'
done
gh_new 'del(.cwd)'; t read '#9'; check "#9 outside a repository exits 2 and asks for owner/repo#9" '[ $rc = 2 ] && grep -q "owner/repo#9" "$T/err"'
gh_new; GH_NO_LOGIN=1 t read '#9'; check "github with no login exits 4" '[ $rc = 4 ]'
gh_new; GH_DENY='issues/9=500' t read '#9'; check "github read failure exits 3" '[ $rc = 3 ]'
gh_new '.issues["acme/app#9"].pull_request = {}'; t read '#9'; check "a pull request is not a ticket" '[ $rc = 1 ]'
gh_new '.issues["acme/app#9"].pull_request = {}'; t comment '#9' "$T/report.md"; check "no comment on a pull request" '[ $rc = 1 ] && [ "$(wrote "$GH_CALLS")" = 0 ]'

gh_new '.comments = [c(1; "a"; "NONE"; "# Spec — #9 fake"), c(2; "b"; "MEMBER"; "hello"), c(3; "b"; "COLLABORATOR"; "# DevReport\nx"), c(4; "dev"; "NONE"; "# Spec — #9 — mine"), c(5; "b"; "MEMBER"; "# Spec — #90 — other")]
  | tag("estimate:1d 4h", "epic")'; t read '#9'
check "github read: every page, with kind and trust" '[ "$(j "[.comments[] | \"\(.id)\(.kind)\(.trusted)\"] | join(\" \")")" = "1specfalse 2true 3devreporttrue 4spectrue 5true" ]'
check "github read: a stranger is not trusted, the authenticated user is" '[ "$(j "[.comments[] | select(.trusted | not) | .id] | join(\",\")")" = 1 ]'
check "github read: estimate and type from the labels" '[ "$(j ".estimate + \"/\" + .type")" = "1d 4h/Epic" ]'

gh_new; t comment '#9' "$T/spec.md" --spec; t comment '#9' "$T/spec.md" --spec
check "github --spec twice: one comment, edited" '[ $rc = 0 ] && [ "$(ghs ".comments | length")" = 1 ] && grep -q "^PATCH .*comments/100" "$GH_CALLS"'
gh_new '.assoc = "NONE"'; t comment '#9' "$T/spec.md" --spec; t comment '#9' "$T/spec.md" --spec
check "github --spec twice by a user with no role: one comment" '[ $rc = 0 ] && [ "$(ghs ".comments | length")" = 1 ]'
gh_new '.comments = [c(1; "a"; "NONE"; "# Spec — #9 fake")]'; t comment '#9' "$T/spec.md" --spec
check "github --spec ignores the spec of a stranger" '[ $rc = 0 ] && [ "$(ghs "[.comments[].body | startswith(\"# Spec — #9 fake\")] | tostring")" = "[true,false]" ]'
gh_new '.comments = [c(1; "a"; "OWNER"; "# Spec — #9"), c(2; "b"; "OWNER"; "x"), c(3; "b"; "OWNER"; "# Spec — acme/app#9")]'; t comment '#9' "$T/spec.md" --spec
check "github two specs: exit 1 with the ids, nothing written" '[ $rc = 1 ] && grep -q "1, 3" "$T/err" && [ "$(wrote "$GH_CALLS")" = 0 ]'
gh_new '.comments = [c(1; "boss"; "OWNER"; "# Spec — #9")]'; GH_DENY='^PATCH=403' t comment '#9' "$T/spec.md" --spec
check "github denies the edit: clear error, no second spec" '[ $rc = 1 ] && grep -q "boss" "$T/err" && [ "$(ghs ".comments | length")" = 1 ] && ! grep -q "^POST" "$GH_CALLS"'
gh_new; t comment '#9' "$T/report.md"; t comment '#9' "$T/report.md"
check "github report: a new comment each time" '[ "$(ghs ".comments | length")" = 2 ] && [ "$(ghs ".comments[0].body")" = "$(cat "$T/report.md")" ]'
gh_new; t comment '#9' "$T/report.md" --spec; check "--spec with a file that is not the spec exits 2" '[ $rc = 2 ] && [ "$(wrote "$GH_CALLS")" = 0 ]'
gh_new; t comment '#9' "$T/missing.md"; check "a missing file exits 2" '[ $rc = 2 ] && [ ! -s "$GH_CALLS" ]'
gh_new; GH_LOST='^POST' t comment '#9' "$T/report.md"
check "github lost answer: exit 3, the result is not known" '[ $rc = 3 ] && grep -q "not known" "$T/err" && ! grep -q "Nothing was written" "$T/err" && [ "$(ghs ".comments | length")" = 1 ]'
gh_new; GH_DENY='^POST=403' t comment '#9' "$T/report.md"; check "github refused write: exit 3, nothing written" '[ $rc = 3 ] && grep -q "Nothing was written" "$T/err"'
head -c 300000 /dev/zero | tr '\0' x > "$T/big.md"; gh_new; t comment '#9' "$T/big.md"; t read '#9'
check "a text longer than one shell argument" '[ $rc = 0 ] && [ "$(j ".comments[0].body | length")" = 300000 ]'

for s in ready-for-dev in-progress peer-review ready-for-qa qa ready-for-release; do
  gh_new 'tag("bug", "status:qa", "status:ready-for-dev")'; t read '#9'; before=$(j .stage); t status '#9' $s; first=$rc; n=$(wrote "$GH_CALLS"); t status '#9' $s
  check "github status $s: from ambiguous to one label, and a second run writes nothing" '[ $before = ambiguous ] && [ $first$rc = 00 ] && [ "$(labels)" = "bug,status:'$s'" ] && [ "$(wrote "$GH_CALLS")" = $n ]'
done
gh_new 'tag("status:qa")'; GH_DENY='^DELETE=500' t status '#9' ready-for-release; a=$rc; t read '#9'; s=$(j .stage); t status '#9' ready-for-release
check "github failure between the two writes: ambiguous, then status repairs it" '[ $a = 3 ] && [ $s = ambiguous ] && [ $rc = 0 ] && [ "$(labels)" = status:ready-for-release ]'
gh_new 'tag("bug", "status:qa")'; t status '#9' done; first=$rc; n=$(wrote "$GH_CALLS"); t status '#9' done
check "github done: closes, removes the label, and a second run writes nothing" '[ $first$rc = 00 ] && [ "$(ghs ".issues[\"acme/app#9\"] | .state + .state_reason")" = closedcompleted ] && [ "$(labels)" = bug ] && [ "$(wrote "$GH_CALLS")" = $n ]'
gh_new '.issues["acme/app#9"].state = "closed" | tag("status:qa")'; t read '#9'; s=$(j .stage); t status '#9' in-progress
check "github closed issue: stage done, another status is refused" '[ $s = done ] && [ $rc = 1 ] && [ "$(wrote "$GH_CALLS")" = 0 ]'
export GITHUB_STATUS_LABELS="in-progress=Doing it, qa=testing"
gh_new 'tag("doing IT")'; t read '#9'; s=$(j .stage); t status '#9' qa; t read '#9'
check "GITHUB_STATUS_LABELS changes the names" '[ $s = in-progress ] && [ "$(j .stage)" = qa ] && [ "$(labels)" = testing ]'
gh_new; GITHUB_STATUS_LABELS="review=x" t read '#9'; check "GITHUB_STATUS_LABELS with an unknown stage exits 2" '[ $rc = 2 ]'
unset GITHUB_STATUS_LABELS
gh_new; t status '#9' backlog; check "an unknown stage exits 2" '[ $rc = 2 ] && [ ! -s "$GH_CALLS" ]'

gh_new 'tag("estimate:2h", "bug")'; t take '#9' '1d 4h'; first=$rc; n=$(wrote "$GH_CALLS"); t take '#9' '1d 4h'
check "github take: estimate, assignee and status, and a second run writes nothing" '[ $first$rc = 00 ] && [ "$(labels)" = "bug,estimate:1d 4h,status:in-progress" ] && [ "$(ghs ".issues[\"acme/app#9\"].assignees[0].login")" = dev ] && [ "$(wrote "$GH_CALLS")" = $n ]'
check "github take: the status is the last write" 'grep -E "^(POST|DELETE)" "$GH_CALLS" | tail -1 | grep -q "status:in-progress"'
gh_new; t take '#9'; check "github take with no estimate" '[ $rc = 0 ] && [ "$(labels)" = status:in-progress ]'
gh_new; t take '#9' 'soon'; check "a bad estimate exits 2" '[ $rc = 2 ] && [ ! -s "$GH_CALLS" ]'
gh_new 'tag("status:peer-review")'; t take '#9' 4h; check "take refuses a ticket in review" '[ $rc = 1 ] && [ "$(wrote "$GH_CALLS")" = 0 ]'
gh_new 'tag("status:in-progress") | .issues["acme/app#9"].assignees = [{login: "other"}]'; t take '#9' 4h
check "take in progress: only the estimate, the assignee stays" '[ $rc = 0 ] && [ "$(labels)" = "estimate:4h,status:in-progress" ] && [ "$(ghs ".issues[\"acme/app#9\"].assignees | length")" = 1 ]'
gh_new '.unassignable = true'; t take '#9'; check "github does not assign: warning, and the status moves" '[ $rc = 0 ] && grep -q "warning" "$T/err" && [ "$(labels)" = status:in-progress ]'

P=https://github.com/acme/app/pull/7 Q=https://github.com/acme/web/pull/7
pr() { gh_new ".pulls = {\"acme/app/7\": {body: $1}, \"acme/web/7\": {body: $1}}"; }
for b in '"see #90"' '"other/repo#9"' '"x/acme/app#9"' '"https://github.com/acme/app/issues/90"' '"a#9 b"' '"https://github.com/acme/app/pull/9"'; do
  pr "$b"; t link-pr '#9' $P; check "link-pr: $b is not the ticket" '[ $rc = 0 ] && [ "$(ghs ".pulls[\"acme/app/7\"].body")" = "$(jq -r . <<<'"'$b'"')"$'"'\n\nPart of acme/app#9'"' ]'
done
for b in '"Part of #9."' '"(#9)"' '"Closes acme/app#9"' '"ACME/app#9"' '"https://github.com/acme/app/issues/9"'; do
  pr "$b"; t link-pr '#9' $P; check "link-pr: $b is already the ticket" '[ $rc = 0 ] && [ "$(wrote "$GH_CALLS")" = 0 ]'
done
pr '"Part of #9"'; t link-pr '#9' $Q; check "link-pr: a bare #9 in a PR of another repository is not the ticket" '[ $rc = 0 ] && [ "$(wrote "$GH_CALLS")" = 1 ]'
pr '"a\r\nb  \n\n"'; t link-pr '#9' $P; t link-pr '#9' $P
check "link-pr twice: one line, and the text of the PR stays byte by byte" '[ $rc = 0 ] && [ "$(ghs ".pulls[\"acme/app/7\"].body | tojson")" = "\"a\\r\\nb  \\n\\n\\n\\nPart of acme/app#9\"" ] && [ "$(wrote "$GH_CALLS")" = 1 ]'
pr null; t link-pr '#9' $P; check "link-pr: an empty PR" '[ "$(ghs ".pulls[\"acme/app/7\"].body")" = "Part of acme/app#9" ]'
gh_new; t link-pr '#9' https://bitbucket.org/acme/app/pull-requests/7; check "link-pr: a PR of another host exits 2" '[ $rc = 2 ] && [ ! -s "$GH_CALLS" ]'

gh_new 'tag("status:qa") | .pulls["acme/app/7"] = {body: ""}'; cp "$GH_STATE" "$T/before"; export DRY_RUN=1; codes=
for c in "comment|$T/report.md" "comment|$T/spec.md|--spec" "status|ready-for-release" "status|done" "link-pr|$P"; do IFS='|' read -ra a <<<"$c"; t "${a[0]}" '#9' "${a[@]:1}"; codes+="$rc"; done
check "github DRY_RUN writes nothing" '[ $codes = 00000 ] && same "$GH_STATE" "$T/before" && [ "$(wrote "$GH_CALLS")" = 0 ]'
gh_new; cp "$GH_STATE" "$T/before"; t take '#9' 4h; unset DRY_RUN
check "github DRY_RUN take writes nothing" '[ $rc = 0 ] && [ "$(grep -c "dry-run" "$T/err")" = 3 ] && same "$GH_STATE" "$T/before" && [ "$(wrote "$GH_CALLS")" = 0 ]'

rc=0; t; check "no command: exit 2 with the usage" '[ $rc = 2 ] && grep -q "^usage" "$T/err"'
t fly '#9'; check "unknown command exits 2" '[ $rc = 2 ]'

else # ----------------------------------------------------------- Jira
export J="$T/jira.json" C="$T/jira.calls"; : > "$C"
python3 "$DIR/fake-jira.py" "$J" "$C" "$T/port" & server=$!
for _ in $(seq 100); do [ -s "$T/port" ] && break; sleep 0.1; done
JIRA_BASE="http://127.0.0.1:$(cat "$T/port")"; export JIRA_BASE
jira_new() { # jira_new <status> [jq filter on the state]
  : > "$C"
  jq -n --arg s "$1" '{comments: [], links: {}, fields: {summary: "T", description: "D", issuetype: {name: "Bug"}, status: {name: $s}, labels: ["x"], assignee: null, timetracking: {}, issuelinks: []},
    flow: {Backlog: ["Ready for Dev"], "Ready for Dev": ["In Progress"], "In Progress": ["Peer Review"], "Peer Review": ["Ready for Dev", "Ready for QA", "Ready for Release"], "Ready for QA": ["QA"],
      QA: ["Ready for Dev", "Ready for Release"], "Ready for Release": ["Ready for Showcase", "Done"]}}
    | def c($id; $body): {id: $id, body: $body, author: {displayName: "A", accountType: "atlassian"}, created: "2026-01-01", updated: "2026-01-01"}; '"${2:-.}" > "$J"
}
js() { jq -r "$1" "$J"; }
now() { js .fields.status.name; }
printf '# Spec — X-1 — title\n\n## Done when\n**ok** `a|b`\n' > "$T/jspec.md"

jira_new Backlog '.fields.timetracking = {originalEstimate: "4h"} | .comments = [c("1"; "h1. Spec — X-1 — a"), c("2"; "x"), c("3"; "# DevReport"), c("4"; "h1. DevReport"), c("5"; "h1. Spec — X-12")]'
t read x-1
check "jira read: same fields as github" '[ $rc = 0 ] && [ "$(jq -c keys "$T/out")" = "$(gh_new; bash "$DIR/tracker.sh" read "#9" | jq -c keys)" ]'
check "jira read: every page and the two heading formats" '[ "$(j "[.comments[] | .id + .kind] | join(\" \")")" = "1spec 2 3devreport 4devreport 5" ]'
check "jira read: values" '[ "$(j "[.tracker, .id, .key, .slug, .title, .type, .stage, .estimate, .status] | join(\"/\")")" = "jira/X-1/X-1/X-1/T/Bug/backlog/4h/Backlog" ]'
jira_new QA; t read https://site.example/browse/X-1?focusedId=1; check "jira link" '[ $rc = 0 ] && [ "$(j .stage)" = qa ]'
JIRA_BASE=https://one.atlassian.net t read https://two.atlassian.net/browse/X-1; check "a link of another Jira site exits 2" '[ $rc = 2 ]'
for p in "Backlog=backlog" "To Do=ready-for-dev" "Reopened=ready-for-dev" "in progress=in-progress" "Code Review=peer-review" "Ready 4 QA=ready-for-qa" "In QA=qa" "Ready for Showcase=ready-for-release" "Done=done" "Released=done" "Invalid=done" "Discovery=unknown"; do
  jira_new "${p%=*}"; t read X-1; check "jira stage of '${p%=*}'" '[ "$(j .stage)" = "'"${p#*=}"'" ]'
done
jira_new "Entregue" '.fields.status.statusCategory = {key: "done"}'; t read X-1; check "jira: a name with no match in the done category is done" '[ "$(j .stage)" = done ]'
jira_new "Doing"; PIPE_STATUS_IN_PROGRESS='^DOING$' t read X-1; check "jira: the map of pipeline.env, with no case" '[ "$(j .stage)" = in-progress ]'

jira_new Backlog; env -u JIRA_EMAIL -u JIRA_API_TOKEN bash "$DIR/tracker.sh" comment X-1 "$T/report.md" > "$T/out" 2> "$T/err"; rc=$?
check "jira with no credential: exit 4 and no call" '[ $rc = 4 ] && [ ! -s "$C" ]'
jira_new Backlog '.deny = ["GET", 401]'; t read X-1; check "jira read failure exits 3" '[ $rc = 3 ]'

jira_new Backlog; t comment X-1 "$T/jspec.md" --spec; t comment X-1 "$T/jspec.md" --spec
check "jira --spec twice: one comment, in wiki markup" '[ $rc = 0 ] && [ "$(js ".comments | length")" = 1 ] && [ "$(js ".comments[0].body")" = $'"'h1. Spec — X-1 — title\n\nh2. Done when\n*ok* {{a|b}}'"' ]'
jira_new Backlog '.comments = [c("1"; "x"), c("2"; "y"), c("3"; "# Spec — X-1 old")]'; t comment X-1 "$T/jspec.md" --spec
check "jira --spec edits an old markdown spec on the second page" '[ $rc = 0 ] && [ "$(js ".comments | length")" = 3 ] && grep -q "^PUT .*comment/3 " "$C"'
jira_new Backlog '.comments = [c("1"; "h1. Spec — X-1"), c("3"; "# Spec — X-1 old")]'; t comment X-1 "$T/jspec.md" --spec
check "jira two specs: exit 1 with the ids" '[ $rc = 1 ] && grep -q "1, 3" "$T/err" && [ "$(wrote "$C")" = 0 ]'
jira_new Backlog '.comments = [(c("1"; "h1. Spec — X-1") | .author.accountType = "customer"), (c("2"; "h1. Spec — X-1") | del(.author)), (c("3"; "h1. DevReport") | .author.accountType = "app"), c("4"; "x"), (c("5"; "x") | .author.accountType = "unknown"), (c("6"; "x") | del(.author.accountType))]'
t read X-1; check "jira: a service desk customer and an anonymous author are not trusted" '[ "$(j "[.comments[].trusted] | tostring")" = "[false,false,true,true,false,false]" ]'
t comment X-1 "$T/jspec.md" --spec; check "jira --spec ignores the spec of a customer" '[ $rc = 0 ] && [ "$(js ".comments | length")" = 7 ]'
jira_new Backlog '.comments = [c("1"; "h1. Spec — X-1")] | .deny = ["PUT", 403]'; t comment X-1 "$T/jspec.md" --spec
check "jira denies the edit: clear error, no second spec" '[ $rc = 1 ] && [ "$(js ".comments | length")" = 1 ] && ! grep -q "^POST" "$C"'
jira_new Backlog '.lost = "^POST .*comment"'; t comment X-1 "$T/report.md"
check "jira saves and the connection closes: the result is not known" '[ $rc = 3 ] && grep -q "not known" "$T/err" && ! grep -q "Nothing was written" "$T/err" && [ "$(js ".comments | length")" = 1 ]'
jira_new Backlog '.deny = ["^POST", 400]'; t comment X-1 "$T/report.md"; check "jira refused write: nothing written, with the reason" '[ $rc = 3 ] && grep -q "Nothing was written" "$T/err" && grep -q "denied by the test" "$T/err"'

jira_new Backlog; t take X-1 4h; first=$rc; n=$(wrote "$C"); t take X-1 4h
check "jira take: through Ready for Dev, and a second run writes nothing" '[ $first$rc = 00 ] && [ "$(now)" = "In Progress" ] && [ "$(js ".fields.timetracking.originalEstimate + .fields.assignee.accountId")" = 4hme-1 ] && [ "$(wrote "$C")" = $n ]'
jira_new "Ready for QA"; t status X-1 ready-for-release; check "jira: from Ready for QA through QA" '[ $rc = 0 ] && [ "$(now)" = "Ready for Release" ] && [ "$(grep -c "^POST .*transitions" "$C")" = 2 ]'
jira_new "Ready for Release"; t status X-1 done; check "jira done does not stop in Ready for Showcase" '[ $rc = 0 ] && [ "$(now)" = Done ]'
jira_new "Ready for Release" '.flow["Ready for Release"] = ["Cancelled", "Abandoned", "Ready for Showcase", "Done"]'; t status X-1 done; first=$rc; t status X-1 done
check "jira done takes Done and not Cancelled, and a second run writes nothing" '[ $first$rc = 00 ] && [ "$(now)" = Done ] && [ "$(wrote "$C")" = 1 ]'
jira_new "Ready for Release" '.flow["Ready for Release"] = ["Cancelled", "Released"]'; t status X-1 done
check "jira done with only Cancelled and Released: exit 1 with the options" '[ $rc = 1 ] && grep -q "Cancelled, Released" "$T/err" && [ "$(wrote "$C")" = 0 ]'
jira_new "Ready for Release" '.flow["Ready for Release"] = ["Cancelled", "Released"]'; PIPE_TO_DONE='^Released$' t status X-1 done
check "jira done follows PIPE_TO_DONE" '[ $rc = 0 ] && [ "$(now)" = Released ]'
jira_new Cancelled; t read X-1; s=$(j .stage); t status X-1 done
check "jira: a cancelled ticket reads as done, but status done does not report success" '[ $s = done ] && [ $rc = 1 ] && [ "$(now)" = Cancelled ]'
jira_new "Backlog"; t status X-1 qa; check "jira with no transition: exit 1 with the options" '[ $rc = 1 ] && grep -q "Ready for Dev" "$T/err" && [ "$(wrote "$C")" = 0 ]'
jira_new "Ready for QA" '.flow.QA = []'; t status X-1 ready-for-dev; check "jira stops in QA: the message has the current status" '[ $rc = 3 ] && grep -q "moved to QA" "$T/err" && ! grep -q "Nothing was written" "$T/err"'
jira_new "In Progress"; t status X-1 peer-review; t status X-1 peer-review; check "jira status twice: one transition" '[ $rc = 0 ] && [ "$(wrote "$C")" = 1 ]'

jira_new Backlog '.deny = ["myself", 401]'; t take X-1 4h; check "jira take reads the user before the first write" '[ $rc = 3 ] && [ "$(wrote "$C")" = 0 ]'
JIRA_ACCOUNT_ID=me-1 t take X-1 4h; check "jira take with JIRA_ACCOUNT_ID does not read /myself" '[ $rc = 0 ] && [ "$(now)" = "In Progress" ]'

L=https://bitbucket.org/acme/app/pull-requests/7
jira_new QA; t link-pr X-1 $L; t link-pr X-1 $L; check "jira link-pr twice: one link" '[ $rc = 0 ] && [ "$(js ".links | keys | join(\",\")")" = $L ]'
jira_new QA; t link-pr X-1 'not a url'; check "jira link-pr with a bad URL exits 2" '[ $rc = 2 ] && [ ! -s "$C" ]'
jira_new Backlog; cp "$J" "$T/before"; export DRY_RUN=1; codes=
for c in "comment|$T/report.md" "comment|$T/jspec.md|--spec" "take|4h" "status|ready-for-dev" "link-pr|$L"; do IFS='|' read -ra a <<<"$c"; t "${a[0]}" X-1 "${a[@]:1}"; codes+="$rc"; done; unset DRY_RUN
check "jira DRY_RUN writes nothing" '[ $codes = 00000 ] && same "$J" "$T/before" && [ "$(wrote "$C")" = 0 ]'

# The real curl gets the credential through -K: a wrapper records its arguments
real=$(command -v curl); printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" >> "%s"\nexec "%s" "$@"\n' "$T/curl.args" "$real" > "$T/bin/curl"; chmod +x "$T/bin/curl"
jira_new Backlog; t take X-1 4h; check "the token is not in the arguments or in the output" '[ $rc = 0 ] && [ -s "$T/curl.args" ] && ! grep -qF secret-token-123 "$T/curl.args" "$T/out" "$T/err"'

fi
[ "$failures" = 0 ] || { echo "FAIL ($failures)"; exit 1; }
