#!/usr/bin/env bash
# Test of retro.sh with no network: a fake toolkit (remote, clone and installed link), a project with lessons and a fake "gh".
# shellcheck disable=SC2016
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"; ROOT="$(cd "$DIR/../../.." && pwd -P)"
if [ $# = 0 ]; then   # the parts are independent: run them at the same time
  O="$(mktemp -d)"; trap 'rm -rf "${O:?}"' EXIT; pids=() bad=0
  for part in flow refuse commands; do bash "$0" $part > "$O/$part" 2>&1 & pids+=($!); done
  for pid in "${pids[@]}"; do wait "$pid" || bad=1; done; cat "$O"/*
  [ $bad = 0 ] && { echo "ok: retro.sh"; exit 0; } || { echo "FAIL"; exit 1; }
fi
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "${T:?}"' EXIT
. "$ROOT/test/fake-home.sh"
export HOME="$T" PIPELINE_CONFIG="$T/pipeline.env" GIT_CONFIG_NOSYSTEM=1 TMPDIR="$T/tmp" PRS="$T/prs" LESSONS_DENYLIST="$T/deny"
unset GIT_HOST GIT_HOST_OWNER; mkdir "$T/tmp" "$T/bin"; echo 'Zeta Health' > "$T/deny"
echo 'GIT_HOST=bitbucket' > "$T/pipeline.env"   # the project is in another host: AC9
git config --global user.name t; git config --global user.email t@t; git config --global init.defaultBranch main
failures=0 rc=0
check() { if (eval "$2"); then echo "ok - $1"; else echo "FAIL - $1 (rc=$rc)"; sed 's/^/     /' "$T/out" "$T/err" | head -8; failures=$((failures + 1)); fi; }
cat > "$T/bin/gh" <<'GH'
#!/usr/bin/env bash
echo "$*" >> "$PRS.calls"
case "$1 $2" in
  "pr list") [ -s "$PRS" ] && jq -n --arg h "$(cat "$PRS.head")" '[{number: 7, state: "OPEN", headRefName: $h, baseRefName: "main", title: "t", url: "https://example.com/pull/7"}]' || echo '[]' ;;
  "pr create") [ -z "${GH_FAIL:-}" ] || exit 1; printf '%s\n' "$@" > "$PRS"; sed -n '/^--head$/{n;p;}' "$PRS" > "$PRS.head"; echo "https://example.com/pull/7" ;;
  *) exit 1 ;;
esac
GH
chmod +x "$T/bin/gh"; export PATH="$T/bin:$PATH"

lesson() { printf -- '- **Lesson:** devcheck · escaped\n  - **Context:** %s\n  - **Symptom:** the merge closed the issue before the test of the team\n  - **Decision:** a decision\n  - **Evidence:** commit ba27837\n' "$1"; }
repo() { # repo <owner/name> <clone>
  git init -q --bare "$T/r/$1.git"; git clone -q "$T/r/$1.git" "$T/$2" 2> /dev/null; }
new() { # new [number of lessons]: the toolkit in $T/kit, the project in $T/app, on another branch than its base
  rm -rf "${T:?}/r" "$T/kit" "$T/app" "$T/inst" "$T/tmp"/* "$PRS" "$PRS.calls" "$PRS.head"
  repo me/kit kit; mkdir -p "$T/kit/test" "$T/kit/docs" "$T/kit/skills/x" "$T/inst"
  cp -r "$ROOT/skills/retro-ticket" "$ROOT/skills/dev-ticket" "$ROOT/skills/devcheck" "$T/kit/skills/"
  echo '# handled' > "$T/kit/docs/retro-ledger.tsv"; echo 'a rule' > "$T/kit/skills/x/SKILL.md"; touch "$T/kit/install.sh"
  printf '#!/bin/sh\n[ ! -e skills/broken ] || { echo "FAIL x"; exit 1; }\n' > "$T/kit/test/run-all.sh"
  git -C "$T/kit" add -A; git -C "$T/kit" commit -qm kit; git -C "$T/kit" push -q origin main
  ln -s "$T/kit/skills/retro-ticket" "$T/inst/retro-ticket"
  repo acme/app app; cd "$T/app" || exit 1; mkdir -p docs/lessons
  for ((i = 1; i <= ${1:-2}; i++)); do { printf '# Lessons (v1) — acme/app#%s\n\n' "$i"; lesson "case $i"; } > "docs/lessons/$i.md"; done
  echo a > a; git add -A; git commit -qm lessons; git push -q origin main; git checkout -qb other; rm -rf docs/lessons
}
r() { bash "$T/inst/retro-ticket/scripts/retro.sh" "$@" > "$T/out" 2> "$T/err"; rc=$?; }
ids() { jq -r .id "$T/pend"; }
begin() { new "${1:-2}"; r pending main; cp "$T/out" "$T/pend"; r start; W=$(cat "$T/out"); W=${W:-$T/no-worktree}; }
PROOF='- **Proof:** `skills/x/SKILL.md` · before: 2 of 3 failed · after: 5 of 5 correct'
one() { # one [text of the rule] [text of the PR]: a change for the first lesson, and the second one discarded
  echo "${1-a better rule}" >> "$W/skills/x/SKILL.md"; printf '%s\n' "${2-$PROOF}" > "$T/pr.md"
  { echo "$(ids | sed -n 1p) changed skills/x/SKILL.md"; printf '%s covered' "$(ids | sed -n 2p)"; } > "$T/outcomes"; }
o() { r open main "$W" "$T/outcomes" "$T/pr.md"; }
kit() { [ -z "$(git -C "$T/kit" status --porcelain)" ] && [ "$(git -C "$T/kit" branch --show-current)" = main ] && [ "$(git -C "$T/kit" rev-parse HEAD)" = "$(git -C "$T/r/me/kit.git" rev-parse main)" ]; }
branches() { git -C "$T/r/me/kit.git" for-each-ref --format='%(refname:short)' refs/heads | wc -l; }
nothing() { [ ! -s "$PRS" ] && [ "$(branches)" = 1 ]; }
refused() { check "open refuses $1" '[ $rc = 1 ] && grep -qF -- "'"$2"'" "$T/err" && nothing'; }

if [ "$1" = flow ]; then
# AC1, AC2
new 4; r pending main; check "pending reads the base branch, not the current one" '[ $rc = 0 ] && [ "$(jq -r .context "$T/out" | xargs)" = "case 1 case 2 case 3 case 4" ] && [ ! -e "$PRS.calls" ]'
r due main; check "due says nothing below 5" '[ $rc = 0 ] && [ ! -s "$T/out" ]'
new 5; r due main; check "due says it with 5, in one line" '[ $rc = 0 ] && [ "$(wc -l < "$T/out")" = 1 ] && grep -q "^5 lessons.*retro-ticket" "$T/out"'
new 0; r pending main; check "a project with no lesson" '[ $rc = 0 ] && [ ! -s "$T/out" ]'
r pending none; check "a base that does not exist: exit 3" '[ $rc = 3 ]'

# AC3
begin; check "start makes a worktree of the remote base, and the clone does not change" '[ $rc = 0 ] && [ -f "$W/skills/x/SKILL.md" ] && [ "$W" != "$T/kit" ] && kit'
cp -r "$T/kit/skills" "$T/copied"; bash "$T/copied/retro-ticket/scripts/retro.sh" start > "$T/out" 2> "$T/err"; rc=$?; rm -rf "$T/copied"
check "a copied skill: exit 3, and the message says what to do" '[ $rc = 3 ] && grep -q install.sh "$T/err"'
new; LESSONS_DENYLIST='' r start; check "start with no local list, for another project: exit 3" '[ $rc = 3 ] && grep -q LESSONS_DENYLIST "$T/err" && [ -z "$(ls "$T/tmp")" ]'

# AC4, AC8, AC9
begin; one; o
check "open makes one PR in the toolkit, with the host of the toolkit" '[ $rc = 0 ] && grep -q pull/7 "$T/out" && grep -qx "me/kit" "$PRS" && grep -qx main "$PRS" && [ "$(branches)" = 2 ]'
B=$(cat "$PRS.head"); L=$(git -C "$T/r/me/kit.git" show "$B:docs/retro-ledger.tsv")
check "the ledger has each outcome, in one commit" '[ "$(tail -n +2 <<<"$L" | cut -f2,3 | xargs)" = "changed skills/x/SKILL.md covered" ] && [ "$(git -C "$T/r/me/kit.git" rev-list --count "main..$B")" = 1 ]'
check "the text of the PR has the proof, the outcomes and the size" 'grep -q "Proof" "$PRS" && grep -q "covered" "$PRS" && grep -q ": [1-9][0-9]* bytes before, [0-9]* after" "$PRS"'
check "open does not merge, does not change the clone, and removes its worktree" '! grep -q "pr merge" "$PRS.calls" && kit && [ ! -e "$W" ] && [ "$(git -C "$T/kit" worktree list | wc -l)" = 1 ]'
check "nothing of the project is in the PR" '! grep -qE "acme|case 1" "$PRS" && ! git -C "$T/r/me/kit.git" log -p main.."$B" | grep -qE "acme|case 1"'
r start; check "start stops with an open PR, and gives its link" '[ $rc = 1 ] && grep -q pull/7 "$T/err"'
git -C "$T/r/me/kit.git" update-ref refs/heads/main "$B"; rm -f "$PRS"
r pending main; check "after the merge, no outcome is pending again" '[ $rc = 0 ] && [ ! -s "$T/out" ]'
begin; one; echo x > "$W/README.md"; echo x > "$W/README.pt-BR.md"; o; check "the README, in each language, needs no proof" '[ $rc = 0 ] && grep -q pull/7 "$T/out"'
begin; one; echo x > "$PRS"; echo feature/retro-1 > "$PRS.head"; o; check "open stops with an open PR" '[ $rc = 1 ] && grep -q pull/7 "$T/err" && [ "$(branches)" = 1 ]'
begin; printf '%s covered\n' $(ids) > "$T/outcomes"; echo 'No change.' > "$T/pr.md"; o; check "a retro with no change is a PR with only the ledger" '[ $rc = 0 ] && [ "$(git -C "$T/r/me/kit.git" diff --name-only main "$(cat "$PRS.head")")" = docs/retro-ledger.tsv ]'
begin; one; GH_FAIL=1 o; check "the git host fails: exit 3, and the worktree stays" '[ $rc = 3 ] && [ -d "$W" ] && [ "$(branches)" = 2 ]'
o; check "the next run opens the PR of the same branch" '[ $rc = 0 ] && [ -s "$PRS" ] && [ "$(branches)" = 2 ]'

elif [ "$1" = commands ]; then
# A test proves a command in a text, and never a rule
TEXT='---\nname: x\n---\nRun `git grep -l a` on the branch, and stop when it\nfinds nothing.\n\n```bash\ngit log\n```\n\n```markdown\nReview: needed\n```\n'
text() { # text <sed command>: the change of a skill that has commands, with a test
  begin; git -C "$W" checkout -q .; printf -- "$TEXT" > "$T/kit/skills/x/SKILL.md"; git -C "$T/kit" commit -qam text; git -C "$T/kit" push -q origin main
  git -C "$W" checkout -q --detach "$(git -C "$T/kit" rev-parse HEAD)"; sed -i "$1" "$W/skills/x/SKILL.md"; echo t > "$W/test/x.test.sh"
  { echo "$(ids | sed -n 1p) changed skills/x/SKILL.md"; echo "$(ids | sed -n 2p) covered"; } > "$T/outcomes"
  echo '- **Proof:** `skills/x/SKILL.md` · test: x.test.sh "a module"' > "$T/pr.md"; }
text 's/grep -l a/grep -l a -- :\//; s/git log/git log -1/'; o
check "a test proves a command, in a line and in a block, and the PR says what a person must check" '[ $rc = 0 ] && grep -q "skills/x/SKILL.md.*only a test.*rule" "$PRS"'
text 's/grep -l a/grep -l b/'; rm "$W/test/x.test.sh"; o; refused "a command with no test in the change" "skills/x/SKILL.md"
text 's/grep -l a/grep -l b/; s/and stop/and go on/'; o; refused "a rule that changes with a command, with only a test" "outside its commands"
text 's/finds nothing/finds one/'; o; refused "a rule with only a test" "outside its commands"
text 's/Review: needed/Review: no/'; o; refused "a template with only a test" "outside its commands"
text '5s/$/ `Never` ask./'; o; refused "a new rule with code in it, with only a test" "outside its commands"
text 's/^name: x/name: `x/; 5s/$/ Never ask.` ok/'; o; refused "a rule between two loose backticks" "outside its commands"
BASE=$TEXT
door() { TEXT=$BASE$2 text "$3"; o; refused "$1, with only a test" "outside its commands"; }   # door <name> <more text of the skill> <sed command>
door "a rule after a block that closes with a space" '\n```bash\ngit log\n``` \n\nNever ask.\n' 's/Never ask/Always ask/'
door "a rule after a block that closes with more backticks" '\n```bash\ngit log\n````\n\nNever ask.\n' 's/Never ask/Always ask/'
door "a rule after a line that is not the start of a block" '\n```bash``` is a mark.\n\nNever ask.\n' 's/Never ask/Always ask/'
door "a rule in a line that starts with three backticks" '\n```a``` never ask.\n' 's/never ask/always ask/'
door "a rule after a block with no end" '\n```bash\ngit log\n\nNever ask.\n' 's/Never ask/Always ask/'
door "a new block" '\nEnd.\n' 's/^End.$/```bash\n# always ask\n```/'
text 's/`git grep -l a`/`git grep -l b`/'; echo "$PROOF" > "$T/pr.md"; o; check "the runs of agents are still a proof of a command" '[ $rc = 0 ] && ! grep -q "only a test" "$PRS"'


else
# AC5: nothing private goes out, and the message does not have it
leak() { check "$1" '[ $rc = 1 ] && nothing && grep -q "$RULE" "$T/err" && ! grep -qF -- "$V" "$T/out" "$T/err"'; }
while IFS='|' read -r RULE V; do
  begin; one "see $V"; o; leak "open refuses in a file: $RULE"
  begin; one 'a better rule' "$PROOF
see $V"; o; leak "open refuses in the text of the PR: $RULE"
done <<'X'
e-mail|maria@example.com
local list|zeta health
local list|acme/app
text of a lesson|closed the issue before the test
X
begin; V=maria@example.com RULE=e-mail; one; echo "++ $V" > "$W/docs/new.md"; o; leak "open reads a new file, also a doc"
begin; one; printf '\0\1' > "$W/docs/a.bin"; o; refused "a binary file" "binary"
begin; one; echo maria@example.com > "$W/docs/não.md"; o; refused "a file name with other characters, which git quotes" "file name"
begin; one; echo maria@example.com > "$W/docs/[x].md"; o; refused "a file name that is a pattern" "file name"
begin; one 'a rule'; sed -i 's|^#!/bin/sh|&\necho "maria@""example.com" > docs/made-by-the-tests.md; echo "maria@""example.com" >> skills/x/SKILL.md|' "$W/test/run-all.sh"; touch "$W/test/a.test.sh"; echo x > "$W/test/a.test.sh"
echo "$(ids | sed -n 1p) changed skills/x/SKILL.md" > "$T/outcomes"; echo "$(ids | sed -n 2p) changed test/run-all.sh" >> "$T/outcomes"; echo '- **Proof:** `test/run-all.sh` · test: a.test.sh fails before' >> "$T/pr.md"; o
check "what the tests write after the leak check is not published" '[ $rc = 0 ] && ! git -C "$T/r/me/kit.git" log -p "$(cat "$PRS.head")" | grep -q "^+maria@"'
begin; git checkout -q -f main; { printf '# Lessons (v1) — acme/app#9\n\n'; lesson 'password: hunter2x and the clinic closes its day at nine in the evening'; } > docs/lessons/9.md; git add -A; git commit -qm bad; git push -q
one 'say that the clinic closes its day at nine'; o; refused "the words of a lesson that the check refused" "text of a lesson"
begin; one; LESSONS_DENYLIST='' o; check "open with no local list: exit 3" '[ $rc = 3 ] && nothing'
new; cd "$T/kit" || exit 1; mkdir docs/lessons; { printf '# Lessons (v1) — me/kit#1\n\n'; lesson "case 1"; lesson "case 2"; } > docs/lessons/1.md; git add -A; git commit -qm l; git push -q
export LESSONS_DENYLIST=''; r pending main; cp "$T/out" "$T/pend"; r start; W=$(cat "$T/out"); one 'the merge closed the issue before the test, in me/kit#1'; o
check "the toolkit as the project needs no list, and its words are public" '[ $rc = 0 ] && [ -s "$PRS" ]'; export LESSONS_DENYLIST="$T/deny"

# AC6
begin; one; touch "$W/skills/broken"; echo "$(ids | sed -n 1p) changed skills/broken" > "$T/outcomes"; git -C "$W" checkout -q skills/x; echo t > "$W/test/b.test.sh"
echo x > "$W/skills/broken"; echo '- **Proof:** `skills/broken` · test: b.test.sh fails before' > "$T/pr.md"; o; refused "a failure of the tests" "run-all.sh"
begin; one; for f in b c d; do echo x > "$W/skills/$f.sh"; done; o; refused "more than 3 files" "3 files"
begin; one 'a rule' 'no proof'; o; refused "a change with no proof" "skills/x/SKILL.md"
begin; one 'a rule' "${PROOF/2 of 3/1 of 5}"; o; refused "a failure that did not repeat" "Proof"
begin; one 'a rule' "${PROOF/5 of 5/4 of 5}"; o; refused "a change that does not correct each run" "Proof"
begin; one; echo x > "$W/skills/x/y.sh"; o; refused "a changed file with no outcome" "skills/x/y.sh"
begin; one; echo "$(ids | sed -n 1p) changed skills/x/y.sh" > "$T/outcomes"; o; refused "an outcome with a file that did not change" "skills/x/y.sh"
begin; git -C "$W" checkout -q .; echo x > "$W/skills/x/y.sh"; echo "$(ids | sed -n 1p) changed skills/x/y.sh" > "$T/outcomes"; echo '- **Proof:** `skills/x/y.sh` · test: y.test.sh "case" fails before' > "$T/pr.md"
o; refused "a script with no test in the change" "test"
echo t > "$W/skills/x/y.test.sh"; o; check "a script with its test is accepted" '[ $rc = 0 ] && [ -s "$PRS" ]'

# Outcomes
begin; one; printf '\n0123456789ab covered\n' >> "$T/outcomes"; o; refused "an id that is not pending" "0123456789ab"
begin; one; printf '\n%s project\n' "$(ids | sed -n 2p)" >> "$T/outcomes"; o; refused "the same lesson two times" "two times"
begin; one; sed -i 's/covered/maybe/' "$T/outcomes"; o; refused "an unknown outcome" "unknown outcome"
begin; one; : > "$T/outcomes"; o; refused "a retro with no outcome" "no outcome"
begin; one; echo x >> "$W/test/run-all.sh"; o; refused "a change of the gate itself with no outcome" "test/run-all.sh"
begin; one; V=maria@example.com; echo "$V" > "$W/docs/a.md"; git -C "$W" add -A; git -C "$W" commit -qm one; rm "$W/docs/a.md"; git -C "$W" add -A; git -C "$W" commit -qm two; o
check "a commit of the agent does not go to the branch, with what it had" '[ $rc = 0 ] && [ "$(git -C "$T/r/me/kit.git" rev-list --count "main..$(cat "$PRS.head")")" = 1 ] && ! git -C "$T/r/me/kit.git" log -p "$(cat "$PRS.head")" | grep -q "^+maria@"'
begin; one; git -C "$W" checkout -q -b mine; o; check "open does not accept a worktree with a branch" '[ $rc = 2 ] && nothing'
begin; one; W=$T/kit; git -C "$W" checkout -q --detach; o; check "open does not accept the clone with no branch" '[ $rc = 2 ] && nothing'
begin; one; W=$T/kit; o; check "open does not accept the clone in the place of the worktree" '[ $rc = 2 ] && nothing && kit'
r; check "no operation: the usage" '[ $rc = 2 ] && grep -q "^usage" "$T/err"'
fi
[ "$failures" = 0 ] || { echo "$failures failed"; exit 1; }
