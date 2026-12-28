#!/usr/bin/env bash
# Test of profile.sh, with profiles in a temporary folder: a new team only creates a file and the script returns the
# queue data as key=value. The file of the repository comes from a temporary git remote.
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

# --repo: the file of the repository, from the default branch of origin
R="$T/remote.git" W="$T/writer" C="$T/clone" REPO_FILE=.pipeline-profile.md
g() { git -c user.email=t@e -c user.name=t "$@" > /dev/null 2>&1; }
publish() { shift; printf -- "$1" > "$W/$REPO_FILE"; g -C "$W" add -A; g -C "$W" commit -m x; g -C "$W" push origin HEAD:trunk; }
g init --bare -b trunk "$R"; g clone "$R" "$W"; g -C "$W" commit --allow-empty -m first; g -C "$W" push origin HEAD:trunk
g clone "$R" "$C"
printf -- '---\nprofile: team\nprojects: TM\nlogin: manual\nbase-branch: develop\nqa-branch: qa-team\nrelease-branch: main\nqa: on\n---\n' > "$T/profiles/team.md"

[ "$(profile TM-1 --repo "$C" 2>&1)" = "$(profile TM-1)" ] && ok "--repo with no repository file: the output of the team file" || bad "no repository file: $(profile TM-1 --repo "$C" 2>&1)"
out=$(profile NONE-1 --repo "$C" 2>&1); rc=$?
[ "$rc" = 1 ] && grep -q 'no profile for NONE' <<<"$out" && ok "no file at all: exit 1" || bad "no file at all: rc=$rc output: $out"
out=$(QA_PROFILES_DIR="$T/does-not-exist" bash "$DIR/profile.sh" TM-1 --repo "$C" 2>/dev/null); rc=$?
[ "$rc" = 1 ] && [ -z "$out" ] && ok "--repo with no profiles folder: no team file, not an ERROR" || bad "--repo, no folder: rc=$rc output: $out"

publish -- '---\nbase-branch: trunk   # a comment\n# a line of comment\nqa-branch:\nqa: off\n---\n## Domain rules\n- login: a rule, not a field\n'
out=$(profile TM-1 --repo "$C" 2>&1); rc=$?
[ "$rc" = 0 ] && grep -qxF 'base-branch=trunk' <<<"$out" && grep -qxF 'qa=off' <<<"$out" && [ "$(grep -c '^base-branch=\|^qa=' <<<"$out")" = 2 ] &&
  ok "a field of the repository file replaces the one of the team, and the clone gets the new commit of origin" || bad "precedence: rc=$rc output: $out"
grep -qxF 'release-branch=main' <<<"$out" && grep -qxF 'login=manual' <<<"$out" && grep -qxF "file=$T/profiles/team.md" <<<"$out" &&
  ok "a field that the repository file does not have comes from the team" || bad "team fields: $out"
[ "$(grep '^qa-branch=' <<<"$out")" = qa-branch=qa-team ] && ok "an empty field of the repository file counts as absent" || bad "empty field: $out"
ref=$(sed -n 's/^repo-file=//p' <<<"$out")
git -C "$C" show "$ref" 2>/dev/null | grep -q '^## Domain rules' && ok "repo-file= is a name that git show reads" || bad "repo-file: $ref"
out=$(profile NONE-1 --repo "$C" 2>&1); rc=$?
[ "$rc" = 0 ] && grep -qxF 'qa=off' <<<"$out" && ! grep -q '^file=' <<<"$out" && [ -z "$(grep -x '' <<<"$out")" ] &&
  ok "only the repository file: exit 0 and no file=" || bad "only the repository file: rc=$rc output: $out"

publish -- '---\nqa: on\n---\n'
g -C "$C" checkout -b feature/9; printf -- '---\nqa: off\n---\n' > "$C/$REPO_FILE"; g -C "$C" add -A; g -C "$C" commit -m off; g -C "$C" push origin feature/9
[ "$(profile NONE-1 --repo "$C" | grep '^qa=')" = qa=on ] && ok "a ticket branch cannot turn off its QA" || bad "ticket branch: $(profile NONE-1 --repo "$C" 2>&1)"
printf -- '---\nqa: off\nlogin: x\n---\n' > "$C/$REPO_FILE"
[ "$(profile NONE-1 --repo "$C" | grep '^qa=')" = qa=on ] && ok "the working tree does not count" || bad "working tree: $(profile NONE-1 --repo "$C" 2>&1)"
g -C "$C" remote set-head origin -d
[ "$(profile NONE-1 --repo "$C" | grep '^qa=')" = qa=on ] && ok "a clone with no origin/HEAD asks origin for the default branch" || bad "no origin/HEAD: $(profile NONE-1 --repo "$C" 2>&1)"

refuse() { # refuse <what> <text of the ERROR> <file>
  publish -- "$3"; out=$(profile TM-1 --repo "$C" 2>/dev/null); rc=$?
  [ "$rc" = 3 ] && [[ "$out" == ERROR*"$2"* ]] && [ "$(wc -l <<<"$out")" = 1 ] && ok "repository file with $1: ERROR (exit 3)" || bad "$1: rc=$rc output: $out"
}
refuse "a field of the team (login)" login '---\nlogin: automatic\n---\n'
refuse "a field of the team (environment)" environment '---\nqa: on\nenvironment: prod\n---\n'
refuse "a qa that is not on or off" 'qa' '---\nqa: maybe\n---\n'
refuse "a command as a branch" 'base-branch' '---\nbase-branch: main;id\n---\n'
refuse "an option as a branch" 'base-branch' '---\nbase-branch: --force\n---\n'
refuse "a branch that git refuses" 'qa-branch' '---\nqa-branch: qa..x\n---\n'
refuse "a field two times" 'qa' '---\nqa: on\nqa: off\n---\n'
refuse "a qa with an = at the end" 'qa' '---\nqa: off=\n---\n'
refuse "no frontmatter" 'frontmatter' 'qa: off\n'
rm "$C/$REPO_FILE"

publish -- '---\r\nqa: off\r\n---\r\n'
[ "$(profile NONE-1 --repo "$C" | grep '^qa=')" = qa=off ] && ok "the repository file accepts CRLF" || bad "CRLF: $(profile NONE-1 --repo "$C" 2>&1 | cat -A)"
g -C "$C" remote set-head origin trunk; g -C "$C" remote set-url origin "$T/no-access.git"
out=$(profile NONE-1 --repo "$C" 2>"$T/err"); rc=$?
[ "$rc" = 0 ] && grep -qxF 'qa=off' <<<"$out" && grep -q '^warning' "$T/err" && ok "origin does not answer: the local copy, with a warning" || bad "offline: rc=$rc output: $out $(cat "$T/err")"
g -C "$C" remote set-head origin -d
out=$(profile TM-1 --repo "$C" 2>/dev/null); rc=$?
[ "$rc" = 3 ] && [[ "$out" == ERROR* ]] && ok "no default branch to read: ERROR (exit 3), not the team file alone" || bad "no default branch: rc=$rc output: $out"
out=$(profile TM-1 --repo "$T/empty" 2>/dev/null); rc=$?
[ "$rc" = 3 ] && [[ "$out" == ERROR* ]] && ok "--repo that is not a repository: ERROR (exit 3)" || bad "not a repository: rc=$rc output: $out"
profile TM-1 --repo > /dev/null 2>&1; [ $? = 2 ] && ok "--repo with no folder: usage (exit 2)" || bad "--repo with no folder"

sed 's/^qa: on/qa: maybe/' "$T/profiles/team.md" > "$T/x" && mv "$T/x" "$T/profiles/team.md"
out=$(profile TM-1); rc=$?
[ "$rc" = 3 ] && [[ "$out" == ERROR*qa* ]] && ok "an invalid qa in the team file: ERROR (exit 3)" || bad "invalid team field: rc=$rc output: $out"

cp "$DIR/../../../$REPO_FILE" "$W/" 2>/dev/null || rm -f "$W/$REPO_FILE"
g -C "$W" add -A; g -C "$W" commit -m own; g -C "$W" push origin HEAD:trunk; g -C "$C" remote set-url origin "$R"
out=$(profile NONE-1 --repo "$C" 2>&1); rc=$?
[ "$rc" = 0 ] && grep -qxF 'base-branch=main' <<<"$out" && grep -qxF 'qa=off' <<<"$out" && ok "the profile of this repository is valid" || bad "this repository: rc=$rc output: $out"

[ "$failures" = 0 ] && echo "ok: profile.sh" || { echo "FAIL ($failures)"; exit 1; }
