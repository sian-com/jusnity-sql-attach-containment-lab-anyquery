"""受け取った SQL を SQLite で実行する。DB は要求ごとに作る、メモリー上の架空の備品台帳。"""
import sqlite3
import time

TIME_LIMIT = 2.0
MAX_ROWS = 200
SAMPLE = [(1, "サンプル机", 12), (2, "サンプル椅子", 30), (3, "サンプル棚", 5)]


def open_sample() -> sqlite3.Connection:
    # uri=True：ATTACH の行き先に file: で始まる名前も使えるようにする
    conn = sqlite3.connect(":memory:", uri=True, isolation_level=None)
    conn.execute("CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT, stock INTEGER)")
    conn.executemany("INSERT INTO items VALUES (?, ?, ?)", SAMPLE)
    conn.setlimit(sqlite3.SQLITE_LIMIT_LENGTH, 1_000_000)
    deadline = time.monotonic() + TIME_LIMIT
    conn.set_progress_handler(lambda: time.monotonic() > deadline, 10_000)
    return conn


def run(statements: list[str], file_output: str, export_dir: str) -> list[list]:
    """文を順に実行し、最後の文の結果を返す。"""
    conn = open_sample()
    try:
        rows = []
        for statement in statements:
            rows = conn.execute(statement).fetchmany(MAX_ROWS)
        return [list(row) for row in rows]
    finally:
        conn.close()
