# Stay Browser 1.5 (build 5)

Release candidate. Do not mark stable until CI and physical iPhone checks pass.

## Changes
- Configurable toolbar buttons, tap/hold actions, appearance and placement.
- Scroll auto-hide, floating menu, configurable gestures and emergency corner access.
- Device controls, brightness presets, native media volume, orientation and keep awake.
- Customizable quick controls with live device status.
- Navigation configuration regression tests added to CI.

## Installation
Download the StayBrowser-iOS artifact from the successful 1.5 workflow, extract StayBrowser.ipa, and install with Sideloadly using the exact same custom bundle identifier and Apple ID as the installed app. Do not uninstall the existing app. If a duplicate appears, stop and check the identifier.

## Device acceptance
- [ ] Existing logins, bookmarks, folders, favorites, history and tab URLs survive upgrade.
- [ ] Existing homepage, toolbar visibility, menu hold and status bar settings survive.
- [ ] Default toolbar and bookmark hold work; custom buttons reorder and persist.
- [ ] Top/bottom toolbar, appearance sliders and labels render in both orientations.
- [ ] Auto-hide and reveal do not reload Y/N or AO3; floating position persists.
- [ ] Emergency top-left triple tap works even when floating menu overlaps.
- [ ] Configured gestures work without unacceptable conflicts with scrolling, links or zoom.
- [ ] Brightness presets, native volume, keep awake, orientation and torch work; torch turns off in background.
- [ ] Quick controls reorder/hide/reset and live status resumes after returning.
- [ ] Closing last tab, opening links, share sheet and relaunch do not crash.
- [ ] Reset navigation/appearance/gestures/quick controls does not delete browsing data.

## Known limitations
No direct media volume presets, silent mode or Focus control. Guided Access is status only. Quick controls use a scrolling panel and move buttons, not drag-and-drop. Website gesture compatibility and orientation require device verification. Dark mode and translation are planned for 1.7. Restored tabs preserve URLs, not guaranteed live DOM state.
