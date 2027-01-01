import UIKit

extension Panel {
    func renderAbout() {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "Unknown"
        let build = info["CFBundleVersion"] as? String ?? "Unknown"
        let ciBuild = info["StayBrowserCIBuild"] as? String ?? "Unavailable"
        let channel = info["StayBrowserChannel"] as? String ?? "Development"
        let milestone = info["StayBrowserMilestone"] as? String ?? "Unknown"
        let candidate = info["StayBrowserCandidate"] as? String ?? "Unknown"
        let releaseDate = info["StayBrowserReleaseDate"] as? String ?? "Unknown"
        let minimum = info["MinimumOSVersion"] as? String ?? "26.0"
        let details = "Aeternum Browser\nDeveloped by MidSubSpace\nVersion: \(version)\nApp build: \(build)\nGitHub build: \(ciBuild)\nChannel: \(channel)\nDevelopment milestone: \(milestone)\nCandidate: \(candidate)\nMinimum iOS: \(minimum)\nProject started: December 7, 2026\nLatest stable version: 1.8\nRelease date: \(releaseDate)"
        if let icons = info["CFBundleIcons"] as? [String: Any], let primary = icons["CFBundlePrimaryIcon"] as? [String: Any], let names = primary["CFBundleIconFiles"] as? [String], let name = names.last, let image = UIImage(named: name) {
            let icon = UIImageView(image: image); icon.contentMode = .scaleAspectFit; icon.heightAnchor.constraint(equalToConstant: 88).isActive = true; stack.addArrangedSubview(icon)
        }
        heading("Aeternum Browser")
        let card = UIStackView(); card.axis = .vertical; card.spacing = 10; card.isLayoutMarginsRelativeArrangement = true; card.layoutMargins = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16); card.backgroundColor = UIColor(white: 0.14, alpha: 1); card.layer.cornerRadius = 14
        for line in details.split(separator: "\n").dropFirst() { let label = UILabel(); label.text = String(line); label.textColor = .white; label.font = .preferredFont(forTextStyle: .body); label.numberOfLines = 0; card.addArrangedSubview(label) }; stack.addArrangedSubview(card)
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
