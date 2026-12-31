#!/usr/bin/env bash
# One session of a scenario in a sandbox with an empty home: run.sh <out folder> opencode|claude <model> <scenario>
# The out folder gets session.jsonl, lab/ (fake tracker, fake git host, state after the session) and work/ (the project).
set -euo pipefail
[ $# = 4 ] || { echo "usage: run.sh <out folder> opencode|claude <model> <scenario>" >&2; exit 2; }
out=$1 agent=$2 model=$3 scenario=$4
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; repo="$(cd "$here/../.." && pwd)"
[ ! -e "$out" ] || { echo "$out exists: use a new folder" >&2; exit 2; }
mkdir -p "$out/lab" "$out/work"; out="$(cd "$out" && pwd)"
printf '{"agent":"%s","model":"%s","scenario":"%s","date":"%s","commit":"%s"}\n' "$agent" "$model" "$scenario" \
  "$(date -u +%FT%TZ)" "$(git -C "$repo" describe --always --dirty)" > "$out/run.json"

args=(--ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64
  --proc /proc --dev /dev --tmpfs /tmp --tmpfs /home --dir /home/dev --bind "$out/lab" /lab --bind "$out/work" /work
  --ro-bind "$(readlink -f "$(command -v jq)")" /opt/bin/jq --ro-bind "$here/gh" /opt/bin/gh)
# A model sees no name of the person or of the machine: an own user, an own host name, and only the files of /etc that the tools need
printf 'dev:x:1000:1000::/home/dev:/bin/bash\n' > "$out/passwd"; printf 'dev:x:1000:\n' > "$out/group"
args+=(--unshare-user --uid 1000 --gid 1000 --unshare-uts --hostname lab --ro-bind "$out/passwd" /etc/passwd --ro-bind "$out/group" /etc/group
  --ro-bind "$(readlink -f /etc/resolv.conf)" /etc/resolv.conf)
for f in ssl ca-certificates alternatives nsswitch.conf ld.so.cache; do args+=(--ro-bind-try "/etc/$f" "/etc/$f"); done
for p in skills adapters AGENTS.md CLAUDE.md install.sh pipeline.env.example; do args+=(--ro-bind "$repo/$p" "/opt/pipeline/$p"); done
path=/opt/bin:/usr/bin:/bin
case $agent in
  opencode) node=$(dirname "$(dirname "$(node -p process.execPath)")")
    args+=(--ro-bind "$node" /opt/node); path=$path:/opt/node/bin ;;
  # The account of the login installs its plugins and skills in each home. With these folders read-only, it cannot.
  claude) args+=(--dir /home/dev/.claude/skills)
    for p in plugins skills/synced; do args+=(--tmpfs "/home/dev/.claude/$p" --remount-ro "/home/dev/.claude/$p"); done
    args+=(--ro-bind "$HOME/.claude/.credentials.json" /home/dev/.claude/.credentials.json
      --ro-bind "$(readlink -f "$(command -v claude)")" /opt/bin/claude) ;;
  *) echo "unknown agent: $agent" >&2; exit 2 ;;
esac
# session.sh goes as text: the session finds no file with the scenarios
exec bwrap "${args[@]}" --new-session --unshare-pid --die-with-parent --clearenv --setenv HOME /home/dev --setenv TERM dumb --setenv PATH "$path" \
  --setenv ALETHE_PASSIVE 0 --setenv LIMIT "${LIMIT:-420}" bash -c "$(cat "$here/session.sh")" session "$agent" "$model" "$scenario"
