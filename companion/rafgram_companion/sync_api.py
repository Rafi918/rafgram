"""Sync API for RafGram, bound to the Tailscale interface only.

No public port: the server refuses to bind anything except a Tailscale
(100.64.0.0/10) or loopback address. Each account has its own bearer
token; a token only ever sees its own account's archive. Optional mTLS
is documented in docs/COMPANION_AR.md.
"""
from __future__ import annotations

import hmac
import ipaddress
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

from .archive import Archive
from .config import AccountConfig, list_accounts
from .crypto import AccountCrypto


def _allowed_bind(addr: str) -> bool:
    ip = ipaddress.ip_address(addr)
    return ip.is_loopback or ip in ipaddress.ip_network("100.64.0.0/10")


class SyncServer:
    def __init__(self, bind: str, port: int = 8787):
        if not _allowed_bind(bind):
            raise SystemExit(f"refusing public bind {bind}: Tailscale/loopback only")
        self.bind, self.port = bind, port
        self.archives: dict[str, Archive] = {}
        self.tokens: dict[str, str] = {}
        for cfg in list_accounts():
            self.tokens[cfg.sync_token()] = cfg.name
            self.archives[cfg.name] = Archive(
                cfg.root, AccountCrypto.for_account(cfg.key_path))

    def handler_class(self):
        server = self

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, *args):  # quiet; no payloads in logs
                pass

            def _send(self, code: int, body: bytes, ctype="application/json"):
                self.send_response(code)
                self.send_header("Content-Type", ctype)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def _account(self) -> str | None:
                auth = self.headers.get("Authorization", "")
                if auth.startswith("Bearer "):
                    presented = auth[7:].strip()
                    presented_b = presented.encode()
                    for token, account in server.tokens.items():
                        token_b = token.encode()
                        if len(presented_b) != len(token_b):
                            hmac.compare_digest(token_b, token_b)
                            continue
                        if hmac.compare_digest(presented_b, token_b):
                            return account
                return None

            def do_GET(self):
                parsed = urlparse(self.path)
                parts = [p for p in parsed.path.split("/") if p]
                if parts == ["health"]:
                    # Unauthenticated liveness only: no account names/stats.
                    return self._send(200, b'{"ok": true}')
                account = self._account()
                if not account:
                    return self._send(401, b'{"error":"unauthorized"}')
                archive = server.archives[account]
                if parts == ["events"]:
                    try:
                        since = max(0, int(parse_qs(parsed.query).get("since", ["0"])[0]))
                    except ValueError:
                        return self._send(400, b'{"error":"bad since"}')
                    events = archive.events_since(since)
                    return self._send(200, json.dumps(
                        {"account": account, "events": events},
                        ensure_ascii=False).encode())
                if len(parts) == 2 and parts[0] == "media":
                    data = archive.get_media(parts[1])
                    if data is None:
                        return self._send(404, b'{"error":"not found"}')
                    return self._send(200, data, "application/octet-stream")
                return self._send(404, b'{"error":"not found"}')

        return Handler

    def serve(self):
        httpd = ThreadingHTTPServer((self.bind, self.port), self.handler_class())
        print(f"sync api on {self.bind}:{self.port} (Tailscale only)", flush=True)
        httpd.serve_forever()


def main():
    bind = os.environ.get("RAFGRAM_SYNC_BIND", "127.0.0.1")
    port = int(os.environ.get("RAFGRAM_SYNC_PORT", "8787"))
    SyncServer(bind, port).serve()


if __name__ == "__main__":
    main()
