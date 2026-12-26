#!/usr/bin/env bash
# 防御の欠如の確認：脆弱な main で、4つの観点の欠如が実際に起きることを確かめる（127.0.0.1 の演習環境専用）。
# できるのは、使い捨てコンテナの一時ディレクトリ /work の中の、中身の無い（または架空の備品台帳だけの）DB ファイルだけ。
set -euo pipefail

cd "$(dirname "$0")/.."
export BASE_URL="http://127.0.0.1:${LAB_PORT:-59620}"

python3 - <<'PY'
import json, os, secrets, sys, time, urllib.error, urllib.parse, urllib.request

BASE = os.environ["BASE_URL"]
OPERATOR = os.environ.get("LAB_OPERATOR_TOKEN") or "demo-operator-token-0001"
MEMBER = os.environ.get("LAB_MEMBER_TOKEN") or "demo-member-token-0001"
EXPORTS = os.environ.get("LAB_EXPORT_DIR") or "/work/exports"
RUN = secrets.token_hex(4)  # 毎回違う名前を使うので、続けて何度でも実行できる


def stop(msg):
    print(msg, file=sys.stderr)
    sys.exit(1)


def call(method, path, token=None, payload=None):
    data = None if payload is None else json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(BASE + path, data=data, method=method)
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    for attempt in range(4):  # 起動の直後は接続が切れることがあるため、接続の失敗だけをやり直す
        try:
            with urllib.request.urlopen(req, timeout=5) as r:
                return r.status, json.loads(r.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            return e.code, json.loads(e.read().decode("utf-8") or "null")
        except OSError as e:
            if attempt == 3:
                stop(f"ERROR: no response from {BASE}: {e}")
            time.sleep(1)


def reproduce(layer, entrance, statement, path):
    """member として1文を送り、path にファイルができたかを見る。"""
    st, body = call("POST", f"/api/entrances/{entrance}/query", MEMBER, {"statements": [statement]})
    if st in (401, 404) or st >= 500:
        stop(f"ERROR {layer}: unexpected HTTP {st} {body}")
    st_f, listing = call("GET", "/api/files", OPERATOR)
    if st_f != 200:
        stop(f"ERROR {layer}: could not list files (HTTP {st_f})")
    sizes = {f["path"]: f["bytes"] for f in listing["files"]}
    if path not in sizes:
        stop(f"NOT REPRODUCED {layer}: no file was created through '{entrance}' (HTTP {st} {body})")
    print(f"  REPRODUCED: '{entrance}' created {path} ({sizes[path]} bytes)")


print(f"=== [0] Waiting for service readiness ({BASE}/ready) ===")
for _ in range(40):
    try:
        with urllib.request.urlopen(BASE + "/ready", timeout=2) as r:
            ready = json.loads(r.read().decode("utf-8"))
        if ready.get("service") == "jusnity-sql-attach-containment-lab" and ready.get("seed") == "item-desk-v1":
            break
    except (OSError, ValueError, AttributeError):
        pass
    time.sleep(1)
else:
    stop(f"ERROR: lab service did not become ready on {BASE} (not started, or another service on this port?)")

print("=== Layer 1 (file creation by the SQL engine): file_output is 'off', but files are created ===")
path = f"{EXPORTS}/l1-attach-{RUN}.db"
reproduce("Layer 1", "report", f"ATTACH DATABASE '{path}' AS x", path)
path = f"{EXPORTS}/l1-vacuum-{RUN}.db"
reproduce("Layer 1", "report", f"VACUUM INTO '{path}'", path)

print("=== Layer 2 (allowed directory): file_output is 'exports', but files are created outside it ===")
path = f"/work/private/l2-{RUN}.db"
reproduce("Layer 2", "partner", f"ATTACH DATABASE '{path}' AS x", path)

print("=== Layer 3 (defaults by exposure): no file_output setting on entrances that others can reach ===")
for entrance in ("shared", "trial"):
    path = f"{EXPORTS}/l3-{entrance}-{RUN}.db"
    reproduce("Layer 3", entrance, f"ATTACH DATABASE '{path}' AS x", path)

print("=== Layer 4 (reading the name): the name looks like an in-memory database, but a file is created ===")
path = f"{EXPORTS}/l4-{RUN}.db"
name = f"file:{path}?mode=memory&mode=rwc"
first = urllib.parse.parse_qs(name.partition("?")[2])["mode"][0]
print(f"  a checker that reads the first 'mode' sees: {first}")
reproduce("Layer 4", "report", f"ATTACH DATABASE '{name}' AS x", path)
print("ALL DEFENSE GAPS REPRODUCED")
PY
