"""CLI: add-account / login (QR, by the owner) / enable / disable /
status / run / sync. Login is interactive and done by the account owner
on the machine itself; codes and passwords never pass through chat."""
from __future__ import annotations

import argparse
import asyncio
import json
import os
import sys
from pathlib import Path

from .config import AccountConfig, api_credentials, list_accounts
from .crypto import AccountCrypto


def cmd_add_account(args):
    cfg = AccountConfig(name=args.name, note=args.note or "")
    if (cfg.root / "account.json").exists():
        raise SystemExit(f"account {args.name} already exists")
    cfg.save()
    AccountCrypto.for_account(cfg.key_path)
    cfg.sync_token()
    print(f"created account slot '{args.name}' (disabled). "
          f"Next: rafgram-companion login {args.name}")


async def _login(cfg: AccountConfig):
    from telethon import TelegramClient
    from telethon.sessions import SQLiteSession
    from .capture import RUNTIME_ROOT
    api_id, api_hash = api_credentials()
    runtime = RUNTIME_ROOT / cfg.name
    runtime.mkdir(parents=True, exist_ok=True)
    os.chmod(runtime, 0o700)
    client = TelegramClient(
        SQLiteSession(str(runtime / "session")), api_id, api_hash,
        device_model="RafGram Companion", system_version="Kali",
        app_version="1.0", lang_code="ar", system_lang_code="ar")
    await client.connect()
    if await client.is_user_authorized():
        print("already authorized")
    else:
        print("Scan the QR from Telegram > Settings > Devices > Link Desktop Device")
        qr = await client.qr_login()
        print(qr.url)
        try:
            await qr.wait(timeout=120)
        except Exception:
            print("QR expired; run login again")
            await client.disconnect()
            return
    me = await client.get_me()
    print(f"logged in as id={me.id} username={me.username}")
    await client.disconnect()
    # encrypt session to disk, wipe tmpfs copy
    crypto = AccountCrypto.for_account(cfg.key_path)
    session_file = runtime / "session.session"
    blob = crypto.encrypt(session_file.read_bytes())
    fd = os.open(cfg.session_enc_path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    try:
        os.write(fd, blob)
    finally:
        os.close(fd)
    session_file.unlink(missing_ok=True)
    print("session encrypted at rest. Enable with: "
          f"rafgram-companion enable {cfg.name}")


def cmd_login(args):
    asyncio.run(_login(AccountConfig.load(args.name)))


def cmd_toggle(args, enabled: bool):
    cfg = AccountConfig.load(args.name)
    cfg.enabled = enabled
    cfg.save()
    print(f"{args.name}: {'enabled' if enabled else 'disabled'}")


def cmd_status(args):
    from .archive import Archive
    for cfg in list_accounts():
        archive = Archive(cfg.root, AccountCrypto.for_account(cfg.key_path))
        print(json.dumps({
            "account": cfg.name, "enabled": cfg.enabled,
            "logged_in": cfg.session_enc_path.exists(),
            **archive.stats(),
            "health": archive.get_state("health"),
        }, ensure_ascii=False))


def cmd_run(args):
    from .capture import CaptureWorker
    cfg = AccountConfig.load(args.name)
    if not cfg.enabled:
        raise SystemExit(f"account {args.name} disabled; enable it first")
    asyncio.run(CaptureWorker(cfg).run())


def cmd_sync(args):
    from .sync_api import main
    main()


def main(argv=None):
    p = argparse.ArgumentParser(prog="rafgram-companion")
    sub = p.add_subparsers(dest="cmd", required=True)
    a = sub.add_parser("add-account"); a.add_argument("name"); a.add_argument("--note")
    a.set_defaults(fn=cmd_add_account)
    for name, fn in [("login", cmd_login), ("run", cmd_run)]:
        s = sub.add_parser(name); s.add_argument("name"); s.set_defaults(fn=fn)
    e = sub.add_parser("enable"); e.add_argument("name")
    e.set_defaults(fn=lambda a: cmd_toggle(a, True))
    d = sub.add_parser("disable"); d.add_argument("name")
    d.set_defaults(fn=lambda a: cmd_toggle(a, False))
    sub.add_parser("status").set_defaults(fn=cmd_status)
    sub.add_parser("sync").set_defaults(fn=cmd_sync)
    args = p.parse_args(argv)
    args.fn(args)


if __name__ == "__main__":
    main()
