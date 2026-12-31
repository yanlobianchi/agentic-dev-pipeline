#!/usr/bin/env bash
# With LC_ALL=C, sed, grep, awk and tr read a class such as [<dash>-] as bytes, and cut a character in two. Write (<dash>|-) in its place.
# shortcut: it reads one line at a time, so it does not see a class in a variable. Add that when such a defect escapes.
# shellcheck disable=SC2016
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
fails=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: $2"; fails=$((fails + 1)); fi; }
# jq is not in the list: it reads characters in each locale
classes() { LC_ALL=C grep -nE $'(^|[^A-Za-z_])(sed|grep|awk|tr) .*\\[[^]"\' ]*[\x80-\xff][^]"\' ]*\\]' "$@"; }

check "found: sed with a dash in a class" "$(printf '%s\n' "x=\$(sed -nE 's/no[—–-]*//p')" | classes | wc -l)" 1
check "found: a class that says what is out" "$(printf '%s\n' 'grep -E "[^—]" f' | classes | wc -l)" 1
check "permitted: alternatives" "$(printf '%s\n' "sed -nE 's/no(—|–|-)*[[:space:]]*//p'" | classes | wc -l)" 0
check "permitted: a character out of a class" "$(printf '%s\n' "sed 's/[a-z]*—//'; echo \"[x] — [y]\"" | classes | wc -l)" 0
n=$(find skills adapters install.sh -name '*.sh' | wc -l)
check "the scripts are there" "$([ "$n" -ge 15 ] && echo yes || echo "only $n")" yes
check "no script has a class with a character out of ASCII" "$(find skills adapters install.sh -name '*.sh' -print0 | LC_ALL=C sort -z | { mapfile -d '' -t f; classes /dev/null "${f[@]}"; })" ""

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
