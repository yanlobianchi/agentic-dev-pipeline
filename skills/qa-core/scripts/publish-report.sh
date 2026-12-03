#!/usr/bin/env bash
# Publishes the QA Report: attaches the cited screenshots, posts the report as a wiki markup comment (API v2), sets the
# image widths (API v3) and moves the ticket by the verdict.
# Usage: bash publish-report.sh <KEY> <report.wiki> <screenshots folder> <APPROVED|REJECTED|INCONCLUSIVE>
#   APPROVED → Ready for Release · REJECTED → Ready for Dev · INCONCLUSIVE → stays in QA (the automatic queue only takes
#   Ready for QA). Before any write (exit 1): a cited image that is not .png, a cited screenshot missing from the folder,
#   no path to the target status, or unreadable Jira.
#   From Ready for QA, the ticket moves to QA before the attachments and the comment. A failed width fix only warns.
#   DRY_RUN=1: nothing is written.
#   Exit 3: Jira failed; the message says what was written ("Nothing was written": run it again; otherwise do not run it
#   again, because it duplicates attachments and the report).
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$DIR/jira.sh"
key=${1:?usage: publish-report.sh <KEY> <report.wiki> <folder> <verdict>} report=${2:?} folder=${3:?} verdict=${4:-}
case "$verdict" in
  APPROVED) target=$PIPE_TO_SHIP ;;
  REJECTED) target=$PIPE_TO_DEV ;;
  INCONCLUSIVE) target= ;;
  *) echo "unknown verdict '$verdict': use APPROVED, REJECTED or INCONCLUSIVE" >&2; exit 2 ;;
esac

# Screenshots in the order the report cites them (with repeats: one mediaSingle per citation); attached once per file
others=$(grep -oE '![^!|[:space:]]+\.[[:alnum:]]{2,5}(\|[^!]*)?!' "$report" | grep -vE '^![^!|]+\.png[|!]' | paste -sd ' ' - || true)
[ -z "$others" ] || { echo "the report cites an image that is not PNG: $others; take the screenshot as PNG" >&2; exit 1; }
mapfile -t cited < <(grep -oE '![^!|[:space:]]+\.png(\|[^!]*)?!' "$report" | sed -E 's/^!//; s/[|!].*$//')
missing=$(for p in "${cited[@]}"; do [ -f "$folder/$p" ] || echo "$p"; done | sort -u | paste -sd ' ' -)
[ -z "$missing" ] || { echo "missing in $folder, cited in the report: $missing" >&2; exit 1; }
mapfile -t files < <(for p in "${cited[@]}"; do echo "$folder/$p"; done | awk '!seen[$0]++')
# Width and height of each cited PNG, read from the IHDR header (bytes 16 to 23)
dim() { local b; read -ra b <<<"$(od -An -tu1 -N24 "$1" | tr '\n' ' ')"
  [ "${b[1]:-}" = 80 ] && [ "${b[2]:-}" = 78 ] && [ "${b[3]:-}" = 71 ] || { echo null; return; }
  echo "[$(( b[16] << 24 | b[17] << 16 | b[18] << 8 | b[19] )),$(( b[20] << 24 | b[21] << 16 | b[22] << 8 | b[23] ))]"; }
dims=$(for p in "${cited[@]}"; do dim "$folder/$p"; done | jq -sc .)

if [ -n "$target" ]; then
  rc=0; jira_can_reach "$key" "$target" || rc=$?
  [ "$rc" = 0 ] || { echo "$key: no path to the verdict target ($verdict) or unreadable Jira; nothing was written" >&2; exit 1; }
fi
# failed <what failed> <what was already written> <Jira response>
failed() { [ -z "$3" ] || echo "$3" >&2
  if [ "$2" = nothing ]; then echo "$key: failed at: $1. Nothing was written: run it again." >&2
  else echo "$key: failed at: $1. Already done: $2. Do not run it again: finish by hand." >&2; fi; exit 3; }
out=$(jira_to_qa "$key") || failed "move to QA" "nothing" "$out"
done="the ticket moved to QA"
if [ "${#files[@]}" -gt 0 ]; then out=$(jira_attach "$key" "${files[@]}") || failed "attachments" "$done" "$out"; done="$done and the attachments were uploaded"; fi
out=$(jira_comment "$key" "$report") || failed "comment" "$done" "$out"
cid=$(jq -r '.id // empty' <<<"$out")

# Jira stores a wiki markup image at 200 px: each mediaSingle, in report order, gets the PNG dimensions and the full
# comment width (100%) when the PNG is 1000 px wide or more; a smaller one keeps its real width, because stretching blurs it.
if [ -n "$cid" ] && [ "${#cited[@]}" -gt 0 ]; then
  _jira GET "/rest/api/3/issue/$key/comment/$cid" | jq -c --argjson d "$dims" '{body: (.body | .content |= (
      [foreach .[] as $n (-1; if $n.type == "mediaSingle" then . + 1 else . end; [$n, .])]
      | map(.[0] as $n | .[1] as $k | if $n.type != "mediaSingle" then $n else $n
          | .attrs = (if $d[$k] and $d[$k][0] < 1000 then {layout: "center", width: $d[$k][0], widthType: "pixel"}
                     else {layout: "center", width: 100, widthType: "percentage"} end)
          | if $d[$k] then .content[0].attrs.width = $d[$k][0] | .content[0].attrs.height = $d[$k][1] else . end end)))}' |
    _jira PUT "/rest/api/3/issue/$key/comment/$cid" -H 'Content-Type: application/json' -H 'X-Atlassian-Token: no-check' -d @- > /dev/null ||
    echo "$key: warning: could not fix the image width of comment $cid; the images stay at 200 px" >&2
fi

if [ -n "$target" ]; then out=$(jira_move "$key" "$target") || failed "transition ($verdict)" "$done and the report comment was posted" "$out"; fi
echo "$key: QA Report published ($verdict)$([ "${DRY_RUN:-0}" = 1 ] && echo '; dry-run: nothing written')"
