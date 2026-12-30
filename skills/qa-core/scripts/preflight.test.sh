#!/usr/bin/env bash
# Test of preflight.sh, no network: an isolated PATH with the basics and fake tools that answer by variable.
# Usage: bash skills/qa-core/scripts/preflight.test.sh   → OK or FAIL (n)
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$DIR/../../../test/fake-home.sh"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
mkdir -p "$T/base"
for b in bash dirname cat sed grep head tr env; do ln -s "$(command -v "$b")" "$T/base/$b"; done
fake() { printf '#!%s\n%s\n' "$(command -v bash)" "$2" > "$T/bin/$1"; chmod +x "$T/bin/$1"; }
# each case builds a fresh bin folder: every tool present and answering well
build() {
  rm -rf "${T:?}/bin"; mkdir -p "$T/bin"
  ln -s "$(command -v jq)" "$T/bin/jq"
  fake curl 'echo "$*" >> "$TT/curl.args"; echo -n "${CURL_CODE:-200}"; [ "${CURL_CODE:-200}" != 000 ]'
  fake psql 'echo "$*" >> "$TT/psql.args"; [ -z "${PSQL_FAIL:-}" ]'
  fake kubectl 'echo "$*" >> "$TT/kubectl.args"; [ -z "${KUBECTL_FAIL:-}" ]'
  fake playwright-cli 'exit 0'
}
export TT="$T"
failures=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; failures=$((failures + 1)); }
BASEENV=(PATH="$T/bin:$T/base" HOME="$T" TT="$T" PIPELINE_CONFIG=/dev/null KUBECONFIG=/dev/null QA_URL=https://qa.example QA_HEALTH_PATH=/health
  PG_QA=postgresql://qa@db/app KUBE_CONTEXT=qa QA_LANGUAGE=Japanese)
pf() { : > "$T/psql.args"; : > "$T/kubectl.args"; : > "$T/curl.args"
  env -i "${BASEENV[@]}" JIRA_BASE=https://jira.example JIRA_EMAIL=qa@example.com JIRA_API_TOKEN=t "$@" bash "$DIR/preflight.sh" > "$T/out" 2>&1; }

build; pf; rc=$?
[ "$rc" = 0 ] && [ "$(grep -c '^OK ' "$T/out")" = 10 ] && ! grep -qE '^(MISSING|SKIP)' "$T/out" && ok "everything present: 10 OK, exit 0" || bad "everything present (rc=$rc): $(cat "$T/out")"
grep -q 'select 1' "$T/psql.args" && ok "Postgres checked with select 1" || bad "psql was not called"
grep -q -- '--context qa' "$T/kubectl.args" && ok "cluster through the qa context" || bad "kubectl: $(cat "$T/kubectl.args")"
grep -q 'https://qa.example/health' "$T/curl.args" && ok "QA environment checked at QA_URL + QA_HEALTH_PATH" || bad "curl: $(cat "$T/curl.args")"

grep -qx 'OK language of automatic QA (Japanese)' "$T/out" && ok "prints QA_LANGUAGE" || bad "QA_LANGUAGE: $(cat "$T/out")"
pf QA_LANGUAGE=; grep -q '^SKIP language of automatic QA: .*language of the ticket' "$T/out" && ok "no QA_LANGUAGE: the language of the ticket" || bad "no QA_LANGUAGE: $(cat "$T/out")"
echo 'QA_LANGUAGE="Korean"' > "$T/pipeline.env"
pf PIPELINE_CONFIG="$T/pipeline.env"; grep -q '(Japanese)' "$T/out" && ok "the environment wins over pipeline.env" || bad "environment: $(cat "$T/out")"
env -i "${BASEENV[@]}" PIPELINE_CONFIG="$T/pipeline.env" bash -c 'unset QA_LANGUAGE; . "$0"' "$DIR/preflight.sh" > "$T/out" 2>&1; grep -q '(Korean)' "$T/out" && ok "QA_LANGUAGE from pipeline.env" || bad "pipeline.env: $(cat "$T/out")"

build; pf KUBE_CONTEXT=-; grep -q -- '--context' "$T/kubectl.args" && bad "context - still passed --context" || ok "KUBE_CONTEXT=-: uses the environment kubeconfig (pod)"
build; pf KUBE_CONTEXT= PG_QA=; rc=$?
[ "$rc" = 0 ] && grep -q '^SKIP cluster' "$T/out" && grep -q '^SKIP QA Postgres' "$T/out" && [ ! -s "$T/kubectl.args" ] && ok "no KUBE_CONTEXT and no PG_QA: SKIP, exit 0" || bad "skip (rc=$rc): $(cat "$T/out")"

build; rm "$T/bin/kubectl" "$T/bin/playwright-cli"; pf; rc=$?
[ "$rc" = 0 ] && grep -q '^MISSING kubectl' "$T/out" && grep -q '^MISSING playwright-cli' "$T/out" && ok "no kubectl and playwright-cli: warns and goes on (exit 0)" || bad "optional missing (rc=$rc): $(cat "$T/out")"

build; pf PSQL_FAIL=1 KUBECTL_FAIL=1; rc=$?
[ "$rc" = 0 ] && grep -q '^MISSING QA Postgres' "$T/out" && grep -q '^MISSING cluster' "$T/out" && ok "Postgres and cluster with no access: warns and goes on" || bad "optional access (rc=$rc): $(cat "$T/out")"

build; pf CURL_CODE=000; rc=$?
[ "$rc" = 1 ] && grep -q '^MISSING QA environment' "$T/out" && ok "QA environment down: exit 1" || bad "QA down (rc=$rc): $(cat "$T/out")"
build; pf QA_URL=; rc=$?
[ "$rc" = 1 ] && grep -q '^MISSING QA environment: QA_URL' "$T/out" && ok "no QA_URL: exit 1" || bad "no QA_URL (rc=$rc): $(cat "$T/out")"

build; env -i "${BASEENV[@]}" bash "$DIR/preflight.sh" > "$T/out" 2>&1; rc=$?
[ "$rc" = 1 ] && grep -q '^MISSING Jira credential' "$T/out" && ok "no Jira credential: exit 1" || bad "no credential (rc=$rc): $(cat "$T/out")"
build; pf JIRA_API_TOKEN=tok-SECRET-9; grep -qF 'tok-SECRET-9' "$T/out" && bad "token in the output" || ok "token out of the output"

build; rm "$T/bin/jq"; pf; rc=$?
[ "$rc" = 1 ] && grep -q '^MISSING jq' "$T/out" && ok "no jq: exit 1" || bad "no jq (rc=$rc): $(cat "$T/out")"

[ "$failures" = 0 ] && echo "ok: preflight.sh" || { echo "FAIL ($failures)"; exit 1; }
