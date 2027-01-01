#!/usr/bin/env python3
"""Strip banned Novagram module deps from BUILD files in a cloned tree.

Our own tool (RafGram), run only inside CI on the pinned Novagram tree.
It never executes Novagram code; it only removes dependency label lines
for modules RafGram bans (analytics, fake premium, closed SDKs, ads,
update check, their proxy lists, bot-token login) and prints each line
it removed. Exit 1 if a banned label survives anywhere under the tree.
"""
import pathlib
import re
import sys

BANNED = [
    "NovagramAnalytics",
    "NovagramPremiumUnlock",
    "NovagramAppStoreIAP",
    "NovagramAppleReview",
    "NovagramReviewPrompt",
    "NovagramReviewPromptCore",
    "NovagramTips",
    "NovagramServicesSDK",
    "NovagramServicesUISDK",
    "NovagramSponsored",
    "NovagramSponsoredBridge",
    "NovagramAdsSDK",
    "NovagramUpdateCheck",
    "NovagramAutoProxy",
    "NovagramBotTokenLogin",
    "NovagramCurrencyRates",
    "NovagramChannelStats",
]
PATTERN = re.compile(r'^\s*"//submodules/Novagram/[^"]*:(?:%s)",?\s*$' % "|".join(BANNED))
# Also same-package labels inside Sponsored/Services BUILD files.
LOCAL = re.compile(r'^\s*":(?:NovagramAdsSDK|NovagramSponsoredBridge|NovagramSponsoredEnvironment|NovagramServicesSDK)",?\s*$')


def main(root: str) -> int:
    removed = 0
    survivors = []
    for build in pathlib.Path(root).rglob("BUILD"):
        lines = build.read_text(encoding="utf-8", errors="replace").splitlines(keepends=True)
        kept = []
        for line in lines:
            if PATTERN.match(line) or LOCAL.match(line):
                print(f"strip {build}: {line.strip()}")
                removed += 1
            else:
                kept.append(line)
        if len(kept) != len(lines):
            build.write_text("".join(kept), encoding="utf-8")
        for name in BANNED:
            if any(name in line and "name =" not in line and "module_name" not in line for line in kept):
                survivors.append(f"{build}: {name}")
    print(f"removed {removed} banned dep lines")
    if survivors:
        print("SURVIVORS (manual patch needed):")
        print("\n".join(survivors))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "."))
