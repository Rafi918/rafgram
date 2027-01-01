# RafGram Companion

Read-only, multi-account Telegram capture service. Each account gets its
own encrypted archive (AES-256-GCM), session, sync token, settings and
resource limits. Syncs to RafGram over Tailscale only — no public port.
Phone works without it; the companion is optional for whoever owns an
always-on device. Never host other people's sessions centrally.

Arabic operations/security/recovery guide: `../docs/COMPANION_AR.md`.
Tests: `python tests/test_companion.py`.
