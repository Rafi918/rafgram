# Security design

- Deleted/edited/view-once archive: on-device only, encrypted with a
  Keychain-held key behind Face ID, above Postbox's own encryption.
  Secret chats are excluded entirely. Per-chat opt-in/exclusion, size and
  age caps, instant wipe, encrypted export with the user's password only.
- No tracking, no analytics, no notification-reading relays. AI features
  use the user's own key with preview-before-send.
- App lock (Face ID / passcode), optional notification redaction,
  session review, never plain-text session export.
- Build chain: pinned Action SHAs, gitleaks overlay scan, SHA-256 per IPA,
  changelog matching the built commit. api_id/api_hash live only in CI
  secrets; public distribution should use per-user api_id.
- Free-signing limits are stated honestly: 7 days, 3 apps, extensions
  consume App IDs, Push/VoIP/iCloud not guaranteed.
- Ghost/deleted/view-once breach Telegram API Terms §1.4. Documented
  sanction is API cut-off after notice; switches default OFF with a plain
  warning, and testing happens on a secondary account first.
