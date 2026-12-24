#!/usr/bin/env python3
"""Fake Jira Cloud for tracker.test.sh: python3 fake-jira.py <state.json> <calls> <port file>. The test uses the real curl.

It has the issue X-1. "flow" in the state lists the transitions of each status. Two comments for each page.
"deny": ["<regex>", <HTTP code>] refuses a call ("METHOD path"). "lost": "<regex>" does the call and closes the connection.
"""
import json, re, sys
from http.server import BaseHTTPRequestHandler, HTTPServer

STATE, CALLS, PORT = sys.argv[1:4]


class Jira(BaseHTTPRequestHandler):
    def log_message(self, *a): pass

    def reply(self, code, body=None):
        self.send_response(code); self.end_headers()
        if body is not None: self.wfile.write(json.dumps(body).encode())

    def handle_call(self):
        n = int(self.headers.get("Content-Length") or 0)
        data = json.loads(self.rfile.read(n)) if n else None
        method, (path, _, qs) = self.command, self.path.partition("?")
        with open(CALLS, "a") as f: f.write(f"{method} {self.path} {json.dumps(data, ensure_ascii=False) if data else ''}\n")
        s = json.load(open(STATE)); fields = s["fields"]; code, out = 200, None
        if s.get("deny") and re.search(s["deny"][0], f"{method} {path}"): return self.reply(s["deny"][1], {"errorMessages": ["denied by the test"]})
        base = "/rest/api/2/issue/X-1"
        if path == "/rest/api/2/myself": out = {"accountId": "me-1"}
        elif path == base and method == "GET": out = {"key": "X-1", "fields": fields}
        elif path == base and method == "PUT": fields.update(data["fields"]); code = 204
        elif path == base + "/assignee": fields["assignee"] = {"accountId": data["accountId"], "displayName": "Me"}; code = 204
        elif path == base + "/transitions" and method == "GET":
            out = {"transitions": [{"id": t, "to": {"name": t}} for t in s["flow"].get(fields["status"]["name"], [])]}
        elif path == base + "/transitions": fields["status"] = {"name": data["transition"]["id"]}; code = 204
        elif path == base + "/remotelink": s["links"][data["globalId"]] = data["object"]; code, out = 201, {"id": 1}
        elif path == base + "/comment" and method == "GET":
            at = int((re.search(r"startAt=(\d+)", qs) or [0, 0])[1])
            out = {"total": len(s["comments"]), "startAt": at, "comments": s["comments"][at:at + 2]}
        elif path == base + "/comment":
            out = {"id": str(900 + len(s["comments"])), "body": data["body"], "author": {"displayName": "Me", "accountId": "me-1", "accountType": "atlassian"}, "created": "2026-01-01", "updated": "2026-01-01"}
            s["comments"].append(out); code = 201
        elif m := re.fullmatch(base + r"/comment/(\d+)", path):
            out = next(c for c in s["comments"] if c["id"] == m[1]); out["body"] = data["body"]
        else: return self.reply(404, {"errorMessages": ["not found"]})
        json.dump(s, open(STATE, "w"))
        if s.get("lost") and re.search(s["lost"], f"{method} {path}"): return self.connection.close()
        self.reply(code, out)

    do_GET = do_POST = do_PUT = handle_call


server = HTTPServer(("127.0.0.1", 0), Jira)
with open(PORT, "w") as f: f.write(str(server.server_port))
server.serve_forever()
