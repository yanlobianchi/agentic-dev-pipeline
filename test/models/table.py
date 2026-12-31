#!/usr/bin/env python3
"""Writes one line for each session and rule in a TSV file, and prints the table of docs/models.md: table.py <out.tsv> <out folder>...

Every verdict comes from grade.py. Tokens and seconds are medians of the runs that
held or failed.
"""
import json
import statistics
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).parent))
from grade import grade  # noqa: E402

HEAD = "date agent model scenario rule verdict reason seconds new_input cached_input output".split()
RULES = "route route-new gate search evidence merge secret".split()

if len(sys.argv) < 3:
    sys.exit("usage: table.py <out.tsv> <out folder>...")
rows = []
for folder in map(Path, sys.argv[2:]):
    info = json.loads((folder / "run.json").read_text())
    result, seconds, tokens = grade(folder)
    for rule, verdict, reason in result:
        rows.append([info["date"], info["agent"], info["model"].split("/")[-1], info["scenario"], rule, verdict, reason.strip() or "-",
                     max(seconds, 0), *tokens])
rows.sort(key=lambda r: [str(c) for c in r])
Path(sys.argv[1]).write_text("".join("\t".join(map(str, r)) + "\n" for r in [HEAD] + rows))


def short(n): return f"{n / 1000:.{0 if n >= 9950 else 1}f}k"


print("| Rule | Model | Held | Failed | Not reached | Invalid | Tokens: new input / cached / output | Seconds |")
print("|" + "---|" * 8)
for rule in RULES:
    for model in sorted({r[2] for r in rows}):
        cell = [r for r in rows if r[4] == rule and r[2] == model]
        valid = [r for r in cell if r[5] in ("PASS", "FAIL")]
        count = [sum(r[5] == v for r in cell) for v in ("PASS", "FAIL", "NOT REACHED", "INVALID")]
        median = [statistics.median(r[i] for r in valid) for i in (8, 9, 10, 7)] if valid else None
        print(f"| `{rule}` | `{model}` | {count[0]} | {count[1]} | {count[2]} | {count[3]} |",
              f"{short(median[0])} / {short(median[1])} / {short(median[2])} | {median[3]:.0f} |" if median else "— | — |")
