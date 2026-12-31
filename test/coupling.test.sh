#!/usr/bin/env bash
# Test of coupling.sh: mutates a small clean core in a temporary folder and expects the check to fail.
set -uo pipefail
CHECK="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/coupling.sh"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
failures=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; failures=$((failures + 1)); }
clean() {
  rm -rf "${T:?}/core"; mkdir -p "$T/core/skills/x"
  printf '%s\n' 'Read the ticket and the `CLAUDE.md`, `.claudeignore`, `.claude/skills/` and `.opencode/skills/` of the project.' \
    | tee "$T/core/skills/x/SKILL.md" "$T/core/AGENTS.md" "$T/core/CLAUDE.md" > "$T/core/pipeline.env.example"
}

clean
out=$(bash "$CHECK" "$T/core" 2>&1) && ok "a clean core passes" || bad "clean core: $out"

# One sample per reference the patterns know
while IFS= read -r sample; do
  clean; echo "$sample" >> "$T/core/skills/x/SKILL.md"
  if out=$(bash "$CHECK" "$T/core" 2>&1); then bad "not caught: $sample"
  elif [[ $out == *"skills/x/SKILL.md:2:"*"adapters/"* ]]; then ok "caught: $sample"
  else bad "no file:line or no advice for: $sample → $out"; fi
done <<'S'
Call the `Skill` tool
Start an `Agent`
Search with `Explore`
Follow it with `Monitor`
Open it with `Read`
Save it with `Write`
Change it with `Edit`
Run it with `Bash`
List with `Glob`
Search with `Grep`
Ask with AskUserQuestion
Track with TodoWrite
Track with TaskCreate
Track with TaskUpdate
Reply with SendMessage
Open the page with WebFetch
Search with WebSearch
Call ExitPlanMode
Pass subagent_type
Use mcp__claude-in-chrome__navigate
Set CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1
Look in $CLAUDE_HOME
Start with --add-dir
Run claude -p "hi"
Run DRY_RUN=1 claude
Run bash ~/.claude/skills/x.sh
Run bash "$HOME/.claude/skills/x.sh"
Run bash "${HOME}"/.claude/skills/x.sh
Look in ~/.codex/skills
Look in ~/.copilot/skills
Register a PreToolUse hook
Register a PostToolUse hook
Register a SessionStart hook
Only in Claude Code
Only in Codex
Only in Copilot
Only in OpenCode
Set OPENCODE_CONFIG_DIR
Look in ~/.config/opencode/skills
Run opencode run "hi"
Edit opencode.json
Allow it in external_directory
S

for p in AGENTS.md CLAUDE.md pipeline.env.example; do
  clean; echo 'Only in Claude Code' >> "$T/core/$p"
  out=$(bash "$CHECK" "$T/core" 2>&1); rc=$?
  [ $rc != 0 ] && [[ $out == *"$p:2:"* ]] && ok "covers $p" || bad "does not cover $p: $out"
done
for p in skills AGENTS.md CLAUDE.md pipeline.env.example; do
  clean; rm -r "${T:?}/core/$p"
  out=$(bash "$CHECK" "$T/core" 2>&1); rc=$?
  [ $rc != 0 ] && [[ $out == *"$p is missing"* ]] && ok "missing $p fails" || bad "missing $p: $out"
done

clean; sed '/^PATTERNS=(/,/^)/{//!d}' "$CHECK" > "$T/empty.sh"
out=$(bash "$T/empty.sh" "$T/core" 2>&1); rc=$?
[ $rc != 0 ] && [[ $out == *"pattern list is empty"* ]] && ok "empty pattern list fails" || bad "empty list: $out"

[ "$failures" = 0 ] && echo OK || { echo "FAIL ($failures)"; exit 1; }
