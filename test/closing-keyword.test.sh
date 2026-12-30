#!/usr/bin/env bash
# The commit and PR title formats for a GitHub issue never close it: only ship-ticket does.
# Keywords and references: https://docs.github.com/en/issues/tracking-your-work-with-issues/using-issues/linking-a-pull-request-to-an-issue
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
REF='([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)?#[0-9]+|GH-[0-9]+|https://github\.com/[^/ ]+/[^/ ]+/(issues|pull)/[0-9]+'
CLOSES="(^|[^A-Za-z0-9_])(close[sd]?|fix(es|ed)?|resolve[sd]?):?[[:space:]]*($REF)"
fails=0
check() { if (eval "$2"); then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
closes() { grep -qiE "$CLOSES" <<<"$1"; }

for k in close closes closed fix fixes fixed resolve resolves resolved; do
  for r in '#9' 'owner/repo#9' 'GH-9' 'https://github.com/owner/repo/issues/9'; do
    check "the pattern knows '$k $r' and '${k^}: $r'" 'closes "$k $r text" && closes "${k^}: $r text"'
  done
done

G=skills/git-conventions/SKILL.md
types=$(sed -nE '/^## Commit messages/,/^## Release/s/^\| `([a-z]+)` \|.*/\1/p' $G)
# The formats with #9 or <number>, in the convention and in the skills that write a commit or a PR title
formats=$(grep -hoE '(<type>|build|docs)(\[\(scope\)\])?: [^`"]*#(9|<number>)[^`"]*' -r --include='*.md' skills/{git-conventions,self-review,ship-ticket,spec-ticket})
check "the convention lists the types" '[ "$(wc -w <<<"$types")" -ge 9 ] && grep -qw fix <<<"$types"'
for s in git-conventions self-review ship-ticket spec-ticket; do
  check "$s has the format for a GitHub issue" 'grep -qE "(<type>|build|docs)(\[\(scope\)\])?: [^\`\"]*#(9|<number>)" -r --include="*.md" skills/$s'
done
check "the file of the GitHub case has the format with the scope" 'grep -qF "<type>[(scope)]: <description in the imperative> (#9)" skills/git-conventions/references/github-issue.md'
while IFS= read -r f; do
  for t in $types; do
    for m in "${f/<type>\[(scope)\]/$t}" "${f/<type>\[(scope)\]/$t(api)}"; do
      m=${m/<type>/$t} m=${m/<number>/9}
      closes "$m" && { echo "FAIL this format closes the issue: $m"; fails=$((fails + 1)); }
    done
  done
done <<<"$formats"
check "the file of the library case has the format of the bump" 'grep -qF "build: bump <library> to <version> (#<number>)" skills/ship-ticket/references/libraries.md'
check "no text of the pipeline closes an issue" '! grep -rniE "$CLOSES" skills AGENTS.md README*.md docs/*.md --include=*.md --include=*.sh --exclude=*.test.sh'

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
