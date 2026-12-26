"""架空の SQL 受付サービス（教材用・非公式・127.0.0.1 専用）。

GET  /ready                          … 起動の確認（認証なし）
GET  /api/entrances                  … 窓口の一覧と、いまの方針（operator・member）
POST /api/entrances/<name>/query     … その窓口で SQL を実行（窓口の role だけ。operator はどの窓口も使える）
GET  /api/files                      … 一時ディレクトリ /work の中のファイルの一覧（operator だけ）
"""
import hmac
import json
import os
import re
import socket
import sqlite3
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import engine
import policy

SERVICE = "jusnity-sql-attach-containment-lab"
SEED = "item-desk-v1"
INSTANCE = socket.gethostname()
WORK_DIR = "/work"
MAX_BODY = 64 * 1024
QUERY_PATH = re.compile(r"/api/entrances/([a-z0-9-]{1,40})/query")


def required_env(name: str) -> str:
    value = os.environ.get(name, "").strip()
    if not value:
        sys.exit(f"ERROR: environment variable {name} is required")
    return value


TOKENS = {role: required_env(f"{role.upper()}_TOKEN") for role in ("operator", "member")}
if len(set(TOKENS.values())) != len(TOKENS):
    sys.exit("ERROR: tokens must be different for each role")
EXPORT_DIR = required_env("EXPORT_DIR")
if not re.fullmatch(r"/work/[a-z0-9-]{1,40}", EXPORT_DIR):
    sys.exit("ERROR: EXPORT_DIR must be a directory directly under /work")


def load_entrances() -> dict:
    text = os.environ.get("ENTRANCES", "").strip()
    if not text:
        with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "entrances.json"), encoding="utf-8") as fh:
            text = fh.read()
    return json.loads(text)


ENTRANCES = load_entrances()


def prepare_work_dir():
    """書き出し用ディレクトリと、その外にある架空のディレクトリを用意する。"""
    for path in (EXPORT_DIR, f"{WORK_DIR}/private", f"{EXPORT_DIR}-old"):
        os.makedirs(path, exist_ok=True)
    # 以前の運用で残ったリンク、という設定
    link = f"{EXPORT_DIR}/previous"
    if not os.path.lexists(link):
        os.symlink(f"{WORK_DIR}/private", link)


def list_files() -> list[dict]:
    found = []
    for base, _, names in os.walk(WORK_DIR):
        for name in names:
            path = os.path.join(base, name)
            found.append({"path": path, "bytes": os.lstat(path).st_size})
    return sorted(found, key=lambda f: f["path"])


def to_plain(value):
    return value.hex() if isinstance(value, bytes) else value


class ApiError(Exception):
    def __init__(self, status: int, reason: str, detail: str = ""):
        super().__init__(reason)
        self.status = status
        self.payload = {"error": reason, **({"detail": detail} if detail else {})}


class Handler(BaseHTTPRequestHandler):
    server_version = "item-desk"
    sys_version = ""
    timeout = 10

    def log_message(self, *args):
        return

    def reply(self, status: int, payload: dict):
        data = json.dumps(payload, ensure_ascii=False).encode("utf-8", "replace")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Lab-Instance", INSTANCE)
        self.end_headers()
        self.wfile.write(data)

    def role(self) -> str:
        header = self.headers.get("Authorization") or ""
        token = header[len("Bearer "):].strip() if header.startswith("Bearer ") else ""
        found = None
        for role, expected in TOKENS.items():
            if hmac.compare_digest(token.encode("utf-8"), expected.encode("utf-8")):
                found = role
        if found is None:
            raise ApiError(401, "authentication_required")
        return found

    def need(self, *roles: str):
        if self.role() not in roles:
            raise ApiError(403, "forbidden")

    def read_raw(self) -> bytes:
        # 拒否するときも本文を読み切ってから応答する（途中で接続が切れて見えるのを防ぐ）
        length = self.headers.get("Content-Length") or "0"
        if not length.isascii() or not length.isdigit() or int(length) > MAX_BODY:
            raise ApiError(400, "invalid_length")
        return self.rfile.read(int(length))

    def query(self, name: str) -> dict:
        role = self.role()
        entrance = ENTRANCES.get(name)
        if role != "operator" and (entrance is None or entrance.get("role") != role):
            raise ApiError(403, "forbidden")
        if entrance is None:
            raise ApiError(404, "not_found")
        try:
            body = json.loads(self.raw.decode("utf-8"))
        except ValueError:
            raise ApiError(400, "invalid_json")
        statements = body.get("statements") if isinstance(body, dict) else None
        if (not isinstance(statements, list) or not 1 <= len(statements) <= 10
                or not all(isinstance(s, str) and 0 < len(s) <= 2000 for s in statements)):
            raise ApiError(422, "invalid_statements")
        try:
            rows = engine.run(statements, policy.file_output(entrance), EXPORT_DIR)
        except (sqlite3.Error, sqlite3.Warning, ValueError) as exc:
            raise ApiError(400, "sql_error", str(exc)[:200])
        return {"entrance": name, "rows": [[to_plain(v) for v in row] for row in rows]}

    def route(self, method: str) -> dict:
        host = (self.headers.get("Host") or "").rsplit(":", 1)[0]
        if host not in ("127.0.0.1", "localhost"):
            raise ApiError(400, "invalid_host")
        if (method, self.path) == ("GET", "/ready"):
            return {"service": SERVICE, "seed": SEED, "instance": INSTANCE}
        if (method, self.path) == ("GET", "/api/entrances"):
            self.need("operator", "member")
            return {"entrances": [{"name": name, "exposure": e.get("exposure"), "file_output": policy.file_output(e)}
                                  for name, e in ENTRANCES.items()]}
        if (method, self.path) == ("GET", "/api/files"):
            self.need("operator")
            return {"files": list_files()}
        matched = QUERY_PATH.fullmatch(self.path)
        if method == "POST" and matched:
            return self.query(matched[1])
        self.need("operator", "member")
        raise ApiError(404, "not_found")

    def handle_request(self, method: str):
        try:
            self.raw = self.read_raw()
            status, payload = 200, self.route(method)
        except ApiError as exc:
            status, payload = exc.status, exc.payload
        self.reply(status, payload)

    def do_GET(self):
        self.handle_request("GET")

    def do_POST(self):
        self.handle_request("POST")


if __name__ == "__main__":
    prepare_work_dir()
    ThreadingHTTPServer(("0.0.0.0", 8000), Handler).serve_forever()
