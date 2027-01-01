"""Per-account encryption: AES-256-GCM with a random key per account.

Keys live in files with 0600 permissions, one per account, never in Git
and never in chat. Every payload (message JSON, media bytes, session
backup) is encrypted before it touches disk.
"""
from __future__ import annotations

import os
import secrets
from pathlib import Path

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

NONCE_LEN = 12


def load_or_create_key(path: Path) -> bytes:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        key = path.read_bytes()
        if len(key) != 32:
            raise ValueError(f"corrupt key file: {path}")
        return key
    key = secrets.token_bytes(32)
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        os.write(fd, key)
    finally:
        os.close(fd)
    return key


class AccountCrypto:
    def __init__(self, key: bytes):
        self._aes = AESGCM(key)

    @classmethod
    def for_account(cls, key_path: Path) -> "AccountCrypto":
        return cls(load_or_create_key(key_path))

    def encrypt(self, plaintext: bytes, aad: bytes = b"") -> bytes:
        nonce = secrets.token_bytes(NONCE_LEN)
        return nonce + self._aes.encrypt(nonce, plaintext, aad)

    def decrypt(self, blob: bytes, aad: bytes = b"") -> bytes:
        nonce, ct = blob[:NONCE_LEN], blob[NONCE_LEN:]
        return self._aes.decrypt(nonce, ct, aad)
