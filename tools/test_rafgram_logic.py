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


if __name__ == "__main__":
    test_proxy_parse()
    test_keywords_and_links()
    print("LOGIC TESTS PASS")
