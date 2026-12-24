#!/usr/bin/env python3
"""Fake "gh api" for tracker.test.sh: a small GitHub in the JSON file $GH_STATE. Each call goes to $GH_CALLS.

Two comments for each page. --paginate prints one array for each page, as older versions of gh do.
GH_DENY="<regex>=<HTTP code>": refuses a call ("METHOD path"). GH_LOST="<regex>": does the call and loses the answer.
GH_NO_LOGIN=1: exit 4.
"""
import json, os, re, sys, urllib.parse as u

args, method, path, paginate, query, data = sys.argv[1:], None, None, False, None, None
if os.environ.get("GH_NO_LOGIN"):
    print("To get started with GitHub CLI, please run:  gh auth login", file=sys.stderr)
    sys.exit(4)
assert args.pop(0) == "api", "only gh api"
while args:
    a = args.pop(0)
    if a == "-X": method = args.pop(0)
    elif a == "--paginate": paginate = True
    elif a == "--input": data = json.load(open(args.pop(0)))
    elif a.startswith("-"): sys.exit("fake gh: unknown option " + a)
    else: path = a
method = method or "GET"
with open(os.environ["GH_CALLS"], "a") as f: f.write(f"{method} {path} {json.dumps(data) if data else ''}\n")
state = json.load(open(os.environ["GH_STATE"]))


def fail(code, message):
    print(json.dumps({"message": message, "status": str(code)}))
    print(f"gh: {message} (HTTP {code})", file=sys.stderr)
    sys.exit(1)


deny = os.environ.get("GH_DENY")
if deny and re.search(deny.rsplit("=", 1)[0], f"{method} {path}"): fail(int(deny.rsplit("=", 1)[1]), "denied by the test")
if "{owner}" in path:
    if not state.get("cwd"): sys.exit("failed to run git: fatal: not a git repository")
    path = path.replace("{owner}/{repo}", state["cwd"])
route, _, qs = path.partition("?")
page = int(u.parse_qs(qs).get("page", ["1"])[0])
me = state["me"]
if route == "user": out = {"login": me}
elif m := re.fullmatch(r"repos/([^/]+/[^/]+)", route): out = {"full_name": m[1]}
elif m := re.fullmatch(r"repos/([^/]+/[^/]+)/pulls/(\d+)", route):
    out = state["pulls"].get(f"{m[1]}/{m[2]}") or fail(404, "Not Found")
    if method == "PATCH": out.update(data)
elif m := re.fullmatch(r"repos/([^/]+/[^/]+)/issues/comments/(\d+)", route):
    out = next((c for c in state["comments"] if c["id"] == int(m[2])), None) or fail(404, "Not Found")
    out["body"] = data["body"]
elif m := re.fullmatch(r"repos/([^/]+/[^/]+)/issues/(\d+)(?:/(\w+)(?:/(.+))?)?", route):
    issue = state["issues"].get(f"{m[1]}#{m[2]}") or fail(404, "Not Found")
    names = [l["name"] for l in issue["labels"]]
    if m[3] is None:
        if method == "PATCH": issue.update(data)
        out = issue
    elif m[3] == "comments" and method == "POST":
        out = {"id": 100 + len(state["comments"]), "body": data["body"], "user": {"login": me}, "author_association": state["assoc"],
               "created_at": "2026-01-01T00:00:00Z", "updated_at": "2026-01-01T00:00:00Z", "html_url": "https://github.com/c"}
        state["comments"].append(out)
    elif m[3] == "comments":
        pages = [state["comments"][i:i + 2] for i in range(0, len(state["comments"]), 2)] or [[]]
        print("".join(json.dumps(p) for p in (pages if paginate else pages[page - 1:page]))); sys.exit()
    elif m[3] == "labels" and method == "POST":
        issue["labels"] += [{"name": n} for n in data["labels"] if n not in names]; out = issue["labels"]
    elif m[3] == "labels" and method == "DELETE":
        name = u.unquote(m[4])
        if name not in names: fail(404, "Label does not exist")
        issue["labels"] = [l for l in issue["labels"] if l["name"] != name]; out = issue["labels"]
    elif m[3] == "assignees":
        if not state.get("unassignable"):
            issue["assignees"] += [{"login": n} for n in data["assignees"] if n not in [a["login"] for a in issue["assignees"]]]
        out = issue
    else: fail(404, "Not Found")
else: fail(404, "Not Found")
json.dump(state, open(os.environ["GH_STATE"], "w"))
lost = os.environ.get("GH_LOST")
if lost and re.search(lost, f"{method} {path}"): sys.exit("error connecting to api.github.com")
print(json.dumps(out))
