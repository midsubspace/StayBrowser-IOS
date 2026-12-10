import UIKit

extension Panel {
    func renderAboutDocument(_ title: String, _ body: String) {
        let search = UISearchBar(); search.placeholder = "Search " + title.lowercased(); search.searchTextField.clearButtonMode = .always; search.searchBarStyle = .minimal
        stack.addArrangedSubview(search)
        let results = UIStackView(); results.axis = .vertical; results.spacing = 10; stack.addArrangedSubview(results)
        var sections: [(String,String)] = []
        for line in body.components(separatedBy: "\n") {
            if line.hasPrefix("# ") { sections.append((String(line.dropFirst(2)), "")) }
            else if sections.isEmpty { sections.append((title,line)) }
            else { sections[sections.count-1].1 += line + "\n" }
        }
        let expandable = title == "Changelog" || title == "Planned features"
        func refresh(_ query: String) {
            for v in results.arrangedSubviews { results.removeArrangedSubview(v); v.removeFromSuperview() }
            var found = false
            for (name, value) in sections where query.isEmpty || (name + " " + value).localizedCaseInsensitiveContains(query) {
                found = true
                let detail = UITextView(); detail.text = value.replacingOccurrences(of: "## ", with: "").trimmingCharacters(in: .whitespacesAndNewlines); detail.textColor = .white; detail.backgroundColor = .clear; detail.font = .preferredFont(forTextStyle: .body); detail.adjustsFontForContentSizeCategory = true; detail.isEditable = false; detail.isSelectable = true; detail.isScrollEnabled = false; detail.isHidden = expandable && query.isEmpty
                if expandable {
                    var config = UIButton.Configuration.filled(); config.title = name; config.image = UIImage(systemName: detail.isHidden ? "chevron.right" : "chevron.down"); config.imagePadding = 8; config.baseBackgroundColor = UIColor(white: 0.18, alpha: 1); config.baseForegroundColor = .white
                    let toggle = UIButton(configuration: config); toggle.contentHorizontalAlignment = .leading; toggle.titleLabel?.numberOfLines = 0
                    toggle.addAction(UIAction { [weak toggle, weak detail] _ in guard let detail = detail else { return }; detail.isHidden.toggle(); toggle?.configuration?.image = UIImage(systemName: detail.isHidden ? "chevron.right" : "chevron.down") }, for: .touchUpInside); results.addArrangedSubview(toggle)
                } else {
                    let heading = UILabel(); heading.text = name; heading.font = .preferredFont(forTextStyle: .headline); heading.textColor = .white; heading.numberOfLines = 0; results.addArrangedSubview(heading)
                }
                results.addArrangedSubview(detail)
            }
            if !found { let label = UILabel(); label.text = "No matching sections"; label.textColor = .lightGray; results.addArrangedSubview(label) }
        }
        refresh("")
        search.searchTextField.addAction(UIAction { [weak search] _ in refresh(search?.text ?? "") }, for: .editingChanged)
        search.searchTextField.addAction(UIAction { [weak search] _ in search?.resignFirstResponder() }, for: .editingDidEndOnExit)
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
