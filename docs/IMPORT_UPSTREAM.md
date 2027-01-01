# Importing upstream Telegram-iOS

RafGram tracks the official
[TelegramMessenger/Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS)
source. A true GitHub fork would be named `Telegram-iOS`, so this repository
keeps the `rafgram` name and imports upstream explicitly:

```bash
git clone --recursive https://github.com/Rafi918/rafgram.git
cd rafgram
git remote add upstream https://github.com/TelegramMessenger/Telegram-iOS.git
git fetch upstream
# Import a pinned upstream release commit (record it in UPSTREAM.md):
git merge --allow-unrelated-histories <upstream-release-commit>
git submodule update --init --recursive
```

Rules:

- Pin every import to a specific upstream commit and record it, with the
  Telegram version, in `UPSTREAM.md`. Never import a moving branch blindly.
- Keep the RafGram diff small and marked (`// RafGram`) so monthly upstream
  merges stay reviewable. Security releases merge immediately.
- Keep upstream licence notices intact (GPL).
- Submodules are imported as upstream pins them; do not vendor random copies.
- `build-system/rafgram/generate_codesigning.py` in this repo generates
  fake-codesigning profiles for the RafGram bundle ID from upstream's
  `build-system/fake-codesigning` templates at build time. The resulting
  IPA is unsigned for distribution and must be re-signed by each user.
- App-group fallback must be verified on first re-sign (free signing breaks
  app-group names; a black screen here is a known failure mode).
