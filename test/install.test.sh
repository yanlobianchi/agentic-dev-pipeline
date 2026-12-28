#!/usr/bin/env bash
# Tests install.sh in a throwaway HOME.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT
. "$ROOT/test/fake-home.sh"
export HOME="$T" CLAUDE_HOME="$T/.claude" PIPELINE_CONFIG_DIR="$T/cfg"
fails=0
check() { if (eval "$2"); then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

mkdir -p "$T/.claude/skills/mine"; echo keep > "$T/.claude/skills/mine/SKILL.md"
bash "$ROOT/install.sh" --dry-run > "$T/dry.out"
check "dry run changes nothing" '[ ! -e "$T/.claude/skills/qa-core" ] && [ ! -e "$T/cfg" ]'

bash "$ROOT/install.sh" --rules > "$T/out"
check "links a skill" '[ "$(readlink "$T/.claude/skills/qa-core")" = "$ROOT/skills/qa-core" ]'
expected="agents/backend.md agents/frontend-angular.md agents/library.md skills/dev-ticket skills/devcheck
skills/git-conventions skills/implement-ticket skills/plan-ticket skills/qa-core skills/qa-ticket skills/retro-ticket skills/review-rubric
skills/self-review skills/ship-ticket skills/spec-ticket skills/ste-writing skills/team-ticket"
installed=$(cd "$T/.claude" && find skills agents -mindepth 1 -maxdepth 1 -type l | sort | xargs)
check "installs exactly the expected names" '[ "$installed" = "$(xargs <<<"$expected")" ]'
check "every link opens a file" 'for l in $installed; do [ -f "$T/.claude/$l" ] || [ -f "$T/.claude/$l/SKILL.md" ] || exit 1; done'
check "the hook path users register exists" '[ -f "$T/.claude/skills/qa-ticket/hooks/block-production-hosts.py" ]'
refs=$(grep -rhoE '<skills>/[a-z-]+/[A-Za-z0-9._/-]*' "$ROOT"/skills/*/SKILL.md | sort -u)
check "every path cited as <skills>/... is installed" '
  [ -n "$refs" ] && for r in $refs; do [ -e "$T/.claude/skills/${r#<skills>/}" ] || { echo "     $r"; exit 1; }; done'
check "no skill runs a script through a relative path" '
  ! grep -nE "(^|[^/])scripts/[a-z-]+\.(sh|py)|\`[a-z-]+\.(sh|py) [a-z<-]" "$ROOT"/skills/*/SKILL.md'
check "a skill that cites <skills> says what it is" '
  for s in $(grep -lF "<skills>/" "$ROOT"/skills/*/SKILL.md); do
    grep -q "^\`<skills>\` is the folder" "$s" || { echo "     $s"; exit 1; }; done'
cited=$(grep -hoE '~/\.claude/skills/[A-Za-z0-9._/-]+' "$ROOT"/adapters/claude/agents/*.md | sort -u)
check "every path an agent cites is installed" '
  [ -n "$cited" ] && for c in $cited; do [ -f "$T/${c#\~/}" ] || { echo "     $c"; exit 1; }; done'
check "each agent points to its role and states the session requirement" '
  for a in "$ROOT"/adapters/claude/agents/*.md; do
    grep -qF "skills/team-ticket/roles/$(basename "$a")" "$a" &&
    awk "/^---\$/{n++} n<2" "$a" | grep -qF "Session requirement: CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1" ||
      { echo "     $a"; exit 1; }
  done'
check "keeps a foreign skill" '[ -f "$T/.claude/skills/mine/SKILL.md" ] && [ ! -L "$T/.claude/skills/mine" ]'
check "creates pipeline.env 600" '[ "$(stat -c %a "$T/cfg/pipeline.env")" = 600 ]'
check "imports CLAUDE.md once" '[ "$(grep -cxF "@$ROOT/CLAUDE.md" "$T/.claude/CLAUDE.md")" = 1 ]'

echo "MY=1" > "$T/cfg/pipeline.env"
ln -s "$ROOT/skills/gone" "$T/.claude/skills/gone"
# An install from when team-ticket was in the adapter, and agents from before adapters/
ln -sfn "$ROOT/adapters/claude/skills/team-ticket" "$T/.claude/skills/team-ticket"
for a in backend frontend-angular library; do ln -sfn "$ROOT/agents/$a.md" "$T/.claude/agents/$a.md"; done
# and from before peer-review became devcheck
rm -f "$T/.claude/skills/devcheck"; ln -sfn "$ROOT/skills/peer-review" "$T/.claude/skills/peer-review"
bash "$ROOT/install.sh" --rules > "$T/out2"
check "second run keeps the import single" '[ "$(grep -cxF "@$ROOT/CLAUDE.md" "$T/.claude/CLAUDE.md")" = 1 ]'
check "second run keeps pipeline.env" 'grep -qx "MY=1" "$T/cfg/pipeline.env"'
check "prunes a dangling link of ours" '[ ! -L "$T/.claude/skills/gone" ]'
check "replaces the peer-review link with devcheck" '
  [ ! -L "$T/.claude/skills/peer-review" ] && [ "$(readlink "$T/.claude/skills/devcheck")" = "$ROOT/skills/devcheck" ] &&
  [ -f "$T/.claude/skills/devcheck/SKILL.md" ]'
check "migrates the links of an old install" '
  [ "$(readlink "$T/.claude/skills/team-ticket")" = "$ROOT/skills/team-ticket" ] &&
  [ -f "$T/.claude/skills/team-ticket/teammate.md" ] &&
  for a in backend frontend-angular library; do
    [ "$(readlink "$T/.claude/agents/$a.md")" = "$ROOT/adapters/claude/agents/$a.md" ] && [ -f "$T/.claude/agents/$a.md" ] || exit 1
  done'

bash "$ROOT/install.sh" --uninstall > "$T/out3"
check "uninstall removes our links" '[ -z "$(find "$T/.claude/skills" "$T/.claude/agents" -type l)" ]'
check "uninstall keeps foreign skill" '[ -f "$T/.claude/skills/mine/SKILL.md" ]'
check "uninstall removes the import" '! grep -qF "$ROOT/CLAUDE.md" "$T/.claude/CLAUDE.md"'
check "uninstall keeps pipeline.env" '[ -f "$T/cfg/pipeline.env" ]'

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
