#!/usr/bin/env python3
"""Linux-side checks for RafGram overlay logic that does not need Xcode.

These tests lock the same rules the Swift kit implements: proxy link
parsing, keyword decisions, tracking-query stripping, and Arabic
normalization. They do not replace a device build.
"""
from urllib.parse import parse_qs, urlparse

TRACKING = {
    "utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content",
    "utm_id", "fbclid", "gclid", "igshid", "igsh", "si", "mc_cid", "mc_eid",
}


def parse_proxy(raw: str):
    comps = urlparse(raw.strip())
    host = (comps.hostname or "").lower()
    if host not in {"proxy", "socks", "t.me", "telegram.me"}:
        return None
    query = {k.lower(): v[0] for k, v in parse_qs(comps.query).items() if v}
    server, port = query.get("server"), query.get("port")
    if not server or not port or not port.isdigit() or not (1 <= int(port) <= 65535):
        return None
    socks = host == "socks" or "socks" in (comps.path or "").lower()
    if socks:
        return {"kind": "socks5", "server": server, "port": int(port)}
    secret = query.get("secret", "")
    if len(secret) < 16:
        return None
    return {"kind": "mtproto", "server": server, "port": int(port)}


def normalize_ar(text: str) -> str:
    table = str.maketrans({"أ": "ا", "إ": "ا", "آ": "ا", "ة": "ه", "ى": "ي", "ؤ": "و", "ئ": "ي"})
    text = text.lower().translate(table)
    return " ".join(text.split())


def keyword_hide(text: str, phrase: str) -> bool:
    return normalize_ar(phrase) in normalize_ar(text)


def clean_link(url: str) -> str:
    comps = urlparse(url)
    kept = [(k, v) for k, vs in parse_qs(comps.query, keep_blank_values=True).items()
            if k.lower() not in TRACKING for v in vs]
    query = "&".join(f"{k}={v}" for k, v in kept)
    return comps._replace(query=query).geturl()


def test_proxy_parse():
    assert parse_proxy("tg://proxy?server=1.2.3.4&port=443&secret=0123456789abcdef")["kind"] == "mtproto"
    assert parse_proxy("tg://socks?server=1.2.3.4&port=1080&user=a&pass=b")["kind"] == "socks5"
    assert parse_proxy("https://t.me/proxy?server=1.2.3.4&port=443&secret=short") is None
    assert parse_proxy("https://example.com") is None


def test_keywords_and_links():
    assert keyword_hide("رسالة فيها مدرسة", "مدرسه")
    assert not keyword_hide("مرحبا", "مدرسة")
    cleaned = clean_link("https://example.com/a?utm_source=x&id=7&fbclid=abc")
    assert "utm_source" not in cleaned and "fbclid" not in cleaned and "id=7" in cleaned


def should_translate(text, detected, target, skip):
    if not any(ch.isalpha() for ch in text):
        return False
    if detected == target or detected in skip:
        return False
    return True


def cache_key(text, source, target, iraqi):
    import hashlib
    raw = f"{source}|{target}|{1 if iraqi else 0}|{text}"
    return hashlib.sha256(raw.encode()).hexdigest()


def needs_authentication(
    lock_on,
    hidden_on,
    locked,
    hidden,
    peer_id,
    unlocked=None,
    revealed=None,
    reveal_all=False,
):
    unlocked = unlocked or set()
    revealed = revealed or set()
    if not lock_on and not hidden_on:
        return False
    # Only the per-chat unlock session skips the gate. Reveal-all and
    # per-chat reveal belong to hidden chats and must not open a lock.
    if peer_id in unlocked:
        return False
    is_locked = lock_on and peer_id in locked
    is_hidden = hidden_on and peer_id in hidden
    if not is_locked and not is_hidden:
        return False
    if is_locked:
        return True
    if peer_id in revealed or reveal_all:
        return False
    return True


def should_mark_deleted(keep_deleted, secret, cloud, incoming_other, already, server_delete):
    return bool(server_delete and keep_deleted and not secret and cloud and incoming_other and not already)


def should_offer_chat_bar(secret, from_lang, target):
    return (not secret) and bool(from_lang) and from_lang != target


def should_offer_message_translate(text, detected, target, secret):
    if secret or not any(ch.isalpha() for ch in text):
        return False
    if detected is None:
        return True
    return detected != target


def account_limit(unlimited):
    return 999 if unlimited else 3


def can_sleep(is_primary, awake_count, waking, awake_limit=5):
    if is_primary:
        return False
    if waking:
        return awake_count < awake_limit
    return awake_count > 1


def health_score(handshake_ms, failures):
    if failures >= 3:
        return 1_000_000
    if handshake_ms is None:
        return 100_000 + failures * 1_000
    return handshake_ms + failures * 250


def race_skips(force, circuit_open, last_ok_age):
    if force:
        return False
    return (not circuit_open) and last_ok_age is not None and last_ok_age < 600


def apply_settings_link(features, wired, risky):
    return [f for f in features if f in wired and f not in risky]


def translation_history_ready(entry_count):
    # Patch 0030 subscribed every non-secret chat open to a history view
    # and waited until it had more than one entry. A chat with 0 or 1
    # messages never satisfied that, so the subscription stayed open.
    # The tap path now accepts the first delivered view.
    return entry_count >= 0


def test_translation_history_accepts_short_chats():
    assert translation_history_ready(0)
    assert translation_history_ready(1)
    assert translation_history_ready(2)
    # The old rule dropped these and never completed.
    assert not (0 > 1)
    assert not (1 > 1)


def test_settings_share_link_rules():
    wired = {"cleanLinks", "ghostRead"}
    risky = {"ghostRead"}
    assert apply_settings_link(["cleanLinks", "ghostRead", "unknown"], wired, risky) == ["cleanLinks"]


def test_connection_health_and_race():
    assert health_score(80, 0) < health_score(200, 0)
    assert health_score(80, 1) > health_score(80, 0)
    assert health_score(None, 0) > health_score(400, 0)
    assert health_score(10, 3) == 1_000_000
    assert race_skips(False, False, 30)
    assert not race_skips(True, False, 30)
    assert not race_skips(False, True, 30)
    assert not race_skips(False, False, None)


def test_account_and_proxy_rules():
    assert account_limit(False) == 3
    assert account_limit(True) == 999
    assert not can_sleep(True, 2, False)
    assert can_sleep(False, 2, False)
    assert not can_sleep(False, 1, False)
    assert not can_sleep(False, 5, True)
    assert can_sleep(False, 4, True)


def test_chat_open_and_deleted_and_translate_gates():
    # Lock and hidden off: a normal tap never asks for authentication.
    assert not needs_authentication(False, False, {1}, {2}, 1)
    assert needs_authentication(True, False, {7}, set(), 7)
    assert not needs_authentication(True, False, {7}, set(), 8)
    # Unlock session opens the chat after a successful prompt (loop fix).
    assert not needs_authentication(True, False, {7}, set(), 7, unlocked={7})
    # Reveal-all hidden must not open a locked chat without a prompt.
    assert needs_authentication(True, True, {7}, {8}, 7, reveal_all=True)
    assert needs_authentication(True, True, {7}, {7}, 7, reveal_all=True)
    # Reveal-all still opens a hidden chat that is not locked.
    assert not needs_authentication(False, True, set(), {8}, 8, reveal_all=True)
    assert not needs_authentication(True, True, {7}, {8}, 8, revealed={8})
    # Deleted badge only for a server delete of a cloud message from someone else.
    assert should_mark_deleted(True, False, True, True, False, True)
    assert not should_mark_deleted(True, False, True, True, False, False)  # local removal
    assert not should_mark_deleted(True, True, True, True, False, True)  # secret chat
    assert not should_mark_deleted(True, False, False, True, False, True)  # not cloud
    assert not should_mark_deleted(False, False, True, True, False, True)
    # Chinese chat offers the bar; Arabic and secret chats do not.
    assert should_offer_chat_bar(False, "zh", "ar")
    assert not should_offer_chat_bar(False, "ar", "ar")
    assert not should_offer_chat_bar(True, "zh", "ar")
    assert should_offer_message_translate("欢迎使用", "zh", "ar", False)
    assert not should_offer_message_translate("مرحبا", "ar", "ar", False)
    assert not should_offer_message_translate("欢迎使用", "zh", "ar", True)


def test_translation_rules():
    assert should_translate("Hello there", "en", "ar", {"ar"})
    assert not should_translate("مرحبا", "ar", "ar", {"ar"})
    assert not should_translate("123", None, "ar", {"ar"})
    assert not should_translate("Bonjour", "fr", "ar", {"ar", "fr"})
    assert cache_key("hi", "en", "ar", False) != cache_key("hi", "en", "ar", True)
    assert cache_key("hi", "en", "ar", False) == cache_key("hi", "en", "ar", False)
    # Secret chats never use the cloud engine.
    def cloud_allowed(is_secret, engine, opted_in, has_key):
        return (not is_secret) and engine == "cloud" and opted_in and has_key
    assert not cloud_allowed(True, "cloud", True, True)
    assert cloud_allowed(False, "cloud", True, True)


if __name__ == "__main__":
    test_proxy_parse()
    test_keywords_and_links()
    test_translation_rules()
    test_chat_open_and_deleted_and_translate_gates()
    test_account_and_proxy_rules()
    test_connection_health_and_race()
    test_settings_share_link_rules()
    test_translation_history_accepts_short_chats()
    print("LOGIC TESTS PASS")
