#!/usr/bin/env bash
# Installs the pipeline into one provider: links each skill of skills/ into its skills folder (for Claude Code, also each agent of
# adapters/claude/agents/), and creates ~/.config/agentic-dev-pipeline/pipeline.env from the example when missing.
# Idempotent and non-interactive (safe to run from a daily job). Links, so a `git pull` here updates the install; run it again
# when a pull adds or moves a skill or an agent.
# Usage: ./install.sh [--target claude|codex|copilot|opencode] [--rules] [--dry-run] [--uninstall]
#   --target     the provider, one for each run (default claude); the other options act only on it
#   --rules      claude: import CLAUDE.md into ~/.claude/CLAUDE.md (one marked line, added once)
#                codex, copilot, opencode: copy AGENTS.md into a marked block of ~/.codex/AGENTS.md,
#                ~/.copilot/copilot-instructions.md or ~/.config/opencode/AGENTS.md.
#                The block is a copy: run this again after each `git pull`
#   --dry-run    print what would change, change nothing
#   --uninstall  remove the links and the import line or block (keeps pipeline.env)
# CLAUDE_HOME (default ~/.claude), CODEX_HOME (~/.codex), COPILOT_HOME (~/.copilot) and PIPELINE_CONFIG_DIR
# (default ~/.config/agentic-dev-pipeline) override the targets. Codex reads skills from ~/.agents/skills only.
# OpenCode: OPENCODE_CONFIG_DIR, or opencode/ in XDG_CONFIG_HOME (default ~/.config).
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
CFG_DIR="${PIPELINE_CONFIG_DIR:-$HOME/.config/agentic-dev-pipeline}"
usage() { echo "usage: install.sh [--target claude|codex|copilot|opencode] [--rules] [--dry-run] [--uninstall]" >&2; exit 2; }
target='' rules=0 dry=0 uninstall=0
while [ $# -gt 0 ]; do
  case $1 in
    --target) [ -z "$target" ] && [ -n "${2:-}" ] || usage; target=$2; shift ;;
    --rules) rules=1 ;;
    --dry-run) dry=1 ;;
    --uninstall) uninstall=1 ;;
    *) usage ;;
  esac
  shift
done
# DIRS: folders that hold our links, skills first. RULES_FILE: where --rules writes.
case ${target:=claude} in
  claude) CLAUDE_HOME="${CLAUDE_HOME:-$HOME/.claude}"; DIRS=("$CLAUDE_HOME/skills" "$CLAUDE_HOME/agents"); RULES_FILE="$CLAUDE_HOME/CLAUDE.md" ;;
  codex) CODEX_HOME="${CODEX_HOME:-$HOME/.codex}"; DIRS=("$HOME/.agents/skills"); RULES_FILE="$CODEX_HOME/AGENTS.md" ;;
  copilot) COPILOT_HOME="${COPILOT_HOME:-$HOME/.copilot}"; DIRS=("$COPILOT_HOME/skills"); RULES_FILE="$COPILOT_HOME/copilot-instructions.md" ;;
  opencode) OC_DIR="${OPENCODE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/opencode}"; DIRS=("$OC_DIR/skills"); RULES_FILE="$OC_DIR/AGENTS.md" ;;
  *) usage ;;
esac
IMPORT="@$REPO/CLAUDE.md"
run() { if [ "$dry" = 1 ]; then echo "[dry-run] $*"; else "$@"; fi; }
ours() { [ -L "$1" ] && case "$(readlink "$1")" in "$REPO"/*) return 0 ;; esac; return 1; }

# link <source> <target>: creates or fixes our link; never replaces a real file or someone else's link.
link() {
  local src=$1 dst=$2
  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then return 0; fi
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    if ours "$dst" || { [ -L "$dst" ] && [ ! -e "$dst" ]; }; then run rm -f "$dst"
    else echo "skip   $dst (exists and is not ours)"; return 0; fi
  fi
  run ln -s "$src" "$dst"; echo "link   $dst"
}

# rules_block add|remove: our block in RULES_FILE; the text around it stays byte for byte, and a symlink stays a symlink.
# A new block starts with a newline that `remove` takes back; a file with no newline before the block is one we created.
BEGIN='<!-- agentic-dev-pipeline:begin' END='<!-- agentic-dev-pipeline:end -->'
rules_block() {
  local f=$RULES_FILE old='' new before='' after='' found=0 broken=0 nl=$'\n' LC_ALL=C
  if [ "$f" -ef "$REPO/AGENTS.md" ]; then echo "skip   $f (already the AGENTS.md of this repository)"; return 0; fi
  if [ -e "$f" ]; then
    old=$({ cat "$f" || true; printf x; } 2> /dev/null | tr '\0' '?'); old=${old%x}
    if ! printf '%s' "$old" | cmp -s - "$f"; then echo "warn   $f not changed: cannot read it as text"; return 0; fi
  fi
  case $old in
    *"$BEGIN"*"$BEGIN"* | *"$END"*"$END"*) broken=1 ;;
    *"$BEGIN"*"$END"*) found=1 before=${old%%"$BEGIN"*} after=${old#*"$END"} ;;
    *"$BEGIN"* | *"$END"*) broken=1 ;;
  esac
  if [ "$broken" = 1 ]; then
    echo "warn   $f not changed: the agentic-dev-pipeline block is broken. Remove its lines and run this again"; return 0
  fi
  if [ "$1" = add ]; then
    if [ "$found" = 0 ]; then after=$nl; [ ! -e "$f" ] || before=$old$nl; fi
    new="$before$BEGIN (a copy made by install.sh: do not edit) -->$nl$(cat "$REPO/AGENTS.md")$nl$END$after"
    [ "$new" != "$old" ] || return 0
    run mkdir -p "$(dirname "$f")"
  else
    [ "$found" = 1 ] || return 0
    after=${after#$'\r'}; after=${after#"$nl"}
    if [ -z "$before$after" ] && [ ! -L "$f" ]; then run rm -f "$f"; echo "unrule $f"; return 0; fi
    if [ -z "$after" ] || [ "$before" = "$nl" ] || [ "${before%"$nl$nl"}" != "$before" ]; then before=${before%"$nl"}; fi
    new=$before$after
  fi
  if [ "$dry" = 1 ]; then echo "[dry-run] $1 the rules block in $f"; else printf '%s' "$new" > "$f"; echo "rules  $f ($1)"; fi
}

if [ "$uninstall" = 1 ]; then
  for d in "${DIRS[@]}"; do for l in "$d"/*; do ours "$l" && { run rm -f "$l"; echo "unlink $l"; }; done; done
  if [ "$target" != claude ]; then rules_block remove
  elif [ -f "$RULES_FILE" ] && grep -qxF "$IMPORT" "$RULES_FILE"; then
    run sed -i "\\|^$(printf '%s' "$IMPORT" | sed 's/[]\/$*.^[]/\\&/g')\$|d" "$RULES_FILE"; echo "unimport $RULES_FILE"
  fi
  exit 0
fi

run mkdir -p "${DIRS[@]}"
for s in "$REPO"/skills/*/; do
  s=${s%/}; [ -f "$s/SKILL.md" ] || continue
  link "$s" "${DIRS[0]}/$(basename "$s")"
done
if [ "$target" = claude ]; then
  for a in "$REPO"/adapters/claude/agents/*.md; do [ -f "$a" ] && link "$a" "$CLAUDE_HOME/agents/$(basename "$a")"; done
fi
# Links whose target left this folder (a renamed or deleted skill)
for d in "${DIRS[@]}"; do for l in "$d"/*; do
  ours "$l" && [ ! -e "$l" ] && { run rm -f "$l"; echo "prune  $l"; }
done; done

if [ ! -f "$CFG_DIR/pipeline.env" ]; then
  run mkdir -p "$CFG_DIR"
  run install -m 600 "$REPO/pipeline.env.example" "$CFG_DIR/pipeline.env"
  echo "config $CFG_DIR/pipeline.env (from the example: fill it in)"
fi

# OpenCode reads ~/.claude/CLAUDE.md only while its own AGENTS.md does not exist: true when our block creates that file (it is
# the start of the file), CLAUDE.md has more than our import, and the "instructions" list does not have it.
# OC_CONFIG: the file with the list that counts, because the list of opencode.jsonc replaces the one of opencode.json.
# shortcut: a text search, so a commented line counts too. Parse the JSON if the warning is ever wrong for someone.
hides_claude_md() {
  OC_CONFIG=$OC_DIR/opencode.jsonc
  if ! grep -qsF '"instructions"' "$OC_CONFIG" && grep -qsF '"instructions"' "$OC_DIR/opencode.json"; then OC_CONFIG=$OC_DIR/opencode.json; fi
  { [ ! -e "$RULES_FILE" ] || [ "$(head -c ${#BEGIN} "$RULES_FILE" 2> /dev/null | tr '\0' '?')" = "$BEGIN" ]; } &&
    [ -n "$(grep -avxF "$IMPORT" "$HOME/.claude/CLAUDE.md" 2> /dev/null | tr -d '[:space:]\0')" ] &&
    ! grep -qsF '.claude/CLAUDE.md' "$OC_CONFIG"
}

if [ "$rules" = 1 ]; then
  if [ "$target" = opencode ] && hides_claude_md; then
    echo "warn   $RULES_FILE takes the place of ~/.claude/CLAUDE.md in OpenCode. To keep your rules, add \"~/.claude/CLAUDE.md\" to the \"instructions\" list of $OC_CONFIG (create the list if it is missing)"
  fi
  if [ "$target" != claude ]; then rules_block add
  elif [ -f "$RULES_FILE" ] && grep -qxF "$IMPORT" "$RULES_FILE"; then :
  elif [ "$dry" = 1 ]; then echo "[dry-run] import CLAUDE.md into $RULES_FILE"
  else printf '\n%s\n' "$IMPORT" >> "$RULES_FILE"; echo "import $RULES_FILE"; fi
  if [ "$target" = codex ] && grep -q '[^[:space:]]' "$CODEX_HOME/AGENTS.override.md" 2> /dev/null; then
    echo "warn   $CODEX_HOME/AGENTS.override.md exists: Codex reads it and ignores $RULES_FILE"
  fi
fi

missing=()
for b in jq curl git; do command -v "$b" > /dev/null || missing+=("$b"); done
[ ${#missing[@]} = 0 ] || echo "warn   missing tools: ${missing[*]}"
cat <<MSG
done. Optional next steps (docs/configuration.md):
  - QA profiles: copy skills/qa-ticket/profiles/example.md into QA_PROFILES_DIR and fill it in.
MSG
hook="python3 ${DIRS[0]}/qa-ticket/hooks/block-production-hosts.py"
case $target in
  claude) cat <<MSG ;;
  - Production host guard for browser QA: merge this into $CLAUDE_HOME/settings.json
    {"hooks": {"PreToolUse": [{"matcher": "Bash|mcp__playwright__.*|mcp__claude-in-chrome__.*",
      "hooks": [{"type": "command", "command": "$hook"}]}]}}
MSG
  codex) cat <<MSG ;;
  - Codex can need the name of the skill: start a ticket with \$dev-ticket <KEY>.
  - Rules: the block of --rules is a copy. Run this again after each git pull.
  - Production host guard for browser QA: merge this into $CODEX_HOME/hooks.json, then approve it with /hooks in Codex
    {"hooks": {"PreToolUse": [{"matcher": "Bash|mcp__playwright__.*",
      "hooks": [{"type": "command", "command": "$hook"}]}]}}
MSG
  copilot) cat <<MSG ;;
  - Rules: the block of --rules is a copy. Run this again after each git pull.
  - Production host guard for browser QA: save this as $COPILOT_HOME/hooks/block-production-hosts.json
    It covers browsers run from the shell. The name of the Playwright MCP tools in Copilot is not confirmed: test it before you trust it.
    {"version": 1, "hooks": {"PreToolUse": [{"type": "command", "matcher": "Bash|mcp__playwright__.*",
      "command": "$hook"}]}}
MSG
  opencode) cat <<MSG ;;
  - Rules: the block of --rules is a copy. Run this again after each git pull.
  - The production host guard for browser QA is not available: OpenCode has no command hooks.
MSG
esac
