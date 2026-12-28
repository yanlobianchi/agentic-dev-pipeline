#!/usr/bin/env bash
# Test of lessons.sh with no network: throwaway git repositories, a fake "gh" and the converter of the Jira comments.
# shellcheck disable=SC2016
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
S="$DIR/.."/scripts/lessons.sh
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
export HOME="$T" PIPELINE_CONFIG=/dev/null GIT_CONFIG_NOSYSTEM=1
unset LESSONS_DENYLIST GIT_HOST GIT_HOST_OWNER
git config --global user.name t; git config --global user.email t@t; git config --global init.defaultBranch main
failures=0 rc=0
check() { if (eval "$2"); then echo "ok - $1"; else echo "FAIL - $1 (rc=$rc)"; sed 's/^/     /' "$T/out" "$T/err" | head -8; failures=$((failures + 1)); fi; }
l() { bash "$S" "$@" > "$T/out" 2> "$T/err"; rc=$?; }
c() { printf '%s\n' "$1" > "$T/in.md"; l check "$T/in.md"; }
wiki() { jq -Rsr -f "$DIR/../../qa-core/scripts/md2wiki.jq" "$1"; }
lesson() { # lesson [head] [context] [symptom] [decision] [evidence]
  printf -- '- **Lesson:** %s\n  - **Context:** %s\n  - **Symptom:** %s\n  - **Decision:** %s\n  - **Evidence:** %s\n' \
    "${1-devcheck · escaped}" "${2-a context}" "${3-a symptom}" "${4-a decision}" "${5-commit ba27837 has the fact}"
}
section() { printf '## Lessons (v1)\n%s\n' "$1"; }

# Three real cases of this repository (#9, #10, #11)
REAL="## Lessons (v1)
$(lesson 'devcheck · escaped' 'a commit of the type `fix`, with the issue number right after the type' 'the merge closed the issue before the QA' 'the number goes at the end of the message' 'commit ba27837 closed the issue; `test/closing-keyword.test.sh` covers it')
$(lesson 'devcheck · escaped' 'two stations read the same label of the DevReport' '`ship-ticket` looked for `required`, but the DevReport has `needed`, so the approval gate never applied' 'compare the values of a label in each station that reads it' 'commit 75c7f3c changes `skills/ship-ticket/SKILL.md`')
$(lesson 'self-review · spec-changed' 'a default value that depends on the branches of the repository {main, develop}' 'the default in the spec sent a library to `develop`, against another criterion' 'try each default against a repository with each branch layout' 'commit d475217 and the Decision log of `docs/specs/11.md`')"

# ---- check: AC1, AC9
c "# DevReport

$REAL

## QA
**Manual QA:** needed"
check "the three real cases are valid in a report, with a warning for the names" '[ $rc = 0 ] && grep -q "LESSONS_DENYLIST" "$T/err"'
printf '# Devcheck\n\n%s\n\n## Result\n1. ok\n' "$REAL" > "$T/r.md"; wiki "$T/r.md" > "$T/r.wiki"; l check "$T/r.wiki"
check "the same section in wiki markup is valid" '[ $rc = 0 ] && grep -q "^h2. Lessons (v1)" "$T/r.wiki"'
l check < "$T/r.md"; check "check reads the standard input" '[ $rc = 0 ]'
{ echo '# Lessons (v1) — acme/app#9'; echo; for i in 1 2 3 4; do lesson 'qa · workaround' "case $i"; done; } > "$T/f.md"; l check "$T/f.md"
check "a lessons file is valid, also with more than 3 lessons" '[ $rc = 0 ]'
c '# DevReport

text'; check "a text with no section exits with 0 and says nothing" '[ $rc = 0 ] && [ ! -s "$T/out" ] && [ ! -s "$T/err" ]'
c "$(printf 'An example:\n```markdown\n## Lessons (v1)\n- nothing\n```\n## Lessons learned\nfree text')"; check "a code block and another heading are not the section" '[ $rc = 0 ]'
c "$(section '- **Lesson:** qa · escaped
  - **Context:** a long context that
    goes on in the next line
  - **Symptom:** s s
  - **Decision:** d d
  - **Evidence:** e e')"; check "a field can go on in the next line" '[ $rc = 0 ]'

# ---- check: AC2
bad() { check "$1: exits 1 and says '$2'" '[ $rc = 1 ] && grep -qiF -- "'"$2"'" "$T/out"'; }
c "$(section "$(lesson | grep -v Symptom)")"; bad "a field is absent" "Symptom: missing"
c "$(section "$(lesson 'qa · escaped' '')")"; bad "a field is empty" "Context: missing"
c "$(section "$(lesson 'qa · escaped' a b '<what the station does>')")"; bad "a field is a placeholder" "Decision: missing"
c "$(section "$(lesson; echo '  - **Evidence:** other')")"; bad "a field comes two times" "Evidence: repeated"
c "$(section "$(lesson 'deploy · escaped')")"; bad "an unknown station" "station"
c "$(section "$(lesson 'qa · idea')")"; bad "an unknown trigger" "trigger"
c "$(section "$(lesson 'qa')")"; bad "no trigger" "trigger"
c "$(section "$(lesson 'qa · escaped' "$(printf 'a%.0s' {1..301})")")"; bad "a field with 301 characters" "Context: more than 300 characters"
c "$(section "$(lesson 'qa · escaped' "$(printf 'é%.0s' {1..300})")")"; check "a field with 300 characters is valid" '[ $rc = 0 ]'
c "$(section "$(lesson; lesson; lesson; lesson)")"; bad "4 lessons in a report" "more than 3 lessons"
c "$(section "free text
$(lesson)")"; bad "text outside a lesson" "text outside a lesson"
c "$(section '')"; bad "a section with no lesson" "no lesson"
c "$(lesson | sed '1i ## Lessons (v2)')"; bad "an unknown version" "version"
c "$(lesson | sed '1i ## Lessons')"; bad "no version" "version"
c "$(section "$(lesson; lesson 'qa · escaped' '')")"; bad "the message names the lesson" "lesson 2, Context"
l check "$T/none.md"; check "a file that does not exist is a usage error" '[ $rc = 2 ]'

# ---- check: AC3
leak() { # leak <rule> <value>: in each field, and never printed
  c "$(section "$(lesson 'qa · escaped' a b c "the output was $2 there")")"
  check "refuses $1 and does not print it: ${2:0:12}..." '[ $rc = 1 ] && grep -q "Evidence: '"$1"'" "$T/out" && ! grep -qF -- "'"$2"'" "$T/out" "$T/err"'
}
leak credential 'password: s3cr3tReal'
leak credential 'DB_PASSWORD=hunter2x'
leak credential 'senha=abc123'
leak credential 'api_key=abc123xyz789'
leak credential 'AKIAABCDEFGHIJKLMNOP'
leak credential "ghp_$(printf 'a1%.0s' {1..18})"
leak credential 'postgresql://app:s3cr3t@db/x'
leak credential 'Bearer abcdefghij0123456789'
leak credential 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIi'
leak credential '-----BEGIN RSA PRIVATE KEY-----'
leak e-mail 'maria.silva@example.com'
leak 'private address' '10.1.2.3'
leak 'private address' '192.168.0.7'
leak 'private address' '172.20.1.1'
leak 'home path' '/ho''me/maria/app'
leak 'home path' '/Use''rs/Maria/app'
leak 'home path' 'C:\Users\maria'
leak 'personal number' '123.456.789-09'
leak 'personal number' '12345678909'
c "$(section "$(lesson 'qa · escaped' 'the token expired and the password field is empty' 'version 10.2.3 of the basic authentication' 'read the api key from the vault' 'commit ba27837, PR 26 and https://github.com/acme/app/pull/26')")"
check "plain words, a version and a link are not a leak" '[ $rc = 0 ]'
printf '# customers\nAcme Health\nACM\n\n  Zeta+Co \r\n' > "$T/deny"; export LESSONS_DENYLIST="$T/deny"
leak 'local list' 'the ACME HEALTH system'
leak 'local list' 'acm_api'
leak 'local list' 'zeta+co'
c "$(section "$(lesson 'qa · escaped' 'an acmatic word')")"; check "a short term matches only a whole word; with a list there is no warning" '[ $rc = 0 ] && [ ! -s "$T/err" ]'
c "$(section "$(lesson 'qa · escaped' "a b" 'Acme
    Health in two lines')")"; check "a term in two lines is found" '[ $rc = 1 ]'
export LESSONS_DENYLIST="$T/no-list"; c "$(section "$(lesson)")"; check "a list that does not exist is an error, not an approval" '[ $rc = 3 ] && grep -q "LESSONS_DENYLIST" "$T/err"'
: > "$T/empty"; export LESSONS_DENYLIST="$T/empty"; c "$(section "$(lesson)")"; check "an empty list gives the warning" '[ $rc = 0 ] && grep -q "LESSONS_DENYLIST" "$T/err"'
unset LESSONS_DENYLIST

[ "$failures" = 0 ] && echo "all passed" || { echo "$failures failed"; exit 1; }
