#!/usr/bin/env bash
# Test of block-production-hosts.py: feeds tool-call events and checks the exit code (2 = blocked).
set -uo pipefail
HOOK="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/block-production-hosts.py"
export PIPELINE_CONFIG=/dev/null PROD_DOMAIN=example.com QA_HOST_PREFIXES="qa staging"
failures=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; failures=$((failures + 1)); }
run() { python3 "$HOOK" <<<"$1" 2>/dev/null; echo $?; }
ev() { jq -cn --arg t "$1" --arg k "$2" --arg v "$3" '{tool_name: $t, tool_input: {($k): $v}}'; }

[ "$(run "$(ev mcp__playwright__browser_navigate url https://app.example.com/login)")" = 2 ] && ok "production host in a browser tool: blocked" || bad "prod in browser tool"
[ "$(run "$(ev mcp__playwright__browser_navigate url https://example.com/)")" = 2 ] && ok "bare production domain: blocked" || bad "bare domain"
[ "$(run "$(ev mcp__playwright__browser_navigate url https://qa-web.example.com/)")" = 0 ] && ok "QA host: allowed" || bad "qa host"
[ "$(run "$(ev mcp__playwright__browser_navigate url https://staging.example.com/)")" = 0 ] && ok "second QA prefix: allowed" || bad "staging host"
[ "$(run "$(ev mcp__playwright__browser_navigate url https://notexample.com/)")" = 0 ] && ok "another domain that ends the same: allowed" || bad "lookalike domain"
[ "$(run "$(ev Bash command 'playwright-cli open https://app.example.com')")" = 2 ] && ok "playwright-cli to production through Bash: blocked" || bad "bash browser"
[ "$(run "$(ev Bash command 'curl -sI https://app.example.com/health')")" = 0 ] && ok "non-browser Bash command: left to the caller" || bad "bash curl"
text='{"tool_name": "Bash", "tool_input": "playwright-cli open https://%s.example.com"}'
# shellcheck disable=SC2059
[ "$(run "$(printf "$text" app)")" = 2 ] && [ "$(run "$(printf "$text" qa)")" = 0 ] && ok "tool input sent as text: same rule" || bad "text input"
[ "$(PROD_DOMAIN= run "$(ev mcp__playwright__browser_navigate url https://app.example.com/)")" = 0 ] && ok "no PROD_DOMAIN: allows everything" || bad "no domain"
[ "$(run 'not json')" = 0 ] && ok "unreadable event: allowed (fails open, never breaks the session)" || bad "bad json"

[ "$failures" = 0 ] && echo "ok: block-production-hosts.py" || { echo "FAIL ($failures)"; exit 1; }
