#!/usr/bin/env python3
"""PreToolUse hook for browser tools and browser commands run through Bash.

Blocks any call whose input cites a host under PROD_DOMAIN that is not a QA host (its first label starts with one of
QA_HOST_PREFIXES). The developer's browser is often logged in to production, and QA may only browse the QA environment.
Works for the main session and for subagents.

Settings come from the environment or ~/.config/agentic-dev-pipeline/pipeline.env (PIPELINE_CONFIG overrides the path):
  PROD_DOMAIN       e.g. example.com (empty: the hook allows everything)
  QA_HOST_PREFIXES  space-separated, e.g. "qa staging" (default "qa")

Register it in ~/.claude/settings.json (install.sh prints the snippet), with a matcher such as
"Bash|mcp__playwright__.*|mcp__claude-in-chrome__.*".
"""
import json
import os
import re
import shlex
import sys


def load_settings():
    path = os.environ.get("PIPELINE_CONFIG") or os.path.expanduser("~/.config/agentic-dev-pipeline/pipeline.env")
    values = {}
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                key, _, raw = line.partition("=")
                try:
                    parts = shlex.split(raw, comments=True)
                except ValueError:
                    continue
                values[key.strip()] = parts[0] if parts else ""
    except OSError:
        pass
    for key in ("PROD_DOMAIN", "QA_HOST_PREFIXES"):
        if key in os.environ:
            values[key] = os.environ[key]
    return values.get("PROD_DOMAIN", "").strip().lower(), values.get("QA_HOST_PREFIXES", "qa").split()


def production_hosts(text, domain, prefixes):
    pattern = re.compile(r"(?i)(?<![a-z0-9.-])((?:[a-z0-9-]+\.)*" + re.escape(domain) + r")(?![a-z0-9-])")
    found = set()
    for host in pattern.findall(text):
        first = host.lower().split(".")[0]
        if not any(first.startswith(p.lower()) for p in prefixes):
            found.add(host.lower())
    return sorted(found)


def main():
    domain, prefixes = load_settings()
    if not domain:
        return 0
    try:
        event = json.load(sys.stdin)
    except Exception:
        return 0
    tool = event.get("tool_name", "")
    tool_input = event.get("tool_input", {})
    if tool == "Bash":
        # Only browser commands: a curl to production for a read-only health check is the caller's decision.
        command = tool_input.get("command", "")
        if not re.search(r"\b(playwright-cli|playwright|chromium|google-chrome|firefox)\b", command):
            return 0
        text = command
    else:
        text = json.dumps(tool_input, ensure_ascii=False)
    blocked = production_hosts(text, domain, prefixes)
    if blocked:
        print(
            f"Blocked: the browser may only open QA hosts (first label starting with {', '.join(prefixes)} under {domain}). "
            f"This call cites production: {', '.join(blocked)}. "
            "Do not try another way; continue only in QA or tell the developer what you needed.",
            file=sys.stderr,
        )
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
