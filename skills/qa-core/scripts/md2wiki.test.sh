#!/usr/bin/env bash
# Test of md2wiki.jq: each kind of text, and the DevReport template checked before and after.
# shellcheck disable=SC2016
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
failures=0
eq() { # eq <name> <markdown> <wiki>
  local got; got=$(printf '%s' "$2" | jq -Rsr -f "$DIR/md2wiki.jq")
  if [ "$got" = "$3" ]; then echo "ok - $1"; else echo "FAIL - $1: $got"; failures=$((failures + 1)); fi
}
eq "headings" $'# A\n### B `c`' $'h1. A\nh3. B {{c}}'
eq "bold, with code in it" '**Manual QA:** needed, **a `b` c**' '*Manual QA:* needed, *a {{b}} c*'
eq "lists" $'- a\n  - b\n1. c\n   2. d' $'* a\n** b\n# c\n## d'
eq "table" $'| A | B |\n|---|:-:|\n| 1 | `x` |' $'|| A || B ||\n| 1 | {{x}} |'
eq "link" 'see [the PR](https://x/pull/1).' 'see [the PR|https://x/pull/1].'
eq "braces and brackets are text" 'a {code} [create] `{x}`' 'a \{code} \[create] {{\{x\}}}'
eq "markdown escapes stay" 'a \| b \[c' 'a \| b \[c'
eq "a code block does not change" $'```bash\n# not a heading\n- **x** [y](z)\n```\n- z' $'{noformat}\n# not a heading\n- **x** [y](z)\n{noformat}\n* z'
eq "quote and rule" $'> a\n---' $'bq. a\n----'
eq "accents and CRLF" $'# Spec — é\r\nç **ã**\r\n' $'h1. Spec — é\nç *ã*'

check=$DIR/../../devcheck/scripts/check-devreport-qa.sh
report=$'# DevReport\n\n## Risk\nx\n\n## QA\n**Manual QA:** needed\n\n**Automated QA:** yes\n**Environment:** qa\n**Services:** app (ns)\n**User:** not needed\n'
md=$(bash "$check" <<<"$report"); wiki=$(jq -Rsr -f "$DIR/md2wiki.jq" <<<"$report" | bash "$check")
if [ -n "$md" ] && [ "$md" = "$wiki" ]; then echo "ok - the DevReport check gives the same gaps in the two formats"; else echo "FAIL - gaps: $md / $wiki"; failures=$((failures + 1)); fi
[ "$failures" = 0 ] && echo "ok: md2wiki.jq" || { echo "FAIL ($failures)"; exit 1; }
