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

Foundation phase. This repository currently holds the RafGram identity,
build pipeline, feature registry and design documents. The upstream
Telegram-iOS source import is documented in
[docs/IMPORT_UPSTREAM.md](docs/IMPORT_UPSTREAM.md) and must land before the
first IPA build can succeed; the workflow fails with a clear message until
then, and until `TG_API_ID` / `TG_API_HASH` secrets are configured.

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

GitHub Actions workflow `.github/workflows/build.yml` builds an unsigned IPA
on `macos-26` with Bazel caching and publishes a SHA-256 checksum with each
release. It reads `TG_API_ID` and `TG_API_HASH` from repository Secrets only.
See [docs/API_ID_AR.md](docs/API_ID_AR.md) for registration steps (Arabic).

## Licence

Telegram-iOS is distributed under the GPL; RafGram keeps upstream notices
and publishes its source accordingly. RafGram name and icon are distinct
from Telegram's, as required for third-party clients.
