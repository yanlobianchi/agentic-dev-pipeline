#!/usr/bin/env bash
# Tests release-footer.sh against throwaway repositories. No network.
set -uo pipefail
S="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/release-footer.sh"
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT
fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
export GIT_AUTHOR_NAME=Dev GIT_AUTHOR_EMAIL=dev@example.com GIT_COMMITTER_NAME=Dev GIT_COMMITTER_EMAIL=dev@example.com

git init -q --bare -b main "$T/origin.git"
git clone -q "$T/origin.git" "$T/w" 2>/dev/null
cd "$T/w" || exit 1
git config user.name Dev; git config user.email dev@example.com
git commit -q --allow-empty -m "chore: init"; git push -q origin HEAD:main 2>/dev/null; git fetch -q
git checkout -q -b feature/PROJ-1

out=$(bash "$S" 2>&1); code=$?
check "no upstream: exit 1" '[ $code = 1 ] && grep -q "no upstream" <<<"$out"'

git commit -q --allow-empty -m "feat: PROJ-1 add export" -m "DOWNTIME: index on a hot table"
git push -q -u origin feature/PROJ-1 2>/dev/null
echo x > f; git add f
out=$(bash "$S" 2>&1); code=$?
check "staged change: exit 1" '[ $code = 1 ] && grep -q "uncommitted" <<<"$out"'
git reset -q; rm f

out=$(bash "$S" --dry-run); code=$?
check "dry run prints the subject" '[ $code = 0 ] && grep -q "^\[skip ci\] RELEASE_FOOTERS_CONFIRMED: reviewed by Dev (dev@example.com) on feature/PROJ-1@origin/feature/PROJ-1$" <<<"$out"'
check "dry run lists the footer" 'grep -qx "DOWNTIME: index on a hot table" <<<"$out"'
check "dry run commits nothing" '[ "$(git log -1 --format=%s)" = "feat: PROJ-1 add export" ]'

out=$(bash "$S"); code=$?
check "commit: exit 0" '[ $code = 0 ]'
check "commit: last subject" 'git log -1 --format=%s | grep -q "^\[skip ci\] RELEASE_FOOTERS_CONFIRMED:"'
check "commit: empty" '[ -z "$(git diff --name-only HEAD~1 HEAD)" ]'

git checkout -q -b feature/PROJ-2 origin/main; git commit -q --allow-empty -m "fix: PROJ-2 typo"; git push -q -u origin feature/PROJ-2 2>/dev/null
out=$(bash "$S" --dry-run)
check "no footer: says so" 'grep -q "No BREAKING CHANGE, DOWNTIME or RECREATE footer" <<<"$out"'
out=$(bash "$S" --bogus 2>&1); code=$?
check "bad option: exit 2" '[ $code = 2 ]'

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
