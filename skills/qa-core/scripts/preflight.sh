#!/usr/bin/env bash
# QA preflight: checks, with no LLM and no writes, what QA needs on the developer machine or in a pod.
# Usage: bash preflight.sh   → one line per item: "OK <item>", "MISSING <item>: <reason>" or "SKIP <item>: <reason>"
# Exit 1 when an essential item is missing (jq, curl, Jira credential, QA environment). The rest only warns: the test
# cases that depend on it become "not validated". Settings: QA_URL, QA_HEALTH_PATH, PG_QA, KUBE_CONTEXT ("-" uses the
# pod kubeconfig; empty skips the cluster), QA_LANGUAGE, from the environment or pipeline.env.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
_language=${QA_LANGUAGE-unset}
. "$DIR/jira.sh"
[ "$_language" = unset ] || QA_LANGUAGE=$_language   # the environment wins over pipeline.env
. "$DIR/kube.sh"
QA_URL="${QA_URL:-}" QA_HEALTH_PATH="${QA_HEALTH_PATH:-/}" PG_QA="${PG_QA:-}" KUBE_CONTEXT="${KUBE_CONTEXT:-}"
kube_args "${KUBE_CONTEXT:--}"
essential=0
ok() { echo "OK $1"; }
missing() { echo "MISSING $1: $2"; [ "${3:-}" = essential ] && essential=1; }
skip() { echo "SKIP $1: $2"; }

for b in jq curl; do command -v "$b" >/dev/null && ok "$b" || missing "$b" "not installed" essential; done
for b in psql kubectl playwright-cli; do command -v "$b" >/dev/null && ok "$b" || missing "$b" "not installed"; done
( _jira_cred ) 2>/dev/null && ok "Jira credential" ||
  missing "Jira credential" "JIRA_BASE, JIRA_EMAIL and JIRA_API_TOKEN in the environment, pipeline.env or ~/.config/jira/credentials.env" essential
if [ -z "$QA_URL" ]; then missing "QA environment" "QA_URL is not set (pipeline.env)" essential
else
  code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 8 "$QA_URL$QA_HEALTH_PATH" 2>/dev/null)
  [[ "$code" =~ ^[23] ]] && ok "QA environment ($code)" || missing "QA environment" "no answer from $QA_URL$QA_HEALTH_PATH ($code): VPN or network" essential
fi
if [ -z "$PG_QA" ]; then skip "QA Postgres" "PG_QA is not set"
elif command -v psql >/dev/null; then psql -X "$PG_QA" -Atqc 'select 1' >/dev/null 2>&1 && ok "QA Postgres" ||
  missing "QA Postgres" "no connection or no password (~/.pgpass or PGPASSWORD)"; fi
if [ -z "$KUBE_CONTEXT" ]; then skip "cluster" "KUBE_CONTEXT is not set"
elif command -v kubectl >/dev/null; then kubectl "${KUBE_ARGS[@]}" get ns --request-timeout=8s >/dev/null 2>&1 && ok "cluster" ||
  missing "cluster" "kubectl has no access ($KUBE_CONTEXT)"; fi
if [ -n "${QA_LANGUAGE:-}" ]; then ok "language of automatic QA ($QA_LANGUAGE)"
else skip "language of automatic QA" "QA_LANGUAGE is not set, so it is the language of the ticket"; fi
exit $essential
