#!/usr/bin/env python3
"""Stands in for Google sign-in and Drive while the google_backup flow runs.

    python3 -I tools/e2e/fake_google.py 8932

The debug app sends its Google requests here when launched with `-fakeGoogle http://127.0.0.1:8932`;
the real host is the first part of the path. A request Google would refuse gets an error and is
listed in GET /_state. GET /_seed?n=8 adds old backups, /_expire drops the access tokens,
/_revoke drops the refresh tokens too.
"""
import base64
import datetime
import email
import hashlib
import json
import secrets
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlencode, urlsplit

SCOPE = "https://www.googleapis.com/auth/drive.appdata"
files, codes, access, refresh, log, problems = [], {}, set(), set(), [], []


def add_file(name, contents, when=None):
    when = when or datetime.datetime.now(datetime.timezone.utc)
    files.append({
        "id": secrets.token_urlsafe(24), "name": name, "contents": contents,
        "createdTime": when.strftime("%Y-%m-%dT%H:%M:%S.") + f"{when.microsecond // 1000:03d}Z"})


class Google(BaseHTTPRequestHandler):
    def reply(self, status, body=b"", kind="application/json", headers=()):
        if not isinstance(body, bytes):
            body = json.dumps(body).encode()
        self.send_response(status)
        for name, value in (("Content-Type", kind), ("Content-Length", str(len(body))), *headers):
            self.send_header(name, value)
        self.end_headers()
        self.wfile.write(body)

    def refuse(self, status, reason):
        problems.append(f"{status} {self.command} {urlsplit(self.path).path}: {reason}")
        self.reply(status, {"error": reason})

    def handle_request(self):
        address = urlsplit(self.path)
        path, query = address.path, {k: v[0] for k, v in parse_qs(address.query).items()}
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        if not path.startswith("/_"):
            log.append(f"{self.command} {path}")
        if path == "/accounts.google.com/o/oauth2/v2/auth":
            self.authorize(query)
        elif path == "/oauth2.googleapis.com/token":
            self.token({k: v[0] for k, v in parse_qs(body.decode()).items()})
        elif path.startswith("/www.googleapis.com/"):
            self.drive(path.removeprefix("/www.googleapis.com"), query, body)
        elif path == "/_state":
            newest = sorted(files, key=lambda f: f["createdTime"], reverse=True)
            self.reply(200, {"files": [f["name"] for f in newest], "log": log, "problems": problems})
        elif path == "/_seed":
            for days in range(int(query["n"]), 0, -1):
                when = datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(days=30 * days)
                add_file(f"old-{days}.cacao", b"old", when)
            self.reply(200)
        elif path in ("/_expire", "/_revoke"):
            access.clear()
            if path == "/_revoke":
                refresh.clear()
            self.reply(200)
        else:
            self.refuse(404, "unknown address")

    do_GET = do_POST = do_DELETE = handle_request

    def authorize(self, query):
        client = query.get("client_id", "")
        scheme = "com.googleusercontent.apps." + client.removesuffix(".apps.googleusercontent.com")
        wanted = {
            "response_type": "code", "scope": SCOPE, "code_challenge_method": "S256",
            "redirect_uri": f"{scheme}:/oauth2redirect"}
        wrong = {k: query.get(k) for k, v in wanted.items() if query.get(k) != v}
        if wrong or not client.endswith(".apps.googleusercontent.com") or len(query.get("code_challenge", "")) != 43:
            return self.refuse(400, f"bad sign-in request {wrong or query}")
        code = "4/0A" + secrets.token_urlsafe(24)
        codes[code] = (query["code_challenge"], query["redirect_uri"], client)
        back = urlencode({"state": query.get("state", ""), "code": code, "scope": SCOPE})
        self.reply(302, headers=[("Location", f"{query['redirect_uri']}?{back}")])

    def token(self, form):
        if form.get("grant_type") == "authorization_code":
            challenge, redirect, client = codes.pop(form.get("code"), (None, None, None))
            digest = hashlib.sha256(form.get("code_verifier", "").encode()).digest()
            if (base64.urlsafe_b64encode(digest).decode().rstrip("="), form.get("redirect_uri"),
                    form.get("client_id")) != (challenge, redirect, client):
                return self.refuse(400, "invalid_grant: code, verifier, redirect or client does not match")
            grant = {"refresh_token": "1//0" + secrets.token_urlsafe(24)}
            refresh.add(grant["refresh_token"])
        elif form.get("refresh_token") in refresh:
            grant = {}
        else:
            return self.reply(400, {"error": "invalid_grant"})
        grant |= {"access_token": "ya29." + secrets.token_urlsafe(48), "expires_in": 3599,
                  "scope": SCOPE, "token_type": "Bearer"}
        access.add(grant["access_token"])
        self.reply(200, grant)

    def drive(self, path, query, body):
        if self.headers.get("Authorization", "").removeprefix("Bearer ") not in access:
            return self.reply(401, {"error": {"code": 401, "status": "UNAUTHENTICATED"}})
        if self.command == "POST" and path == "/upload/drive/v3/files":
            kind = self.headers["Content-Type"].encode()
            message = email.message_from_bytes(b"Content-Type: " + kind + b"\r\n\r\n" + body)
            parts = message.get_payload() if message.is_multipart() else []
            if len(parts) != 2 or query.get("uploadType") != "multipart":
                return self.refuse(400, "the upload is not a two-part multipart body")
            about = json.loads(parts[0].get_payload(decode=True))
            if about.get("parents") != ["appDataFolder"]:
                return self.refuse(403, "outside appDataFolder")
            start = body.index(b"\r\n\r\n", body.index(b"octet-stream")) + 4
            add_file(about["name"], body[start:body.rindex(b"\r\n--")])
            return self.reply(200, {"id": files[-1]["id"], "name": about["name"]})
        if self.command == "GET" and path == "/drive/v3/files":
            if query.get("spaces") != "appDataFolder":
                return self.refuse(403, "the list is not limited to appDataFolder")
            newest = sorted(files, key=lambda f: f["createdTime"], reverse=query.get("orderBy") == "createdTime desc")
            fields = [{k: f[k] for k in ("id", "name", "createdTime")} for f in newest]
            return self.reply(200, {"files": fields[: int(query.get("pageSize", 100))]})
        match = next((f for f in files if path == f"/drive/v3/files/{f['id']}"), None)
        if match is None:
            return self.refuse(404, "no such file")
        if self.command == "DELETE":
            files.remove(match)
            return self.reply(204)
        if query.get("alt") != "media":
            return self.refuse(400, "download without alt=media")
        self.reply(200, match["contents"], "application/octet-stream")


ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Google).serve_forever()
