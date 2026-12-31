#!/usr/bin/env bash
# Minimal pull request client used by devcheck and ship-ticket. One interface, two hosts:
#   GIT_HOST=github     uses the gh CLI (already logged in)
#   GIT_HOST=bitbucket  uses the Bitbucket Cloud REST API with an Atlassian API token (BITBUCKET_EMAIL and
#                       BITBUCKET_API_TOKEN in $BITBUCKET_CREDENTIALS_FILE; scopes read/write:pullrequest:bitbucket and
#                       read:repository:bitbucket). The token reaches curl through -K, never in the arguments.
# GIT_HOST and GIT_HOST_OWNER come from the environment or pipeline.env; --owner overrides the owner.
# A credential, an owner, a login or a token scope is missing: the last line of stderr says which file to read. No other
# error names that file, because the skills do not say when to open it.
# Every list prints one line per item, tab-separated: "#<id>  <state>  <source> -> <destination>  <title>  <url>".
set -euo pipefail
_host=${GIT_HOST:-}
_cfg="${PIPELINE_CONFIG:-$HOME/.config/agentic-dev-pipeline/pipeline.env}"
# shellcheck disable=SC1090
[ -f "$_cfg" ] && . "$_cfg"
HOST="${_host:-${GIT_HOST:-github}}"   # the environment wins
OWNER="${GIT_HOST_OWNER:-}"
BB_API="${BITBUCKET_API_BASE:-https://api.bitbucket.org/2.0}"

# the folder as it was called, with links: the agent can open a path in the folder of its skills
# it names who acts: an agent took "read <file>" as an order for the developer
SETUP="setup: agent, open $(cd "$(dirname "${BASH_SOURCE[0]}")/.." > /dev/null && pwd)/references/git-host-setup.md now, before you answer. Then tell the developer what to set. Never ask for a token."

die() { echo "error: $*" >&2; exit 1; }

usage() {
  cat >&2 <<'USAGE'
usage: githost.sh <command> [options]

commands:
  list-prs   --repo <repo> [--state open|merged|declined]
  find-pr    --repo <repo> --branch <branch>               (open PRs from that branch)
  get-pr     --repo <repo> --id <number>                   (raw JSON)
  create-pr  --repo <repo> --source <branch> --destination <branch> --title <title> [--description <text>]
             [--keep-source-branch]
  merge-pr   --repo <repo> --id <number>                   (merge commit; deletes the source branch)
  ci         --repo <repo>                                 (last 5 CI runs)

common options: --owner <org|workspace> (default: GIT_HOST_OWNER)
USAGE
  exit 2
}

# ---- Bitbucket ---------------------------------------------------------------
bb_cred() {
  local f="${BITBUCKET_CREDENTIALS_FILE:-$HOME/.config/bitbucket/credentials.env}"
  # shellcheck disable=SC1090
  if { [ -z "${BITBUCKET_EMAIL:-}" ] || [ -z "${BITBUCKET_API_TOKEN:-}" ]; } && [ -f "$f" ]; then . "$f"; fi
  [ -n "${BITBUCKET_EMAIL:-}" ] && [ -n "${BITBUCKET_API_TOKEN:-}" ] ||
    die "missing Bitbucket credentials (BITBUCKET_EMAIL and BITBUCKET_API_TOKEN, or $f)"$'\n'"$SETUP"
}
bb() { # bb <method> <path> [json body]
  local method=$1 path=$2 data=${3:-} out status
  bb_cred
  local args=(-sS -w '\n%{http_code}' -X "$method")
  [ -z "$data" ] || args+=(-H 'Content-Type: application/json' --data "$data")
  # the process substitution must sit on the curl command itself: inside an array assignment it closes too early
  out=$(curl -K <(printf 'user = "%s:%s"\n' "$BITBUCKET_EMAIL" "$BITBUCKET_API_TOKEN") "${args[@]}" "$BB_API$path")
  status=${out##*$'\n'}; out=${out%$'\n'*}
  if [ "$status" -ge 400 ]; then jq . <<<"$out" >&2 2>/dev/null || echo "$out" >&2
    [ "$status" != 401 ] && ! grep -qE 'privilege scopes|no Bitbucket scopes' <<<"$out" || die "Bitbucket API call failed (HTTP $status)"$'\n'"$SETUP"
    die "Bitbucket API call failed (HTTP $status)"
  fi
  printf '%s\n' "$out"
}
BB_LINE='.values[] | "#\(.id)\t\(.state)\t\(.source.branch.name) -> \(.destination.branch.name)\t\(.title)\t\(.links.html.href)"'

# ---- GitHub ------------------------------------------------------------------
GH_LINE='.[] | "#\(.number)\t\(.state)\t\(.headRefName) -> \(.baseRefName)\t\(.title)\t\(.url)"'
GH_FIELDS=number,state,headRefName,baseRefName,title,url
GH_ACCESS='gh auth (login|refresh)|HTTP 401|required scopes|`[a-z:_]+` scope|not accessible by (personal access token|integration)'
gh() { # the real gh, with its stderr and its exit code. Exit 4 is "no login"
  local err rc=0
  { err=$(command gh "$@" 2>&1 >&3); } 3>&1 || rc=$?
  [ -z "$err" ] || printf '%s\n' "$err" >&2
  if [ "$rc" = 4 ] || { [ "$rc" != 0 ] && grep -qE "$GH_ACCESS" <<<"$err"; }; then echo "$SETUP" >&2; fi
  return "$rc"
}

# ---- commands ----------------------------------------------------------------
main() {
  local cmd=${1:-}; [ -n "$cmd" ] || usage; shift
  local repo="" state=open branch="" id="" src="" dst="" title="" desc="" keep=false
  while [ $# -gt 0 ]; do
    case "$1" in
      --repo) repo=$2; shift 2 ;;
      --owner|--workspace) OWNER=$2; shift 2 ;;
      --state) state=${2,,}; shift 2 ;;
      --branch) branch=$2; shift 2 ;;
      --id) id=$2; shift 2 ;;
      --source) src=$2; shift 2 ;;
      --destination) dst=$2; shift 2 ;;
      --title) title=$2; shift 2 ;;
      --description) desc=$2; shift 2 ;;
      --keep-source-branch) keep=true; shift ;;
      -h|--help) usage ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  [ -n "$repo" ] || die "$cmd needs --repo <repo>"
  [ -n "$OWNER" ] || die "no owner: set GIT_HOST_OWNER or pass --owner"$'\n'"$SETUP"
  local slug="$OWNER/$repo"

  case "$HOST:$cmd" in
    github:list-prs) gh pr list --repo "$slug" --state "$state" --limit 50 --json "$GH_FIELDS" | jq -r "$GH_LINE" ;;
    github:find-pr) [ -n "$branch" ] || die "find-pr needs --branch"
      gh pr list --repo "$slug" --head "$branch" --state open --json "$GH_FIELDS" | jq -r "$GH_LINE" ;;
    github:get-pr) [ -n "$id" ] || die "get-pr needs --id"
      gh pr view "$id" --repo "$slug" --json "$GH_FIELDS,body,mergeable,reviewDecision,statusCheckRollup" ;;
    github:create-pr) [ -n "$src" ] && [ -n "$dst" ] && [ -n "$title" ] || die "create-pr needs --source, --destination and --title"
      gh pr create --repo "$slug" --head "$src" --base "$dst" --title "$title" --body "$desc" ;;
    github:merge-pr) [ -n "$id" ] || die "merge-pr needs --id"
      gh pr merge "$id" --repo "$slug" --merge --delete-branch ;;
    github:ci) gh run list --repo "$slug" --limit 5 --json databaseId,headBranch,headSha,status,conclusion |
      jq -r '.[] | "#\(.databaseId)\t\(.headBranch)\t\(.headSha[0:9])\t\(.status)\t\(.conclusion // "-")"' ;;

    bitbucket:list-prs) bb GET "/repositories/$slug/pullrequests?state=${state^^}&pagelen=50" | jq -r "$BB_LINE" ;;
    bitbucket:find-pr) [ -n "$branch" ] || die "find-pr needs --branch"
      bb GET "/repositories/$slug/pullrequests?q=$(jq -rn --arg b "$branch" '"source.branch.name=\"\($b)\"" | @uri')&state=OPEN" | jq -r "$BB_LINE" ;;
    bitbucket:get-pr) [ -n "$id" ] || die "get-pr needs --id"
      bb GET "/repositories/$slug/pullrequests/$id" ;;
    bitbucket:create-pr) [ -n "$src" ] && [ -n "$dst" ] && [ -n "$title" ] || die "create-pr needs --source, --destination and --title"
      local close=true; [ "$keep" = true ] && close=false
      bb POST "/repositories/$slug/pullrequests" "$(jq -cn --arg t "$title" --arg d "$desc" --arg s "$src" --arg b "$dst" --argjson c "$close" \
        '{title: $t, description: $d, source: {branch: {name: $s}}, destination: {branch: {name: $b}}, close_source_branch: $c}')" |
        jq -r '"#\(.id)\t\(.state)\t\(.source.branch.name) -> \(.destination.branch.name)\t\(.title)\t\(.links.html.href)"' ;;
    bitbucket:merge-pr) [ -n "$id" ] || die "merge-pr needs --id"
      bb POST "/repositories/$slug/pullrequests/$id/merge" '{"merge_strategy":"merge_commit","close_source_branch":true}' |
        jq -r '"\(.state)\t\(.merge_commit.hash)"' ;;
    bitbucket:ci) bb GET "/repositories/$slug/pipelines/?sort=-created_on&pagelen=5" |
      jq -r '.values[] | "#\(.build_number)\t\(.target.ref_name)\t\(.target.commit.hash[0:9])\t\(.state.name)\t\(.state.result.name // "-")"' ;;

    *:list-prs|*:find-pr|*:get-pr|*:create-pr|*:merge-pr|*:ci) die "unknown GIT_HOST: $HOST (github or bitbucket)" ;;
    *) die "unknown command: $cmd" ;;
  esac
}

main "$@"
