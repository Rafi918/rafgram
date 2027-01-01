"""Encrypted per-account archive.

SQLite holds only routing metadata (ids, timestamps, event kind); every
message payload and media blob is AES-GCM encrypted with the account key.
Events get a monotonic sequence number so RafGram can sync incrementally.
"""
from __future__ import annotations

import hashlib
import json
import sqlite3
import threading
import time
from pathlib import Path

from .crypto import AccountCrypto

SCHEMA = """
CREATE TABLE IF NOT EXISTS events(
  seq INTEGER PRIMARY KEY AUTOINCREMENT,
  kind TEXT NOT NULL,            -- new | edit | delete | adminlog
  chat_id INTEGER,
  message_id INTEGER,
  ts INTEGER NOT NULL,
  payload BLOB NOT NULL          -- encrypted JSON
);
CREATE INDEX IF NOT EXISTS idx_events_msg ON events(chat_id, message_id);
CREATE TABLE IF NOT EXISTS media(
  sha256 TEXT PRIMARY KEY,
  size INTEGER NOT NULL,
  blob BLOB NOT NULL             -- encrypted bytes
);
CREATE TABLE IF NOT EXISTS state(k TEXT PRIMARY KEY, v TEXT);
"""


class Archive:
    def __init__(self, root: Path, crypto: AccountCrypto):
        root.mkdir(parents=True, exist_ok=True)
        self.crypto = crypto
        self.db = sqlite3.connect(root / "archive.db", check_same_thread=False)
        self._lock = threading.Lock()
        self.db.executescript(SCHEMA)
        self.db.commit()

    def add_event(self, kind: str, chat_id, message_id, payload: dict) -> int:
        with self._lock:
            blob = self.crypto.encrypt(json.dumps(payload, ensure_ascii=False).encode())
            cur = self.db.execute(
                "INSERT INTO events(kind,chat_id,message_id,ts,payload) VALUES(?,?,?,?,?)",
                (kind, chat_id, message_id, int(time.time()), blob),
            )
            self.db.commit()
            return cur.lastrowid

    def events_since(self, since: int, limit: int = 500) -> list[dict]:
        with self._lock:
            rows = self.db.execute(
                "SELECT seq,kind,chat_id,message_id,ts,payload FROM events "
                "WHERE seq>? ORDER BY seq LIMIT ?", (since, limit)).fetchall()
            out = []
            for seq, kind, chat_id, message_id, ts, blob in rows:
                out.append({
                    "seq": seq, "kind": kind, "chat_id": chat_id,
                    "message_id": message_id, "ts": ts,
                    "payload": json.loads(self.crypto.decrypt(blob)),
                })
            return out

    def store_media(self, data: bytes) -> str:
        with self._lock:
            digest = hashlib.sha256(data).hexdigest()
            self.db.execute(
                "INSERT OR IGNORE INTO media(sha256,size,blob) VALUES(?,?,?)",
                (digest, len(data), self.crypto.encrypt(data)))
            self.db.commit()
            return digest

    def get_media(self, digest: str) -> bytes | None:
        with self._lock:
            row = self.db.execute(
                "SELECT blob FROM media WHERE sha256=?", (digest,)).fetchone()
            return self.crypto.decrypt(row[0]) if row else None

    def set_state(self, k: str, v: str) -> None:
        with self._lock:
            self.db.execute("INSERT OR REPLACE INTO state(k,v) VALUES(?,?)", (k, v))
            self.db.commit()

    def get_state(self, k: str, default=None):
        with self._lock:
            row = self.db.execute("SELECT v FROM state WHERE k=?", (k,)).fetchone()
            return row[0] if row else default

    def stats(self) -> dict:
        with self._lock:
            ev = self.db.execute("SELECT COUNT(*),COALESCE(MAX(seq),0) FROM events").fetchone()
            md = self.db.execute("SELECT COUNT(*),COALESCE(SUM(size),0) FROM media").fetchone()
            return {"events": ev[0], "max_seq": ev[1], "media_files": md[0], "media_bytes": md[1]}
