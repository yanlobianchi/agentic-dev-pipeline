#!/usr/bin/env bash
# Test of memory.py: 15 questions with their expected documents on a fixed commit of this repository, and the edge cases in a
# temporary repository. No network. Usage: bash skills/spec-ticket/scripts/memory.test.sh   → OK or FAIL (n)
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
PIN=3f0ad59f406d68d54bacc19d76eea3d36978381d
failures=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; failures=$((failures + 1)); }
# run <folder> <args>: sets rc, out (stdout) and err (stderr)
run() { local d=$1; shift; out=$(cd "$d" && python3 "$DIR/memory.py" "$@" 2> "$T/err"); rc=$?; err=$(cat "$T/err"); }
paths() { sed -n 's/ | .*//p' <<<"$out" | grep '^docs/'; }
# refused <name> <rc>: this exit code, a message, and nothing that looks like a result
refused() { [ "$rc" = "$2" ] && [ -n "$err" ] && [ -z "$out" ] && [[ $err != *Traceback* ]] && ok "$1" || bad "$1: rc=$rc out=$out err=$err"; }

# --- The questions of the spike (docs/adr/2026-12-30-bm25-memory-search.md): id | question | words in English | expected documents
if ! git -C "$DIR" cat-file -e "$PIN^{commit}" 2> /dev/null; then
  bad "the commit $PIN is not in this clone, so nobody measured the search. In a shallow clone, run: git fetch --unshallow"
else
  hits=0 raw=0 asked=0
  while IFS='|' read -r id question words expected; do
    asked=$((asked + 1))
    # shellcheck disable=SC2086  # the words are separate arguments
    run "$DIR" "$PIN" $words
    if [ -z "$expected" ]; then [ "$rc" -le 1 ] || bad "$id: rc=$rc $err"; continue; fi
    if paths | grep -qxF "$(tr ' ' '\n' <<<"$expected")"; then hits=$((hits + 1)); else echo "  miss $id: $(paths | xargs)"; fi
    [ "$(paths | wc -l)" -le 3 ] || bad "$id: more than 3 documents"
    run "$DIR" "$PIN" "$question"; paths | grep -qxF "$(tr ' ' '\n' <<<"$expected")" && raw=$((raw + 1))
  done <<'Q'
Q01|Did we already decide where the lessons log lives?|lessons log lives place|docs/specs/12.md docs/design.md
Q02|Do the ADR files have a sequential number or a date in the name?|ADR file name number date|docs/specs/15.md docs/design.md
Q03|Has a large log ever broken a script because of the size of an argument?|large log script size argument|docs/lessons/13.md
Q04|When should the agent learn from its past mistakes: after each delivery, or when a person asks?|learn mistakes delivery request|docs/specs/13.md docs/design.md
Q05|How do we stop a stranger from planting fake instructions in a public ticket?|stranger fake instructions public ticket|docs/specs/9.md docs/design.md
Q06|How can two squads on the same computer have different branch names?|squads computer different branch names|docs/specs/11.md docs/configuration.md
Q07|Já decidimos se um script gera os arquivos de regras para cada provedor?|script generates rules files provider|docs/specs/6.md docs/specs/5.md docs/specs/7.md
Q08|Por que o nome do arquivo local de passagem de trabalho mudou?|local handoff file name changed|docs/specs/5.md
Q09|Um texto para um caso raro fica na skill ou em um arquivo separado?|text rare case skill separate file|docs/specs/14.md docs/specs/39.md docs/design.md
Q10|O comando não mostrou nada quando rodei fora da raiz do projeto. Já tivemos esse problema?|command printed nothing outside root|docs/lessons/15.md docs/specs/15.md
Q11|Dois tickets ao mesmo tempo podem apagar o plano um do outro?|two tickets same time overwrite plan|docs/lessons/39.md
Q12|Did we choose a message broker between the stations?|message broker stations|
Q13|How long do we keep the QA screenshots?|keep QA screenshots days retention|
Q14|Qual banco de dados guarda o histórico das revisões?|database stores review history|
Q15|Já decidimos usar Terraform para a infraestrutura?|Terraform infrastructure|
Q
  [ "$asked" = 15 ] && [ "$hits" = 11 ] && ok "11 of 11 expected documents in the first 3 results" || bad "$hits of 11 expected documents ($asked questions)"
  [ "$raw" -ge 8 ] && ok "with the question itself, 8 of 11 as in the ADR" || bad "with the question itself: $raw of 11"
fi

# --- Edge cases: a project with only docs/lessons and docs/adr
R="$T/repo"; mkdir -p "$R/docs/lessons" "$R/docs/adr" "$R/docs/other" "$R/src/deep"
git -C "$R" init -q; git -C "$R" config user.email t@example.com; git -C "$R" config user.name t
printf '# Lessons of 7\n\n- **Lesson:** qa\n  - the zebra queue stops\n' > "$R/docs/lessons/7.md"
printf -- '---\nid: 1\n---\n# Usar fila de decisão\n\nA migração usa girafa.\n' > "$R/docs/adr/2026-01-01-decisão.md"
printf '# Bad name\n\nokapi\n' > "$R/docs/adr/$(printf 'b\351.md')"
echo '# Other: zebra' > "$R/docs/other/x.md"; echo 'zebra' > "$R/docs/lessons/notes.txt"
git -C "$R" add .; git -C "$R" commit -qm x
echo '# Not committed: zebra unicorn' > "$R/docs/lessons/8.md"

run "$R/src/deep" HEAD zebra
[ "$rc" = 0 ] && [ "$(paths)" = docs/lessons/7.md ] && grep -q 'Lessons of 7' <<<"$out" && grep -q 'zebra queue' <<<"$out" &&
  ok "from a subfolder, only the committed .md files of the sources, with title and extract" || bad "subfolder: rc=$rc $out $err"
run "$R" HEAD decisao
[ "$rc" = 0 ] && grep -qF 'docs/adr/2026-01-01-decisão.md | Usar fila de decisão' <<<"$out" && ok "accents in the word, the text and the file name; the title after a front matter" || bad "accents: rc=$rc $out $err"
run "$R" HEAD zebras; [ "$(paths)" = docs/lessons/7.md ] && ok "another form of the word" || bad "zebras: rc=$rc $out $err"
out=$(cd "$R" && LC_ALL=C PYTHONUTF8=0 PYTHONCOERCECLOCALE=0 python3 "$DIR/memory.py" HEAD girafa 2>&1) && grep -q 'decisão' <<<"$out" && ok "works with LC_ALL=C" || bad "LC_ALL=C: $out"
run "$R" HEAD okapi; [ "$rc" = 0 ] && grep -q "Bad name" <<<"$out" && ok "a file name out of UTF-8 does not stop the search" || bad "file name: rc=$rc $err"

# The words are data: FTS5 operators, quotes, options of git and shell syntax
n=$failures
for w in 'zebra" OR "' "zebra' --" 'NEAR(zebra' 'title:zebra' 'zebra AND NOT zebra' '-zebra' '--output=x zebra' '^zebra*' '{zebra}' '_ zebra' "\$(touch $T/pwned) zebra" "\`touch $T/pwned\`; zebra"; do
  run "$R" HEAD "$w"; [ "$rc" = 0 ] && [ "$(paths)" = docs/lessons/7.md ] || bad "word <$w>: rc=$rc $out $err"
done
[ ! -e "$T/pwned" ] && [ "$n" = "$failures" ] && ok "operators, quotes and shell syntax in the words are only text" || bad "a word was not only text"

run "$R" HEAD unicorn; refused "no result: exit 1 and a message (the working tree does not count)" 1
run "$R" "$(git -C "$R" commit-tree -m x "$(git -C "$R" hash-object -w -t tree /dev/null)")" zebra; refused "a project with no source: exit 1 and a message" 1
run "$R"; refused "no arguments: exit 2" 2
run "$R" HEAD; refused "no words: exit 2" 2
run "$R" HEAD '"*" --'; refused "words with no letter and no digit: exit 2" 2
run "$R" absent zebra; refused "a <ref> that does not exist: exit 3" 3
run "$R" "--output=$T/pwned" zebra; refused "a <ref> that starts with - is not an option of git: exit 3" 3
[ ! -e "$T/pwned" ] || bad "a <ref> wrote a file"
run "$T" HEAD zebra; refused "out of a repository: exit 3" 3
mkdir "$T/nofts" "$T/nosqlite"; echo 'raise ImportError("no sqlite3")' > "$T/nosqlite/sqlite3.py"
printf 'class C:\n    def execute(self, *a): raise Exception("no such module: fts5")\nconnect = lambda *a: C()\n' > "$T/nofts/sqlite3.py"
for f in nofts nosqlite; do export PYTHONPATH="$T/$f"; run "$R" HEAD zebra; unset PYTHONPATH; refused "$f: exit 3" 3; done

# --- The two commands of the skill, as an agent runs them: in a subfolder, with the placeholders replaced
git clone -q "$R" "$T/clone"; mkdir -p "$T/clone/src/deep"; branch=$(git -C "$R" symbolic-ref --short HEAD)
for start in 'python3 <skills>' 'git grep --full-name -ilE'; do
  cmd=$(grep -oE "$start"'[^`]*' "$DIR/../SKILL.md" | sed -e "s|<skills>|$DIR/../..|" -e "s|<base-branch>|$branch|" -e 's/<word>/zebra/' -e 's/<word>/queue/')
  out=$(cd "$T/clone/src/deep" && bash -c "$cmd" 2>&1); rc=$?
  [ "$rc" = 0 ] && [[ $cmd != *'<'* ]] && grep -q 'docs/lessons/7\.md' <<<"$out" && ok "the command of the skill works in a subfolder: $start" || bad "skill <$cmd>: rc=$rc $out"
done
# An agent skipped the search when no output asked for its result
for f in bug improvement epic; do
  grep -q '^Earlier decisions: <.*memory\.py' "$DIR/../references/$f.md" && ok "the template asks for the result of the search: $f.md" || bad "$f.md has no line 'Earlier decisions:'"
done

[ "$failures" = 0 ] && echo OK || { echo "FAIL ($failures)"; exit 1; }
