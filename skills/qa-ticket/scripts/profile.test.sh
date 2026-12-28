#!/usr/bin/env bash
# Test of profile.sh, with profiles in a temporary folder: a new team only creates a file and the script returns the
# queue data as key=value.
# Usage: bash skills/qa-ticket/scripts/profile.test.sh   → OK or FAIL (n)
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
export PIPELINE_CONFIG=/dev/null
failures=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; failures=$((failures + 1)); }
profile() { QA_PROFILES_DIR="$T/profiles" bash "$DIR/profile.sh" "$@"; }

mkdir -p "$T/profiles"
cat > "$T/profiles/example.md" <<'P'
---
profile: example
projects: EX EXB
login: automatic
environment: qa
fallback:
slots: 2
chat-space: spaces/EXAMPLE
---
# Example profile

projects: AB (outside the frontmatter: does not count)
P
cat > "$T/profiles/other.md" <<'P'
---
profile: other
projects: APP APPN
---
P

out=$(profile EX-12); rc=$?
[ "$rc" = 0 ] && grep -qxF "file=$T/profiles/example.md" <<<"$out" && ok "finds the example profile by ticket, with no skill change" || bad "EX-12: rc=$rc output: $out"
grep -qxF 'profile=example' <<<"$out" && grep -qxF 'projects=EX EXB' <<<"$out" && grep -qxF 'login=automatic' <<<"$out" &&
  grep -qxF 'slots=2' <<<"$out" && grep -qxF 'environment=qa' <<<"$out" && grep -qxF 'chat-space=spaces/EXAMPLE' <<<"$out" &&
  ok "returns the frontmatter fields as key=value, hyphenated keys included" || bad "fields: $out"
grep -qxF 'fallback=' <<<"$out" && ok "an empty field comes out with an empty value" || bad "empty field: $out"
grep -q '^# Example\|outside the frontmatter' <<<"$out" && bad "read the profile body" || ok "reads only the frontmatter"

[ "$(profile EXB | sed -n 's/^profile=//p')" = example ] && ok "accepts the project with no number" || bad "project with no number"
[ "$(profile APPN-1 | sed -n 's/^profile=//p')" = other ] && ok "finds the second project of the list" || bad "APPN-1"

# --all: a queue reads every profile through the same frontmatter reader
out=$(profile --all); rc=$?
blk() { awk -v n="$1" 'BEGIN { RS = "" } NR == n' <<<"$out"; }
[ "$rc" = 0 ] && [ "$(awk 'BEGIN { RS = "" } END { print NR }' <<<"$out")" = 2 ] &&
  [ "$(blk 1 | head -1)" = "file=$T/profiles/example.md" ] && grep -qxF 'slots=2' <<<"$(blk 1)" &&
  [ "$(blk 2 | head -1)" = "file=$T/profiles/other.md" ] && grep -qxF 'projects=APP APPN' <<<"$(blk 2)" &&
  ok "--all: one key=value block per profile, split by an empty line" || bad "--all: rc=$rc output: $out"
mkdir -p "$T/empty"; QA_PROFILES_DIR="$T/empty" bash "$DIR/profile.sh" --all > /dev/null 2>&1; rc=$?
[ "$rc" = 1 ] && ok "--all with no profile in the folder: exit 1" || bad "--all empty: rc=$rc"

err=$(profile AB-1 2>&1 >/dev/null); rc=$?
[ "$rc" = 1 ] && grep -q 'no profile for AB' <<<"$err" && ok "AB matches neither APP nor the projects: line of the body (exit 1)" || bad "AB-1: rc=$rc error: $err"

cp "$T/profiles/other.md" "$T/profiles/duplicate.md"
out=$(profile APP-5 2>&1); rc=$?
[ "$rc" = 3 ] && grep -q '^ERROR APP' <<<"$out" && ok "project in two profiles: ERROR (exit 3)" || bad "duplicate: rc=$rc output: $out"

use=$(profile 2>&1); rc=$?
[ "$rc" = 2 ] && grep -q -- '--all' <<<"$use" && ok "no argument: usage with --all (exit 2)" || bad "no argument: rc=$rc usage: $use"

# Formats a team may write: CRLF, TAB between projects, a comment and trailing spaces
mkdir -p "$T/formats"
printf -- '---\r\nprofile: crlf\r\nprojects: CR\tTB\r\nlogin: automatic   # comment\r\nslots: 1 \r\n---\r\n' > "$T/formats/crlf.md"
out=$(QA_PROFILES_DIR="$T/formats" bash "$DIR/profile.sh" TB-1 2>&1); rc=$?
[ "$rc" = 0 ] && grep -qxF 'profile=crlf' <<<"$out" && grep -qxF 'login=automatic' <<<"$out" && grep -qxF 'slots=1' <<<"$out" &&
  ok "accepts CRLF, TAB, a comment and trailing spaces" || bad "formats: rc=$rc output: $(cat -A <<<"$out")"
[ "$(QA_PROFILES_DIR="$T/formats" bash "$DIR/profile.sh" comment 2>/dev/null; echo "rc=$?")" = "rc=1" ] && ok "the comment does not become a project" || bad "the comment became a project"

out=$(QA_PROFILES_DIR="$T/does-not-exist" bash "$DIR/profile.sh" EX-1 2>&1); rc=$?
[ "$rc" = 3 ] && grep -q '^ERROR no profiles folder' <<<"$out" && ok "no profiles folder: ERROR (exit 3)" || bad "no folder: rc=$rc output: $out"

# A GitHub repository in projects: the id of the ticket is owner/repo#9
mkdir -p "$T/github"
printf -- '---\nprofile: shop\nprojects: SHOP my-org/my-shop\n---\n' > "$T/github/shop.md"
printf -- '---\nprofile: api\nprojects: my-org/my-shop-api\n---\n' > "$T/github/api.md"
github() { QA_PROFILES_DIR="$T/github" bash "$DIR/profile.sh" "$@" 2>&1; }
name() { sed -n 's/^profile=//p'; }
[ "$(github my-org/my-shop#9 | name)" = shop ] && [ "$(github my-org/my-shop-api#12 | name)" = api ] &&
  ok "finds the team by a GitHub id, with hyphens in the owner and in the repository" || bad "GitHub id: $(github my-org/my-shop#9)"
[ "$(github SHOP-9 | name)" = shop ] && ok "the same team has a Jira project too" || bad "SHOP-9: $(github SHOP-9)"
[ "$(github My-Org/My-Shop#9 | name)" = shop ] && ok "GitHub names have no case difference" || bad "case: $(github My-Org/My-Shop#9)"
out=$(github other/my-shop#9); rc=$?
[ "$rc" = 1 ] && grep -q 'no profile for other/my-shop' <<<"$out" && ok "another owner: no profile (exit 1)" || bad "other owner: rc=$rc output: $out"
out=$(github '#9'); rc=$?
[ "$rc" = 2 ] && grep -q '^usage' <<<"$out" && ok "#9 does not say the repository: usage (exit 2)" || bad "#9: rc=$rc output: $out"

[ "$failures" = 0 ] && echo "ok: profile.sh" || { echo "FAIL ($failures)"; exit 1; }
