#!/usr/bin/env bash
# The README and docs/reference.md have the same structure and the same links in
# the two languages, and each relative path exists. No network.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
fails=0
targets() { grep -oE '\]\([^)]+\)' "$1" | sed 's/^](//; s/)$//'; }
# Headings, table rows, list items, code fences and links, with no name of a language.
# Out: the Miro widget and the heading of a page, which each language has its own.
shape() {
  grep -oE '^(#+ |\||- |[0-9]+\. |```)' "$1"
  targets "$1" | sed -E 's/\.(en|pt-BR)\././; s/moveToWidget=[0-9]+//; s/(\.md)#.*/\1/'
}
for f in README docs/reference; do
  # The line that changes the language points to the other file, so both sides are equal here.
  if ! d=$(diff <(shape "$f.md") <(shape "$f.pt-BR.md")); then
    echo "FAIL $f.md and $f.pt-BR.md differ:"; echo "$d"; fails=1
  fi
  for page in "$f.md" "$f.pt-BR.md"; do
    [ -s "$page" ] || { echo "FAIL $page does not exist"; fails=1; continue; }
    case $page in *.pt-BR.md) other=en;; *) other=pt-BR;; esac
    grep -qF ".$other.svg" "$page" && { echo "FAIL $page: an image of the other language"; fails=1; }
    while IFS= read -r t; do
      case $t in http*) continue;; '#'*) p=$page;; *) p=$(dirname "$page")/${t%%#*};; esac
      [ -e "$p" ] || { echo "FAIL $page: no such path: $t"; fails=1; }
    done < <(targets "$page")
  done
done
[ "$fails" = 0 ] && echo OK
exit "$fails"
