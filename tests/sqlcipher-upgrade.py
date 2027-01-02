"""Exercise the Android Room schema with two local SQLCipher core libraries."""
import ctypes as c
import json
import os
from pathlib import Path
import sys
import tempfile


def exercise(library, path, key, statements):
    sql = c.CDLL(library)
    db = c.c_void_p()
    sql.sqlite3_errmsg.restype = c.c_char_p
    callback = c.CFUNCTYPE(c.c_int, c.c_void_p, c.c_int, c.POINTER(c.c_char_p), c.POINTER(c.c_char_p))

    def check(code):
        if code:
            raise RuntimeError(sql.sqlite3_errmsg(db).decode())

    @callback
    def collect(_, count, values, names):
        rows.append(tuple(values[i].decode() for i in range(count)))
        return 0

    check(sql.sqlite3_open(os.fsencode(path), c.byref(db)))
    try:
        check(sql.sqlite3_key(db, key, len(key)))
        for query, expected in statements:
            rows = []
            check(sql.sqlite3_exec(db, query.encode(), collect, None, None))
            if query == "PRAGMA cipher_version":
                if not rows:
                    raise RuntimeError("SQLCipher missing")
                print(rows[0][0])
            elif rows != expected:
                raise AssertionError((query, rows))
    finally:
        check(sql.sqlite3_close(db))


def main(old, new):
    root = Path(__file__).resolve().parents[1]
    schema = json.loads((root / "apps/android/app/schemas/dev.pdca.diary.DiaryDb/1.json").read_text())["database"]
    create = [e["createSql"].replace("${TABLE_NAME}", e["tableName"]) for e in schema["entities"]]
    create.extend(schema["setupQueries"])
    create.extend(["PRAGMA user_version=1", "INSERT INTO Record VALUES('day','2025-01-01','旧日记🌳')",
                   "INSERT INTO Picture VALUES('4_image',0,x'00FF8042')"])
    checks = [("PRAGMA cipher_version", None), ("PRAGMA quick_check", [("ok",)]),
              ("PRAGMA cipher_integrity_check", []), ("PRAGMA user_version", [("1",)]),
              ("SELECT identity_hash FROM room_master_table WHERE id=42", [(schema["identityHash"],)]),
              ("SELECT hex(bytes) FROM Picture", [("00FF8042",)])]
    query = "SELECT body FROM Record"
    key = b'\x00' + os.urandom(31)
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "sample.db"
        exercise(old, path, key, [(q, []) for q in create] + checks)
        exercise(new, path, key, checks + [(query, [("旧日记🌳",)]), ("UPDATE Record SET body='已更新'", [])])
        exercise(new, path, key, checks + [(query, [("已更新",)])])
        if path.read_bytes().startswith(b"SQLite format 3"):
            raise AssertionError("Unexpected plaintext header")


if __name__ == "__main__":
    main(*sys.argv[1:])
