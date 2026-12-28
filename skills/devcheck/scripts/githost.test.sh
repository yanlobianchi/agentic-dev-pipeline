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
case "$1 $2" in
  "pr list") echo '[{"number":7,"state":"OPEN","headRefName":"feature/PROJ-1","baseRefName":"main","title":"PROJ-1 thing","url":"https://gh/pr/7"}]' ;;
esac
GH
cat > "$T/bin/curl" <<'CURL'
#!/usr/bin/env bash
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

[ "$failures" = 0 ] && echo "ok: githost.sh" || { echo "FAIL ($failures)"; exit 1; }
