#!/usr/bin/env bash
# Self-check of githost.sh with fake gh and curl on the PATH: checks the calls each host receives and that the
# Bitbucket token never shows up in the curl arguments. No network.
set -uo pipefail
SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/githost.sh"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
mkdir -p "$T/bin"
failures=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; failures=$((failures + 1)); }

cat > "$T/bin/gh" <<'GH'
#!/usr/bin/env bash
echo "$*" >> "$LOG"
[ -z "${GH_SAYS:-}" ] || echo "$GH_SAYS" >&2
[ "${GH_EXIT:-0}" = 0 ] || exit "$GH_EXIT"
case "$1 $2" in
  "pr list") echo '[{"number":7,"state":"OPEN","headRefName":"feature/PROJ-1","baseRefName":"main","title":"PROJ-1 thing","url":"https://gh/pr/7"}]' ;;
esac
GH
cat > "$T/bin/curl" <<'CURL'
#!/usr/bin/env bash
[ -z "${BB_EXIT:-}" ] || { echo "curl: (6) Could not resolve host" >&2; exit "$BB_EXIT"; }
[ -z "${BB_SAYS:-}" ] || { printf '%s' "$BB_SAYS"; exit; }
k=
for a in "$@"; do echo "arg: $a" >> "$LOG"; [ "$k" = 1 ] && cat "$a" > "$LOG.k"; [ "$a" = -K ] && k=1 || k=; done
printf '%s\n200' '{"values":[{"id":9,"state":"OPEN","source":{"branch":{"name":"feature/PROJ-1"}},"destination":{"branch":{"name":"qa"}},"title":"PROJ-1 thing","links":{"html":{"href":"https://bb/pr/9"}}}]}'
CURL
chmod +x "$T/bin/"*
export PATH="$T/bin:$PATH" LOG="$T/log" PIPELINE_CONFIG=/dev/null GIT_HOST_OWNER=acme

out=$(GIT_HOST=github bash "$SCRIPT" find-pr --repo app --branch feature/PROJ-1)
[ "$out" = $'#7\tOPEN\tfeature/PROJ-1 -> main\tPROJ-1 thing\thttps://gh/pr/7' ] && ok "github find-pr line" || bad "github find-pr: $out"
grep -q -- '--repo acme/app --head feature/PROJ-1' "$LOG" && ok "github uses owner/repo and --head" || bad "github call: $(cat "$LOG")"

: > "$LOG"; echo 'GIT_HOST=bitbucket' > "$T/pipeline.env"
PIPELINE_CONFIG="$T/pipeline.env" GIT_HOST=github bash "$SCRIPT" find-pr --repo app --branch x > /dev/null 2>&1
grep -q -- '--repo acme/app --head x' "$LOG" && ok "GIT_HOST of the environment wins over pipeline.env" || bad "pipeline.env won: $(cat "$LOG")"

: > "$LOG"
out=$(GIT_HOST=bitbucket BITBUCKET_EMAIL=me@example.com BITBUCKET_API_TOKEN=tok-SECRET bash "$SCRIPT" find-pr --repo app --branch feature/PROJ-1)
[ "$out" = $'#9\tOPEN\tfeature/PROJ-1 -> qa\tPROJ-1 thing\thttps://bb/pr/9' ] && ok "bitbucket find-pr line" || bad "bitbucket find-pr: $out"
grep -q 'repositories/acme/app/pullrequests?q=source.branch.name%3D%22feature%2FPROJ-1%22' "$LOG" && ok "bitbucket query is URL-encoded" || bad "bitbucket url: $(cat "$LOG")"
! grep -q 'tok-SECRET' "$LOG" && ok "token not in the curl arguments" || bad "token leaked into the arguments"
grep -q 'tok-SECRET' "$LOG.k" && ok "token goes through -K" || bad "token not passed through -K"

out=$(GIT_HOST=bitbucket BITBUCKET_CREDENTIALS_FILE=/nonexistent BITBUCKET_EMAIL= BITBUCKET_API_TOKEN= bash "$SCRIPT" list-prs --repo app 2>&1); rc=$?
[ "$rc" = 1 ] && grep -q 'missing Bitbucket credentials' <<<"$out" && ok "no credentials: clear error" || bad "no credentials (rc=$rc): $out"
out=$(GIT_HOST=gitlab bash "$SCRIPT" list-prs --repo app 2>&1); rc=$?
[ "$rc" = 1 ] && grep -q 'unknown GIT_HOST' <<<"$out" && ok "unknown host" || bad "unknown host (rc=$rc): $out"
out=$(GIT_HOST_OWNER= bash "$SCRIPT" list-prs --repo app 2>&1); rc=$?
[ "$rc" = 1 ] && grep -q 'no owner' <<<"$out" && ok "no owner" || bad "no owner (rc=$rc): $out"

# ---- The setup line: only when a credential, an owner, a login or a token scope is missing
# The script runs through a link, as in an installed skill: the path is in that folder, and the file opens
mkdir -p "$T/agent/skills"; ln -s "$(cd "$(dirname "$SCRIPT")/.." && pwd)" "$T/agent/skills/devcheck"
LINK="$T/agent/skills/devcheck/scripts/githost.sh" SETUP="$T/agent/skills/devcheck/references/git-host-setup.md"
unset GIT_HOST BITBUCKET_EMAIL BITBUCKET_API_TOKEN; export BITBUCKET_CREDENTIALS_FILE=/nonexistent
[ -s "$SETUP" ] && ok "the setup file exists" || bad "no file: $SETUP"
run() { # run <VAR=value>... <command and options>: stdout, stderr and exit code
  rc=0; env "${@:1:$#-1}" bash -c "bash '$LINK' ${*: -1}" > "$T/out" 2> "$T/err" || rc=$?
}
setup() { # setup <name> <text of the error> <exit code> <arguments of run>
  local name=$1 text=$2 code=$3; shift 3; run "$@"
  [ "$rc" = "$code" ] && [ ! -s "$T/out" ] && grep -qF -- "$text" "$T/err" &&
    [ "$(tail -1 "$T/err")" = "setup: agent, open $SETUP now, before you answer. Then tell the developer what to set. Never ask for a token." ] &&
    ok "setup: $name" || bad "setup: $name (rc=$rc): $(cat "$T/out" "$T/err")"
}
other() { # other <name> <text of the error> <exit code> <arguments of run>
  local name=$1 text=$2 code=$3; shift 3; run "$@"
  [ "$rc" = "$code" ] && grep -qF -- "$text" "$T/err" && ! grep -q 'git-host-setup' "$T/out" "$T/err" &&
    ok "no setup: $name" || bad "no setup: $name (rc=$rc): $(cat "$T/out" "$T/err")"
}
find='find-pr --repo app --branch x' bb=(GIT_HOST=bitbucket BITBUCKET_EMAIL=me@example.com BITBUCKET_API_TOKEN=t)
create='create-pr --repo app --source x --destination main --title t'
setup "no owner" 'no owner' 1 GIT_HOST_OWNER= "$find"
setup "no Bitbucket credential" 'missing Bitbucket credentials' 1 GIT_HOST=bitbucket "$find"
setup "Bitbucket, wrong token" 'HTTP 401' 1 "${bb[@]}" BB_SAYS=$'{"error":{"message":"Token is invalid, expired, or not supported for this endpoint."}}\n401' "$find"
setup "Bitbucket, no scope" 'HTTP 403' 1 "${bb[@]}" BB_SAYS=$'{"error":{"message":"Your credentials lack one or more required privilege scopes."}}\n403' "$create"
setup "Bitbucket, a token with no scope" 'HTTP 403' 1 "${bb[@]}" BB_SAYS=$'{"error":{"message":"API Token provided has no Bitbucket scopes."}}\n403' "$find"
setup "gh, no login" 'please run' 4 GH_EXIT=4 GH_SAYS='To get started with GitHub CLI, please run:  gh auth login' "$find"
setup "gh, exit 4 with another text" 'authentication' 4 GH_EXIT=4 GH_SAYS='authentication required' "get-pr --repo app --id 7"
setup "gh, wrong token" 'HTTP 401' 1 GH_EXIT=1 GH_SAYS='HTTP 401: Bad credentials (https://api.github.com/graphql)' "$find"
while IFS= read -r m; do setup "gh, scope: $m" "$m" 1 GH_EXIT=1 "GH_SAYS=$m" "$create"; done <<'M'
This API operation needs the "read:org" scope. To request it, run:  gh auth refresh -h github.com -s read:org
error: your authentication token is missing required scopes [repo]
GraphQL: Your token has not been granted the required scopes to execute this query.
GraphQL: Resource not accessible by personal access token (createPullRequest)
GraphQL: Resource not accessible by integration (createPullRequest)
refusing to allow an OAuth App to create or update workflow `.github/workflows/ci.yml` without `workflow` scope
M
while IFS= read -r m; do other "gh: $m" "$m" 1 GH_EXIT=1 "GH_SAYS=$m" "$create"; done <<'M'
GraphQL: Could not resolve to a Repository with the name 'acme/app'. (repository)
pull request create failed: GraphQL: No commits between main and x (createPullRequest)
GraphQL: Resource not accessible (createPullRequest)
error connecting to api.github.com
HTTP 502: Bad Gateway (https://api.github.com/graphql)
M
other "a gh that works and has a notice" 'gh auth refresh' 0 GH_SAYS='notice: gh auth refresh' "$find"
grep -q '^#7' "$T/out" && ok "the notice does not change the list" || bad "list with a notice: $(cat "$T/out")"
other "Bitbucket, no permission" 'HTTP 403' 1 "${bb[@]}" BB_SAYS=$'{"error":{"message":"Access denied. You must have write access."}}\n403' "$create"
other "Bitbucket, not found" 'HTTP 404' 1 "${bb[@]}" BB_SAYS=$'{"error":{"message":"Repository acme/app not found"}}\n404' "$find"
other "Bitbucket, a name with the word scopes" 'HTTP 404' 1 "${bb[@]}" BB_SAYS=$'{"error":{"message":"Repository acme/oauth-scopes not found"}}\n404' "$find"
other "Bitbucket, no network" 'Could not resolve host' 6 "${bb[@]}" BB_EXIT=6 "$find"
other "unknown host" 'unknown GIT_HOST' 1 GIT_HOST=gitlab "$find"
other "no --repo" 'needs --repo' 1 find-pr
other "no command" 'usage:' 2 ''
out=$(cd "$T/agent/skills" && CDPATH=. GIT_HOST_OWNER= bash devcheck/scripts/githost.sh list-prs --repo app 2>&1 | tail -1)
[[ $out == "setup: agent, open $SETUP now"* ]] && ok "the path is absolute with a relative call and CDPATH" || bad "path with CDPATH: $out"

[ "$failures" = 0 ] && echo "ok: githost.sh" || { echo "FAIL ($failures)"; exit 1; }
