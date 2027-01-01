# Aeternum Browser

**Always where you left off.** An iOS browser by **MidSubSpace**, formerly Stay Browser.

| App Store name | Aeternum Browser |
|---|---|
| Home Screen label | Aeternum |
| Subtitle | Always where you left off |
| SKU | `aeternum-browser-ios` |
| Team ID | `H8J66896WZ` |
| Permanent bundle ID | `com.midsubspace.staybrowser` |
| Repository | `midsubspace/StayBrowser-IOS` |
| Minimum iOS | 26.0 |
| Accepted baseline | 1.9, GitHub unsigned Build 102 |
| Next status | Aeternum 1.9 experimental signed TestFlight |

The iOS default homepage for new users is DuckDuckGo. Previously saved homepages, tabs, sessions, cookies, bookmarks, history, clipboard entries and settings are not intentionally cleared or renamed.

The existing [unsigned IPA workflow](.github/workflows/build-ios.yml) remains for Sideloadly. The [separate signed TestFlight workflow](.github/workflows/testflight.yml) is manually triggered after creating the App Store Connect record. It never submits the app to public App Store review.

**Before using TestFlight:** read [Signing transition risks](SIGNING-MIGRATION.md). Installing a different Team ID over Sideloadly is not guaranteed to work; previous Keychain App Lock credentials may become inaccessible. **Do not uninstall your sideloaded installation.**

## Documents
- [Roadmap](ROADMAP.md)
- [Design and implementation](DESIGN.md)
- [AI coding handoff](AI-DESIGN.md)
- [Signing and data migration](SIGNING-MIGRATION.md)
- [App Store Connect / TestFlight setup](TESTFLIGHT-SETUP.md)
- [App Store support and privacy pages](https://midsubspace.github.io/StayBrowser-IOS/)
- [Builds](https://github.com/midsubspace/StayBrowser-IOS/actions)

Existing planned features are preserved. No paid services beyond the existing Apple Developer membership.


## 1.9.1 experimental: Icon customization
Owner confirmed TestFlight 1.9 (107) installed over sideloaded app with all data including clipboard history retained. New vector ouroboros compass icon family: Gold default, seven alternate colors, Appearance previews, native iOS icon switching. Vector artwork is an approximation of the generated mockups, not the original raster artwork. TestFlight and unsigned workflows remain manual. Settings overhaul remains planned. Device testing pending.


1.9.1 experimental: local portable backup and restore, plus full browser wipe. Operations queued until cold launch before Browser creation. Explicit allowlist, versioned format, clipboard validation, private tabs and opaque WebKit interaction state excluded. Unencrypted export; cookies and App Lock not transferable. Restore replaces supported data; manually export safety backup first. Wipe requires App Lock disabled and typed WIPE. Separate Dev bundle deferred until owner testing. Selective wipe and encrypted exports remain planned.
