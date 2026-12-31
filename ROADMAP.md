# Stay Browser roadmap
## 1.8 Stable
Build 95 passed CI on retry and was accepted by the owner. App lock, biometrics, privacy cover and persistent regular-tab back/forward navigation. Current rollback baseline: 593d54858b89efb9811efd7f36305908ff51261a. iOS 26.0 minimum; bundle ID com.midsubspace.staybrowser.
## 1.9 — Clipboard Library (development)
1. Stage 1 prototype implemented; CI and owner device verification pending. See CLIPBOARD-STAGE1-TEST.md. Persistent history remains Stage 2.
2. Persistent local clipboard history, deduplication, manual capture and optional foreground capture subject to iOS permissions.
3. Saved entries, nicknames, descriptions, tags, favorites, pins and usage dates.
4. Nested folders, icons, colors, moving, sorting, search and customizable list/grid/card layouts.
5. Long-press Clipboard Library, Save to Clipboard Library and Paste Favorite actions where supported; direct insertion into original editable field.
6. Main menu, configurable toolbar tap/hold and Quick Controls fallback.
7. Retention, private-mode exclusion, sensitive-content safeguards and optional biometric protection.
8. Manual import/export and backup; text and URLs first, images and formatted text after validation.
9. Regression tests, device acceptance and stable release.
## 2.0 — Settings UI overhaul (deferred)
Grouped settings, improved navigation, search, consistent controls and easier toolbar action configuration. Preserve existing preferences.
## 2.1 — Additional clipboard integration (planned)
Keyboard accessory where supported; optional share extension and optional system-wide keyboard only after signing, privacy and App Store review.
## Unscheduled backlog
Bookmark tags, import/export, trash, recovery, backups and duplicate management; privacy controls, history disabling, browsing-data and cookie management; per-site CSS/JavaScript, content blocking, user agent, themes and update checker; reader mode, downloads, accessibility, automatic scrolling, find on page, pull to refresh and unified reading controls. Files in clipboard are future scope. Silent/Focus controls and favicon/group-hover work remain deferred. No automatic cloud backup commitment.
## Policy
No paid services or private Apple APIs. Plans are not release promises. Preserve stable rollback, existing data and bundle identity; require CI and owner device acceptance before stable designation.
