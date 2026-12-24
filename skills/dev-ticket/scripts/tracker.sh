#!/usr/bin/env bash
# Ticket client of the pipeline stations: one interface, two trackers. The format of <ref> selects the tracker:
#   Jira    PROJ-123 or https://<site>/browse/PROJ-123           (REST, through qa-core/scripts/jira.sh)
#   GitHub  #9 (repository of the current folder), owner/repo#9 or https://github.com/owner/repo/issues/9   (gh, logged in)
# Contract, exit codes and the MCP table: ../references/tracker.md. Status map: pipeline.env. DRY_RUN=1 writes nothing.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
QA_CORE="$DIR/../../qa-core/scripts"
. "$QA_CORE/jira.sh"
TMP=$(mktemp -d); trap 'rm -rf "${TMP:?}"' EXIT
STAGES="ready-for-dev in-progress peer-review ready-for-qa qa ready-for-release"
ISSUE="$TMP/issue" COMMENTS="$TMP/comments" WRITTEN=

die() { local code=$1; shift; echo "tracker: $*" >&2; exit "$code"; }
usage() {
  cat >&2 <<USAGE
usage: tracker.sh read    <ref>
       tracker.sh take    <ref> [estimate]          (30m, 4h, 1d 4h)
       tracker.sh comment <ref> <file.md> [--spec]  (--spec: edits the spec comment, or creates it)
       tracker.sh status  <ref> <$(tr ' ' '|' <<<"$STAGES")|done>
       tracker.sh link-pr <ref> <pull request URL>
USAGE
  exit 2
}

# ---- calls: the output goes to $TMP/out ---------------------------------------
call() { "$@" > "$TMP/out" 2> "$TMP/err"; }
reason() { { cat "$TMP/err"; jq -r '(.errorMessages // [])[], (.errors // {} | tostring | select(. != "{}"))' "$TMP/out"; } 2> /dev/null | tr '\n' ' ' | cut -c1-400; }
http() { grep -oE '(HTTP |returned error: )[0-9]{3}' "$TMP/err" | grep -oE '[0-9]{3}' | tail -1; }
get() { # get <what> <command...>
  local what=$1 code; shift
  call "$@"; code=$?
  [ "$code" = 0 ] && return 0
  [ "$TRACKER$code" = github4 ] && die 4 "gh is not logged in: run gh auth login"
  die 3 "could not read $what: $(reason)"
}
# 0 = the tracker refused the last call, so it wrote nothing. Otherwise (timeout, closed connection, 5xx) nobody knows.
refused() { local h; h=$(http); [[ "$h" == 4?? && "$h" != 408 ]] || grep -qE 'curl: \((6|7)\)' "$TMP/err"; }
failed() { # failed <what>
  local before="Nothing was written."
  [ -z "$WRITTEN" ] || before="Written before the failure: $WRITTEN."
  if refused; then die 3 "$ID: could not $1: $(reason)$before"; fi
  die 3 "$ID: the result of this write is not known: $1: $(reason)${WRITTEN:+$before }Read the ticket before you try again."
}
put() { # put <what> <command...>
  local what=$1; shift
  call "$@" || failed "$what"
  cat "$TMP/err" >&2   # the [dry-run] lines
  WRITTEN+="${WRITTEN:+, }$what"
}

# ---- status map ---------------------------------------------------------------
jira_stage() { # jira_stage <status name> [status category]
  shopt -s nocasematch
  if [[ "$1" =~ $PIPE_STATUS_READY_FOR_QA ]]; then echo ready-for-qa
  elif [[ "$1" =~ $PIPE_STATUS_QA ]]; then echo qa
  elif [[ "$1" =~ $PIPE_TO_SHIP ]]; then echo ready-for-release
  elif [[ "$1" =~ $PIPE_TO_DEV ]]; then echo ready-for-dev
  elif [[ "$1" =~ $PIPE_STATUS_IN_PROGRESS ]]; then echo in-progress
  elif [[ "$1" =~ $PIPE_STATUS_PEER_REVIEW ]]; then echo peer-review
  elif [[ "$1" =~ $PIPE_STATUS_BACKLOG ]]; then echo backlog
  elif [[ "$1" =~ $PIPE_TO_DONE || "$1" =~ $PIPE_STATUS_CLOSED || "${2:-}" = "done" ]]; then echo "done"
  else echo unknown; fi
  shopt -u nocasematch
}
# jira_is <stage> <status name>: a status that a move to <stage> can end in. Cancelled reads as done, but only a name in
# PIPE_TO_DONE is a target of done. The match starts at a word, so "Abandoned" does not match "done".
jira_is() (
  shopt -s nocasematch
  [ "$(jira_stage "$2")" = "$1" ] && { [ "$1" != "done" ] || [[ "$2" =~ (^|[^[:alnum:]])($PIPE_TO_DONE) ]]; }
)
github_map() { # {"<stage>": "<label>"} from the defaults and GITHUB_STATUS_LABELS
  jq -cn --arg s "$STAGES" --arg o "${GITHUB_STATUS_LABELS:-}" '($s / " " | map({key: ., value: "status:\(.)"}) | from_entries) as $d
    | reduce ($o | split(",")[] | select(test("\\S"))) as $p ($d; ($p | capture("^\\s*(?<k>[^=]*?)\\s*=\\s*(?<v>.*?\\S)\\s*$") // error("bad pair")) as $m
      | if has($m.k) then .[$m.k] = $m.v else error("unknown stage") end)' 2> /dev/null ||
    die 2 "GITHUB_STATUS_LABELS is not a list of <stage>=<label>, with the stages: $STAGES"
}

# ---- reference ----------------------------------------------------------------
parse() {
  local ref=$1 re_gh='^([A-Za-z0-9._-]+/[A-Za-z0-9._-]+)?#([0-9]+)$' re_url='^https://github\.com/([^/]+/[^/]+)/issues/([0-9]+)([?#].*)?$'
  local re_jira='^([A-Za-z][A-Za-z0-9_]*-[0-9]+)$' re_browse='^https?://([^/]+)/browse/([A-Za-z][A-Za-z0-9_]*-[0-9]+)([/?#].*)?$' base
  [[ "$ref" != *$'\n'* ]] || die 2 "not a ticket: $ref"
  if [[ "$ref" =~ $re_jira ]]; then TRACKER=jira KEY=${BASH_REMATCH[1]^^}
  elif [[ "$ref" =~ $re_browse ]]; then
    TRACKER=jira KEY=${BASH_REMATCH[2]^^} base=${JIRA_BASE#*://}; base=${base%%/*}
    if [[ "${BASH_REMATCH[1]}" == *.atlassian.net && "$base" == *.atlassian.net && "${BASH_REMATCH[1]}" != "$base" ]]; then
      die 2 "$ref is not in JIRA_BASE ($JIRA_BASE)"; fi
  elif [[ "$ref" =~ $re_url || "$ref" =~ $re_gh ]]; then TRACKER=github REPO=${BASH_REMATCH[1]} NUM=${BASH_REMATCH[2]}
  else die 2 "not a ticket: '$ref'. Use PROJ-123, #9, owner/repo#9 or the link of the ticket"; fi
}
connect() { # after the arguments are checked: the credential and the full id
  if [ "$TRACKER" = jira ]; then ID=$KEY; (_jira_cred) || exit 4; return; fi
  MAP=$(github_map) || exit 2
  if [ -z "$REPO" ]; then
    call gh api 'repos/{owner}/{repo}' || {
      if grep -qE 'git repository|git remote|GitHub host' "$TMP/err"; then die 2 "#$NUM needs a clone of its repository: use owner/repo#$NUM"; fi
      get "the repository of the current folder" gh api 'repos/{owner}/{repo}'; }
    REPO=$(jq -r .full_name "$TMP/out")
  fi
  KEY="#$NUM" ID="$REPO#$NUM" API="repos/$REPO/issues/$NUM"
}

# ---- read ---------------------------------------------------------------------
load() { # the issue, normalized, in $ISSUE
  if [ "$TRACKER" = jira ]; then
    get "$ID" _jira GET "/rest/api/2/issue/$KEY?fields=summary,description,issuetype,status,labels,assignee,timetracking,issuelinks"
    local stage; stage=$(jira_stage "$(jq -r '.fields.status.name // ""' "$TMP/out")" "$(jq -r '.fields.status.statusCategory.key // ""' "$TMP/out")")
    jq --arg stage "$stage" --arg base "$JIRA_BASE" '.key as $k | .fields | {tracker: "jira", id: $k, key: $k, slug: $k, url: "\($base)/browse/\($k)", title: .summary,
      body: (.description // ""), type: (.issuetype.name // ""), status: (.status.name // ""), stage: $stage, estimate: (.timetracking.originalEstimate // ""),
      labels: (.labels // []), assignees: [.assignee // empty | .accountId],
      links: [.issuelinks[]? | if .outwardIssue then "\(.type.outward) \(.outwardIssue.key)" else "\(.type.inward) \(.inwardIssue.key)" end]}' "$TMP/out" > "$ISSUE" || die 3 "unreadable answer for $ID"
    return
  fi
  get "$ID" gh api "$API"
  jq -e .pull_request "$TMP/out" > /dev/null && die 1 "$ID is a pull request, not a ticket"
  jq --argjson map "$MAP" --arg id "$ID" --arg slug "$NUM" '[.labels[].name] as $l
    | [$map | to_entries[] | select(.value as $v | $l | any(ascii_downcase == ($v | ascii_downcase)))] as $s
    | {tracker: "github", id: $id, key: "#\($slug)", slug: $slug, url: .html_url, title, body: (.body // ""),
      type: (.type.name? // ([$l[] | ascii_downcase | select(. == "epic" or . == "bug")] | first // "" | if . == "" then . else (.[:1] | ascii_upcase) + .[1:] end)),
      status: (if .state == "closed" then "closed" else [$s[].value] | join(", ") end),
      stage: (if .state == "closed" then "done" elif $s == [] then "backlog" elif ($s | length) > 1 then "ambiguous" else $s[0].key end),
      estimate: ([$l[] | select(startswith("estimate:"))] | first // "" | ltrimstr("estimate:")), labels: $l, assignees: [.assignees[].login], links: []}' "$TMP/out" > "$ISSUE" ||
    die 3 "unreadable answer for $ID"
}
field() { jq -r ".$1" "$ISSUE"; }
me() {
  if [ "$TRACKER" = jira ]; then get "the user of the credential" jira_me; cat "$TMP/out"
  else get "the authenticated user" gh api user; jq -r .login "$TMP/out"; fi
}
# The heading "Spec — <key>" or "DevReport", in markdown or wiki markup. The key ends there: #9 is not #90.
spec_re() {
  local k="${KEY}"; [ "$TRACKER" = github ] && k="(${REPO//./\\.})?#$NUM"
  echo "^\\s*(#|h1\\.)\\s*\\**Spec\\s*[—–-]+\\s*\\[?$k([^0-9]|\$)"
}
load_comments() { # every comment, normalized, in $COMMENTS
  local me=''
  if [ "$TRACKER" = jira ]; then get "the comments of $ID" jira_comments "$KEY"
  else me=$(me) || exit $?; get "the comments of $ID" gh api --paginate "$API/comments?per_page=100"; fi
  jq -s --arg t "$TRACKER" --arg me "$me" --arg spec "$(spec_re)" '[.[][] | {id: (.id | tostring), author: (.user.login // .author.displayName // ""),
    trusted: (if $t == "jira" then (.author.accountType | IN("atlassian", "app")) else .user.login == $me or (.author_association | IN("OWNER", "MEMBER", "COLLABORATOR")) end),
    created: (.created_at // .created), updated: (.updated_at // .updated), body: (.body // "")}
    | .kind = (if .body | test($spec; "i") then "spec" elif .body | test("^\\s*(#|h1\\.)\\s*\\**DevReport") then "devreport" else "" end)]' "$TMP/out" > "$COMMENTS" ||
    die 3 "unreadable comments for $ID"
}

# ---- writes -------------------------------------------------------------------
gh_put() { # gh_put <what> <method> <path> <jq filter for the body> [jq args]
  local what=$1 method=$2 path=$3 filter=$4; shift 4
  if [ "${DRY_RUN:-0}" = 1 ]; then echo "[dry-run] would $what on $ID" >&2; return 0; fi
  jq -n "$@" "$filter" > "$TMP/body" || die 3 "could not build the request: $what"
  put "$what" gh api -X "$method" "$path" --input "$TMP/body"
}
gh_unlabel() { # gh_unlabel <label>: a label that is already gone is fine
  if [ "${DRY_RUN:-0}" = 1 ]; then echo "[dry-run] would remove the label $1 from $ID" >&2; return 0; fi
  call gh api -X DELETE "$API/labels/$(jq -rn --arg l "$1" '$l | @uri')" || grep -q 'Label does not exist' "$TMP/err" || failed "remove the label $1"
  WRITTEN+="${WRITTEN:+, }remove the label $1"
}
# gh_swap <new label, or empty> <jq condition on the labels of the group>: adds the new one before it removes the others
gh_swap() {
  local new=$1 old l
  jq -e --arg n "$new" '$n == "" or any(.labels[]; ascii_downcase == ($n | ascii_downcase))' "$ISSUE" > /dev/null ||
    gh_put "add the label $new" POST "$API/labels" '{labels: [$n]}' --arg n "$new"
  mapfile -t old < <(jq -r --arg n "$new" --argjson map "$MAP" ".labels[] | select($2) | select(ascii_downcase != (\$n | ascii_downcase))" "$ISSUE")
  for l in "${old[@]}"; do gh_unlabel "$l"; done
}

set_status() { # set_status <stage>
  local stage=$1 now; now=$(field stage)
  if [ "$TRACKER" = jira ]; then jira_is "$stage" "$(field status)" || jira_walk "$now" "$stage"; return; fi
  local group='ascii_downcase as $x | $map | any(.[]; ascii_downcase == $x)'
  if [ "$stage" = "done" ]; then
    [ "$now" = "done" ] || gh_put "close the issue" PATCH "$API" '{state: "closed", state_reason: "completed"}'
    gh_swap "" "$group"; return
  fi
  [ "$now" != "done" ] || die 1 "$ID is closed: reopen it before you change the status. Nothing was written."
  gh_swap "$(jq -r --arg s "$stage" '.[$s]' <<<"$MAP")" "$group"
}
jira_step() { # jira_step <stage>: the first transition whose target is that stage. Exit 1: there is none.
  local id name
  get "the transitions of $ID" _jira GET "/rest/api/2/issue/$KEY/transitions"
  OPTIONS=$(jq -r '[.transitions[].to.name] | join(", ")' "$TMP/out")
  while IFS=$'\t' read -r id name; do
    jira_is "$1" "$name" || continue
    if _dry "would move $ID to $name"; then return 0; fi
    put "moved to $name" _do_transition "$KEY" "$id"; return 0
  done < <(jq -r '.transitions[] | [.id, .to.name] | @tsv' "$TMP/out")
  return 1
}
jira_walk() { # Ready for QA always leaves through QA. The path to In Progress can go through Ready for Dev.
  local stage=$2
  if [ "$1" = ready-for-qa ] && [ "$stage" != qa ]; then jira_step qa || no_path qa; [ "${DRY_RUN:-0}" = 1 ] && return 0; fi
  jira_step "$stage" && return 0
  if [ "$stage" = in-progress ] && [ "$1" != ready-for-dev ] && jira_step ready-for-dev; then
    [ "${DRY_RUN:-0}" = 1 ] && return 0
    jira_step "$stage" && return 0
  fi
  no_path "$stage"
}
no_path() {
  [ -z "$WRITTEN" ] || die 3 "$ID: no transition to $1. Written before: $WRITTEN. Transitions now: ${OPTIONS:-none}"
  die 1 "$ID: no transition to $1. Nothing was written. Transitions now: ${OPTIONS:-none}"
}

take() { # the status is the last write: after a failure, the same command completes the work
  local estimate=$1 now who=''; now=$(field stage)
  case "$now" in backlog|ready-for-dev|in-progress|unknown) ;; *) die 1 "$ID is in '$now': take only starts a ticket. Nothing was written." ;; esac
  if [ "$now" != in-progress ] || [ "$(field 'assignees | length')" = 0 ]; then who=$(me) || exit $?; fi
  if [ -n "$estimate" ] && [ "$(field estimate)" != "$estimate" ]; then
    if [ "$TRACKER" = jira ]; then put "save the estimate" jira_estimate "$KEY" "$estimate"
    else gh_swap "estimate:$estimate" 'startswith("estimate:")'; fi
  fi
  if [ -n "$who" ] && ! jq -e --arg w "$who" '.assignees | index($w)' "$ISSUE" > /dev/null; then
    if [ "$TRACKER" = jira ]; then put "assign the ticket" jira_assign "$KEY" "$who"
    else
      gh_put "assign the ticket" POST "$API/assignees" '{assignees: [$w]}' --arg w "$who"
      [ "${DRY_RUN:-0}" = 1 ] || jq -e --arg w "$who" 'any(.assignees[]; .login == $w)' "$TMP/out" > /dev/null ||
        echo "tracker: warning: GitHub did not assign $ID to $who (no write access)" >&2
    fi
  fi
  set_status in-progress
}

comment() { # comment <file> <spec: 0|1>
  local file=$1 id='' ids author
  if [ "$TRACKER" = jira ]; then jq -Rsr -f "$QA_CORE/md2wiki.jq" "$1" > "$TMP/wiki" || die 2 "could not convert $1"; file="$TMP/wiki"; fi
  if [ "$2" = 1 ]; then
    load_comments
    ids=$(jq -r '[.[] | select(.kind == "spec" and .trusted) | .id] | join(", ")' "$COMMENTS")
    case "$ids" in *,*) die 1 "$ID has more than one spec comment ($ids): keep one. Nothing was written." ;; esac
    id=$ids
  fi
  if [ -z "$id" ]; then
    if [ "$TRACKER" = jira ]; then put "create the comment" jira_comment "$KEY" "$file"
    else gh_put "create the comment" POST "$API/comments" '{body: $b}' --rawfile b "$file"; fi
    [ "${DRY_RUN:-0}" = 1 ] || echo "created comment $(jq -r .id "$TMP/out") on $ID"
    return
  fi
  author=$(jq -r --arg i "$id" '.[] | select(.id == $i) | .author' "$COMMENTS")
  if [ "${DRY_RUN:-0}" = 1 ]; then echo "[dry-run] would edit comment $id of $ID" >&2; return; fi
  jq -n --rawfile b "$file" '{body: $b}' > "$TMP/body"
  if [ "$TRACKER" = jira ]; then call jira_comment_edit "$KEY" "$id" "$file"
  else call gh api -X PATCH "repos/$REPO/issues/comments/$id" --input "$TMP/body"; fi || {
    case "$(http)" in 401|403|404) die 1 "$ID: the tracker does not let you edit the spec, comment $id of $author. Nothing was written, and there is no second spec. Ask $author or a maintainer to edit it." ;; esac
    failed "edit comment $id"; }
  echo "edited comment $id on $ID"
}

link_pr() { # link_pr <url>
  if [ "$TRACKER" = jira ]; then put "link the pull request" jira_link "$KEY" "$1"; return; fi
  local re='^https://github\.com/([^/]+/[^/]+)/pull/([0-9]+)' pr api
  [[ "$1" =~ $re ]]; pr=${BASH_REMATCH[1]} api="repos/${BASH_REMATCH[1]}/pulls/${BASH_REMATCH[2]}"
  get "$1" gh api "$api"; cp "$TMP/out" "$TMP/pr"
  # An exact reference: owner/repo#9, the link, or #9 when the PR is in the repository of the issue
  if jq -e --arg r "$REPO" --arg n "$NUM" --arg pr "$pr" '($r | gsub("\\."; "\\.")) as $q | (.body // "")
      | test("(^|[^\\w./#-])(" + $q + (if ($r | ascii_downcase) == ($pr | ascii_downcase) then "|" else "" end) + ")#" + $n + "(?!\\w)"; "i")
        or test("https://github\\.com/" + $q + "/issues/" + $n + "(?!\\w)"; "i")' "$TMP/pr" > /dev/null; then
    echo "$1 already refers to $ID"; return; fi
  gh_put "add 'Part of $ID' to $1" PATCH "$api" '{body: (($p[0].body // "") | if . == "" then . else . + "\n\n" end + "Part of \($i)")}' --slurpfile p "$TMP/pr" --arg i "$ID"
}

# ---- commands -----------------------------------------------------------------
[ $# -ge 2 ] || usage
cmd=$1 REPO='' NUM='' KEY='' ID='' OPTIONS=''; parse "$2"; shift 2
case "$cmd" in
  read) [ $# = 0 ] || usage
    connect; load; load_comments
    jq --slurpfile c "$COMMENTS" '. + {comments: $c[0]}' "$ISSUE" ;;
  take) [ $# -le 1 ] || usage
    [[ "${1:-1h}" =~ ^[0-9]+[wdhm](\ [0-9]+[wdhm])*$ ]] || die 2 "bad estimate '$1': use 30m, 4h or 1d 4h"
    connect; load; take "${1:-}" ;;
  comment) [ $# = 1 ] || { [ $# = 2 ] && [ "$2" = --spec ]; } || usage
    [ -s "$1" ] || die 2 "no text in $1"
    connect
    if [ $# = 2 ]; then
      jq -Rse --arg s "$(spec_re)" 'test($s; "i")' "$1" > /dev/null || die 2 "$1 does not start with '# Spec — $KEY'"
      load; comment "$1" 1
    else load; comment "$1" 0; fi ;;
  status) [ $# = 1 ] || usage
    case " $STAGES done " in *" $1 "*) ;; *) usage ;; esac
    connect; load; set_status "$1" ;;
  link-pr) [ $# = 1 ] || usage
    if [ "$TRACKER" = jira ]; then [[ "$1" =~ ^https?://[^[:space:]]+$ ]] || die 2 "not a URL: $1"
    else [[ "$1" =~ ^https://github\.com/[^/]+/[^/]+/pull/[0-9]+([/?#].*)?$ ]] || die 2 "a GitHub issue links only to a GitHub pull request, not to $1"; fi
    connect; load; link_pr "$1" ;;
  *) usage ;;
esac
