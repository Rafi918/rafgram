# Upstream pin

RafGram is a clean overlay: this repository does **not** vendor the
40k-file Telegram-iOS tree. The build workflow clones upstream at build
time, verifies the exact commit below, applies `patches/*.patch`, copies
`RafGramKit/` and `build-system/rafgram/` into the tree, then builds.

- Upstream: https://github.com/TelegramMessenger/Telegram-iOS
- Tag: `release-13.5`
- Commit: `4334a025cfdfcbf10ed5d98d5f07914797e7c19f`
- Submodules: initialised recursively at build time, as upstream pins them.

Updating upstream is deliberate: change the tag/commit here and in
`.github/workflows/build.yml` together, re-check every patch applies
(`git apply --check`), and record the new pin. Security releases are
adopted immediately. See docs/IMPORT_UPSTREAM.md.

Continuous updates: `.github/workflows/upstream-watch.yml` checks daily
for a newer upstream tag, opens a candidate Issue and dispatches a
candidate build (artifact only). This pin only moves after a green
candidate build, the checklist and a secondary-account test — full
policy in docs/UPSTREAM_UPDATES_AR.md.
