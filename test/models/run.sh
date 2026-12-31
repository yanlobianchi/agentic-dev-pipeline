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

# The sandbox shows copies in a neutral folder, and gets its arguments and session.sh through a descriptor: a session that reads
# its mounts or its processes finds no name of a person and no answer. The copies also keep the skills equal during the session.
stage=$(mktemp -d); mkdir "$stage/lab" "$stage/work"
trap 'mv "$stage/lab" "$stage/work" "$out/"; rm -rf "${stage:?}"' EXIT
trap 'exit 143' TERM INT
for p in skills adapters AGENTS.md CLAUDE.md install.sh pipeline.env.example; do cp -r "$repo/$p" "$stage/"; done
cp "$(readlink -f "$(command -v jq)")" "$stage/jq"; cp "$here/gh" "$stage/gh"
printf 'dev:x:1000:1000::/home/dev:/bin/bash\n' > "$stage/passwd"; printf 'dev:x:1000:\n' > "$stage/group"

args=(--ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64
  --proc /proc --dev /dev --tmpfs /tmp --tmpfs /home --dir /home/dev --bind "$stage/lab" /lab --bind "$stage/work" /work
  --ro-bind "$stage/jq" /opt/bin/jq --ro-bind "$stage/gh" /opt/bin/gh
  --unshare-user --uid 1000 --gid 1000 --unshare-uts --hostname lab --ro-bind "$stage/passwd" /etc/passwd --ro-bind "$stage/group" /etc/group
  --ro-bind "$(readlink -f /etc/resolv.conf)" /etc/resolv.conf)
for f in ssl ca-certificates alternatives nsswitch.conf ld.so.cache; do args+=(--ro-bind-try "/etc/$f" "/etc/$f"); done
for p in skills adapters AGENTS.md CLAUDE.md install.sh pipeline.env.example; do args+=(--ro-bind "$stage/$p" "/opt/pipeline/$p"); done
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
args+=(--new-session --unshare-pid --die-with-parent --clearenv --setenv HOME /home/dev --setenv TERM dumb --setenv PATH "$path"
  --setenv ALETHE_PASSIVE 0 --setenv LIMIT "${LIMIT:-420}")
bwrap --args 9 bash -c 'eval "$(cat)"' session "$agent" "$model" "$scenario" 9< <(printf '%s\0' "${args[@]}") < <(cat "$here/session.sh")
