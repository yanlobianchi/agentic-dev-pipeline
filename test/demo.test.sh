#!/usr/bin/env bash
# docs/demo/record.py: the cut of the waiting time and the check of private data. docs/images/demo.gif: 30 seconds and 1 MB at most.
# No network, and no recording.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
PYTHONDONTWRITEBYTECODE=1 PYTHONPATH=docs/demo python3 - <<'PY' && echo OK
import json, os, pathlib, re, tempfile
from record import CAP, GATE, LAST, TOTAL, WORK, clean, cut, leaks, no_tips

# Only the indicator and the blinking dot move: one screen. The next one comes after CAP seconds, not after 40.
wait = [(i, f"● Running 1 command…\n✻ Baking… ({i}s)" if i % 2 else f"  Running 1 command…\n· Baking… ({i}s)") for i in range(40)]
assert [t for t, _ in cut(wait + [(40, "done")])] == [0, CAP]
# The question of the gate stays longer than the other screens, and an agent that works is not at the gate
assert [t for t, _ in cut([(0, "Do you approve?"), (60, "x")])] == [0, GATE]
assert [t for t, _ in cut([(0, "Do you approve?\n✻ Baking… (1s)"), (60, "x")])] == [0, CAP]
# A long recording gets shorter screens, and loses none
long = cut([(i * 5, f"screen {i}") for i in range(40)])
assert len(long) == 40 and long[-1][0] + LAST <= TOTAL, long[-1]

assert leaks("$ cat docs/specs/7.md\n$ cd /tmp/demo/bakery\nacme/bakery#7", ["ana", "host-1"]) == []
for bad in ["Co-Authored-By: a <a@example.com>", "ghp_abc123", "sk-ant-oat01", "/home/bob/x", "by Ana", "host-1", "mail a@exam\n     ple.com", "/ho\n  me/bob"]:
    assert leaks(bad, ["ana", "host-1"]), bad
assert list(no_tips(["a", "∷ Tip: Run this", "  3 left", "", "b"])) == ["a", "", "", "", "b"]

# The real Claude Code folder: a deleted backup comes back, one of the run goes out, and one of another session stays
with tempfile.TemporaryDirectory() as d:
    os.environ["CLAUDE_CONFIG_DIR"] = d
    b = pathlib.Path(d) / "backups"; b.mkdir()
    (b / ".claude.json.backup.2").write_text(json.dumps({"projects": {f"{WORK}/bakery": {}}}))
    (b / ".claude.json.backup.3").write_text('{"projects": {"/other": {}}}')
    clean({".claude.json.backup.1": b"mine"})
    assert sorted(f.name[-1] for f in b.iterdir()) == ["1", "3"] and (b / ".claude.json.backup.1").read_bytes() == b"mine"

gif = open("docs/images/demo.gif", "rb").read()
seconds = sum(int.from_bytes(d, "little") for d in re.findall(rb"\x21\xf9\x04.(..).\x00", gif, re.S)) / 100
assert 10 < seconds <= 30, f"{seconds} seconds"
assert len(gif) <= 1_000_000, f"{len(gif)} bytes"
PY
