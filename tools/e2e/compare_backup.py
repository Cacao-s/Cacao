#!/usr/bin/env python3
"""compare_backup.py <plain .cacao> <restored cacao.db>: the restored database must hold every row of
the backup, plus only the $5 that cross_restore.yaml adds."""
import sqlite3
import sys
import tempfile
import zipfile
from pathlib import Path

with tempfile.TemporaryDirectory() as folder:
    original = Path(folder) / "backup.db"
    original.write_bytes(zipfile.ZipFile(sys.argv[1]).read("cacao.db"))
    old, new = sqlite3.connect(original), sqlite3.connect(sys.argv[2])
    problems, total = [], 0
    if new.execute("PRAGMA integrity_check").fetchone() != ("ok",):
        problems.append("integrity check failed")
    versions = [db.execute("PRAGMA user_version").fetchone()[0] for db in (old, new)]
    if versions[0] != versions[1]:
        problems.append(f"schema version {versions}")
    for (table,) in old.execute("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT IN ('android_metadata')"):
        columns = ", ".join(row[1] for row in old.execute(f"PRAGMA table_info({table})"))
        before, after = (set(db.execute(f"SELECT {columns} FROM {table}")) for db in (old, new))
        total += len(before)
        added = after - before
        expected = 1 if table == "ledger_entry" else 0
        if before - after:
            problems.append(f"{table}: {len(before - after)} rows lost or changed")
        if len(added) != expected:
            problems.append(f"{table}: {len(added)} rows added, expected {expected}")
        if not before and table != "ledger_void":
            problems.append(f"{table}: empty, so nothing was checked")
print("\n".join(problems) or f"{total} rows identical")
sys.exit(bool(problems))
