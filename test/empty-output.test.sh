#!/usr/bin/env bash
# The commands of the skills where an empty output means "all is well" or "nothing to do". Each one comes from the text of the skill and runs
# in a project with modules and in one with no module, from the root and from a subfolder. The other commands: ship-snapshot, decision, scan-credentials.
# shellcheck disable=SC2016
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
S="$PWD/skills/self-review/SKILL.md"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
failures=0
check() { if [ "$2" = "$3" ]; then echo "ok - $1"; else echo "FAIL - $1: expected <$3>, got <$2>"; failures=$((failures + 1)); fi; }
g() { git -C "$T/r" -c user.name=t -c user.email=t@example.invalid "$@"; }
put() { mkdir -p "$T/r/$(dirname "$1")"; printf '%s\n' "$2" > "$T/r/$1"; }
command_of() { tr '\n' ' ' < "$S" | grep -oE "\`$1[^\`]*\`" | head -1 | tr -d '`' | tr -s ' '; }   # the first command that starts with $1

removed=$(command_of 'git diff <base>...HEAD -- '); removed=${removed//<base>/base}
related=$(command_of '(git grep -l|grep -rln) "ClassName"')
[[ $removed == *'| grep '* && -n $related ]] || { echo "FAIL - the commands are not in $S"; exit 1; }

# path|a line with a test. The first ones are the paths of a project with no module
CASES='src/test/groovy/ASpec.groovy|def "removed"() {
src/test/java/ATest.java|@Test void removed() {
src/integration-test/java/BTest.java|@Test
test/c.js|it("removed", () => {
mod/src/test/java/DTest.java|@Test
src/test/java/ETest.java|@ParameterizedTest
mod/src/integration-test/groovy/FSpec.groovy|def "removed"() {
mod/sub/src/integrationTest/java/GTest.java|@Test
mod/test/h.js|test("removed", () => {
src/app/i.spec.ts|it("removed", () => {
mod/src/app/j.test.ts|test("removed", () => {
mod/src/app/k.spec.ts|it.each([1])("removed", () => {
mod/src/__tests__/l.tsx|it("removed", () => {'
git init -q -b main "$T/r"; put mod/src/main/A.java 'emit(it);'; put mod/src/main/B.java 'emit(it);'; put README.md 'test("x")'
while IFS='|' read -r path line; do put "$path" "$line ClassName"; done <<<"$CASES"
g add .; g commit -qm base; g tag base
run() { (cd "$T/r/$1" && bash -c "$2" 2> /dev/null); }
both() { # both <name> <command> <lines>: the same number of lines from the root and from a subfolder
  check "$1, from the root" "$(run . "$2" | wc -l)" "$3"; check "$1, from a subfolder" "$(run mod/src/main "$2" | wc -l)" "$3"; }

while IFS='|' read -r path line; do
  g rm -q "$path"; g commit -qm "remove $path"; mkdir -p "$T/r/mod/src/main"
  both "a test removed in $path" "$removed" 1; g reset -q --hard base
done <<<"$CASES"
while IFS='|' read -r path line; do
  echo "$line" >> "$T/r/$path"; g add .; g commit -qm disable; both "a test disabled in $path: $line" "$removed" 1; g reset -q --hard base
done <<'X'
src/test/java/ATest.java|@Disabled
mod/src/test/java/DTest.java|@Disabled
mod/src/app/j.test.ts|test.skip("other", () => {
mod/src/app/k.spec.ts|xdescribe("other", () => {
X
g rm -q mod/src/main/B.java README.md; g commit -qm code; both "a change with no test removed prints nothing" "$removed" 0; g reset -q --hard base
both "the tests that use a class" "$related" "$(wc -l <<<"$CASES")"

[ "$failures" = 0 ] && echo OK || { echo "FAIL ($failures)"; exit 1; }
