# 1.9 Stage 1 — Clipboard Menu Prototype (Development; CI and owner device verification pending)
Use the same bundle ID and signing identity for an in-place installation. Do not uninstall.
## Owner test checklist (all pending)
- Open toolbar Search or address, long-press field, expand native edit menu if needed. Verify Cut/Copy/Paste/Select All remain available and Apple keyboard is unchanged. Insert greeting at caret, replace selected text, try URL and Unicode; multiline is disabled in single-line targets.
- Select text in Search or address and choose Save to Clipboard Library; reopen menu and insert Temporary selection 1. Verify Paste Favorite and Copy for manual Paste (then use native Paste).
- On an ordinary website with main-frame text, search and URL inputs, repeat; test textarea with multiline and selected text. Verify page handles input, no unexpected submit, and check undo. Some sites may reject synthetic input events.
- Verify password, OTP, credential forms, disabled/readonly, private tabs and noneditable content show no prototype actions. Rich contenteditable, shadow DOM and iframe editors are intentionally not supported in this stage.
- Open menu then change focus, selection, tab, navigate, or background. No stale insert/capture should occur. Background and tab switch clear temporary entries. No system pasteboard reads; direct insertion leaves prior clipboard unchanged. Manual copy is local-only and expires after two minutes.
- Check stable regressions: cookies/login, private tabs, normal tab restoration/back and forward after relaunch, app lock, Quick Controls and existing settings.
- Record device iOS version, exact CI build number, menu visibility, insertion outcomes, exclusions and failures. Keep Development until owner accepts.
## CI
Existing storage regression suite, mock DOM JavaScript contract checks, Swift compile, metadata and bundle checks, ZIP integrity and archived Info.plist comparison. No simulator or physical-device test claimed.
