import json
import os
import sys
import tempfile
import threading
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
os.environ["RAFGRAM_COMPANION_ROOT"] = tempfile.mkdtemp()

from rafgram_companion.archive import Archive
from rafgram_companion.config import AccountConfig
from rafgram_companion.crypto import AccountCrypto
from rafgram_companion.sync_api import SyncServer, _allowed_bind


def make_account(name):
    cfg = AccountConfig(name=name)
    cfg.save()
    crypto = AccountCrypto.for_account(cfg.key_path)
    cfg.sync_token()
    return cfg, Archive(cfg.root, crypto)


def test_encrypted_archive_and_isolation():
    cfg_a, arc_a = make_account("secondary")
    cfg_b, arc_b = make_account("main")
    arc_a.add_event("new", 111, 1, {"text": "سر محذوف"})
    arc_a.add_event("delete", 111, 1, {"message_id": 1})
    sha = arc_a.store_media(b"\xff\xd8fake-jpeg")
    # ciphertext on disk must not contain plaintext
    raw = (cfg_a.root / "archive.db").read_bytes()
    assert "سر محذوف".encode() not in raw
    assert b"fake-jpeg" not in raw
    # other account cannot read it (different key)
    events = arc_a.events_since(0)
    assert events[0]["payload"]["text"] == "سر محذوف"
    assert arc_b.events_since(0) == []
    assert arc_a.get_media(sha) == b"\xff\xd8fake-jpeg"
    assert arc_b.get_media(sha) is None
    # key files are 0600 and distinct
    assert oct(cfg_a.key_path.stat().st_mode)[-3:] == "600"
    assert cfg_a.key_path.read_bytes() != cfg_b.key_path.read_bytes()
    print("archive/isolation ok")


def test_sync_api_auth_and_bind():
    assert _allowed_bind("127.0.0.1")
    assert _allowed_bind("100.127.90.98")
    assert not _allowed_bind("0.0.0.0")
    assert not _allowed_bind("8.8.8.8")
    server = SyncServer("127.0.0.1", 18787)
    t = threading.Thread(target=server.serve, daemon=True)
    t.start()
    import time; time.sleep(0.5)
    health = json.loads(urllib.request.urlopen("http://127.0.0.1:18787/health").read())
    assert health == {"ok": True}
    # no token -> 401
    try:
        urllib.request.urlopen("http://127.0.0.1:18787/events?since=0")
        raise AssertionError("expected 401")
    except urllib.error.HTTPError as e:
        assert e.code == 401
    # secondary token sees only its events
    cfg = AccountConfig.load("secondary")
    req = urllib.request.Request("http://127.0.0.1:18787/events?since=0",
                                 headers={"Authorization": f"Bearer {cfg.sync_token()}"})
    data = json.loads(urllib.request.urlopen(req).read())
    assert data["account"] == "secondary" and len(data["events"]) == 2
    # mismatched token length must 401, never crash compare_digest
    bad = urllib.request.Request("http://127.0.0.1:18787/events?since=0",
                                 headers={"Authorization": "Bearer short"})
    try:
        urllib.request.urlopen(bad)
        raise AssertionError("expected 401")
    except urllib.error.HTTPError as e:
        assert e.code == 401
    print("sync api ok")


if __name__ == "__main__":
    test_encrypted_archive_and_isolation()
    test_sync_api_auth_and_bind()
    print("ALL TESTS PASS")
