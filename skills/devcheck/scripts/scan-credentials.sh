#!/usr/bin/env bash
# Lists credential candidates written as literals in the added lines of the diff <base>...HEAD and of the branch
# history <base>..HEAD: a secret removed in a later commit is still published by the push.
# A candidate is not a finding: open each one. Files listed in .aiignore/.claudeignore are never read: only the name
# comes out ("restricted"), for human review. Run it in the repository, in any folder.
#
# Usage:  bash scan-credentials.sh <base>      (e.g. origin/main)
# Output: "diff <file>:<line>: <excerpt>", "hist <commit> <file>:<line>: <excerpt>", "restricted <file>"
# Exit:   0 no candidate · 1 candidates · 2 usage error or unknown base
set -euo pipefail
[ $# -eq 1 ] || { echo "usage: bash scan-credentials.sh <base>" >&2; exit 2; }
BASE="$1"
git rev-parse -q --verify "$BASE^{commit}" >/dev/null ||
  { echo "base does not exist: $BASE (use origin/<branch>)" >&2; exit 2; }
cd "$(git rev-parse --show-toplevel)"   # the paths below start at the root: a subfolder would hide the other files

# "pass" and "secret" need a right boundary: "passage", "passes" and "secretary" are noise. "senha" (Portuguese) and
# "passwort" (German) are common in mixed-language codebases. No {n} interval: mawk (Debian/Ubuntu awk) rejects it.
PATTERN='(pass(word|wd|phrase|wort)?([^a-z]|$)|senha|secret([^a]|$)|token|api[_-]?key|client[_-]?secret|access[_-]?key|private[_-]?key|credential|authorization|bearer|basic [a-z0-9+/=]+|jaas|[a-z0-9+]+://[^/[:space:]:@]+:[^/[:space:]@]+@|akia[0-9a-z]+|aiza[0-9a-z_-]+|-----begin [a-z ]*private key)'
# accepted form: the value is only ${VAR} (no fallback) or only System.getenv(...) (no ?:)
ACCEPTED="^[^=:]*[=:][[:space:]]*[\"']?([\$][{][a-z0-9_.]+[}]|system[.]getenv[(][^)]*[)])[\"']?[[:space:]]*,?[[:space:]]*\$"

# gitignore pattern → glob pathspec: "/x" and "a/b" match from the root; "x" matches in any folder; "x/" is a folder.
# Negation ("!x") is not handled.
EXCLUDE=(); RESTRICTED=()
for f in .aiignore .claudeignore; do
  [ -f "$f" ] || continue
  while IFS= read -r p || [ -n "$p" ]; do
    p="${p%$'\r'}"; p="${p%"${p##*[![:space:]]}"}"
    case "$p" in ''|'#'*|'!'*) continue ;; esac
    dir=; case "$p" in */) dir=1; p="${p%/}" ;; esac
    case "$p" in */*) p="${p#/}" ;; *) p="**/$p" ;; esac
    for g in "$p" "$p/**"; do
      [ -n "$dir" ] && [ "$g" = "$p" ] && continue
      EXCLUDE+=(":(exclude,glob)$g"); RESTRICTED+=(":(glob)$g")
    done
  done < "$f"
done

GIT=(git -c core.quotepath=off)
OPTS=(--no-ext-diff --no-textconv --no-color -U0 --src-prefix=a/ --dst-prefix=b/)
AWK='/^commit /{c=$2" ";next} /^diff --git /{h=1;next} h&&/^\+\+\+ /{f=substr($0,7);next}
/^@@/{h=0;split($3,a,/[+,]/);l=a[2];next}
!h&&/^\+/{s=tolower(substr($0,2)); if(s~re && s!~ok) print p c f":"l": "substr(substr($0,2),1,160); l++}'

D="$("${GIT[@]}" diff "${OPTS[@]}" "$BASE"...HEAD -- . ${EXCLUDE[@]+"${EXCLUDE[@]}"} |
  awk -v re="$PATTERN" -v ok="$ACCEPTED" -v p="diff " "$AWK")"
H="$("${GIT[@]}" log -p "${OPTS[@]}" --format='commit %h' "$BASE"..HEAD -- . ${EXCLUDE[@]+"${EXCLUDE[@]}"} |
  awk -v re="$PATTERN" -v ok="$ACCEPTED" -v p="hist " "$AWK")"
# what is still in the final diff already came out as "diff"; from the history only the rest remains
H="$(printf '%s\n' "$H" | D="$D" awk 'BEGIN{n=split(ENVIRON["D"],L,"\n"); for(i=1;i<=n;i++){sub(/^[^:]*:[0-9]+: /,"",L[i]); k[L[i]]}}
  NF{t=$0; sub(/^[^:]*:[0-9]+: /,"",t); if(!(t in k)) print}')"
X=
if [ ${#RESTRICTED[@]} -gt 0 ]; then
  X="$("${GIT[@]}" log --format= --name-only "$BASE"..HEAD -- "${RESTRICTED[@]}" | sort -u | sed '/^$/d; s/^/restricted /')"
fi

[ -z "$D$H$X" ] && exit 0
for s in "$D" "$H" "$X"; do [ -z "$s" ] || printf '%s\n' "$s"; done
exit 1
