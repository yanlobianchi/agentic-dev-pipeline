#!/usr/bin/env python3
"""Finds the decisions and lessons of a project: memory.py <ref> <word>...

Reads the documents of <ref> from git, not the working tree, builds a BM25 index in memory (SQLite FTS5), and prints the 3 best
documents: "<path> | <title>", then an extract. A result does not prove that the answer exists: open the document.
Exit: 0 results · 1 no result · 2 wrong use · 3 the search did not run. Each exit other than 0 has a message on stderr.
Why BM25, and the measurement: docs/adr/2026-12-30-bm25-memory-search.md.
"""
import re
import subprocess
import sys

SOURCES = ["docs/specs", "docs/lessons", "docs/adr", "docs/design.md"]


def stop(code, message):
    print("memory.py: " + message, file=sys.stderr)
    sys.exit(code)


def git(*args):
    r = subprocess.run(["git", *args], capture_output=True, encoding="utf-8", errors="replace")
    if r.returncode:
        raise RuntimeError(r.stderr.strip() or "git %s failed" % args[0])
    return r.stdout


def search(ref, words):
    import sqlite3
    # The words come from a ticket: only letters, digits and _ stay, each word in quotes, so none is an operator of FTS5
    query = " OR ".join('"%s"' % w for w in re.findall(r"\w+", " ".join(words)))
    if not query:
        stop(2, "no word with a letter or a digit")
    if ref.startswith("-"):
        raise RuntimeError("%s is not a ref" % ref)
    commit = git("rev-parse", "--verify", ref + "^{commit}").strip()
    db = sqlite3.connect(":memory:")
    db.execute("create virtual table doc using fts5(path unindexed, title, body, tokenize='porter unicode61')")
    for entry in git("ls-tree", "-rz", "--full-tree", commit, "--", *SOURCES).split("\0"):
        info, _, path = entry.partition("\t")
        if path.endswith(".md"):
            text = git("cat-file", "blob", info.split()[2])  # by hash: a path can have a character that the locale does not
            title = re.search(r"(?m)^# (.*)", text)
            # One row for each section, or for each lesson
            for part in re.split(r"(?m)^(?=## |- \*\*Lesson)", text):
                db.execute("insert into doc values (?, ?, ?)", (path, title[1].strip() if title else "", part))
    best = {}
    for path, title, extract in db.execute(
            "select path, title, snippet(doc, 2, '', '', '…', 24) from doc where doc match ? order by rank", (query,)):
        best.setdefault(path, "%s | %s\n  %s" % (path, title[:90], " ".join(extract.split())))
        if len(best) == 3:
            break
    return list(best.values())


if __name__ == "__main__":
    if len(sys.argv) < 3:
        stop(2, "usage: memory.py <ref> <word>...")
    try:
        found = search(sys.argv[1], sys.argv[2:])
        sys.stdout.reconfigure(encoding="utf-8")
    except Exception as e:  # any failure is exit 3: the exit 1 of Python would read as "no result"
        stop(3, "the search in %s did not run: %s" % (sys.argv[1], e))
    if not found:
        stop(1, "no result in %s of %s" % (", ".join(SOURCES), sys.argv[1]))
    print("\n".join(found))
