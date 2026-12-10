import UIKit

extension Panel {
    func renderAboutDocument(_ title: String, _ body: String) {
        if title == "Changelog" || title == "Planned features" {
            let entries = body.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            var sections: [(String,String)] = []
            for line in entries {
                if line.first?.isNumber == true { sections.append((line.components(separatedBy: " — ").first ?? line, line)) }
                else if !sections.isEmpty { sections[sections.count-1].1 += "\n" + line }
            }
            for (name, text) in sections {
                let detail = UITextView(); detail.text = text; detail.textColor = .white; detail.backgroundColor = .clear; detail.font = .systemFont(ofSize: 16); detail.isEditable = false; detail.isScrollEnabled = false; detail.isHidden = true
                stack.addArrangedSubview(button(name, "chevron.down") { detail.isHidden.toggle() }); stack.addArrangedSubview(detail)
            }
        } else {
            for (i, paragraph) in body.components(separatedBy: "\n\n").enumerated() { if i > 0 { heading("Section " + String(i+1)) }; aboutText(paragraph) }
        }
        stack.addArrangedSubview(button("Copy document", "doc.on.doc") { UIPasteboard.general.string = body })
    }
    func renderSettingMatches() {
        let entries: [(String,[String])] = [
            ("General",["Change homepage"]),("Search engines",["Normal search engine","Private search engine","Custom search URL"]),
            ("Tab manager",["Title size","Thumbnail height","Card spacing","Card background brightness","Website domains","Webpage previews","High contrast","Grid","Large","List","Compact list","Full-width pinned cards","Header"]),
            ("Bookmark manager",["Title size","Icon size","Card spacing","Background brightness","Website domains","Folder counts","High contrast","Grid","Large","List","Compact list","Expanded header"]),
            ("Startup and sessions",["Startup behavior","Restore all tabs","Pinned tabs","Homepage","Last active tab","Session archive","Restore session scroll","Duplicate scroll"]),
            ("Link behavior",["Ordinary hyperlinks","External website links","New-window links","Bookmark links","History links","Long-pressed links"]),
            ("Appearance",["Status bar"]),("Toolbar appearance",["Toolbar height","Icon size","Spacing","Opacity","Color","Border","Blur","Haptics","Position","Labels"]),
            ("Full screen",["Auto hide toolbar","Scroll","Floating navigation","Reveal delay"]),("Gestures",["Corner gestures","Two-finger gestures","Toolbar gestures"]),
            ("Navigation bar",["Browser toolbar","Button actions","Button order","Reset navigation defaults"]),("Device controls",["Brightness","Volume","Flashlight","Orientation","Keep awake","Battery","Clock","Guided Access"]),
            ("History",["History retention","Automatic deletion","Manual deletion","Never delete"]),("About Stay Browser",Self.aboutDocuments.map { $0.0 } + ["Version","Build","Developer"])
        ]
        var found = false
        for (category, names) in entries {
            for name in names where (category + " " + name).localizedCaseInsensitiveContains(settingsQuery) {
                found = true; stack.addArrangedSubview(button(name + " · " + category, "magnifyingglass") { [weak self] in self?.settingsCategory = category == "About Stay Browser" && Self.aboutDocuments.contains(where: { $0.0 == name }) ? "About: " + name : category; self?.render() })
            }
        }
        if !found { heading("No matching settings") }
    }
}
