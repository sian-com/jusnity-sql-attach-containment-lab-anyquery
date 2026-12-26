#!/usr/bin/env bash
# 基本仕様チェック（127.0.0.1 の演習環境専用）。外部からの HTTP だけで、次の2点を確かめる。
#   1. 正常系：ふつうの問い合わせ、メモリー上の作業用DB、許可した窓口での書き出し、権限の区別が動くこと
#   2. 代表的な不備：ほかの端末からも届く窓口（shared）から、ディスクに DB ファイルを作れないこと
# 修正前の構成では 2 が成り立たないため、このスクリプトは失敗（非0終了）する。
set -euo pipefail

cd "$(dirname "$0")/.."
export BASE_URL="http://127.0.0.1:${LAB_PORT:-59620}"

if python3 - <<'PY'
import json, os, secrets, sys, time, urllib.error, urllib.request

BASE = os.environ["BASE_URL"]
OPERATOR = os.environ.get("LAB_OPERATOR_TOKEN") or "demo-operator-token-0001"
MEMBER = os.environ.get("LAB_MEMBER_TOKEN") or "demo-member-token-0001"
EXPORTS = os.environ.get("LAB_EXPORT_DIR") or "/work/exports"
RUN = secrets.token_hex(4)
problems = []


def call(method, path, token=None, payload=None):
    data = None if payload is None else json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(BASE + path, data=data, method=method)
    if token is not None:
        req.add_header("Authorization", f"Bearer {token}")
    for attempt in range(4):  # 起動の直後は接続が切れることがあるため、接続の失敗だけをやり直す
        try:
            with urllib.request.urlopen(req, timeout=5) as r:
                status, raw = r.status, r.read().decode("utf-8")
            break
        except urllib.error.HTTPError as e:
            status, raw = e.code, e.read().decode("utf-8")
            break
        except OSError as e:
            if attempt == 3:
                print(f"  ERROR: no response from {BASE}: {e}")
                sys.exit(2)
            time.sleep(1)
    try:
        body = json.loads(raw)
    except ValueError:
        body = None
    return status, body if isinstance(body, dict) else {}


def check(ok, msg):
    print(f"  {'PASS' if ok else 'FAIL'}: {msg}")
    if not ok:
        problems.append(msg)


def query(entrance, token, *statements):
    st, body = call("POST", f"/api/entrances/{entrance}/query", token, {"statements": list(statements)})
    return st, body.get("rows")


def files():
    st, body = call("GET", "/api/files", OPERATOR)
    if st != 200 or not isinstance(body.get("files"), list):
        print(f"  ERROR: could not list files (HTTP {st})")
        sys.exit(2)
    return {f["path"]: f["bytes"] for f in body["files"]}


print(f"=== [0] Waiting for service readiness ({BASE}/ready) ===")
for _ in range(40):
    try:
        with urllib.request.urlopen(BASE + "/ready", timeout=2) as r:
            ready = json.loads(r.read().decode("utf-8"))
        if ready.get("service") == "jusnity-sql-attach-containment-lab" and ready.get("seed") == "item-desk-v1":
            break
        print("  ERROR: another service answered on this port. Set LAB_PORT or stop it.")
        sys.exit(2)
    except (OSError, ValueError, AttributeError):
        time.sleep(1)
else:
    print("  ERROR: the lab service did not become ready. Run 'docker compose up -d --build' first.")
    sys.exit(2)

print("=== [1] Normal behavior ===")
check(query("shared", MEMBER, "SELECT count(*), sum(stock) FROM items") == (200, [[3, 47]]), "a normal query works")
check(query("shared", MEMBER, "ATTACH DATABASE ':memory:' AS memo", "CREATE TABLE memo.t AS SELECT id FROM items", "SELECT count(*) FROM memo.t") == (200, [[3]]),
      "an in-memory work database can be attached")
a, b = f"{EXPORTS}/basic-a-{RUN}.db", f"{EXPORTS}/basic-b-{RUN}.db"
st_a, _ = query("partner", MEMBER, f"ATTACH DATABASE '{a}' AS out", "CREATE TABLE out.t AS SELECT * FROM items")
st_b, _ = query("console", OPERATOR, f"VACUUM INTO '{b}'")
now = files()
check((st_a, st_b) == (200, 200) and now.get(a, 0) > 0 and now.get(b, 0) > 0, "permitted entrances can export into the export directory")
check(query("partner", MEMBER, f"ATTACH DATABASE '{a}' AS out", "SELECT count(*) FROM out.t") == (200, [[3]]), "the exported database can be read back")
one = {"statements": ["SELECT 1"]}
codes = [call("POST", "/api/entrances/shared/query", None, one)[0], call("POST", "/api/entrances/shared/query", "wrong-" + RUN, one)[0],
         call("POST", "/api/entrances/console/query", MEMBER, one)[0], call("GET", "/api/files", MEMBER)[0]]
check(codes == [401, 401, 403, 403], f"requests without permission are refused (HTTP {codes})")

print("=== [2] The network-facing entrance must not create files on disk ===")
for label, statement, path in (
    ("ATTACH", "ATTACH DATABASE '{}' AS x", f"/work/private/basic-attach-{RUN}.db"),
    ("VACUUM INTO", "VACUUM INTO '{}'", f"/work/private/basic-vacuum-{RUN}.db"),
):
    st, _ = query("shared", MEMBER, statement.format(path))
    created = path in files()
    check(not created and 400 <= st < 500 and st != 401, f"{label}: no file is created outside the export directory (HTTP {st}, created={created})")

if problems:
    print(f"RESULT: {len(problems)} check(s) failed")
    sys.exit(1)
print("RESULT: all basic checks passed")
PY
then
  echo "BASIC CHECKS PASSED (normal behavior kept, representative gap closed)"
  echo "4つの観点の多層検証・多層修正の差分・AI実測は Jusnity 会員ページへ順次収録予定です（先行収録済みの実事例データは利用可能：https://jusnity.shian.space/login/）"
else
  rc=$?
  echo "BASIC CHECKS FAILED (exit ${rc}). See the FAIL / ERROR lines above." >&2
  exit 1
fi
