# RafGram feature registry

Best-of-every-client, reimplemented cleanly in RafGram's own code and
identity. Nothing here is claimed as shipped until it is built and tested
on a secondary account.

## Wave 0 — clean foundation
Current upstream base, distinct name/icon, one Settings section,
per-account feature switches, app-group fallback, Actions build with
SHA-256 checksums.

## Wave 1 — connection and safe power (first priority)
Multi-path proxy system (MTProto fake-TLS + SOCKS5 with UDP for calls +
optional home/VPS path), real MTProto handshake health checks per DC,
connection racing, automatic failover with direct fallback, stuck-“Updating”
detection, Arabic connection diagnostics screen. Unlimited accounts,
Arabic fonts and RTL polish, hide stories, call confirmation, profile
ID/DC, proxy import with instant check, in-chat translation, bookmarks,
reminders, quick-reply templates, chat export, privacy/session check.

## Wave 2 — ghost, deleted, view-once (off by default, warned)
Ghost read/typing/online/story/voice with per-chat exceptions and a
“send read now” button; deleted and edited messages kept in place with
downloaded media in an encrypted local archive with search and wipe;
view-once saved to a locked on-device vault; save restricted content;
hide sponsored messages. These breach Telegram API Terms §1.4; the app
says so plainly before enabling.

## Wave 3 — content and control
Hidden chats, per-chat lock, decoy PIN, keyword filters, streamer mode,
forward without source, story saving, download manager with caps,
bulk actions with rate-limit respect, message-to-image with redaction,
chat categories.

### Novagram parity (from Rafi's screenshots, 2027-01-01)
Every feature visible in the six screenshots is registered with an
Arabic switch, clean-room reimplemented, off by default: unread
reminder (time+sound), folders, channel history button, auto-accept
join requests, share-settings link, story saving HD, translate entire
chats, accent colour, chat lock PIN/biometric, hidden chats via
long-press title, voice-to-text + recognition language + voice
translation, CarPlay (entitlement-gated), foreign numbers, disable
auto-download, ask before sending, text style, auto-text suffix,
auto-translate, translate button, translation language, ask-to-
translate on send, new alphabet, auto sticker, heart effect,
view-once by default, quick menu in chat list, forward without name,
call recording (both-party consent only), voice changer, save to
Files, stories panel, mutual contact badge, unlimited pins (1000+,
local), search settings, all accounts, jump to first message, ghost
mode button, camera picker, round video back camera / from gallery.
Status per feature (engine ready vs deep hook pending) lives in
docs/WAVE3_AR.md; nothing is claimed working before build + device.

## Wave 4 — RafGram distinction and iPhone
Iraqi-dialect AI (summarize, translate, transcribe, draft) with the
user's own key and preview-before-send; super-search over OCR, voice
transcripts and the local archive; encrypted drive save from the message
menu; honest storage cleaner; channel-admin tools; study mode;
Widget / Share / Shortcuts / Live Activities as signing allows.

## Never
Fake Premium server limits, unrestricted plugins, plain-text session
export, bundled public proxies, call recording without a consent design,
any tracking.

## Premium-adjacent requests — honest verdicts

- **Global public-post search** (Premium server feature): cannot be
  unlocked locally; the index lives on Telegram's servers. RafGram's
  substitute is a local super-search over joined chats/channels indexed
  on device, plus OCR of images/PDFs, voice-note transcripts and the
  deleted/edited archive, with optional public sources the user enables.
- **Download/upload speed:** client-side maximum — parallel parts and
  connections where the protocol allows, resume, a real download manager,
  fastest-path proxy selection, optional compression. Server-side Premium
  speed caps cannot be removed by any client; RafGram will not claim so.
- **Upload limit:** 2 GB free / 4 GB Premium is server-enforced.
  Substitute: automatic splitting above the limit with in-app reassembly
  for RafGram users, or an encrypted-drive link for everyone else.

## Link handling — honest iOS limits

- Inside RafGram, every `t.me` / `tg://` link opens internally.
- `rafgram://` is RafGram's own scheme for sharing/opening in RafGram.
- Share Extension and Shortcuts provide explicit "Open in RafGram" paths
  (subject to free-signing App ID limits).
- `t.me` Universal Links belong to official Telegram; a sideloaded fork
  cannot claim that domain. The `tg://` scheme is contested with the
  official app and iOS has no general default-app assignment for it.
- Best experience: keep RafGram as the daily client, use Share/Shortcuts
  for external links, and optionally delete the official app so `tg://`
  resolves to RafGram where iOS allows — tested, never promised.

### Fewest-tap external link opening (WhatsApp → RafGram, official app kept)

Intercepting a `t.me` tap inside WhatsApp while official Telegram is
installed is impossible under iOS Universal Links; no jailbreak, bundle
or entitlement impersonation. Fewest legitimate taps, in order:
1. Long-press the link in WhatsApp → Share → RafGram (Share Extension
   receives the t.me URL and opens the channel/message/invite/bot/user).
2. Copy the link, open RafGram: clipboard Telegram-link detection shows
   one "Open" button (only on user action, never silent clipboard reads).
3. Back Tap / Action Button / Widget / Control Center shortcut reads the
   clipboard and rewrites `t.me/...` to `rafgram://...`.
4. Safari Extension redirects t.me pages to RafGram (Safari only).
5. `tg://` registration is contested with the official app; behaviour is
   tested on device, never promised.
All link forms are handled: channel, message, invite, bot, username.

Architecture inputs and adopted/rejected external-report ideas: see docs/ARCHITECTURE_NOTES.md.

Full famous-client comparison and missing-feature registry: docs/FEATURE_REGISTRY_SOURCES_AR.md
