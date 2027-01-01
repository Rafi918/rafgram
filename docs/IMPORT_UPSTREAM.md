# Upstream overlay design

RafGram does not import or vendor the Telegram-iOS source tree into this
repository. Pushing ~40,536 upstream files would make every review and
upstream update painful, so this repo stays a small, auditable overlay:

- `docs/` — design, feature registry, security and proxy specs.
- `RafGramKit/` — RafGram's own Swift sources.
- `patches/` — reviewed `*.patch` diffs against upstream, applied in
  filename order at build time. Mark RafGram code with `// RafGram`.
- `build-system/rafgram/` — codesigning generator for the RafGram
  bundle ID, copied into the upstream tree at build time.

## Build-time flow (`.github/workflows/build.yml`)

1. Check out this overlay repository into `overlay/`.
2. Clone `TelegramMessenger/Telegram-iOS` tag `release-13.5` into
   `upstream/` and verify HEAD equals the pinned commit
   `4334a025cfdfcbf10ed5d98d5f07914797e7c19f` (recorded in `UPSTREAM.md`).
   The build fails loudly if the tag ever moves.
3. Initialise upstream submodules recursively, as upstream pins them.
4. Copy `RafGramKit/` and `build-system/rafgram/` into the tree and
   apply every `patches/*.patch` with `git apply --check` first.
5. Generate RafGram fake-codesigning data, write the build configuration
   from `TG_API_ID` / `TG_API_HASH` repository Secrets, and build
   `release_arm64` with upstream's `build-system/Make/Make.py`.
6. Publish the unsigned IPA with a SHA-256 checksum. Each user re-signs
   it with their own certificate.

## Local development

```bash
git clone https://github.com/Rafi918/rafgram.git
git clone --branch release-13.5 https://github.com/TelegramMessenger/Telegram-iOS.git
cd Telegram-iOS && git submodule update --init --recursive
# apply overlay patches, copy RafGramKit, then build with Make.py
```

## Rules

- Pin every upstream adoption to a specific commit in `UPSTREAM.md` and
  the workflow together. Never track a moving branch.
- Keep the RafGram diff small and marked so upstream updates stay
  reviewable; adopt security releases immediately.
- Keep upstream licence notices intact (GPL). The overlay publishes its
  own source and patches accordingly.
- App-group fallback must be verified on first re-sign (free signing
  breaks app-group names; a black screen here is a known failure mode).
