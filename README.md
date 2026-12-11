# StayBrowser-IOS
Full-screen iOS browser with persistent tabs


## Release status
Stable: 1.6 (build 6), iOS 16+. Development: 1.7, temporary iOS 26+ baseline. Build 63 owner-tested; not fully accepted.

## Known issues
### Translation | 1.7 development, Build 63
OPEN: Visible content priority (Stage 2.3). Starting translation after scrolling down still translates in document order on the owner's device. Target correction: Build 64.
OPEN: Restore original text. The Original text action fails to restore the original language on the owner's device. Target correction: Build 64. Cache clearing works and is separate from restoration.
Translation is limited to 400 eligible text nodes, each at most 5000 characters. Mixed-language filtering remains incomplete; both are planned for Build 64. Next-chapter pretranslation is planned for Build 65. Local cache can be purged by iOS; translation while reading does not imply background execution when the app is closed.

[Development roadmap](https://app.notion.com/p/43139b3335278147b38eeeedab737abf) · [Builds](https://github.com/midsubspace/StayBrowser-IOS/actions)
