# Stay Browser 1.9 Stage 2 — owner test checklist
Build status: Development; CI and owner device validation pending. Install over existing app using the same bundle and signing identity.
- In a normal website text field select text and Save to Clipboard Library. Open main menu → Clipboard Library. Verify the text, then fully close and reopen the app, switch tabs, restart device, and confirm persistence. Stage 1 temporary entries are not recoverable.
- Create a named multiline entry; add description, tags, favorite, pin and saved flag. Create parent/subfolder, edit its icon/color and move entry. Verify search and each layout/sort. Duplicate and edit a copy. Delete folder: children reparent; entry retained.
- Choose saved/favorite entries from long-press menu. Direct insert at caret and replace selection. Test multiline textarea and no multiline insertion in single-line field. Verify Copy for manual Paste and use counts. Manager copy works even for entries not in quick menu.
- Verify capture deduplication, unlimited default retention, apply count/day history limits, and clear unprotected history while protected entries survive.
- Export JSON to Files; merge same backup twice (no duplicated IDs); import invalid/oversized file (no changes); inspect manual export warning. Protect exported files.
- Verify private tab cannot access manager or capture/insert; password/OTP and credential fields remain excluded. Confirm no automatic pasteboard access and Apple keyboard remains. App Lock cover, regular cookies, tabs, back/forward and other controls continue working.
- Test main menu, customizable toolbar tap/hold, Quick Controls. Record iOS version, build, failures and screenshot if applicable.
- CI runs existing storage tests, persistent clipboard model tests, existing mock WebKit contract tests, Swift compilation and unsigned IPA metadata/archive verification.

## Build 99 long-press regression retest
Use the same normal website and ordinary text box that worked in Build 97. Test caret-only long press and selected-text menu; check Clipboard Library, direct recent entries, Paste Recent/Favorite and Save to Clipboard Library. Test empty library separately without deleting real history (e.g. a disposable test install). Check native Search/address field, textarea, and exclusions. Owner confirmation pending.


## Plain-text editor compatibility retest
- In a normal Y/N story chat (not private), focus the message bar. Long-press at a caret and check Clipboard Library/Paste Recent or Favorite; swipe/tap the edit menu arrow if needed. Do not publish the private story link.
- Paste a disposable saved single-line entry and a multiline Unicode entry, check the composer content and normal typing/undo; do not send the message. Select a word and replace it; explicitly save a selection and confirm persistence after relaunch.
- Verify Apple Cut/Copy/Paste still work. If insertion is rejected, use Copy for manual Paste. Verify no wrong-field insertion after focus changes, selection changes, navigation or backgrounding.
- Retest ordinary text fields, textareas, password/OTP, private tabs and excluded rich contenteditable/frame editors. No owner pass claimed until observed.
