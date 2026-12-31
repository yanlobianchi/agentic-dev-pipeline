#!/usr/bin/env bash
# Tests install.sh --target in a throwaway HOME: folders, rules block and hook text of each provider.
# shellcheck disable=SC2016
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT
unset CLAUDE_HOME CODEX_HOME COPILOT_HOME OPENCODE_CONFIG_DIR XDG_CONFIG_HOME PIPELINE_CONFIG_DIR   # the machine may export them: never touch its real folders
fails=0
check() { if (eval "$2"); then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
. "$ROOT/test/fake-home.sh"
new_home() { export HOME="$T/$1"; mkdir -p "$HOME"; }
inst() { bash "$ROOT/install.sh" "$@" > "$T/out" 2> "$T/err"; }
tree() { (cd "$HOME" && find . -mindepth 1 \( -type l -printf '%p -> %l\n' -o -type f -printf '%p ' -exec cksum {} \; -o -print \) | sort); }
BEGIN='<!-- agentic-dev-pipeline:begin' END='<!-- agentic-dev-pipeline:end -->'
skills=$(cd "$ROOT/skills" && for s in */; do [ -f "$s/SKILL.md" ] && echo "${s%/}"; done | sort)

# The path the skills cite, <skills>/dev-ticket/scripts/tracker.sh: it finds jira.sh through the link. No credential: exit 4.
tracker_runs() {
  local cited; cited=$(grep -rhoE '<skills>/dev-ticket/(scripts/tracker\.sh|references/tracker\.md)' "$ROOT/skills" | sort -u)
  [ "$(wc -l <<<"$cited")" = 2 ] || return 1
  while read -r p; do [ -f "$1/${p#<skills>/}" ] || return 1; done <<<"$cited"
  env -u JIRA_EMAIL -u JIRA_API_TOKEN -u JIRA_CREDENTIALS_FILE PIPELINE_CONFIG=/dev/null JIRA_BASE=http://127.0.0.1:9 \
    bash "$1/dev-ticket/scripts/tracker.sh" read PROJ-1 > "$T/tracker.out" 2>&1
  [ $? = 4 ] && grep -q "missing Jira credentials" "$T/tracker.out"
}

# --- arguments
new_home args
for bad in "--target" "--target cursor" "--target --rules" "--target codex --target copilot" "--rules --target"; do
  # shellcheck disable=SC2086
  inst $bad; code=$?
  check "'$bad' exits 2 with the usage and changes nothing" '[ $code = 2 ] && grep -q "^usage: " "$T/err" && [ -z "$(tree)" ]'
done

# --- Claude: the default and --target claude are the same
new_home claude; inst --rules; cp "$T/out" "$T/default.out"; default=$(tree)
rm -rf "${HOME:?}"; mkdir -p "$HOME"; inst --target claude --rules
check "--target claude is the default: same output and same files" 'cmp -s "$T/out" "$T/default.out" && [ "$(tree)" = "$default" ]'
check "claude: tracker.sh runs from the installed path" 'tracker_runs "$HOME/.claude/skills"'
check "claude touches no other provider" '[ ! -e "$HOME/.codex" ] && [ ! -e "$HOME/.agents" ] && [ ! -e "$HOME/.copilot" ] && [ ! -e "$HOME/.config/opencode" ]'

# --- Codex, Copilot and OpenCode, in parallel: each one has its own folder
pids=()
for target in codex copilot opencode; do (
  T="$T/run-$target" fails=0; mkdir "$T"
  new_home "$target"
  case $target in
    codex) dir=.agents/skills rules=.codex/AGENTS.md others=".claude .copilot .config/opencode" hook=.codex/hooks.json ;;
    copilot) dir=.copilot/skills rules=.copilot/copilot-instructions.md others=".claude .codex .agents .config/opencode" hook=.copilot/hooks ;;
    opencode) dir=.config/opencode/skills rules=.config/opencode/AGENTS.md others=".claude .codex .agents .copilot" hook=.config/opencode/plugins ;;
  esac
  F="$HOME/$rules"

  inst --target "$target" --rules --dry-run
  check "$target: dry run changes nothing" '[ -z "$(tree)" ] && grep -q "dry-run.*$rules" "$T/out"'

  mkdir -p "$HOME/$dir/mine"; echo keep > "$HOME/$dir/mine/SKILL.md"
  inst --target "$target"
  check "$target: without --rules there is no rules file" '[ ! -e "$F" ]'
  inst --target "$target" --rules
  check "$target: links every skill, and each link opens" '
    [ "$(cd "$HOME/$dir" && find . -type l -printf "%f\n" | sort)" = "$skills" ] &&
    for s in $skills; do [ "$(readlink "$HOME/$dir/$s")" = "$ROOT/skills/$s" ] && [ -f "$HOME/$dir/$s/SKILL.md" ] || exit 1; done'
  check "$target: creates pipeline.env" '[ -f "$HOME/.config/agentic-dev-pipeline/pipeline.env" ]'
  check "$target: the block holds AGENTS.md" 'diff <(sed "1d;\$d" "$F") "$ROOT/AGENTS.md"'
  check "$target: touches no other provider and writes no hook" '
    for o in $others; do [ ! -e "$HOME/$o" ] || exit 1; done; [ ! -e "$HOME/$hook" ]'

  check "$target: tracker.sh runs from the installed path" 'tracker_runs "$HOME/$dir"'

  first=$(tree); ln -s "$ROOT/skills/gone" "$HOME/$dir/gone"
  inst --target "$target" --rules
  check "$target: the second run changes nothing and prunes a dangling link" '[ "$(tree)" = "$first" ]'
  inst --target "$target" --rules --uninstall --dry-run
  check "$target: uninstall --dry-run changes nothing" '[ "$(tree)" = "$first" ]'
  CLAUDE_HOME="$HOME/.claude" inst --target claude --rules
  with_claude=$(cd "$HOME/.claude" && find . | sort)
  inst --target "$target" --uninstall
  check "$target: uninstall removes our links and the file we created" '[ -z "$(find "$HOME/$dir" -type l)" ] && [ ! -e "$F" ]'
  check "$target: uninstall keeps a foreign skill, pipeline.env and Claude Code" '
    [ -f "$HOME/$dir/mine/SKILL.md" ] && [ -f "$HOME/.config/agentic-dev-pipeline/pipeline.env" ] &&
    [ "$(cd "$HOME/.claude" && find . | sort)" = "$with_claude" ]'

  # The user's own rules: what is in the file, byte by byte
  i=0
  for text in '# Mine\n\n- one\n' '# Mine\n- no final newline' '# Mine\n\n\n' '' '\n' 'caf\xe9 \xff\r\nCRLF\r\n'; do
    i=$((i + 1)); mkdir -p "$(dirname "$F")"
    # shellcheck disable=SC2059
    printf "$text" > "$T/orig"; cp "$T/orig" "$F"; chmod 640 "$F"
    inst --target "$target" --rules; cp "$F" "$T/once"; inst --target "$target" --rules
    check "$target: text $i stays before the block, and there is one block" '
      cmp -s -n "$(stat -c %s "$T/orig")" "$T/orig" "$F" && [ "$(grep -caF "$BEGIN" "$F")" = 1 ] && cmp -s "$F" "$T/once"'
    inst --target "$target" --uninstall
    check "$target: text $i returns as it was" 'cmp -s "$F" "$T/orig" && [ "$(stat -c %a "$F")" = 640 ]'
  done

  # Text after the block, and an old version of the block
  for before in '# Before\n' '# Before'; do
    # shellcheck disable=SC2059
    { printf "$before"; printf '\n%s (old) -->\nold rule\n%s\n' "$BEGIN" "$END"; printf '# After\nlast'; } > "$F"
    inst --target "$target" --rules
    check "$target: updates an old block in place" '
      ! grep -qF "old rule" "$F" && grep -qF "never skip a station" "$F" && [ "$(grep -cF "$BEGIN" "$F")" = 1 ] &&
      [ "$(head -1 "$F")" = "# Before" ] && [ "$(tail -n 2 "$F")" = "$(printf "# After\nlast")" ]'
    inst --target "$target" --uninstall
    check "$target: uninstall keeps the text on both sides" 'cmp -s "$F" <(printf "# Before\n# After\nlast")'
  done

  # Symlink
  rm -f "$F"; mkdir -p "$HOME/dotfiles"; printf 'dot' > "$HOME/dotfiles/rules.md"; ln -s "$HOME/dotfiles/rules.md" "$F"
  inst --target "$target" --rules
  check "$target: a symlink stays, and the block goes to its file" '[ -L "$F" ] && grep -qF "$BEGIN" "$HOME/dotfiles/rules.md"'
  inst --target "$target" --uninstall
  check "$target: uninstall keeps the symlink and its file" '[ -L "$F" ] && [ "$(cat "$HOME/dotfiles/rules.md")" = dot ]'
  rm -f "$HOME/dotfiles/rules.md"; inst --target "$target" --rules; inst --target "$target" --uninstall
  check "$target: uninstall keeps a symlink that had no file" '[ -L "$F" ]'
  rm -f "$F"; ln -s "$ROOT/AGENTS.md" "$F"; before=$(cksum < "$ROOT/AGENTS.md")
  inst --target "$target" --rules; code=$?
  check "$target: a link to the AGENTS.md of the repository stays as it is" '
    [ $code = 0 ] && [ -L "$F" ] && [ "$(cksum < "$ROOT/AGENTS.md")" = "$before" ]'
  rm -f "$F"

  # Broken blocks: never touched
  for text in "$BEGIN x -->\nmine\n" "mine\n$END\n" "$END\nmine\n$BEGIN x -->\n" "$BEGIN x -->\n$END\n$BEGIN x -->\n$END\n" "nul \0 byte\n"; do
    # shellcheck disable=SC2059
    printf "$text" > "$T/orig"; cp "$T/orig" "$F"
    for o in --rules --uninstall; do
      inst --target "$target" $o; code=$?
      check "$target: $o leaves a file it cannot edit safely, warns and goes on" '
        [ $code = 0 ] && cmp -s "$F" "$T/orig" && grep -q "^warn .*$rules" "$T/out"'
    done
  done
  rm -f "$F"; inst --target "$target"

  if [ "$target" = opencode ]; then
    check "opencode: says that the production guard is not available, and prints no hook" 'grep -qi "guard.*not available" "$T/out" && ! grep -q PreToolUse "$T/out"'
    [ "$fails" = 0 ]; exit
  fi
  # Hook: the printed registration is valid JSON, and its command blocks production
  json=$(sed -n '/^ *{/,$p' "$T/out")
  cmd=$(jq -r '.hooks.PreToolUse[0] | (.command // .hooks[0].command)' <<< "$json")
  matcher=$(jq -r '.hooks.PreToolUse[0].matcher' <<< "$json")
  check "$target: the hook text names its file and matches Bash" 'grep -qF "$HOME/$hook" "$T/out" && grep -qxE "$matcher" <<< Bash'
  guard() { jq -cn --arg c "playwright-cli open https://$1.example.com" '{tool_name: "Bash", tool_input: {command: $c}}' |
    PIPELINE_CONFIG=/dev/null PROD_DOMAIN=example.com bash -c "$cmd" 2> /dev/null; }
  guard app; prod=$?; guard qa; qa=$?
  check "$target: the hook command blocks production and allows QA" '[ $prod = 2 ] && [ $qa = 0 ]'
  if [ "$target" = copilot ]; then check "copilot: says that the MCP matcher is not confirmed" 'grep -qi "not confirmed" "$T/out"'; fi
  [ "$fails" = 0 ]
) > "$T/$target.log" 2>&1 & pids+=($!); done
for p in "${pids[@]}"; do wait "$p" || fails=$((fails + 1)); done
cat "$T/codex.log" "$T/copilot.log" "$T/opencode.log"

# --- Codex only
new_home codex-only; mkdir -p "$HOME/.codex"
inst --target codex --rules; check "codex: no override, no warning" '! grep -q override "$T/out"'
echo > "$HOME/.codex/AGENTS.override.md"
inst --target codex --rules; check "codex: an empty override gives no warning" '! grep -q override "$T/out"'
echo mine > "$HOME/.codex/AGENTS.override.md"
inst --target codex --rules; check "codex: warns when AGENTS.override.md hides the rules" 'grep -q "^warn .*AGENTS.override.md" "$T/out"'
check "codex: says to approve the hook and to call the skill by name" 'grep -qF "/hooks" "$T/out" && grep -qF "\$dev-ticket" "$T/out"'

# --- OpenCode only: a new AGENTS.md takes the place of ~/.claude/CLAUDE.md
new_home opencode-only; C="$HOME/.claude/CLAUDE.md" O="$HOME/.config/opencode"; mkdir -p "$HOME/.claude" "$O"
hides() { grep -q '^warn .*\.claude/CLAUDE\.md.*"instructions"' "$T/out"; }
inst --target opencode --rules; check "opencode: no CLAUDE.md, no warning" '! hides'
inst --target claude --rules; inst --target opencode --rules; check "opencode: a CLAUDE.md with only our import gives no warning" '! hides'
echo '- my rule' >> "$C"; inst --target opencode; check "opencode: without --rules there is no warning" '! hides'
inst --target opencode --rules; check "opencode: warns in each run while our AGENTS.md hides CLAUDE.md" hides
cp "$C" "$T/small"; seq 100000 >> "$C"
inst --target opencode --rules; check "opencode: warns also with a large CLAUDE.md" hides; cp "$T/small" "$C"
inst --target opencode --uninstall; inst --target opencode --rules --dry-run
check "opencode: --dry-run warns before the change" 'hides && [ ! -e "$O/AGENTS.md" ]'
echo '{"instructions": ["~/.claude/CLAUDE.md"]}' > "$O/opencode.jsonc"
inst --target opencode --rules; check "opencode: no warning when the configuration already reads CLAUDE.md" '! hides'
# the list of opencode.jsonc replaces the one of opencode.json: the advice names the file with the list that counts
echo '{"instructions": ["~/.claude/CLAUDE.md"]}' > "$O/opencode.json"; echo '{"instructions": ["~/mine.md"]}' > "$O/opencode.jsonc"
inst --target opencode --rules; check "opencode: warns when opencode.jsonc replaces the list that has CLAUDE.md" 'hides && grep -q "list of $O/opencode.jsonc" "$T/out"'
echo '{"instructions": ["~/mine.md"]}' > "$O/opencode.json"; echo '{}' > "$O/opencode.jsonc"
inst --target opencode --rules; check "opencode: the advice names opencode.json when the list is there" 'hides && grep -q "list of $O/opencode.json " "$T/out"'
rm "$O/opencode.jsonc" "$O/opencode.json"; echo '# Mine' > "$O/AGENTS.md"
inst --target opencode --rules; check "opencode: no warning when the person already had an AGENTS.md" '! hides'

# --- the variables of each provider
new_home vars
CODEX_HOME="$T/ch" inst --target codex --rules
check "CODEX_HOME moves the rules and the hook, not the skills" '
  [ -f "$T/ch/AGENTS.md" ] && grep -qF "$T/ch/hooks.json" "$T/out" && [ -L "$HOME/.agents/skills/qa-core" ] && [ ! -e "$HOME/.codex" ]'
COPILOT_HOME="$T/cp" inst --target copilot --rules
check "COPILOT_HOME moves the skills, the rules and the hook" '
  [ -f "$T/cp/copilot-instructions.md" ] && [ -L "$T/cp/skills/qa-core" ] && grep -qF "$T/cp/hooks/" "$T/out" && [ ! -e "$HOME/.copilot" ]'

XDG_CONFIG_HOME="$T/xdg" inst --target opencode --rules
check "XDG_CONFIG_HOME moves the skills and the rules of OpenCode" '
  [ -f "$T/xdg/opencode/AGENTS.md" ] && [ -L "$T/xdg/opencode/skills/qa-core" ] && [ ! -e "$HOME/.config/opencode" ]'
XDG_CONFIG_HOME="$T/no" OPENCODE_CONFIG_DIR="$T/oc" inst --target opencode --rules
check "OPENCODE_CONFIG_DIR wins over XDG_CONFIG_HOME" '[ -f "$T/oc/AGENTS.md" ] && [ -L "$T/oc/skills/qa-core" ] && [ ! -e "$T/no" ]'

# --- both on one HOME: one uninstall keeps the other
new_home both; inst --target codex --rules; inst --target copilot --rules; inst --target codex --uninstall
check "uninstalling Codex keeps Copilot" '
  [ -L "$HOME/.copilot/skills/qa-core" ] && [ -f "$HOME/.copilot/copilot-instructions.md" ] && [ ! -e "$HOME/.codex/AGENTS.md" ]'

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
