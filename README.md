# RafGram

**RafGram** is an unofficial Telegram client for iOS, built on the open-source
[Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS) codebase and
the Telegram API. It is not affiliated with Telegram Messenger Inc.

عميل تيليغرام غير رسمي لآيفون، بشكله الطبيعي المألوف، مع قسم إعدادات واحد
للميزات الإضافية. المشروع قيد التطوير النشط؛ لا تُدّعى ميزة قبل بنائها واختبارها.

## Identity

- App name: **RafGram**
- Bundle ID: `me.devrafi.rafgram`
- URL scheme: `rafgram://`
- Distribution: unsigned IPA from GitHub Releases, re-signed by each user
  with their own certificate (RafiSign / SideStore / AltStore).

## Status

Foundation phase. This repository is a clean overlay: it holds the
RafGram identity, build pipeline, feature registry, design documents,
`RafGramKit/` sources and `patches/` — not the 40k-file upstream tree.
At build time the workflow clones the pinned Telegram-iOS release
(`release-13.5`, see [UPSTREAM.md](UPSTREAM.md)), applies our patches and
builds the IPA. See [docs/IMPORT_UPSTREAM.md](docs/IMPORT_UPSTREAM.md).
The first build also needs `TG_API_ID` / `TG_API_HASH` repository
Secrets; the workflow fails with a clear message until they exist.

## Principles

- Stock Telegram look and navigation. No extra tabs.
- One Settings section; every extra feature has its own switch.
- Risky features are off by default, with a plain warning on first enable.
- No tracking, no analytics, no notification-reading relays.
- Local archives (deleted / edited / view-once) are encrypted on device,
  behind Face ID, and secret chats are excluded.
- Connection first: multiple proxy paths, real health checks, automatic
  failover instead of hanging on “Updating…”.

## Build

GitHub Actions workflow `.github/workflows/build.yml` clones the pinned
upstream Telegram-iOS release, applies the RafGram overlay and patches,
builds an unsigned IPA on `macos-26` with Bazel caching, and publishes a
SHA-256 checksum with each release. It reads `TG_API_ID` and
`TG_API_HASH` from repository Secrets only.
See [docs/API_ID_AR.md](docs/API_ID_AR.md) for registration steps (Arabic).

## Licence

Telegram-iOS is distributed under the GPL; RafGram keeps upstream notices
and publishes its source accordingly. RafGram name and icon are distinct
from Telegram's, as required for third-party clients.
