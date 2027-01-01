# Migration: Sideloadly to TestFlight

**Do not uninstall your existing Stay Browser / Aeternum installation.** The unchanged bundle ID `com.midsubspace.staybrowser` is necessary but insufficient to guarantee that a build signed under a different Apple Team can replace an existing sideloaded installation.

## Risk that must be addressed first
The prior Sideloadly app may be associated with a different application-identifier entitlement and Keychain access-group Team ID. The password hash in Keychain service `StayBrowser.standardLock.v1` could become inaccessible after re-signing. Meanwhile the stored preference `standardLockExpected` may remain true. This combination may **lock the app without any usable password or recovery**. App storage and WebKit cookies may also not transfer if iOS refuses in-place replacement.

## Before testing a TestFlight install
1. Open the current Sideloadly installation and **disable App Lock while you can still enter its current password**. Confirm the lock is fully disabled.
2. Open Clipboard Library, choose its manual **Export backup** option, and save the exported JSON file outside the app. The JSON is **unencrypted**, so keep it somewhere private.
3. Preserve important URLs, bookmarks, tabs, preferences and logins separately. There is not yet a full browser-data export. WebKit cookies and login state cannot currently be exported by Aeternum.
4. Keep the current installation and an unsigned IPA for recovery. Do not uninstall, replace, or attempt to defeat signing restrictions before checking the exact error.
5. Finish creating the Apple App Store Connect app record with the **same existing bundle ID**, then manually run the TestFlight workflow and let Apple process the uploaded build.
6. Try TestFlight's installation. **If iOS reports a conflict or requires removal of the old app, stop. Do not uninstall.** Report the exact message. A supported backup/migration plan is then needed.
7. If iOS does install over the old app, verify old tab sessions, browser history, bookmarks, cookies/login, custom homepage, website preferences and clipboard saved entries. Only then consider enabling App Lock again.

## Limits and security
The app's internal Swift target, UserDefaults keys, WebKit data store, clipboard storage directory (`StayBrowserClipboard`) and Keychain service are intentionally unchanged. They cannot independently guarantee data access across signing teams. A separate share/export feature for bookmarks and browser settings may need to be built before any forced uninstall. Neither CI nor App Store Connect can verify physical iPhone app-container migration. There is no cloud data-transfer service.
