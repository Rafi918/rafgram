"""Read-only capture worker for one account.

Hard rules enforced in code:
- No send, no read receipts, no typing, no reactions, no votes, ever.
  This module only registers passive event handlers and read-only
  requests (getDifference via Telethon catch_up, admin log harvest).
- Offline status asserted on connect and refreshed periodically.
- Secret chats are excluded: Telethon user sessions do not receive
  secret-chat content anyway, and nothing here requests it.
- Session lives in tmpfs while running; only an encrypted backup is
  kept on disk. Telethon persists pts/qts/channel-pts in its session,
  so reconnects replay differences instead of losing updates.
"""
from __future__ import annotations

import asyncio
import logging
import os
import shutil
import time
from pathlib import Path

from telethon import TelegramClient, events
from telethon.sessions import SQLiteSession
from telethon.tl.functions.account import UpdateStatusRequest
from telethon.tl.functions.channels import GetAdminLogRequest
from telethon.tl.types import (
    ChannelAdminLogEventActionDeleteMessage,
    ChannelAdminLogEventActionEditMessage,
    InputChannel,
)

from .archive import Archive
from .config import AccountConfig, api_credentials
from .crypto import AccountCrypto

log = logging.getLogger("rafgram-companion")
RUNTIME_ROOT = Path(os.environ.get("RAFGRAM_RUNTIME_ROOT", "/dev/shm/rafgram-companion"))


def message_payload(msg, media_sha=None) -> dict:
    return {
        "message_id": msg.id,
        "chat_id": msg.chat_id,
        "sender_id": msg.sender_id,
        "date": msg.date.isoformat() if msg.date else None,
        "edit_date": msg.edit_date.isoformat() if getattr(msg, "edit_date", None) else None,
        "text": msg.message or "",
        "reply_to": getattr(msg.reply_to, "reply_to_msg_id", None) if msg.reply_to else None,
        "media_sha256": media_sha,
        "media_kind": type(msg.media).__name__ if msg.media else None,
        "ttl_seconds": getattr(msg.media, "ttl_seconds", None) if msg.media else None,
        "views": getattr(msg, "views", None),
        "forwards": getattr(msg, "forwards", None),
        "grouped_id": getattr(msg, "grouped_id", None),
        "captured_at": int(time.time()),
    }


class CaptureWorker:
    def __init__(self, cfg: AccountConfig):
        self.cfg = cfg
        self.crypto = AccountCrypto.for_account(cfg.key_path)
        self.archive = Archive(cfg.root, self.crypto)
        self.client: TelegramClient | None = None
        self.runtime_dir = RUNTIME_ROOT / cfg.name
        self.last_event_at = 0

    # -- session handling -------------------------------------------------
    def _restore_session(self) -> Path:
        self.runtime_dir.mkdir(parents=True, exist_ok=True)
        os.chmod(self.runtime_dir, 0o700)
        session_file = self.runtime_dir / "session.session"
        if self.cfg.session_enc_path.exists() and not session_file.exists():
            data = self.crypto.decrypt(self.cfg.session_enc_path.read_bytes())
            fd = os.open(session_file, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            try:
                os.write(fd, data)
            finally:
                os.close(fd)
        return session_file

    def _backup_session(self) -> None:
        session_file = self.runtime_dir / "session.session"
        if session_file.exists():
            blob = self.crypto.encrypt(session_file.read_bytes())
            tmp = self.cfg.session_enc_path.with_suffix(".tmp")
            fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
            try:
                os.write(fd, blob)
            finally:
                os.close(fd)
            tmp.replace(self.cfg.session_enc_path)

    # -- capture ----------------------------------------------------------
    async def _maybe_download_media(self, msg) -> str | None:
        if not msg.media or not self.cfg.media_kinds:
            return None
        size = getattr(getattr(msg, "file", None), "size", None)
        if size and size > self.cfg.media_max_bytes:
            return None
        try:
            data = await msg.download_media(bytes)
        except Exception as exc:  # media may already be gone; keep metadata
            log.warning("[%s] media download failed msg=%s: %s", self.cfg.name, msg.id, exc)
            return None
        if not data:
            return None
        return self.archive.store_media(data)

    async def _on_new(self, event):
        msg = event.message
        if msg.chat_id in self.cfg.excluded_chats or msg.out:
            return
        sha = await self._maybe_download_media(msg)
        self.archive.add_event("new", msg.chat_id, msg.id, message_payload(msg, sha))
        self.last_event_at = int(time.time())

    async def _on_edit(self, event):
        msg = event.message
        if msg.chat_id in self.cfg.excluded_chats:
            return
        sha = await self._maybe_download_media(msg)
        self.archive.add_event("edit", msg.chat_id, msg.id, message_payload(msg, sha))
        self.last_event_at = int(time.time())

    async def _on_delete(self, event):
        # Delete updates carry ids only; the archive already holds content.
        for msg_id in event.deleted_ids:
            self.archive.add_event("delete", event.chat_id, msg_id,
                                   {"message_id": msg_id, "chat_id": event.chat_id,
                                    "deleted_at": int(time.time())})
        self.last_event_at = int(time.time())

    async def _harvest_adminlog(self):
        """Recent Actions: deleted/edited originals for chats we admin (48h)."""
        if not self.cfg.adminlog_harvest:
            return
        async for dialog in self.client.iter_dialogs():
            entity = dialog.entity
            if not getattr(entity, "admin_rights", None) and not getattr(entity, "creator", False):
                continue
            if not hasattr(entity, "access_hash"):
                continue
            try:
                result = await self.client(GetAdminLogRequest(
                    channel=InputChannel(entity.id, entity.access_hash),
                    q="", max_id=0, min_id=0, limit=100))
            except Exception as exc:
                log.warning("[%s] adminlog %s failed: %s", self.cfg.name, entity.id, exc)
                continue
            seen_key = f"adminlog_seen_{entity.id}"
            seen = set((self.archive.get_state(seen_key, "") or "").split(","))
            for ev in result.events:
                if str(ev.id) in seen:
                    continue
                seen.add(str(ev.id))
                action = ev.action
                if isinstance(action, (ChannelAdminLogEventActionDeleteMessage,
                                       ChannelAdminLogEventActionEditMessage)):
                    msg = action.message if hasattr(action, "message") else action.prev_message
                    kind = "adminlog_delete" if isinstance(
                        action, ChannelAdminLogEventActionDeleteMessage) else "adminlog_edit"
                    self.archive.add_event(kind, dialog.id, msg.id, message_payload(msg))
            self.archive.set_state(seen_key, ",".join(sorted(seen)[-2000:]))

    async def _offline_keeper(self):
        while True:
            try:
                await self.client(UpdateStatusRequest(offline=True))
            except Exception:
                pass
            self._backup_session()
            self.archive.set_state("health", str({
                "last_event_at": self.last_event_at,
                "connected": bool(self.client and self.client.is_connected()),
                "ts": int(time.time()),
            }))
            await asyncio.sleep(300)

    async def _adminlog_loop(self):
        while True:
            try:
                await self._harvest_adminlog()
            except Exception as exc:
                log.warning("[%s] adminlog loop: %s", self.cfg.name, exc)
            await asyncio.sleep(3600)

    async def run(self):
        api_id, api_hash = api_credentials()
        session_file = self._restore_session()
        self.client = TelegramClient(
            SQLiteSession(str(session_file.with_suffix(""))),
            api_id, api_hash,
            device_model="RafGram Companion", system_version="Kali",
            app_version="1.0", lang_code="ar", system_lang_code="ar",
            catch_up=True,  # replay pts/qts differences after reconnect
            auto_reconnect=True, connection_retries=None, retry_delay=5,
        )
        self.client.add_event_handler(self._on_new, events.NewMessage(incoming=True))
        self.client.add_event_handler(self._on_edit, events.MessageEdited())
        self.client.add_event_handler(self._on_delete, events.MessageDeleted())
        await self.client.connect()
        if not await self.client.is_user_authorized():
            raise SystemExit(
                f"account {self.cfg.name} not logged in; run: "
                f"rafgram-companion login {self.cfg.name}")
        await self.client(UpdateStatusRequest(offline=True))
        self._backup_session()
        log.info("[%s] capture running (read-only, offline asserted)", self.cfg.name)
        tasks = [asyncio.create_task(self._offline_keeper()),
                 asyncio.create_task(self._adminlog_loop())]
        try:
            await self.client.run_until_disconnected()
        finally:
            for t in tasks:
                t.cancel()
            self._backup_session()
            shutil.rmtree(self.runtime_dir, ignore_errors=True)
