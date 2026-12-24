#!/usr/bin/env bash
# Installs the pipeline into Claude Code: links each skill of skills/ and adapters/claude/skills/ into
# ~/.claude/skills/<name> and each agent of adapters/claude/agents/ into ~/.claude/agents/<name>.md, and creates ~/.config/agentic-dev-pipeline/pipeline.env from the example when missing.
# Idempotent and non-interactive (safe to run from a daily job). Links, so a `git pull` here updates the install; run it again
# when a pull adds or moves a skill or an agent.
# Usage: ./install.sh [--rules] [--dry-run] [--uninstall]
#   --rules      also import CLAUDE.md into ~/.claude/CLAUDE.md (one marked line, added once)
#   --dry-run    print what would change, change nothing
#   --uninstall  remove the links and the import line that point into this folder (keeps pipeline.env)
# CLAUDE_HOME (default ~/.claude) and PIPELINE_CONFIG_DIR (default ~/.config/agentic-dev-pipeline) override the targets.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
CLAUDE_HOME="${CLAUDE_HOME:-$HOME/.claude}"
CFG_DIR="${PIPELINE_CONFIG_DIR:-$HOME/.config/agentic-dev-pipeline}"
rules=0 dry=0 uninstall=0
for a in "$@"; do
  case $a in
    --rules) rules=1 ;;
    --dry-run) dry=1 ;;
    --uninstall) uninstall=1 ;;
    *) echo "usage: install.sh [--rules] [--dry-run] [--uninstall]" >&2; exit 2 ;;
  esac
done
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

if [ "$uninstall" = 1 ]; then
  for l in "$CLAUDE_HOME"/skills/* "$CLAUDE_HOME"/agents/*; do ours "$l" && { run rm -f "$l"; echo "unlink $l"; }; done
  if [ -f "$CLAUDE_HOME/CLAUDE.md" ] && grep -qxF "$IMPORT" "$CLAUDE_HOME/CLAUDE.md"; then
    run sed -i "\\|^$(printf '%s' "$IMPORT" | sed 's/[]\/$*.^[]/\\&/g')\$|d" "$CLAUDE_HOME/CLAUDE.md"; echo "unimport $CLAUDE_HOME/CLAUDE.md"
  fi
  exit 0
fi

run mkdir -p "$CLAUDE_HOME/skills" "$CLAUDE_HOME/agents"
for s in "$REPO"/skills/*/ "$REPO"/adapters/claude/skills/*/; do
  s=${s%/}; [ -f "$s/SKILL.md" ] || continue
  link "$s" "$CLAUDE_HOME/skills/$(basename "$s")"
done
for a in "$REPO"/adapters/claude/agents/*.md; do [ -f "$a" ] && link "$a" "$CLAUDE_HOME/agents/$(basename "$a")"; done
# Links whose target left this folder (a renamed or deleted skill)
for l in "$CLAUDE_HOME"/skills/* "$CLAUDE_HOME"/agents/*; do
  ours "$l" && [ ! -e "$l" ] && { run rm -f "$l"; echo "prune  $l"; }
done

if [ ! -f "$CFG_DIR/pipeline.env" ]; then
  run mkdir -p "$CFG_DIR"
  run install -m 600 "$REPO/pipeline.env.example" "$CFG_DIR/pipeline.env"
  echo "config $CFG_DIR/pipeline.env (from the example: fill it in)"
fi

if [ "$rules" = 1 ]; then
  if [ -f "$CLAUDE_HOME/CLAUDE.md" ] && grep -qxF "$IMPORT" "$CLAUDE_HOME/CLAUDE.md"; then :
  elif [ "$dry" = 1 ]; then echo "[dry-run] import CLAUDE.md into $CLAUDE_HOME/CLAUDE.md"
  else printf '\n%s\n' "$IMPORT" >> "$CLAUDE_HOME/CLAUDE.md"; echo "import $CLAUDE_HOME/CLAUDE.md"; fi
fi

missing=()
for b in jq curl git; do command -v "$b" > /dev/null || missing+=("$b"); done
[ ${#missing[@]} = 0 ] || echo "warn   missing tools: ${missing[*]}"
cat <<MSG
done. Optional next steps (docs/configuration.md):
  - QA profiles: copy skills/qa-ticket/profiles/example.md into QA_PROFILES_DIR and fill it in.
  - Production host guard for browser QA: merge this into $CLAUDE_HOME/settings.json
    {"hooks": {"PreToolUse": [{"matcher": "Bash|mcp__playwright__.*|mcp__claude-in-chrome__.*",
      "hooks": [{"type": "command", "command": "python3 $CLAUDE_HOME/skills/qa-ticket/hooks/block-production-hosts.py"}]}]}}
MSG
