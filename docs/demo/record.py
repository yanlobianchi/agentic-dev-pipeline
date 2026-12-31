#!/usr/bin/env python3
"""Records docs/images/demo.gif: a real run of Claude Code with the skills of this repository, on an invented ticket.

1. Install tmux and log in to Claude Code. The run uses your plan or your API key.
2. Download agg (https://github.com/asciinema/agg/releases, 1.9.0 or later) to a temporary folder. It needs no install.
3. Commit your changes: the run uses the skills of HEAD.
4. python3 docs/demo/record.py <path of agg> docs/images/demo.gif
5. Look at the frames before you publish the file: the model writes a different text in each run.

The repository of the ticket, the home folder and a `gh` that talks to no server are in the temporary folder WORK. The script types
what the person types. The login comes from your real Claude Code folder, so Claude Code writes there too: the script takes out its
settings file and its backups at the end. The CLAUDE.md of the ticket's repository asks for short messages, for the small terminal.

The screens are the ones of the terminal, with two changes. What Claude Code says about itself is out: the lines of the
start (version, plan, news), its tips and the status bar below the input box. The waiting time is cut: a screen where only the
waiting indicator moves is not a new screen, and each screen stays for CAP seconds at most, or less when the recording has more
than TOTAL seconds. The question of the gate and the last screen stay longer.
"""
import json, os, re, shutil, signal, subprocess, sys, tempfile, time
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
WORK = Path(tempfile.gettempdir()) / "demo"
COLS, ROWS = 52, 20
TOTAL, CAP, GATE, LAST = 29, 1.4, 6, 4   # seconds: the GIF, a normal screen, the question of the gate, the last screen
WAITING = re.compile(r"^[·✢✳✶✻✽*] ?\S+…|^ +/buddy$")
FILES = {
    "receipt.py": '''def receipt(items):
    """One line for each item: name and price."""
    return "\\n".join(f"{name}  {price:.2f}" for name, price in items)
''',
    "test_receipt.py": '''import unittest
from receipt import receipt


class ReceiptTest(unittest.TestCase):
    def test_one_line_for_each_item(self):
        self.assertEqual(receipt([("Bread", 2.5), ("Cake", 9)]), "Bread  2.50\\nCake  9.00")
''',
    "CLAUDE.md": """# Bakery

- Tests: `python3 -m unittest`.
- The terminal is small. Each message to the person has 6 short lines at most, with no table and no heading.
- At the spec gate, show each acceptance criterion and the design in one short line, then ask for the approval in plain text.
- Shell: short commands with relative paths, one thing in each command.
- Before you call the skill of the next station, write one short line: what this station did, and which station is next.
- No ticket is in work, so there is no `.handoff.local.md` yet.
""",
    "docs/specs/3.md": """# Spec — #3 — Print the receipt

## Design
Each line has the name, two spaces and the price with two decimals. A new line of the receipt has the same format.
""",
    ".gitignore": ".claude/\n*.local.md\n__pycache__/\n",
    ".claude/settings.json": '{"spinnerTipsEnabled": false, "attribution": {"commit": "", "pr": ""}}\n',
}
TICKET = {
    "number": 7, "title": "Show the total on the receipt", "state": "open", "assignees": [],
    "html_url": "https://github.com/acme/bakery/issues/7",
    "labels": [{"name": "status:ready-for-dev"}, {"name": "estimate:1h"}],
    "body": """A customer adds up the prices by hand.

## Acceptance criteria
- **AC1**: the last line of the receipt is `Total` and the sum, with two decimals. *Prove:* a unit test.
- **AC2**: an empty order shows `Total  0.00`. *Prove:* a unit test.

## Out of scope
Taxes, discounts and currencies.
""",
}


def plain(screen):
    return re.sub(r"\x1b\[[0-9;:]*m", "", screen)


def gate(text):
    """The agent asks for the approval, and does not work."""
    return "approve" in text.lower() and not any(WAITING.match(line) for line in text.splitlines())


def cut(shots, cap=CAP):
    """[(time, screen)] -> [(time, screen)]: one entry for each new screen, with the waiting time cut."""
    out, now, before, start, stay = [], 0.0, None, 0.0, cap
    for at, screen in shots:
        same = [line.strip("● ") for line in plain(screen).splitlines() if line.strip() and not WAITING.match(line)]   # ● blinks
        if same == before: continue
        if out: now += min(at - start, stay)
        out.append((round(now, 2), screen)); before, start = same, at
        stay = GATE if gate(plain(screen)) else cap
    return cut(shots, cap * 0.9) if now + LAST > TOTAL and cap > 0.3 else out


def leaks(text, names):
    """What must not be in a frame: an e-mail, a token, a home folder, and the names of this machine and of its user."""
    text += "\n" + re.sub(r"\s*\n\s*", "", text)   # the terminal cuts a long word in two lines
    found = re.findall(r"[\w.+-]+@[\w-]+\.\w+|(?:sk-|gh[a-z]_|github_pat_)\w+|/(?:home|Users|media|mnt)/\S+", text)
    return found + [n for n in names if n and re.search(rf"\b{re.escape(n)}\b", text, re.I)]


def sh(*cmd, **kw):
    return subprocess.run(cmd, check=True, text=True, capture_output=True, **kw).stdout


def setup():
    shop, home = WORK / "bakery", WORK / "home"
    for d in (shop / ".claude", shop / "docs/specs", home, WORK / "bin", WORK / "pipeline"): d.mkdir(parents=True)
    # A copy: a link to the clone would show its path on the screen
    subprocess.run(f'git -C "{REPO}" archive HEAD | tar -x -C "{WORK}/pipeline"', shell=True, check=True)
    shutil.copy(WORK / "pipeline/skills/dev-ticket/scripts/fake-gh.py", WORK / "bin/gh")
    (WORK / "bin/gh").chmod(0o755)
    (WORK / "gh.json").write_text(json.dumps({"me": "dev", "assoc": "OWNER", "cwd": "acme/bakery", "comments": [], "pulls": {},
                                              "issues": {"acme/bakery#7": TICKET}}))
    for name, text in FILES.items(): (shop / name).write_text(text)
    # The real python3 first: the one of a version manager needs the real home folder
    path = [WORK / "bin", os.path.dirname(os.path.realpath(sys.executable)), os.path.dirname(shutil.which("claude")), os.path.dirname(shutil.which("tmux")), "/usr/local/bin:/usr/bin:/bin"]
    env = {"HOME": home, "PATH": ":".join(map(str, path)), "TERM": "xterm-256color", "COLORTERM": "truecolor", "LANG": "C.UTF-8",
           "GH_STATE": WORK / "gh.json", "GH_CALLS": WORK / "gh.calls", "PIPELINE_CONFIG": "/dev/null",
           "CLAUDE_CONFIG_DIR": config(), "CLAUDE_CODE_SKIP_PROMPT_HISTORY": 1, "CLAUDE_CODE_ENABLE_PROMPT_SUGGESTION": "false",
           "IS_DEMO": 1, "DISABLE_AUTOUPDATER": 1}
    env |= {k: os.environ[k] for k in ("ANTHROPIC_API_KEY", "TMUX_TMPDIR") if k in os.environ}
    env = {k: str(v) for k, v in env.items()}
    sh(str(WORK / "pipeline/install.sh"), env={**env, "CLAUDE_HOME": str(shop / ".claude")})
    git = lambda *a: sh("git", "-c", "user.name=dev", "-c", "user.email=dev@example.com", *a, cwd=shop, env=env)
    git("init", "-qb", "main"); git("add", "."); git("commit", "-qm", "feat: print the receipt")
    git("config", "user.name", "dev"); git("config", "user.email", "dev@example.com")
    git("init", "-q", "--bare", "../origin.git"); git("remote", "add", "origin", "../origin.git"); git("push", "-qu", "origin", "main"); git("remote", "set-head", "origin", "main")
    return shop, env


def config():
    return Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude")


def tmux(*args, **kw):
    return sh("tmux", "-L", "demo", *args, **kw)


def no_tips(lines):
    """A tip starts with "Tip:" and ends at the next empty line. It can show data of the account."""
    tip = False
    for line in lines:
        tip = bool(plain(line).strip()) and (tip or bool(re.match(r"^\W*Tip: ", plain(line))))
        yield "" if tip else line


def screen(hide=()):
    """The screen with its colors, with no line of `hide` and no status bar: the input box ends at the last horizontal line."""
    lines = tmux("capture-pane", "-ep", "-t", "demo").replace("\xa0", " ").splitlines()   # agg draws a mark for this space
    lines = ["" if plain(line).strip() in hide or plain(line).endswith("/buddy") else line for line in no_tips(lines)]
    end = max((i for i, line in enumerate(lines) if re.match("─{20}", plain(line))), default=len(lines) - 1)
    return "\n".join(lines[: end + 1])


def clean(before):
    """Takes out of the real Claude Code folder what the run wrote, and puts back the backups that Claude Code deleted for its own."""
    backups = config() / "backups"
    for name, data in before.items():
        if not (f := backups / name).exists():
            f.touch(mode=0o600); f.write_bytes(data)
    for f in backups.glob(".claude.json.backup.*"):
        try: text = f.read_text()
        except FileNotFoundError: continue   # another session deleted it
        if f.name not in before and (str(WORK) in text or '"projects"' not in text): f.unlink(missing_ok=True)


def record():
    shop, env = setup()
    shots = []

    def watch(done, limit):
        """Reads the screen until done(text) is true, and for one second more."""
        stop, found = time.time() + limit, None
        while time.time() < stop:
            s = screen(start); shots.append((time.time(), s))
            found = (found or time.time()) if done(plain(s)) else None
            if found and time.time() - found > 1: return
            time.sleep(0.1)
        sys.exit("no answer in time:\n" + plain(s))

    def say(text):
        for c in text: tmux("send-keys", "-t", "demo", "-l", c); time.sleep(0.09); shots.append((time.time(), screen(start)))
        time.sleep(0.6); tmux("send-keys", "-t", "demo", "Enter")

    # Asked before the first run in a folder: the theme, the security notes and the trust in WORK/bakery
    first = {"Choose the text style": "Enter", "Press Enter to continue": "Enter", "❯ Yes, I trust": "Enter", "Trust this folder?": "Down"}
    tmux("-f", "/dev/null", "new-session", "-d", "-s", "demo", "-x", str(COLS), "-y", str(ROWS), "-c", str(shop),
         "env", "TERM=xterm-256color", "claude", "--setting-sources", "project", "--strict-mcp-config",
         "--model", "sonnet", "--effort", "low", "--allowedTools", "Bash", "Read", "Write", "Edit", "Skill", "Glob", "Grep", env=env)   # env, and not arguments: `ps` shows the arguments
    for _ in range(60):
        time.sleep(1)
        text = plain(tmux("capture-pane", "-p", "-t", "demo"))
        if key := next((k for t, k in first.items() if t in text), None): tmux("send-keys", "-t", "demo", key)
        elif re.search(r"^❯", text, re.M): break
    else: sys.exit("Claude Code did not start:\n" + text)
    time.sleep(2)
    start = {t for line in plain(screen()).splitlines() if (t := line.strip()) and t[0] not in "─❯"}
    shots.append((time.time(), screen(start)))
    say("work on #7")
    watch(gate, 75)
    time.sleep(GATE)
    say("approved")
    saved = lambda: json.loads((WORK / "gh.json").read_text() or "{}").get("comments")
    watch(lambda t: "Skill(plan-ticket)" in t and saved(), 75)
    return cut(shots)


def main(agg, gif):
    mine = config() / ".claude.json"
    new = not mine.exists()
    backups = {f.name: f.read_bytes() for f in (config() / "backups").glob(".claude.json.backup.*")}
    try: WORK.mkdir(mode=0o700)
    except FileExistsError: sys.exit(f"{WORK} exists: another recording runs, or remove it first")
    signal.signal(signal.SIGTERM, lambda *_: sys.exit("stopped"))   # so that `finally` runs
    try: frames = record()
    finally:
        subprocess.run(["tmux", "-L", "demo", "kill-server"], capture_output=True)
        if new: mine.unlink(missing_ok=True)
        clean(backups)
    text = "\n".join(plain(s) for _, s in frames)
    if bad := leaks(text, [os.environ.get("USER"), os.uname().nodename]): sys.exit(f"private data on the screen: {sorted(set(bad))}")
    if frames[-1][0] + LAST > 30: sys.exit("more than 30 seconds: record it again")
    cast = WORK / "demo.cast"
    rows = max(s.count("\n") for _, s in frames) + 1
    with open(cast, "w") as f:
        print(json.dumps({"version": 2, "width": COLS, "height": rows}), file=f)
        for at, s in frames: print(json.dumps([at, "o", "\x1b[?25l\x1b[H\x1b[2J" + s.replace("\n", "\r\n") + "\x1b[0m"]), file=f)
    subprocess.run([agg, "-q", "--font-size", "26", "--theme", "asciinema", "--idle-time-limit", "60",
                    "--last-frame-duration", str(LAST), str(cast), gif], check=True)
    print(f"{gif}: {len(frames)} screens, {frames[-1][0] + LAST:.0f} seconds, {os.path.getsize(gif) // 1024} KB. The run is in {WORK}")


if __name__ == "__main__":
    if len(sys.argv) != 3: sys.exit(__doc__)
    main(*sys.argv[1:])
