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
    static var aboutDocuments: [(String, String)] {
        [("Changelog","Changelog"),("Planned features","PlannedFeatures"),("Privacy policy","PrivacyPolicy"),("Data collection policy","DataCollectionPolicy"),("Terms of use","TermsOfUse"),("Known issues","KnownIssues"),("Acknowledgments","Acknowledgments")].map { title, file in
            let url = Bundle.main.url(forResource: file, withExtension: "txt", subdirectory: "Documentation") ?? Bundle.main.url(forResource: file, withExtension: "txt")
            let body = url.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "Document unavailable in this build. Please report the packaging issue."
            return (title, body)
        }
    }
}
