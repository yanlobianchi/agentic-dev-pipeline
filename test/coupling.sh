#!/usr/bin/env bash
# Fails when the core names something only one provider has. Usage: test/coupling.sh [root]
# Core = what every provider reads. adapters/, install.sh, README.md, docs/ and test/ stay out: see docs/specs/8.md.
set -uo pipefail
cd "${1:-$(dirname "${BASH_SOURCE[0]}")/..}" || exit 1
CORE=(skills AGENTS.md CLAUDE.md pipeline.env.example)
PATTERNS=(
  '`(Skill|Agent|Explore|Monitor|Read|Write|Edit|Bash|Glob|Grep)`'
  'AskUserQuestion|TodoWrite|Task(Create|Update)|SendMessage|Web(Fetch|Search)|ExitPlanMode|subagent_type|mcp__claude'
  '(CLAUDE|OPENCODE)_[A-Z]'
  '(^|[^[:alnum:]_./-])(claude -|opencode )|DRY_RUN=1 claude|--add-dir'
  '(~|HOME\}?"?)/\.(claude|codex|copilot)|\.config/opencode|opencode\.json|external_directory'
  '(Pre|Post)ToolUse|SessionStart'
  'Claude|Codex|Copilot|OpenCode'
)
[ ${#PATTERNS[@]} -gt 0 ] || { echo "     the pattern list is empty in test/coupling.sh"; exit 1; }
for p in "${CORE[@]}"; do
  [ -e "$p" ] || { echo "     $p is missing: fix CORE in test/coupling.sh"; exit 1; }
done
grep -rnIE "$(IFS='|'; echo "${PATTERNS[*]}")" "${CORE[@]}"
case $? in
  1) exit 0 ;;
  0) echo "     Provider reference in the core: name the action (\"ask the developer\"), or move the text to adapters/<provider>/." ;;
  *) echo "     grep failed: fix PATTERNS in test/coupling.sh" ;;
esac
exit 1
