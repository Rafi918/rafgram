"""Multi-account configuration.

Layout under the data root (default /data/rafgram-companion):
  accounts/<name>/account.json   settings, enabled flag, limits
  accounts/<name>/key.bin        per-account AES key (0600)
  accounts/<name>/archive.db     encrypted archive
  accounts/<name>/session.enc    encrypted Telethon session backup
  accounts/<name>/sync_token     per-account sync token (0600)
API id/hash are read from environment variables only, never stored in Git.
"""
from __future__ import annotations

import json
import os
import secrets
from dataclasses import dataclass, field
from pathlib import Path

DEFAULT_ROOT = Path(os.environ.get("RAFGRAM_COMPANION_ROOT", "/data/rafgram-companion"))


@dataclass
class AccountConfig:
    name: str
    enabled: bool = False            # accounts start disabled until login done
    media_max_bytes: int = 50 * 1024 * 1024
    media_kinds: list = field(default_factory=lambda: ["photo", "voice", "video_note", "sticker", "gif", "video", "document"])
    excluded_chats: list = field(default_factory=list)
    adminlog_harvest: bool = True
    memory_max_mb: int = 512
    note: str = ""

    @property
    def root(self) -> Path:
        return DEFAULT_ROOT / "accounts" / self.name

    @property
    def key_path(self) -> Path:
        return self.root / "key.bin"

    @property
    def session_enc_path(self) -> Path:
        return self.root / "session.enc"

    @property
    def token_path(self) -> Path:
        return self.root / "sync_token"

    def save(self) -> None:
        self.root.mkdir(parents=True, exist_ok=True)
        (self.root / "account.json").write_text(
            json.dumps(self.__dict__, ensure_ascii=False, indent=2))

    @classmethod
    def load(cls, name: str) -> "AccountConfig":
        p = DEFAULT_ROOT / "accounts" / name / "account.json"
        data = json.loads(p.read_text())
        return cls(**{k: v for k, v in data.items() if k in cls.__dataclass_fields__})

    def sync_token(self) -> str:
        if self.token_path.exists():
            return self.token_path.read_text().strip()
        token = secrets.token_urlsafe(32)
        fd = os.open(self.token_path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        try:
            os.write(fd, token.encode())
        finally:
            os.close(fd)
        return token


def list_accounts() -> list[AccountConfig]:
    base = DEFAULT_ROOT / "accounts"
    if not base.exists():
        return []
    out = []
    for child in sorted(base.iterdir()):
        if (child / "account.json").exists():
            out.append(AccountConfig.load(child.name))
    return out


def api_credentials() -> tuple[int, str]:
    api_id = os.environ.get("TG_API_ID", "")
    api_hash = os.environ.get("TG_API_HASH", "")
    if not api_id.isdigit() or not api_hash:
        raise SystemExit("TG_API_ID/TG_API_HASH missing from environment "
                         "(set them in the systemd EnvironmentFile, never in Git)")
    return int(api_id), api_hash
