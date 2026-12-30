#!/usr/bin/env bash
# Test of lessons.sh with no network: throwaway git repositories, a fake "gh" and the converter of the Jira comments.
# shellcheck disable=SC2016
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
S="$DIR/lessons.sh"
if [ $# = 0 ]; then   # the two halves are independent: run them at the same time
  O="$(mktemp -d)"; trap 'rm -rf "${O:?}"' EXIT
  bash "$0" check > "$O/check" 2>&1 & a=$!; bash "$0" record > "$O/record" 2>&1 & b=$!
  wait $a; ra=$?; wait $b; rb=$?; cat "$O/check" "$O/record"
  [ $ra$rb = 00 ] && { echo "all passed"; exit 0; } || { echo "FAIL"; exit 1; }
fi
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
. "$DIR/../../../test/fake-home.sh"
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

if [ "$1" = check ]; then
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
for x in 'Reviewed by a person' '### Versions' '---' '| a | b |' 'h3. Versions'; do
  c "$(section "$(lesson)

$x")"; bad "text after the last lesson: $x" "text outside a lesson"
  c "$(section "$(lesson)
$x
")"; [ "$x" = 'Reviewed by a person' ] || bad "right after the lesson: $x" "text outside a lesson"
done
for x in … ... TODO tbd - n/a '`<x>`'; do c "$(section "$(lesson 'qa · escaped' "$x")")"; bad "a placeholder: $x" "Context: missing"; done
for h in '### Lessons (v1)' '## Lessons (v1):' '## 5. Lessons (v1)' '## lessons (v1)' 'h3. Lessons (v1)'; do c "$h
$(lesson)"; bad "a heading with another form: $h" "heading"; done
for x in '{noformat}git log{noformat}' '{code}x{code}' '```git log```'; do c "$x

$(section "$(lesson 'qa · idea')")"; bad "a code in one line does not hide the section: $x" "trigger"; done
i=0; for x in 'Output: {noformat}\nx\n{noformat}' '{noformat}\nx{noformat}' '{noformat}x\ny{noformat}' '{code:java}\n{noformat}\n{code}' '```\n{code}\n```' 'the text `{code}` opens a block'; do
  i=$((i + 1)); c "$(printf "$x")

$(section "$(lesson 'qa · idea')")"; bad "a closed block does not hide the section ($i)" "trigger"; done
i=0; for x in '````markdown\n%s\n````' '```\n%s\n```' '~~~\n%s\n~~~' '````\n```\n%s\n```\n````' '{noformat}\n%s\n{noformat}' 'Example: {code}\n%s\n{code}'; do
  i=$((i + 1)); c "$(printf -- "$x" "$(section "$(lesson 'qa · idea')")")"; check "a section in a code block is an example ($i)" '[ $rc = 0 ] && [ ! -s "$T/out" ]'; done
c "$(printf '```\nopen\n\n%s' "$(section "$(lesson)")")"; bad "a block that does not close before the section" "code block"
c "$(section "$(lesson)
- **Result:** ok")"; bad "another list item right after the lesson" "text outside a lesson"
c "$(section "$(lesson)
    #9 has the rest of the text")"; check "a line that starts with a number of a ticket goes on with the field" '[ $rc = 0 ]'
c "$(section '')"; bad "a section with no lesson" "no lesson"
c "$(lesson | sed '1i ## Lessons (v2)')"; bad "an unknown version" "version"
c "$(lesson | sed '1i ## Lessons')"; bad "no version" "version"
c "$(section "$(lesson; lesson 'qa · escaped' '')")"; bad "the message names the lesson" "lesson 2, Context"
l check "$T/none.md"; check "a file that does not exist is a usage error" '[ $rc = 2 ]'

# ---- check: AC3
leak() { # leak <rule> <value>: refused, and never printed
  V=$2
  c "$(section "$(lesson 'qa · escaped' a b c "the output was $2 there")")"
  check "refuses $1 and does not print it: ${2:0:12}..." '[ $rc = 1 ] && grep -q "Evidence: '"$1"'" "$T/out" && ! grep -qF -- "$V" "$T/out" "$T/err"'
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
leak credential '**password:** hunter2x'
leak credential 'pwd=hunter2x'
leak credential 'DB_PWD: hunter2x'
leak credential 'credential: hunter2x'
leak credential 'AccountKey=abcd1234abcd=='
leak credential 'curl -u admin:hunter2x host'
leak credential 'curl -uadmin:hunter2x host'
leak credential 'curl --user admin:hunter2x host'
leak credential 'Bearer abcdefghijabcdefghijabcdefghij'
leak credential '${DB_PASSWORD}, password: hunter2x'
leak e-mail 'maria.silva@example.com'
leak 'private address' '10.1.2.3'
leak 'private address' '192.168.0.7'
leak 'private address' '172.20.1.1'
leak 'home path' '/ho''me/maria/app'
leak 'home path' '/Use''rs/Maria/app'
leak 'home path' 'C:\Users\maria'
leak 'personal number' '123.456.789-09'
leak 'personal number' '12345678909'
for x in '12.345.678/0001-95' '12.ABC.345/01DE-35' '(62) 99999-8888' '(62)3222-1111' '(062) 3222-1111' '(62) 9 9999-8888' '62 99999-8888' '62-99999-8888' '62 9 9999-8888' '62 3222-1111' \
  '+55 62 99999-8888' '+5562999998888' '+55 (62) 3222-1111' '+55 62 3222 1111' '99999-8888'; do leak 'personal number' "$x"; done
c "$(section "$(lesson 'qa · escaped' 'the token expired and the password field is empty' 'version 10.2.3 of the basic authentication' 'read the api key from the vault' 'commit ba27837, PR 26 and https://github.com/acme/app/pull/26')")"
check "plain words, a version and a link are not a leak" '[ $rc = 0 ]'
for x in 'password: ${DB_PASSWORD}' 'the basic responsibilities of the class' '/ho''me/runner/work/app' 'git@github.com:acme/app.git' 'https://github.com/a/b/actions/runs/12345678901' 'V20261228101112__add.sql' 'docker run -u 1000:1000 image' 'PWD=/workspace in the job' \
  'version 1.2.3 to 12.345.678' '2026-12-28 10:30' 'from 2024-2025' 'in 12 2024-2025' 'pages 10 2000-2100' '(10) 2025 2026' 'commit ba27837 and 7831230' '3f2a99999-8888' \
  '91234567-1234-4abc-8def-123456789012' '1.0.9-SNAPSHOT' '20261228-1030' 'run 1735387200' 'PROJ-12345-6789' 'lines 12000-12500' 'jdk 21.0.13+100000002.0.LTS' 'port 5432 to 5433'; do
  c "$(section "$(lesson 'qa · escaped' "$x")")"; check "ordinary text is not a leak: $x" '[ $rc = 0 ]'
done
printf '\xef\xbb\xbfFirst Name Co\n# customers\nAcme Health\nACM\n\n  Zeta+Co \r\n東芝\n삼성\n' > "$T/deny"; export LESSONS_DENYLIST="$T/deny"
leak 'local list' 'the ACME HEALTH system'
leak 'local list' 'first name co'
leak 'local list' 'Acme-Health'
leak 'local list' '**Acme** Health'
leak 'local list' 'acm_api'
leak 'local list' 'the AcmeHealthClient class'
leak 'local list' 'zeta+co'
leak 'local list' 'システムは東芝の環境で停止した'   # no space between words: a short name is inside the text
leak 'local list' '이것은 삼성의 환경이다'
c "$(section "$(lesson 'qa · escaped' 'an acmatic word')")"; check "a short term matches only a whole word; with a list there is no warning" '[ $rc = 0 ] && [ ! -s "$T/err" ]'
c "$(section "$(lesson 'qa · escaped' "a b" 'Acme
    Health in two lines')")"; check "a term in two lines is found" '[ $rc = 1 ]'
export LESSONS_DENYLIST="$T/no-list"; c "$(section "$(lesson)")"; check "a list that does not exist is an error, not an approval" '[ $rc = 3 ] && grep -q "LESSONS_DENYLIST" "$T/err"'
echo 'C++' > "$T/symbols"; export LESSONS_DENYLIST="$T/symbols"; leak 'local list' 'the c++ team'
c "$(section "$(lesson 'qa · escaped' 'a class in C and Java')")"; check "a term with symbols is not only its letter" '[ $rc = 0 ]'
: > "$T/empty"; export LESSONS_DENYLIST="$T/empty"; c "$(section "$(lesson)")"; check "an empty list gives the warning" '[ $rc = 0 ] && grep -q "LESSONS_DENYLIST" "$T/err"'
unset LESSONS_DENYLIST

# ---- list and scan: what retro-ticket uses (docs/specs/13.md)
{ echo '# Lessons (v1) — acme/app#9'; echo; lesson 'qa · escaped' 'one case'; echo; echo '# Lessons (v1) — acme/app#10'; echo; lesson 'plan · stuck' 'other case'; } > "$T/two.md"
l list < "$T/two.md"; cp "$T/out" "$T/ids"; check "list prints each lesson with an id, of more than one file" '[ $rc = 0 ] && [ "$(jq -r .context "$T/out" | xargs)" = "one case other case" ] && [ "$(jq -r .id "$T/out" | grep -cE "^[0-9a-f]{12}$")" = 2 ] && [ "$(jq -r .id "$T/out" | sort -u | wc -l)" = 2 ]'
section "$(lesson 'qa · escaped' '**One**   case.')" > "$T/again.md"; l list < "$T/again.md"; check "the same text in another form has the same id" '[ -s "$T/out" ] && [ "$(jq -r .id "$T/out")" = "$(head -1 "$T/ids" | jq -r .id)" ]'
section "$(lesson 'qa · escaped' 'password: hunter2x'; lesson)" > "$T/mix.md"; l list < "$T/mix.md"
check "list leaves out a refused lesson, and says so with no value" '[ $rc = 1 ] && [ "$(wc -l < "$T/out")" = 1 ] && grep -q credential "$T/err" && ! grep -q hunter2x "$T/out" "$T/err"'
s() { printf '%s\n' "$1" > "$T/text"; shift; l scan "$@" < "$T/text"; }
{ printf '# Lessons (v1) — ZETACARE-123\n\n'; lesson 'qa · escaped' 'the merge closed the issue before the QA of the team'; } > "$T/raw.md"
for ((i = 1; i <= 150; i++)); do lesson 'qa · escaped' "case $i $(printf 'word%.0s ' {1..50})" "$(printf 'more%.0s ' {1..55})" "$(printf 'text%.0s ' {1..55})" "$(printf 'long%.0s ' {1..55})"; done > "$T/lines"; { echo '# Lessons (v1) — a/b#1'; cat "$T/lines"; } > "$T/long.md"
l list < "$T/long.md"; check "list reads a log that is bigger than one argument can be" '[ $rc = 0 ] && [ "$(wc -c < "$T/long.md")" -gt 131072 ] && [ "$(wc -l < "$T/out")" = 150 ]'
s 'a normal rule'; check "scan accepts normal text" '[ $rc = 0 ] && [ ! -s "$T/out" ]'
s 'write to maria@example.com'; check "scan refuses the values that check refuses, and does not print them" '[ $rc = 1 ] && [ "$(cat "$T/out")" = e-mail ] && ! grep -q maria "$T/out" "$T/err"'
s 'a normal rule' acme/app; check "scan of the text of another project needs the local list" '[ $rc = 3 ] && grep -q LESSONS_DENYLIST "$T/err"'
echo 'Zeta Health' > "$T/deny"; export LESSONS_DENYLIST="$T/deny"
s 'see acme/app#9' acme/app; check "scan refuses the name of the project" '[ $rc = 1 ] && [ "$(cat "$T/out")" = "local list" ]'
for x in 'the acme module' 'ticket ZETACARE-123' 'class AcmeApp'; do s "$x" acme/app "$T/raw.md"; check "scan refuses the owner, a ticket and the name with no space: $x" '[ $rc = 1 ] && [ "$(cat "$T/out")" = "local list" ]'; done
for x in 'the parcel-tracker app' 'a ParcelTracker class'; do s "$x" acme/parcel-tracker; check "scan refuses a repository name of two words alone: $x" '[ $rc = 1 ]'; done
s 'the app starts' acme/app; check "a repository name of one word alone is ordinary text" '[ $rc = 0 ]'
s 'the zeta
health case' acme/app; check "scan finds a term in two lines" '[ $rc = 1 ]'
s 'token:
missing' acme/app; check "a word at the end of a line is not a credential" '[ $rc = 0 ]'
s 'A **merge** closed the
issue, before noon' acme/app "$T/raw.md"; check "five words in sequence of a lesson are accepted" '[ $rc = 0 ]'
s 'Now: the merge closed the
issue - before it' acme/app "$T/raw.md"; check "six words in sequence of a lesson are refused, also in two lines" '[ $rc = 1 ] && [ "$(cat "$T/out")" = "text of a lesson" ]'
l scan acme/app "$T/long.md" < "$T/raw.md"; check "scan compares with a long log" '[ $rc -le 1 ]'
unset LESSONS_DENYLIST

else
# ---- commit and pr: a clone of acme/app with the ticket branch, and a fake gh that keeps the PRs in a file
mkdir "$T/bin"; cat > "$T/bin/gh" <<'GH'
#!/usr/bin/env bash
echo "$*" >> "$PRS.calls"
case "$1 $2" in
  "pr list") [ -s "$PRS" ] && echo '[{"number":7,"state":"OPEN","headRefName":"b","baseRefName":"main","title":"t","url":"https://example.com/pull/7"}]' || echo '[]' ;;
  "pr create") [ -z "${GH_FAIL:-}" ] || exit 1; printf '%s\n' "$@" >> "$PRS"; echo "https://example.com/pull/7" ;;
  *) exit 1 ;;
esac
GH
chmod +x "$T/bin/gh"; export PATH="$T/bin:$PATH" PRS="$T/prs"
new() { # new: a remote with main, and a clone on the branch feature/9-x with one commit
  rm -rf "$T/acme" "$T/c" "$PRS" "$PRS.calls"; git init -q --bare "$T/acme/app.git"; git clone -q "$T/acme/app.git" "$T/c" 2> /dev/null; cd "$T/c" || exit 1
  echo a > a; git add a; git commit -qm a; git push -q origin main; git remote set-head origin main
  git checkout -qb feature/9-x; echo b > b; git add b; git commit -qm "feat: b (#9)"; git push -qu origin feature/9-x
}
ticket() { # ticket <github|jira> [comment file, trusted, kind]...: the output of tracker.sh read
  local t=$1 cs='[]'; shift
  while [ $# -gt 0 ]; do cs=$(jq --rawfile b "$1" --argjson t "$2" --arg k "$3" '. + [{body: $b, trusted: $t, kind: $k}]' <<<"$cs"); shift 3; done
  if [ "$t" = jira ]; then git checkout -q -B feature/BILL-9-x; jq '{tracker: "jira", id: "BILL-9", key: "BILL-9", slug: "BILL-9", comments: .}' <<<"$cs"
  else jq '{tracker: "github", id: "acme/app#9", key: "#9", slug: "9", comments: .}' <<<"$cs"; fi > "$T/t.json"
}
F=docs/lessons/9.md
count() { grep -c '^- \*\*Lesson' "$1"; }
one() { section "$(lesson "${1:-plan · stuck}" "${2:-one context}")" > "$T/s.md"; }
clean() { [ -z "$(git status --porcelain)" ] && [ "$(git worktree list | wc -l)" = 1 ]; }
heads() { git ls-remote --heads origin | wc -l; }

# AC4: before the merge, the lesson goes to the ticket branch, and so to its PR
new; ticket github; one; echo other > other; git add other; l commit "$T/t.json" "$T/s.md"
check "commit records a lesson on the ticket branch" '[ $rc = 0 ] && [ "$(git log -1 --format=%s)" = "docs: record the lessons of the ticket (#9)" ] && [ "$(count $F)" = 1 ]'
check "the only message is the warning about the list" '[ "$(wc -l < "$T/err")" = 1 ] && grep -q LESSONS_DENYLIST "$T/err"'
check "the commit has only the lessons file" '[ "$(git show --format= --name-only)" = "$F" ] && [ "$(git diff --cached --name-only)" = other ]'
check "the file names the ticket and passes the check" 'head -1 $F | grep -qx "# Lessons (v1) — acme/app#9" && bash "$S" check $F 2> /dev/null'
check "the lesson is in the diff of the PR of the ticket" 'git diff --name-only origin/main...HEAD | grep -qx "$F"'
l commit "$T/t.json" "$T/s.md"; check "the same lesson does not enter two times" '[ $rc = 0 ] && [ "$(count $F)" = 1 ] && [ "$(git log --oneline -- $F | wc -l)" = 1 ]'
one 'self-review · escaped' two; l commit "$T/t.json" "$T/s.md"; check "a second lesson goes at the end of the same file" '[ $rc = 0 ] && [ "$(count $F)" = 2 ] && tail -4 $F | grep -q two && bash "$S" check $F 2> /dev/null'
new; ticket github; mkdir -p docs/lessons; w=$(printf 'word%.0s ' {1..55})
{ printf '# Lessons (v1) — acme/app#9\n\n'; for i in {1..150}; do lesson 'qa · escaped' "case $i" "$w" "$w" "$w$w"; done; } | sed 's/ $//' > $F; git add $F; git commit -qm long; one 'qa · escaped' 'one more'; l commit "$T/t.json" "$T/s.md"
check "commit adds to a file that is bigger than one argument can be" '[ $rc = 0 ] && [ "$(wc -c < $F)" -gt 131072 ] && [ "$(count $F)" = 151 ]'
new; ticket jira; one; l commit "$T/t.json" "$T/s.md"
check "a Jira ticket: file and message with its key" '[ $rc = 0 ] && [ -f docs/lessons/BILL-9.md ] && [ "$(git log -1 --format=%s)" = "docs: BILL-9 record the lessons of the ticket" ]'
for b in main develop master release hotfix; do
  new; ticket github; one; git checkout -q -B "$b"; l commit "$T/t.json" "$T/s.md"; check "commit refuses the shared branch $b" '[ $rc = 3 ] && [ ! -e $F ] && clean'
done
for b in feature/20-other qa homolog release/9 hotfix/2.9 feature/BILL-9-x feature/90 feature/20-fix-9-items feature/PROJ-20-phase-9 release-9 releases/9 qa-9; do
  new; ticket github; one; git checkout -q -B "$b"; l commit "$T/t.json" "$T/s.md"; check "commit refuses a branch that is not of the ticket 9: $b" '[ $rc = 3 ] && [ ! -e $F ] && clean'
done
for b in feature/9 bugfix/9-x dev-feature-9 feature/GH-9-x 9; do
  new; ticket github; one; git checkout -q -B "$b"; l commit "$T/t.json" "$T/s.md"; check "commit accepts the branch $b" '[ $rc = 0 ]'
done
new; ticket jira; one; for b in feature/BILL-90 feature/BILL-20-after-BILL-9 feature/XBILL-9; do git checkout -q -B "$b"; l commit "$T/t.json" "$T/s.md"; check "$b is not a branch of BILL-9" '[ $rc = 3 ]'; done
new; ticket github; one; l commit "$T/t.json" "$T/s.md"; echo '- password: hunter2x' >> $F; one 'qa · escaped' two; l commit "$T/t.json" "$T/s.md"
check "an edit by hand does not enter the commit" '[ $rc = 3 ] && ! git log -p | grep -q hunter2x && grep -q hunter2x $F'
printf '\n## Notes\n' > "$T/notes"; git checkout -q $F; cat "$T/notes" >> $F; git commit -qam notes; l commit "$T/t.json" "$T/s.md"
check "a file in another format is an error, and it does not change" '[ $rc = 3 ] && [ "$(count $F)" = 1 ] && clean'
new; ticket github; one; git checkout -q --detach; l commit "$T/t.json" "$T/s.md"; check "commit refuses a detached HEAD" '[ $rc = 3 ] && [ ! -e $F ]'
new; ticket github; one; mkdir -p sub; cd sub; l commit "$T/t.json" "$T/s.md"; cd ..; check "commit works from a folder of the repository" '[ $rc = 0 ] && [ -f $F ]'
new; ticket github; one; printf '#!/bin/sh\nexit 1\n' > .git/hooks/pre-commit; chmod +x .git/hooks/pre-commit; l commit "$T/t.json" "$T/s.md"
check "a commit that fails leaves nothing behind" '[ $rc = 3 ] && [ ! -e $F ] && clean'

# A refused lesson does not enter the file or a commit; the good one does
new; ticket github; section "$(lesson 'plan · stuck' good; lesson 'plan · stuck' 'password: s3cr3tReal')" > "$T/s.md"; l commit "$T/t.json" "$T/s.md"
check "a refused lesson does not enter the commit, and the exit is 1" '[ $rc = 1 ] && [ "$(count $F)" = 1 ] && ! git log -p | grep -q s3cr3tReal && ! grep -q s3cr3tReal "$T/out" "$T/err" && grep -q credential "$T/err"'
new; ticket github; one 'plan · stuck' 'password: s3cr3tReal'; l commit "$T/t.json" "$T/s.md"; check "only a refused lesson: no file and no commit" '[ $rc = 1 ] && [ ! -e $F ] && [ "$(git log -1 --format=%s)" = "feat: b (#9)" ]'

# AC5: the reports of the other stations
printf '# Devcheck\n\n%s\n\n## Result\nok\n' "$REAL" > "$T/r.md"; wiki "$T/r.md" > "$T/r.wiki"
new; ticket github "$T/r.md" true ''; l commit "$T/t.json"; check "commit takes the lessons of a report in markdown" '[ $rc = 0 ] && [ "$(count $F)" = 3 ]'; cp $F "$T/from-md"
new; ticket jira "$T/r.wiki" true ''; l commit "$T/t.json"; check "the same report in wiki markup gives the same lessons" '[ $rc = 0 ] && diff <(tail -n +2 "$T/from-md") <(tail -n +2 docs/lessons/BILL-9.md) > "$T/out"'
l commit "$T/t.json" "$T/r.md"; check "a lesson of the file and of the comment is the same lesson" '[ $rc = 0 ] && [ "$(count docs/lessons/BILL-9.md)" = 3 ]'
{ echo '# Spec — #9 — t'; cat "$T/r.md"; } > "$T/spec.md"; printf '# Doc\n```\n%s\n```\n' "$REAL" > "$T/code.md"
new; ticket github "$T/r.md" false '' "$T/spec.md" true spec "$T/code.md" true ''; l commit "$T/t.json"
check "an untrusted comment, a spec and a code block give no lesson" '[ $rc = 0 ] && [ ! -e $F ] && clean'

# AC6: after the merge, one PR from the base branch
new; ticket github "$T/r.md" true ''; one 'ship · workaround' 'ship context'; git checkout -q main; l pr "$T/t.json" main "$T/s.md"
B=feature/9-record-lessons
check "pr puts the lessons of the reports and of ship in one PR" '[ $rc = 0 ] && grep -q "pull/7" "$T/out" && [ "$(grep -c "^pr create" "$PRS.calls")" = 1 ] && [ "$(git show "origin/$B:$F" 2> /dev/null | grep -c "^- .*Lesson")" = 4 ]'
check "the PR goes from the lessons branch to the base, and names the ticket" 'grep -qx -- "$B" "$PRS" && grep -qx main "$PRS" && grep -q "Part of acme/app#9" "$PRS" && grep -q "(#9)" "$PRS"'
check "the PR has only the lessons file" '[ "$(git diff --name-only origin/main "origin/$B")" = "$F" ]'
check "pr does not merge, and does not touch the clone" '! grep -q "pr merge" "$PRS.calls" && [ ! -e $F ] && [ "$(git branch --show-current)" = main ] && clean'
l pr "$T/t.json" main "$T/s.md"; check "a second run opens no second PR and no commit" '[ $rc = 0 ] && grep -q "pull/7" "$T/out" && [ "$(grep -c "^pr create" "$PRS.calls")" = 1 ] && [ "$(git rev-list --count origin/main.."origin/$B")" = 1 ]'
one 'ship · escaped' 'a later lesson'; l pr "$T/t.json" main "$T/s.md"; check "a later lesson goes to the same PR" '[ $rc = 0 ] && [ "$(grep -c "^pr create" "$PRS.calls")" = 1 ] && [ "$(git show "origin/$B:$F" | grep -c "^- .*Lesson")" = 5 ]'
new; ticket github; one 'ship · workaround'; GH_FAIL=1 l pr "$T/t.json" main "$T/s.md"; check "a PR that fails: exit 3, and the message says that the branch is there" '[ $rc = 3 ] && grep -q "$B" "$T/err"'
l pr "$T/t.json" main "$T/s.md"; check "the next run opens the PR of that branch" '[ $rc = 0 ] && [ -s "$PRS" ] && [ "$(git rev-list --count origin/main.."origin/$B")" = 1 ]'
new; ticket github; one 'ship · workaround'; l pr "$T/t.json" main "$T/s.md"; git checkout -q main; git merge -q --squash "origin/$B" > /dev/null; git commit -qm squash; git push -q; rm -f "$PRS"
one 'ship · escaped' 'a later lesson'; l pr "$T/t.json" main "$T/s.md"
check "after a squash merge, a later lesson gets a new branch with no conflict" '[ $rc = 0 ] && [ -s "$PRS" ] && git merge-tree --write-tree origin/main "origin/$B-2" > /dev/null && [ "$(git show "origin/$B-2:$F" | grep -c "^- .*Lesson")" = 2 ]'
new; ticket github "$T/r.md" true ''; l commit "$T/t.json"; git push -q; git checkout -q main; git merge -q --no-ff -m m feature/9-x; git push -q; rm -f "$PRS.calls"
l pr "$T/t.json" main; check "the lessons that went with the ticket need no other PR" '[ $rc = 0 ] && [ ! -e "$PRS.calls" ] && [ "$(heads)" = 2 ]'
new; ticket github; one 'ship · stuck' 'password: s3cr3tReal'; l pr "$T/t.json" main "$T/s.md"; check "pr with only a refused lesson: no branch and no PR" '[ $rc = 1 ] && [ ! -e "$PRS.calls" ] && [ "$(heads)" = 2 ]'
l pr "$T/t.json" no-branch "$T/s.md"; check "a base that does not exist: exit 3" '[ $rc = 3 ] && clean'

# AC7: no lesson
printf '# Devcheck\n\napproved\n' > "$T/none.md"
new; ticket github "$T/none.md" true ''; l commit "$T/t.json"; check "commit with no lesson: no file and no commit" '[ $rc = 0 ] && [ ! -e docs ] && clean && [ "$(git log -1 --format=%s)" = "feat: b (#9)" ]'
l pr "$T/t.json" main; check "pr with no lesson: no branch and no PR" '[ $rc = 0 ] && [ ! -e "$PRS.calls" ] && [ "$(heads)" = 2 ] && clean'
echo '{}' > "$T/t.json"; l commit "$T/t.json"; check "a file that is not a ticket is a usage error" '[ $rc = 2 ]'
jq -n '{tracker: "github", id: "a/b#9", key: "#9", slug: "../9", comments: []}' > "$T/t.json"; one; l commit "$T/t.json" "$T/s.md"; check "a slug cannot leave the folder" '[ $rc = 2 ] && clean'

# AC8: the other gates of the branch
new; ticket github; one; bash "$DIR/../../git-conventions/scripts/release-footer.sh" --base origin/main > /dev/null; l commit "$T/t.json" "$T/s.md"
check "after the release-footer commit, commit asks for a new one" '[ $rc = 0 ] && grep -q "release-footer" "$T/out"'
git push -q; out=$(bash "$DIR/../../git-conventions/scripts/release-footer.sh" --base origin/main); check "release-footer.sh works after the lessons commit" 'grep -q RELEASE_FOOTERS_CONFIRMED <<<"$out" && git log -1 --format=%s | grep -q RELEASE_FOOTERS_CONFIRMED'
new; ticket github; one; l commit "$T/t.json" "$T/s.md"; check "with no release-footer commit, commit does not ask for one" '! grep -q release-footer "$T/out"'
check "scan-credentials.sh accepts the branch with the lessons file" 'bash "$DIR/../../devcheck/scripts/scan-credentials.sh" origin/main'

fi
[ "$failures" = 0 ] || { echo "$failures failed"; exit 1; }
