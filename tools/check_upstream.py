#!/usr/bin/env python3
"""Check Telegram-iOS upstream for a newer release tag than the RafGram pin.

Reads the pinned tag/commit from UPSTREAM.md, queries the GitHub API for
release-* tags of TelegramMessenger/Telegram-iOS, and reports whether a
newer candidate exists. Used by .github/workflows/upstream-watch.yml.

Outputs key=value lines (also appended to $GITHUB_OUTPUT when set) and an
optional Markdown report. Exit code 0 always on a successful check;
`has_update=true` signals a candidate. Network/API failure exits 2 so the
watch workflow fails loudly instead of silently missing an update.
"""

import argparse
import json
import os
import re
import sys
import urllib.request

UPSTREAM = "TelegramMessenger/Telegram-iOS"


def parse_pin(path):
    text = open(path, encoding="utf-8").read()
    tag = re.search(r"Tag:\s*`(release-[\d.]+)`", text)
    commit = re.search(r"Commit:\s*`([0-9a-f]{40})`", text)
    if not tag or not commit:
        raise SystemExit(f"could not parse pin from {path}")
    return tag.group(1), commit.group(1)


def version_key(tag):
    return tuple(int(p) for p in tag.removeprefix("release-").split("."))


def fetch_tags():
    url = f"https://api.github.com/repos/{UPSTREAM}/tags?per_page=100"
    req = urllib.request.Request(url, headers={"Accept": "application/vnd.github+json", "User-Agent": "RafGram-Upstream-Watch"})
    token = os.environ.get("GITHUB_TOKEN")
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    with urllib.request.urlopen(req, timeout=30) as resp:
        tags = json.load(resp)
    releases = [t for t in tags if re.fullmatch(r"release-[\d.]+", t["name"])]
    releases.sort(key=lambda t: version_key(t["name"]))
    return releases


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pin-file", default="UPSTREAM.md")
    ap.add_argument("--report", help="write a Markdown candidate report here")
    args = ap.parse_args()

    pin_tag, pin_commit = parse_pin(args.pin_file)
    try:
        releases = fetch_tags()
    except Exception as exc:  # fail loudly, never silently skip an update
        print(f"::error::upstream check failed: {exc}", file=sys.stderr)
        return 2
    if not releases:
        print("::error::no release-* tags returned by GitHub API", file=sys.stderr)
        return 2

    latest = releases[-1]
    has_update = version_key(latest["name"]) > version_key(pin_tag)
    out = {
        "pinned_tag": pin_tag,
        "pinned_commit": pin_commit,
        "latest_tag": latest["name"],
        "latest_commit": latest["commit"]["sha"],
        "has_update": str(has_update).lower(),
    }
    for key, value in out.items():
        print(f"{key}={value}")
    gh_out = os.environ.get("GITHUB_OUTPUT")
    if gh_out:
        with open(gh_out, "a", encoding="utf-8") as fh:
            for key, value in out.items():
                fh.write(f"{key}={value}\n")

    if args.report:
        lines = [
            f"## Upstream candidate: {latest['name']}",
            "",
            f"- Pinned: `{pin_tag}` (`{pin_commit}`)",
            f"- Latest upstream: `{latest['name']}` (`{latest['commit']['sha']}`)",
            f"- Compare: https://github.com/{UPSTREAM}/compare/{pin_tag}...{latest['name']}",
            "",
            "Candidate build runs automatically; the pin only moves after a",
            "green candidate build, the checklist in docs/UPSTREAM_UPDATES_AR.md,",
            "and a secondary-account test. Security fixes use the fast lane.",
        ]
        with open(args.report, "w", encoding="utf-8") as fh:
            fh.write("\n".join(lines) + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
