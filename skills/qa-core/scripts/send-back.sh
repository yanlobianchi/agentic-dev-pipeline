#!/usr/bin/env bash
# QA send-back: the standard comment on the ticket and the action of each case.
# Usage: bash send-back.sh <KEY> <devreport|test-data|local-only> <text>
#   devreport  → comments the gaps of the QA section (text: "Environment; step-by-step", or "no DevReport") and moves the
#                ticket to Ready for Dev
#   test-data  → comments what was missing to build the test data, asks the developer for guidance, moves to Ready for Dev
#   local-only → adds the local-only label and comments that QA only runs on the developer machine, without moving
# Exit: 0 done · 1 no path to Ready for Dev, nothing written · 2 unknown type · 3 Jira failed: the message says what was
# written ("Nothing was written": run it again; otherwise do not run it again, finish by hand).
# The write that would repeat a comment comes last: from Ready for QA the ticket goes to QA before the comment (the
# automatic queue only takes Ready for QA), and the label comes before the comment (the gate stops on the label).
# DRY_RUN=1: nothing is written.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$DIR/jira.sh"
key="${1:?usage: send-back.sh <KEY> <devreport|test-data|local-only> <text>}" kind="${2:-}" text="${3:-}"
wiki=$(mktemp); trap 'rm -f "$wiki"' EXIT
case "$kind" in
  devreport)
    if [ "$text" = "no DevReport" ]; then
      { echo "h3. QA not started: the ticket has no DevReport"; echo
        echo "QA looks for a comment that starts with the heading {{DevReport}} (skill {{self-review}}) and found none."
        echo; echo "Write the DevReport with a complete QA section and move the ticket back to Ready for QA."; } > "$wiki"
    else
      { echo "h3. QA not started: the QA section of the DevReport is incomplete"; echo
        echo "QA needs a complete QA section in the DevReport (skill {{self-review}}). Missing:"
        tr ';' '\n' <<<"$text" | sed -E 's/^[[:space:]]*/* /'
        echo; echo "Complete the DevReport and move the ticket back to Ready for QA."; } > "$wiki"
    fi ;;
  test-data)
    { echo "h3. QA stopped: could not build the test data"; echo; echo "$text"; echo
      echo "Developer: explain in this ticket how to build the test data (or fix the Test data line of the DevReport) and move it back to Ready for QA."; } > "$wiki" ;;
  local-only)
    { echo "h3. Local-only QA"; echo; echo "This ticket does not run in the QA environment: $text."
      echo "Its QA only runs on the developer machine, with the QA skill. Automatic QA skips the ticket (label {{$PIPE_LABEL_QA_LOCAL_ONLY}})."; } > "$wiki" ;;
  *) echo "unknown type '$kind': use devreport, test-data or local-only" >&2; exit 2 ;;
esac

done_() { echo "$key: send-back '$kind' done$([ "${DRY_RUN:-0}" = 1 ] && echo ' (dry-run: nothing written)')"; exit 0; }
# failed <what failed> <what was already written> <Jira response>
failed() { [ -z "$3" ] || echo "$3" >&2
  if [ "$2" = nothing ]; then echo "$key: failed at: $1. Nothing was written: run it again." >&2
  else echo "$key: failed at: $1. Already done: $2. Do not run it again: finish by hand." >&2; fi; exit 3; }
if [ "$kind" = local-only ]; then
  out=$(jira_label "$key" "$PIPE_LABEL_QA_LOCAL_ONLY") || failed "label $PIPE_LABEL_QA_LOCAL_ONLY" "nothing" "$out"
  out=$(jira_comment "$key" "$wiki") || failed "comment" "label $PIPE_LABEL_QA_LOCAL_ONLY" "$out"
  done_
fi
jira_can_reach "$key" "$PIPE_TO_DEV"; rc=$?
[ "$rc" = 1 ] && { echo "$key: no path to Ready for Dev from the current status; nothing was written" >&2; exit 1; }
[ "$rc" = 0 ] || { echo "$key: could not read the ticket in Jira (credential or network); nothing was written" >&2; exit 3; }
out=$(jira_to_qa "$key") || failed "move to QA" "nothing" "$out"
out=$(jira_comment "$key" "$wiki") || failed "comment" "the ticket moved to QA" "$out"
out=$(jira_move "$key" "$PIPE_TO_DEV") || failed "transition to Ready for Dev" "the ticket moved to QA and the comment was posted" "$out"
done_
