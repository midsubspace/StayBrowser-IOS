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
    static let settingCategories = ["Backup & Restore","App lock","General","Website fonts", "Website translation","Website dark mode","Reading positions","Saved positions","Website sizing","Desktop browsing","Search engines","Tab manager","Bookmark manager","Startup and sessions","Link behavior","Appearance","Toolbar appearance","Full screen","Gestures","Navigation bar","Device controls","Quick controls","History","About Aeternum Browser"]
    func settingControls(_ root: UIView) -> [(String, UIView)] {
        if let b = root as? UIButton { return [(b.configuration?.title ?? b.title(for: .normal) ?? b.accessibilityLabel ?? "", b)] }
        if let slider = root as? UISlider { return [(slider.accessibilityLabel ?? "", slider)] }
        if let field = root as? UITextField { return [(field.accessibilityLabel ?? field.placeholder ?? "", field)] }
        if let segment = root as? UISegmentedControl { return [( (0..<segment.numberOfSegments).compactMap { segment.titleForSegment(at: $0) }.joined(separator: " / "), segment)] }
        return root.subviews.flatMap { settingControls($0) }
    }
    func renderSettingMatches() {
        let keywords = ["Website dark mode":"dark light amoled sepia contrast brightness color theme image","Website fonts":"opendyslexic dyslexia reading font typeface size weight spacing", "General":"home start page address", "Search engines":"google duckduckgo bing brave yahoo custom query private", "Tab manager":"tabs pin group grid list drag preview thumbnail", "Bookmark manager":"folder favorite bookmark icon sort", "Startup and sessions":"restore recovery archive scroll launch", "Link behavior":"popup external hyperlink background foreground private long press", "Appearance":"status bar", "Toolbar appearance":"color opacity size border blur haptic", "Full screen":"immersive hide floating scroll", "Gestures":"tap swipe corner", "Navigation bar":"toolbar button action order", "Device controls":"brightness volume flashlight torch orientation battery clock guided access", "Quick controls":"customize reorder hide add brightness presets", "History":"retention delete visits", "About Aeternum Browser":"privacy terms data collection developer version roadmap"]
        let words = settingsQuery.lowercased().split(whereSeparator: { $0.isWhitespace })
        var found = false
        for category in Self.settingCategories {
            let probe = Panel(browser: browser)
            probe.settingsCategory = category
            probe.renderSettings()
            var seen = Set<String>()
            for (name, _) in probe.settingControls(probe.stack) where !name.isEmpty && !name.hasPrefix("Back to") && seen.insert(name).inserted {
                let searchable = (name + " " + category + " " + (keywords[category] ?? "")).lowercased()
                guard words.allSatisfy({ searchable.contains($0) }) else { continue }
                found = true
                stack.addArrangedSubview(button(name + " · " + category, "magnifyingglass") { [weak self] in
                    guard let s = self else { return }
                    s.settingsCategory = category == "About Aeternum Browser" && Self.aboutDocuments.contains(where: { $0.0 == name }) ? "About: " + name : category
                    s.settingFocus = name; s.render()
                })
            }
        }
        if !found { heading("No matching settings") }
    }
    func focusSettingIfNeeded() {
        guard let name = settingFocus else { return }; settingFocus = nil
        guard let target = settingControls(stack).first(where: { $0.0 == name })?.1, let scroll = settingScroll else { return }
        view.layoutIfNeeded()
        let rect = target.convert(target.bounds, to: scroll).insetBy(dx: 0, dy: -12)
        scroll.scrollRectToVisible(rect, animated: false)
        let border = target.layer.borderColor, width = target.layer.borderWidth
        target.layer.borderColor = UIColor.systemYellow.cgColor; target.layer.borderWidth = 2
        UIAccessibility.post(notification: .layoutChanged, argument: target)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak target] in target?.layer.borderColor = border; target?.layer.borderWidth = width }
    }
}
