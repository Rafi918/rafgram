# RafGram patches

Overlay patches applied in filename order by the build workflow
(`git apply --check` then `git apply`) onto pinned Telegram-iOS 13.5.
RafGramKit/ is copied into the tree first (patch 0002 adds its BUILD).

- 0001 identity (RafGram name, rafgram:// scheme, icon) + extensions
  (ShareExtension always kept, NotificationService kept, rest stripped)
- 0002 RafGramKit Bazel module + deps
- 0003 one Arabic Settings section row
- 0004 ghost read (both paths) / typing / online / stories
- 0005 deleted/edited encrypted archive capture (secret chats excluded)
- 0006 proxy watchdog + pool adapter (soft reset, failover, direct)
- 0007 font control (always-bold, weight, size, Arabic fonts)
- 0008 unlimited local accounts

Status and honest limits: docs/WAVE1_AR.md. Nothing is claimed working
until the Bitrise build and secondary-account test pass.
- 0009 view-once/restricted/deleted-in-place with media retention
- 0010 translation/hidden chats/chat lock/hide sponsored/stories
- 0011 download manager/local super-search/templates/reminders/
  chat wallpaper/line spacing
- 0012 RafGram row in the legacy PeerInfo settings path (device path)

Status and honest limits: docs/WAVE2_AR.md.
- 0013 no allowlist entry: RafGram Postbox work lives in TelegramCore
  (0012 helper); file keeps its old name because the snapshot push cannot
  delete files in the same commit. See docs/AUDIT_AR.md.
- 0014 call confirmation at the real requestCall entry point
- 0015 edited badge «معدّلة» beside deleted badge (competitor audit 2027-01-02)
- 0016 edited badge gated by the keepEdited switch (final audit 2027-01-02)
- 0017 outgoing bold: official Bold entities at enqueue + edit,
  code/pre/custom-emoji excluded, links/mentions preserved
- 0018 free Arabic auto-translation for channels/groups (Novagram-like):
  in-chat translation bar without Premium, Arabic target by default,
  per-chat on/off from that bar, on-device Apple Translation first and
  Telegram's own server translation as fallback — no paid key, no
  third-party translator. Secret chats stay excluded upstream.
- 0019 edited history in message context menu (tap-only targeted decrypt)
- 0020 navigation stack fix: default chat navigation never stacks on a stale chat/forum list
- 0021 forward without source: official hide-sender-name flag on every
  forward at the enqueue funnel (Saved Messages excluded)
- 0022 ask before sending: voice release shows the preview draft,
  stickers confirm first (gifts already confirm natively, excluded)
- 0023 disable auto-download: one switch in both auto-download
  decisions, before the ad/sticker bypasses native switches miss
- 0024 free signing: drop NotificationServiceExtension (no APNs)
- 0025 ghost leaks: TypingDraftStop, voice consume, per-chat
  overrides, send-as-read
- 0026 keyword filters, bookmarks, local pins/folders, clean-link
  copy, EXIF strip, fallback-PIN chat menu
- 0027 Direct-first failback probe + AccountUtils defaults fallback
- 0028 streamer mode masks phone and username on the Settings header
- 0029 client-side translation without Premium unlock
- 0030 P0 hotfix: chat-open gate stays off when lock/hidden are off;
  «محذوفة» only for a real server delete of a cloud message, and a
  server re-fetch clears a stale badge; translation bar, header menu,
  and per-message Translate for foreign-language chats without Premium
- 0031 native proxy list as the store, all-accounts switcher, account
  cap 999, and cheaper account-limit reads
- 0032 account photos, QR login, connection diagnostics, sleeping
  accounts enforced at startup, call wake window
- 0033 all-accounts badge, settings share link, save to Files, jump
  to first message, race after waiting-for-network. The profile
  menu uses the already-unwrapped strongSelf, and the existing
  scrollToStartOfHistory is made public instead of redeclared.
- 0034 outgoing text options, voice translation, second timestamps
- 0035 chat-open gate recovery: unreadable privacy sets quarantine
  after successful authentication instead of looping forever; unread
  scan and keyword rules leave the per-rebuild/per-message hot paths
- 0036 tap-path diagnostics behind the hidden Diagnostics switch, and
  chat-open translation no longer waits forever for a second message
