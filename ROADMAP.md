# Aeternum Browser roadmap
## 1.8 Stable
Build 95 passed CI on retry and was accepted by the owner. App lock, biometrics, privacy cover and persistent regular-tab back/forward navigation. Current rollback baseline: 593d54858b89efb9811efd7f36305908ff51261a. iOS 26.0 minimum; bundle ID com.midsubspace.staybrowser.
## 1.9 — Clipboard Library (development)
1. Stage 1 prototype: Build 97 CI passed, owner confirmed menu and insertion.
2. Stage 2 combined library: persistent explicit capture, organization, nested folders, nickname/search, layouts, sorting, edit/duplicate/move/delete, favorites/pins, protected retention, manual import/export, manager and native edit-menu integration implemented.
3. Stage 2 Build 99 CI passed; owner confirmed history works but reported missing long-press menu. Clipboard menu regression candidate restores direct actions and adds fallback menu placement. Owner identified Y/N's plaintext-only story composer as the failing target; Build 101 CI passed and owner confirmed Y/N composer clipboard compatibility. Website text sizing/appearance compatibility follow-up in development; owner retest pending.
4. Deferred: opt-in automatic foreground capture, separate clipboard biometric gate, rich editors, formatted text/images and expanded integrations. Do not start Settings overhaul until owner accepts 1.9.
## 2.0 — Settings UI overhaul (deferred)
Grouped settings, improved navigation, search, consistent controls and easier toolbar action configuration. Preserve existing preferences.
## 2.1 — Additional clipboard integration (planned)
Keyboard accessory where supported; optional share extension and optional system-wide keyboard only after signing, privacy and App Store review.
## Unscheduled backlog
Bookmark tags, import/export, trash, recovery, backups and duplicate management; privacy controls, history disabling, browsing-data and cookie management; per-site CSS/JavaScript, content blocking, user agent, themes and update checker; reader mode, downloads, accessibility, automatic scrolling, find on page, pull to refresh and unified reading controls. Files in clipboard are future scope. Silent/Focus controls and favicon/group-hover work remain deferred. No automatic cloud backup commitment.
## Policy
No paid services or private Apple APIs. Plans are not release promises. Preserve stable rollback, existing data and bundle identity; require CI and owner device acceptance before stable designation.

## January 1, 2027: Aeternum Browser rebrand and TestFlight
User-facing name Aeternum Browser, Home Screen Aeternum, developer MidSubSpace, subtitle Always where you left off. The GitHub repository and `com.midsubspace.staybrowser` are unchanged. Existing keys, cookies, local files, clipboard library paths, App Lock service and browser sessions retain their identifiers. New normal homepage fallback is `https://duckduckgo.com/`; saved homepage values are never overwritten. The old icon artwork is temporarily retained until a new icon is approved. An independent, manually triggered TestFlight workflow uses Apple Distribution certificate and profile; unsigned Sideloadly builds continue. Signing transition can lock out preexisting app-lock credentials and may prevent in-place upgrades. Disable the old app lock and export data before attempting. Do not uninstall without a verified migration. Stable/production status requires device acceptance; no public review submission.

## 2.0 Settings UI overhaul (after TestFlight acceptance)
Continue planned settings improvements and all earlier deferred features, including clipboard improvements, from the existing roadmap. Do not reset the development plan or version numbering.


## 1.9.1 experimental: Icon customization
Owner confirmed TestFlight 1.9 (107) installed over sideloaded app with all data including clipboard history retained. New vector ouroboros compass icon family: Gold default, seven alternate colors, Appearance previews, native iOS icon switching. Vector artwork is an approximation of the generated mockups, not the original raster artwork. TestFlight and unsigned workflows remain manual. Settings overhaul remains planned. Device testing pending.


1.9.1 experimental: local portable backup and restore, plus full browser wipe. Operations queued until cold launch before Browser creation. Explicit allowlist, versioned format, clipboard validation, private tabs and opaque WebKit interaction state excluded. Unencrypted export; cookies and App Lock not transferable. Restore replaces supported data; manually export safety backup first. Wipe requires App Lock disabled and typed WIPE. Separate Dev bundle deferred until owner testing. Selective wipe and encrypted exports remain planned.
