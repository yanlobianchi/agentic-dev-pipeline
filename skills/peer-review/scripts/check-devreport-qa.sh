#!/usr/bin/env bash
# Checks the QA section of the DevReport against the self-review contract (self-review/references/devreport-qa.fields).
# No network and no LLM.
# Usage:  bash check-devreport-qa.sh < comment.txt   (the whole DevReport comment, unedited: markdown, or Jira wiki markup
#         from the REST API v2)
# Output: one "missing: <field>" line per gap and exit 1. Complete section, or "Manual QA: not needed": exit 0.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FIELDS="${FIELDS:-$DIR/../../self-review/references/devreport-qa.fields}"

# Only the QA section: from the "## QA" (markdown) or "h2. QA" (wiki) heading to the next level 1 or 2 heading. Without
# the section, nothing counts. The first line tells the format; bold (**Label:** and *Label:*) becomes "Label:".
section=$(tr -d '\r' | awk '
  /^##?[ \t]+QA[ \t]*$/ || /^h[12]\.[ \t]+QA[ \t]*$/ { inside = 1; wiki = ($0 ~ /^h/); print (wiki ? "@wiki" : "@md"); next }
  inside && ((!wiki && /^##?[ \t]/) || /^h[12]\./) { exit }
  inside' | sed -E 's/\*\*//g; s/\*([^*]+:)\*/\1/g')

if grep -qiE '^[[:space:]]*Manual QA:[[:space:]]*not (needed|required)' <<<"$section"; then exit 0; fi

# A label has a value on the same line or, when the line ends at the label, in a list item right below.
# A <...> placeholder does not count.
has_value() {
  awk -v r="$1" '
    BEGIN { st = 1; r = tolower(r) }
    found && /[^ \t]/ { st = ($0 ~ /^[ \t]*([-*#]|[0-9]+\.)[ \t]+[^< \t]/) ? 0 : 1; exit }
    tolower($0) ~ ("^[ \t]*[-*]?[ \t]*" r ":") {
      rest = $0; sub(/^[^:]*:[ \t]*/, "", rest)
      if (rest ~ /^[^< \t]/) { st = 0; exit }
      if (rest == "") { found = 1; next }
      exit
    }
    END { exit st }' <<<"$section"
}

missing=()
while IFS= read -r field || [ -n "$field" ]; do
  [[ -z "$field" || "$field" == \#* ]] && continue
  has_value "$field" || missing+=("$field")
done < "$FIELDS"

# Step-by-step: a numbered step (markdown "1."; in wiki, the "#" list) and an Expected with a value, inside the section.
step='^[[:space:]]*[0-9]+\.[[:space:]]+[^<[:space:]]'
[ "$(head -1 <<<"$section")" = @wiki ] && step='^#[[:space:]]+[^<[:space:]]'
{ grep -qE "$step" <<<"$section" && has_value Expected; } || missing+=("step-by-step")

[ "${#missing[@]}" = 0 ] && exit 0
printf 'missing: %s\n' "${missing[@]}"
exit 1
