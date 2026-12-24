# shellcheck shell=bash
# Jira REST helpers for the qa-core scripts. Usage: source jira.sh
# Settings come from the environment or ~/.config/agentic-dev-pipeline/pipeline.env (PIPELINE_CONFIG overrides the path).
# Credentials: JIRA_EMAIL and JIRA_API_TOKEN (environment or $JIRA_CREDENTIALS_FILE). The token reaches curl through -K and
# never shows up in arguments or output.
# DRY_RUN=1: nothing is written; every write becomes a "[dry-run] ..." line on stderr.
_pipe_cfg="${PIPELINE_CONFIG:-$HOME/.config/agentic-dev-pipeline/pipeline.env}"
# shellcheck disable=SC1090
[ -f "$_pipe_cfg" ] && . "$_pipe_cfg"
JIRA_BASE="${JIRA_BASE:-}"
JIRA_QA_FIELD="${JIRA_QA_FIELD:-}"
PIPE_STATUS_READY_FOR_QA="${PIPE_STATUS_READY_FOR_QA:-^(ready ?(4|for|to) ?qa)$}"
PIPE_STATUS_QA="${PIPE_STATUS_QA:-^(qa|in qa|testing)$}"
PIPE_TO_DEV="${PIPE_TO_DEV:-ready ?(4|for|to) ?dev|to ?do|reopened}"
PIPE_TO_SHIP="${PIPE_TO_SHIP:-ready ?(4|for|to) ?(ship|showcase|release|merge)}"
PIPE_TO_DONE="${PIPE_TO_DONE:-done|shipped|showcase}"
PIPE_STATUS_BACKLOG="${PIPE_STATUS_BACKLOG:-^(backlog|open|new)$}"
PIPE_STATUS_IN_PROGRESS="${PIPE_STATUS_IN_PROGRESS:-^(in progress|in development|doing)$}"
PIPE_STATUS_PEER_REVIEW="${PIPE_STATUS_PEER_REVIEW:-^(peer review|code review|in review|devcheck)$}"
PIPE_STATUS_CLOSED="${PIPE_STATUS_CLOSED:-^(released|closed|invalid|cancell?ed|won.?t (do|fix))$}"
PIPE_LABEL_QA_LOCAL_ONLY="${PIPE_LABEL_QA_LOCAL_ONLY:-qa-local-only}"

_jira_cred() {
  local f="${JIRA_CREDENTIALS_FILE:-$HOME/.config/jira/credentials.env}"
  # shellcheck disable=SC1090
  if { [ -z "${JIRA_EMAIL:-}" ] || [ -z "${JIRA_API_TOKEN:-}" ]; } && [ -f "$f" ]; then . "$f"; fi
  [ -n "${JIRA_BASE:-}" ] || { echo "JIRA_BASE is not set (environment or pipeline.env)" >&2; return 2; }
  [ -n "${JIRA_EMAIL:-}" ] && [ -n "${JIRA_API_TOKEN:-}" ] && return 0
  echo "missing Jira credentials (JIRA_EMAIL and JIRA_API_TOKEN, or $f): ask the person" >&2
  return 2
}

# _jira <method> <path> [curl args]: a JSON body, when any, comes from stdin (-d @-).
_jira() {
  _jira_cred || return $?
  local method=$1 path=$2; shift 2
  curl -sS --fail-with-body -K <(printf 'user = "%s:%s"\n' "$JIRA_EMAIL" "$JIRA_API_TOKEN") -X "$method" "$@" "$JIRA_BASE$path"
}

_dry() { [ "${DRY_RUN:-0}" = 1 ] || return 1; echo "[dry-run] $*" >&2; }

_fields() { echo "status,labels,comment,issuelinks${JIRA_QA_FIELD:+,$JIRA_QA_FIELD}"; }

# jira_ticket <KEY>: status, labels, comments (wiki markup), links and the QA field, through API v2
jira_ticket() { _jira GET "/rest/api/2/issue/$1?fields=$(_fields)"; }

# jira_comment <KEY> <wiki markup file>: prints the created comment JSON (with its id). In dry-run, logs the full text.
jira_comment() {
  if _dry "would comment on $1:"; then sed 's/^/[dry-run] | /' "$2" >&2; return 0; fi
  jq -cRs '{body: .}' "$2" | _jira POST "/rest/api/2/issue/$1/comment" -H 'Content-Type: application/json' -d @-
}

# jira_comments <KEY>: a JSON array with the comments of every page, oldest first
jira_comments() {
  local at=0 r all='' n
  while :; do
    r=$(_jira GET "/rest/api/2/issue/$1/comment?startAt=$at&maxResults=100") || return $?
    all+=$(jq -c '.comments[]' <<<"$r")$'\n' || return $?
    n=$(jq '.comments | length' <<<"$r"); at=$((at + n))
    [ "$n" -gt 0 ] && [ "$at" -lt "$(jq '.total // 0' <<<"$r")" ] || break
  done
  jq -cs . <<<"$all"
}

# jira_comment_edit <KEY> <comment id> <wiki markup file>
jira_comment_edit() {
  _dry "would edit comment $2 of $1" && return 0
  jq -cRs '{body: .}' "$3" | _jira PUT "/rest/api/2/issue/$1/comment/$2" -H 'Content-Type: application/json' -d @-
}

# jira_estimate <KEY> <4h>: Original Estimate
jira_estimate() {
  _dry "would set the estimate of $1 to $2" && return 0
  jq -cn --arg e "$2" '{fields: {timetracking: {originalEstimate: $e}}}' | _jira PUT "/rest/api/2/issue/$1" -H 'Content-Type: application/json' -d @-
}

# jira_assign <KEY> <accountId>
jira_assign() {
  _dry "would assign $1 to $2" && return 0
  jq -cn --arg a "$2" '{accountId: $a}' | _jira PUT "/rest/api/2/issue/$1/assignee" -H 'Content-Type: application/json' -d @-
}

# jira_link <KEY> <url>: remote link. The URL is its global id, so a second call updates the same link.
jira_link() {
  _dry "would link $2 to $1" && return 0
  jq -cn --arg u "$2" '{globalId: $u, object: {url: $u, title: ($u | sub("^https?://"; ""))}}' |
    _jira POST "/rest/api/2/issue/$1/remotelink" -H 'Content-Type: application/json' -d @-
}

# _jira_attach_cred: like _jira, but with JIRA_ATTACH_EMAIL/JIRA_ATTACH_TOKEN/JIRA_ATTACH_BASE when set.
# Scoped API tokens (e.g. a service account) often cannot upload attachments, search with JQL or read /myself.
_jira_attach_cred() {
  JIRA_EMAIL=${JIRA_ATTACH_EMAIL:-${JIRA_EMAIL:-}} JIRA_API_TOKEN=${JIRA_ATTACH_TOKEN:-${JIRA_API_TOKEN:-}} \
    JIRA_BASE=${JIRA_ATTACH_BASE:-$JIRA_BASE} _jira "$@"
}

# jira_attach <KEY> <file>...
jira_attach() {
  local key=$1; shift
  _dry "would attach to $key: $*" && return 0
  local args=() f
  for f in "$@"; do args+=(-F "file=@$f"); done
  _jira_attach_cred POST "/rest/api/3/issue/$key/attachments" -H 'X-Atlassian-Token: no-check' "${args[@]}"
}

# Workflow rule: leaving "Ready for QA" always goes through "QA" (Ready for QA → QA → target).
_status() { jira_ticket "$1" | jq -r '.fields.status.name // ""'; }
_is_ready_for_qa() { [[ "${1,,}" =~ $PIPE_STATUS_READY_FOR_QA ]]; }
_target_is_qa() { jq -ne --arg r "$1" --arg q "$PIPE_STATUS_QA" '$r == $q' > /dev/null; }
_transition() { _jira GET "/rest/api/2/issue/$1/transitions" | jq -r --arg r "$2" '[.transitions[] | select(.to.name | test($r; "i")) | .id][0] // empty'; }
_do_transition() { jq -cn --arg id "$2" '{transition: {id: $id}}' | _jira POST "/rest/api/2/issue/$1/transitions" -H 'Content-Type: application/json' -d @-; }

# jira_can_reach <KEY> <target regex>: read only. From Ready for QA it checks the move to QA (Jira only lists QA → target
# after the move); otherwise the direct transition. Exit 0 = path exists, 1 = none, other = read failure.
jira_can_reach() {
  local st id; st=$(_status "$1") || return $?
  if _is_ready_for_qa "$st" && ! _target_is_qa "$2"; then id=$(_transition "$1" "$PIPE_STATUS_QA") || return $?
  else id=$(_transition "$1" "$2") || return $?; fi
  [ -n "$id" ]
}

# jira_move <KEY> <target regex, case-insensitive>: picks the transition by to.name; from Ready for QA, goes through QA
jira_move() {
  local st id
  st=$(_status "$1") || return $?
  if _is_ready_for_qa "$st" && ! _target_is_qa "$2"; then
    id=$(_transition "$1" "$PIPE_STATUS_QA") || return $?
    [ -n "$id" ] || { echo "no transition from $st to QA on $1" >&2; return 1; }
    if _dry "would move $1 to QA (transition $id) and then to '$2'"; then return 0; fi
    _do_transition "$1" "$id" > /dev/null || return $?
  fi
  id=$(_transition "$1" "$2") || return $?
  [ -n "$id" ] || { echo "no transition to '$2' on $1" >&2; return 1; }
  _dry "would move $1 through transition $id ($2)" && return 0
  _do_transition "$1" "$id"
}

# jira_to_qa <KEY>: in Ready for QA, moves the ticket to QA; in any other status, does nothing
jira_to_qa() { local st; st=$(_status "$1") || return $?; _is_ready_for_qa "$st" || return 0; jira_move "$1" "$PIPE_STATUS_QA"; }

# jira_me: accountId of the credential owner. JIRA_ACCOUNT_ID replaces /myself, which scoped tokens may refuse.
jira_me() { [ -z "${JIRA_ACCOUNT_ID:-}" ] || { echo "$JIRA_ACCOUNT_ID"; return 0; }; _jira GET "/rest/api/2/myself" | jq -r '.accountId // empty'; }

# jira_queue <PROJECT>...: keys of the tickets in Ready for QA, one per line, all pages (automatic QA queue).
# PIPE_QUEUE_STATUS is the exact status name used in the JQL (default "Ready for QA").
jira_queue() {
  local p r token= jql
  for p in "$@"; do [[ "$p" =~ ^[A-Z][A-Z0-9]*$ ]] || { echo "invalid project: $p" >&2; return 2; }; done
  jql="project in ($(IFS=,; sed 's/,/, /g' <<<"$*")) AND status = \"${PIPE_QUEUE_STATUS:-Ready for QA}\""
  while :; do
    r=$(jq -cn --arg j "$jql" --arg t "$token" '{jql: $j, fields: ["key"], maxResults: 100} + (if $t == "" then {} else {nextPageToken: $t} end)' |
      _jira_attach_cred POST "/rest/api/3/search/jql" -H 'Content-Type: application/json' -d @-) || return $?
    jq -r '.issues[]?.key' <<<"$r"
    token=$(jq -r '.nextPageToken // empty' <<<"$r"); [ -n "$token" ] || return 0
  done
}

# jira_entered_ready_for_qa <KEY>: epoch of the last status change to Ready for QA; nothing when there is none (exit 0).
# The changelog is oldest first: with more than 100 changes, reads the last page.
jira_entered_ready_for_qa() {
  local c total
  c=$(_jira_attach_cred GET "/rest/api/2/issue/$1/changelog?maxResults=100") || return $?
  total=$(jq -r '.total // 0' <<<"$c")
  if [ "$total" -gt 100 ]; then c=$(_jira_attach_cred GET "/rest/api/2/issue/$1/changelog?startAt=$((total - 100))&maxResults=100") || return $?; fi
  c=$(jq -r --arg re "$PIPE_STATUS_READY_FOR_QA" '[.values[]? | select(any(.items[]?; .field == "status" and (.toString // "" | test($re; "i")))) | .created] | last // empty' <<<"$c")
  [ -z "$c" ] || date -d "$c" +%s
}

# jira_label <KEY> <label>: adds the label without touching the others
jira_label() {
  _dry "would add label $2 to $1" && return 0
  jq -cn --arg l "$2" '{update: {labels: [{add: $l}]}}' | _jira PUT "/rest/api/2/issue/$1" -H 'Content-Type: application/json' -d @-
}

# jira_take_qa <KEY> [accountId]: moves the ticket to QA and, when JIRA_QA_FIELD is set, records the person in it
# (default: the credential owner). The transition comes first: a workflow post-function may overwrite the field with
# whoever transitions.
jira_take_qa() {
  local account="${2:-}"
  if [ -n "$JIRA_QA_FIELD" ] && [ -z "$account" ]; then account=$(jira_me) || return $?; fi
  _dry "would take QA of $1 (status QA${JIRA_QA_FIELD:+, field $JIRA_QA_FIELD = $account})" && return 0
  jira_to_qa "$1" > /dev/null || return $?
  [ -n "$JIRA_QA_FIELD" ] || return 0
  jq -cn --arg c "$JIRA_QA_FIELD" --arg a "$account" '{fields: {($c): {accountId: $a}}}' |
    _jira PUT "/rest/api/2/issue/$1" -H 'Content-Type: application/json' -d @- > /dev/null
}
