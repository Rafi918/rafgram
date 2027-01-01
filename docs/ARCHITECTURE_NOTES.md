# RafGram architecture notes

Source: an external Grok architecture report supplied by the project owner
on 2027-01-01 (`rafgram-architecture-report.md`, 311 lines), reviewed in
full against our own research. Everything below is a **design input, not
verified fact**: every file path and line number must be re-verified
against the pinned upstream commit at import time before any patch relies
on it. Closed-client claims in the report are marketing-grade and are not
relied on.

## Adopted (strongest ideas, to verify at import)

1. **Ghost has two read paths in 13.5.** Read receipts may flow through
   both the legacy `SynchronizePeerReadState` and the newer SyncCore
   executors (`SyncCoreReadStateExecutors`). Patching only one leaks
   receipts. Both must be gated, plus typing, presence, story views and
   media-consumed receipts. All ghost toggles OFF by default.
2. **Anti-delete/anti-edit funnel.** In 13.5, cloud deletes/edits are
   applied in `State/Sync/StateReplay+Messages.swift`
   (`applyDeleteMessages` / `applyEditMessage`), while secret-chat
   deletes live in a separate file. Snapshot before applying, keep
   `pts`/`qts` parsing intact, tag messages in place with media, and
   leave the secret-chat path untouched so secret chats are structurally
   excluded (plus an assertion in the vault writer).
3. **Real proxy health = MTProto handshake.** `MTProxyConnectivity`
   already probes with `req_pq_multi` → `res_pq`; a TCP ping proves
   nothing against DPI/dead proxies. Build per-DC handshake probing,
   route racing with a direct-route preference (never force a weaker
   proxy over healthy home routing), and automatic failover on top.
4. **Stuck-"Updating" watchdog.** "Updating" means the sync state
   machine is waiting on a `getDifference` chain, not just a dead
   socket. Watchdog: sync stuck + no bytes while awake and network
   satisfied → probe route → fail over / recycle transport → soft sync
   reset, with strict backoff so it never loops or drains battery.
5. **Strip extensions for the free-signing build.** Official Telegram
   bundles 6+ extensions, each eating a scarce App ID and risking
   app-group breakage under free signing. The free build ships the main
   app only (1 App ID); a full variant with Share/Widget/Intents is a
   paid-certificate option. Exact Bazel flags are **unverified** and must
   be proven on the first CI build — do not trust report flag names.
6. **Encrypted vault on SQLCipher.** Reuse the already-bundled
   `submodules/sqlcipher` for a separate vault database (deleted/edited
   archive, view-once media, OCR/transcript FTS5 for super-search),
   key in Keychain behind Face ID/passcode, per-file AES-GCM media
   blobs, excluded from backups. Decoy PIN opens a separate empty vault.
7. **Settings in both generations.** 13.5 is mid-transition (Settings
   v1 and v2, legacy sync and SyncCore). The single RafGram settings row
   must be wired into both, and RafGram code isolated in its own module
   with 1–3 line hooks so monthly upstream merges stay reviewable.
8. **Honest ceilings.** Server-enforced Premium limits (4 GB upload,
   download speed, doubled limits, global public-post search) cannot be
   unlocked locally; local substitutes only (split-and-reassemble,
   parallel download parts, local super-search). No fake Premium.
   APNs/VoIP wake/iCloud are impossible under free signing; no push
   relay that sees plaintext. Nekogram is ideas-only (trust warning:
   silent phone-number collection reported); no code from closed
   clients, ever.

## Rejected / deferred from the report

- **The week-by-week roadmap** (Waves 0–5 over 13 weeks) is too slow for
  this project. Waves stay as ordering, not as a calendar.
- **Any unverified build flag** (e.g. a named Bazel config for extension
  stripping) is treated as a hypothesis until the first `macos-26` CI
  build proves it. The report itself flags Xcode/macOS version risk for
  13.5 on current runners; first CI run is the judge.
- **Closed-client feature claims** (NovaGram, iMe, Plus, TGExtra,
  iQTele, Lead) are marketing/unverified; ideas may inspire clean
  reimplementation, nothing is copied and nothing is promised from them.
- **Line numbers** throughout the report are leads, not ground truth;
  each is re-checked against the pinned upstream commit at import.

## Upstream pin candidate

Report targets `release-13.5`. We import the newest stable upstream
release available at import time, pin its exact commit in
`UPSTREAM.md`, and verify every hook above against that tree before
patching.
