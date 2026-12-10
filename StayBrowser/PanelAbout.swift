import UIKit

extension Panel {
    func renderAbout() {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "Unknown"
        let build = info["CFBundleVersion"] as? String ?? "Unknown"
        let details = "Stay Browser\nDeveloped by Midsubspace\nVersion: \(version)\nBuild: \(build)\nChannel: Development\nMinimum iOS: 16"
        if let icons = info["CFBundleIcons"] as? [String: Any], let primary = icons["CFBundlePrimaryIcon"] as? [String: Any], let names = primary["CFBundleIconFiles"] as? [String], let name = names.last, let image = UIImage(named: name) {
            let icon = UIImageView(image: image); icon.contentMode = .scaleAspectFit; icon.heightAnchor.constraint(equalToConstant: 88).isActive = true; stack.addArrangedSubview(icon)
        }
        heading("Stay Browser")
        for line in details.split(separator: "\n").dropFirst() { aboutText(String(line)) }
        for (title, _) in Self.aboutDocuments {
            stack.addArrangedSubview(button(title, "doc.text") { [weak self] in self?.settingsCategory = "About: " + title; self?.render() })
        }
        stack.addArrangedSubview(button("Copy application information", "doc.on.doc") { UIPasteboard.general.string = details })
        for (title, address) in [("Source code", "https://github.com/midsubspace/StayBrowser-IOS"), ("Report an issue", "https://github.com/midsubspace/StayBrowser-IOS/issues")] {
            stack.addArrangedSubview(button(title, "arrow.up.right.square") { if let url = URL(string: address) { UIApplication.shared.open(url) } })
        }
    }
    func aboutText(_ body: String) {
        let t = UITextView(); t.text = body; t.font = .systemFont(ofSize: 16); t.textColor = .white; t.backgroundColor = .clear; t.isEditable = false; t.isScrollEnabled = false; t.isSelectable = true
        stack.addArrangedSubview(t)
    }
    static var aboutDocuments: [(String, String)] { [
        ("Changelog", """
        1.6 — Development
        Advanced tab management, groups, pins, private tabs, search engines, visual managers, recently closed tabs, session recovery, link routing, bookmark editor and folder navigation.
        
        1.5
        Custom toolbar actions and appearance, fullscreen navigation, gestures, device controls and Quick Controls.
        
        1.4
        Bookmark folder selection, history retention, status bar, brightness and configurable hold actions.
        
        1.3
        Navigation toolbar, session restoration, nested bookmarks, favorites and history.
        
        1.0–1.2
        Initial fullscreen WebKit browser foundation. Detailed early release records and dates are not yet verified.
        """),
        ("Planned features", """
        1.7 — Planned: automatic scrolling, text scaling, desktop mode, find on page, pull to refresh, dark mode and translation.
        1.8 — Planned: tags, import/export, trash and local backups.
        1.9 — Planned: app lock, Face ID, passcode and advanced privacy controls.
        2.0 — Planned: per-site settings, CSS, JavaScript, content blocking, themes and update checker.
        2.1 — Planned: reader mode, downloads and accessibility.
        Plans may change.
        """),
        ("Privacy policy", """
        Draft for development builds. Stay Browser stores bookmarks, folders, settings, normal browsing history, open sessions, recently closed tabs and session archives locally. WebKit manages website cookies and storage. Optional scroll positions are stored with normal sessions. Private tabs use nonpersistent WebKit storage and are excluded from saved sessions and history; explicitly saving a bookmark can create a permanent record. Private browsing does not hide activity from websites, network operators or search providers. Device backups may retain local information. Third-party sites have their own privacy policies.
        """),
        ("Data collection policy", """
        Draft for development builds. The app uses local storage to provide browser features. Website requests and search queries are sent to the selected sites and search providers. The configured homepage also receives ordinary website requests. No dedicated developer account or analytics feature is intended; a full source audit remains pending. Local recovery copies may retain earlier records. Clearing individual records does not necessarily erase every backup. Uninstalling the app may remove local data.
        """),
        ("Terms of use", """
        Draft project terms, not professionally reviewed. Stay Browser is experimental software provided as available. Keep backups of important information. Website compatibility, availability, privacy and data retention are not guaranteed. Users are responsible for lawful use and third-party website terms. Updates may change functionality. To the extent permitted by applicable law, the software is provided without warranties; liability limitations do not override mandatory legal rights.
        """),
        ("Known issues", """
        Dynamic websites may not restore scroll positions exactly. Duplicating tabs does not copy live JavaScript state or unsaved forms. WebKit snapshots and background behavior may vary. Drag and drop and iOS beta compatibility require device testing. Sideloaded builds may require periodic signing.
        """),
        ("Acknowledgments", "Apple UIKit, WebKit, SF Symbols and Xcode; XcodeGen; GitHub Actions.")
    ] }
}
