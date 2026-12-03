#!/usr/bin/env bash
# QA gate: decides, with no LLM, whether the QA skill runs the ticket's QA. Only reads Jira.
# Usage: bash gate.sh <KEY> [--auto]
# Output, one line: GO | STOP <reason> | SEND_BACK <gaps separated by "; "> | LOCAL_ONLY <reason>
#   | ERROR <reason> (exit 3: reading Jira or the DevReport checker failed; nothing to decide).
# --auto (the automatic QA queue): only "Ready for QA" (in QA, someone is already testing); stops when the QA field holds
# another person or an open ticket blocks this one.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$DIR/jira.sh"
CHECKER="${CHECKER:-$DIR/../../peer-review/scripts/check-devreport-qa.sh}"
key="${1:?usage: gate.sh <KEY> [--auto]}" auto=0
[ "${2:-}" = --auto ] && auto=1
error() { echo "ERROR $*"; exit 3; }

ticket=$(jira_ticket "$key") || error "could not read $key in Jira (credential or network)"
status=$(jq -r '.fields.status.name' <<<"$ticket") || error "unreadable Jira response for $key"
if [ "$auto" = 1 ]; then _is_ready_for_qa "$status" || { echo "STOP status $status"; exit 0; }
else _is_ready_for_qa "$status" || [[ "${status,,}" =~ $PIPE_STATUS_QA ]] || { echo "STOP status $status"; exit 0; }; fi
jq -e --arg l "$PIPE_LABEL_QA_LOCAL_ONLY" '.fields.labels | index($l)' <<<"$ticket" >/dev/null &&
  { echo "STOP local-only: the ticket has the label $PIPE_LABEL_QA_LOCAL_ONLY"; exit 0; }

if [ "$auto" = 1 ]; then
  if [ -n "$JIRA_QA_FIELD" ]; then
    qa=$(jq -r --arg c "$JIRA_QA_FIELD" '.fields[$c].accountId // empty' <<<"$ticket")
    if [ -n "$qa" ]; then
      me=$(jira_me) || error "could not read the credential owner in Jira"
      [ "$qa" = "$me" ] || { echo "STOP qa-taken: the QA field has $(jq -r --arg c "$JIRA_QA_FIELD" '.fields[$c].displayName // .fields[$c].accountId' <<<"$ticket")"; exit 0; }
    fi
  fi
  blocker=$(jq -r '[.fields.issuelinks[]? | select(.type.name == "Blocks" and .inwardIssue
    and .inwardIssue.fields.status.statusCategory.key != "done") | .inwardIssue.key] | join(", ")' <<<"$ticket")
  [ -z "$blocker" ] || { echo "STOP blocked by $blocker"; exit 0; }
fi

# The most recent DevReport (wiki from API v2: "h1. DevReport"; markdown: "# DevReport")
devreport=$(jq -r '[.fields.comment.comments[].body | select(test("^\\s*(h1\\.|#)\\s*DevReport"))] | last // empty' <<<"$ticket") ||
  error "could not read the comments of $key"
[ -n "$devreport" ] || { echo "SEND_BACK no DevReport"; exit 0; }
text=$(sed -E 's/\*//g' <<<"$devreport")
grep -qiE '^[[:space:]]*Manual QA:[[:space:]]*not (needed|required)' <<<"$text" &&
  { echo "STOP qa-not-needed: the DevReport says manual QA is not needed"; exit 0; }
gaps=$(bash "$CHECKER" <<<"$devreport"); rc=$?
case "$rc" in
  0) ;;
  1) grep -q '^missing: ' <<<"$gaps" || error "the DevReport checker exited 1 without saying what is missing"
     echo "SEND_BACK $(sed -n 's/^missing: //p' <<<"$gaps" | paste -sd ';' - | sed 's/;/; /g')"; exit 0 ;;
  *) error "the DevReport checker failed (exit $rc): $CHECKER" ;;
esac
reason=$(sed -nE 's/^[[:space:]]*Automated QA:[[:space:]]*no[[:space:]]*[—–-]*[[:space:]]*//Ip' <<<"$text" | head -1)
if grep -qiE '^[[:space:]]*Automated QA:[[:space:]]*no([^a-z]|$)' <<<"$text"; then echo "LOCAL_ONLY ${reason:-the DevReport says Automated QA: no}"; exit 0; fi
echo GO
