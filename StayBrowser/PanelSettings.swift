import UIKit

extension Panel {
    func renderBrightness() {
        heading("Screen brightness")
        let label = UILabel()
        label.textColor = .white
        label.text = "\(Int((UIScreen.main.brightness * 100).rounded()))%"
        stack.addArrangedSubview(label)
        let slider = UISlider()
        slider.minimumValue = 0
        slider.maximumValue = 1
        slider.value = Float(UIScreen.main.brightness)
        slider.minimumTrackTintColor = .systemBlue
        slider.accessibilityLabel = "Screen brightness"
        slider.addAction(UIAction { [weak slider, weak label] _ in
            guard let value = slider?.value else { return }
            UIScreen.main.brightness = CGFloat(value)
            label?.text = "\(Int((value * 100).rounded()))%"
        }, for: .valueChanged)
        stack.addArrangedSubview(slider)
        stack.addArrangedSubview(button("Done", "xmark") { [weak self] in self?.dismiss(animated: true) })
    }
    func renderSettings() {
        guard let category = settingsCategory else {
            if !liveSearchRefresh {
                let search = UISearchBar(); search.placeholder = "Search settings"; search.text = settingsQuery; search.searchTextField.clearButtonMode = .always
                search.searchTextField.addAction(UIAction { [weak self, weak search] _ in self?.settingsQuery = search?.text ?? ""; self?.refreshSearchResults() }, for: .editingChanged)
                search.searchTextField.addAction(UIAction { [weak search] _ in search?.resignFirstResponder() }, for: .editingDidEndOnExit)
                tabHeader.addArrangedSubview(search)
            }
            heading("Settings")
            stack.addArrangedSubview(button("Back to menu", "chevron.left") { [weak self] in self?.settingsOnly = false; self?.render() })
            if !settingsQuery.isEmpty { renderSettingMatches(); return }
            let sections: [(String, [(String,String)])] = [
                ("Browsing", [("General","house"),("Website fonts","textformat"),("Website translation","globe"),("Website dark mode","moon"),("Reading positions","bookmark"),("Website sizing","textformat.size"),("Desktop browsing","desktopcomputer"),("Search engines","magnifyingglass"),("Startup and sessions","arrow.up.right.square"),("Link behavior","link")]),
                ("Managers", [("Tab manager","square.on.square"),("Bookmark manager","bookmark"),("History","clock")]),
                ("Interface", [("Appearance","paintbrush"),("Navigation bar","rectangle.bottomthird.inset.filled"),("Toolbar appearance","slider.horizontal.3"),("Full screen","arrow.up.left.and.arrow.down.right")]),
                ("Controls", [("Gestures","hand.tap"),("Device controls","sun.max"),("Quick controls","switch.2")]),
                ("Security", [("App lock","lock"),("Backup & Restore","externaldrive")]),
                ("Information", [("About Aeternum Browser","info.circle")])
            ]
            for (section, items) in sections {
                heading(section)
                for (title, icon) in items {
                    stack.addArrangedSubview(button(title, icon) { [weak self] in self?.settingsCategory = title; self?.render() })
                }
            }
            return
        }
        heading(category.replacingOccurrences(of: "About: ", with: ""))
        stack.addArrangedSubview(button(category.hasPrefix("About: ") ? "Back to About" : "Back to settings", "chevron.left") { [weak self] in
            guard let self else { return }
            if category.hasPrefix("About: ") { self.settingsCategory = "About Aeternum Browser"; self.render(); return }
            let owner = self.browser
            self.view.endEditing(true)
            self.dismiss(animated: false) { [weak owner] in
                guard let owner, owner.presentedViewController == nil else { return }
                let panel = Panel(browser: owner)
                panel.settingsOnly = true
                panel.modalPresentationStyle = .fullScreen
                owner.present(panel, animated: false)
            }
        })
        if category.hasPrefix("About: ") { if let doc = Self.aboutDocuments.first(where: { "About: " + $0.0 == category }) { renderAboutDocument(doc.0, doc.1) }; return }
        switch category {
        case "App lock": renderAppLock()
        case "Backup & Restore": renderBackupSettings()
        case "About Aeternum Browser": renderAbout()
        case "Link behavior": renderCompactLinks()
        case "Bookmark manager":
            heading("Card appearance")
            renderMarkAppearance()
            heading("Layout preferences")
            managerToggle("Compact list", key: "compactMarkList")
            managerToggle("Expanded header", key: "expandedMarkHeader")
            managerToggle("Bookmark drag haptics", key: "markDragHaptics")
        case "Startup and links", "Startup and sessions":
            renderStartupLinks()
        case "Tab manager":
            heading("Card appearance")
            renderTabAppearance()
            heading("Layout preferences")
            managerToggle("Compact list", key: "compactTabList")
            managerToggle("Full-width pinned cards", key: "widePinnedCards")
            managerToggle("Compact pinned section", key: "compactPinnedSection")
            managerToggle("List website icons", key: "tabListIcons")
            managerToggle("List single-line titles", key: "tabSingleLine")
            managerToggle("Manager drag haptics", key: "tabDragHaptics")
            let expanded = browser.defaults.bool(forKey: "expandedTabHeader")
            stack.addArrangedSubview(button(expanded ? "Header: Expanded" : "Header: Compact", "rectangle.topthird.inset.filled") { [weak self] in self?.browser.defaults.set(!expanded, forKey: "expandedTabHeader"); self?.render() })
        case "Search engines":
            renderSearchSettings()
        case "Reading positions","Website sizing","Desktop browsing": renderReadingSettings(category)
        case "Saved positions": renderSavedReading()
        case "Website dark mode": renderWebsiteDarkMode()
        case "Website translation": renderTranslationSettings()
        case "Website fonts": renderWebsiteFonts()
        case "General":
            stack.addArrangedSubview(button("Change homepage", "house") { [weak self] in self?.changeHome() })
        case "Appearance":
            renderAppIconChoices()
            stack.addArrangedSubview(button(browser.showStatus ? "Status bar: On" : "Status bar: Off", "iphone") { [weak self] in
                guard let s = self else { return }
                s.browser.defaults.set(!s.browser.showStatus, forKey: "showStatus")
                s.setNeedsStatusBarAppearanceUpdate(); s.browser.setNeedsStatusBarAppearanceUpdate(); s.render()
            })
        case "Gestures":
            renderGestureSettings()
        case "Full screen":
            renderFullscreenSettings()
        case "Toolbar appearance":
            renderToolbarAppearance()
        case "Navigation bar":
            stack.addArrangedSubview(button(browser.toolbarVisible ? "Browser toolbar: On" : "Browser toolbar: Off", "rectangle.bottomthird.inset.filled") { [weak self] in guard let s = self else { return }; s.browser.setToolbar(!s.browser.toolbarVisible); s.render() })
            renderToolbarConfiguration()
            stack.addArrangedSubview(button("Reset navigation defaults", "arrow.counterclockwise") { [weak self] in
                guard let s = self else { return }
                let a = UIAlertController(title: "Reset navigation?", message: "Bookmarks, history and tabs will not be deleted.", preferredStyle: .alert)
                a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                a.addAction(UIAlertAction(title: "Reset", style: .destructive) { _ in s.browser.resetNavigationConfiguration(); s.render() })
                s.present(a, animated: true)
            })
        case "Quick controls":
            aboutText("Choose which controls appear in the Quick Controls panel and their order.")
            renderQuickEditor()
        case "Device controls":
            renderDeviceControls()
        case "History":
            renderHistoryAppearance()
            managerToggle("Compact history rows", key: "compactHistoryRows")
            managerToggle("Expanded history header", key: "expandedHistoryHeader")
            heading("History retention")
            for (mode, label) in [("manual", "Manual deletion only"), ("never", "Never delete"), ("auto", "Automatic deletion")] {
                stack.addArrangedSubview(button(label, browser.historyMode == mode ? "checkmark.circle.fill" : "circle") { [weak self] in guard let s = self else { return }; s.browser.defaults.set(mode, forKey: "historyMode"); s.browser.pruneHistory(); s.render() })
            }
            if browser.historyMode == "auto" {
                for days in [1, 7, 30, 90, 365] {
                    stack.addArrangedSubview(button("After \(days) days", browser.historyDays == days ? "checkmark.circle.fill" : "circle") { [weak self] in guard let s = self else { return }; s.browser.defaults.set(days, forKey: "historyDays"); s.browser.pruneHistory(); s.render() })
                }
            }
        default: break
        }
    }
}

extension Panel {
    func renderTabAppearance() {
        for (key, title, fallback, low, high) in [("tabFont", "Title size", 16, 12, 24), ("tabHeight", "Thumbnail height", 140, 80, 300), ("tabSpacing", "Card spacing", 8, 4, 20), ("tabShade", "Card background brightness", 18, 8, 40)] {
            let label = UILabel(); label.textColor = .white
            let value = tabNumber(key, fallback, low, high)
            label.text = title + ": " + String(value)
            stack.addArrangedSubview(label)
            let slider = UISlider(); slider.minimumValue = Float(low); slider.maximumValue = Float(high); slider.value = Float(value)
            slider.accessibilityLabel = title
            slider.addAction(UIAction { [weak self, weak slider, weak label] _ in
                guard let s = self, let slider = slider else { return }
                let n = Int(slider.value.rounded()); s.browser.defaults.set(n, forKey: key); label?.text = title + ": " + String(n)
            }, for: .valueChanged)
            stack.addArrangedSubview(slider)
        }
        for (key, title, enabled) in [("tabDomains", "Website domains", tabDomains), ("tabPreviews", "Webpage previews", tabPreviews), ("tabContrast", "High contrast", tabContrast)] {
            stack.addArrangedSubview(button(title + (enabled ? ": On" : ": Off"), enabled ? "checkmark.circle.fill" : "circle") { [weak self] in
                self?.browser.defaults.set(!enabled, forKey: key); self?.render()
            })
        }
        for (i, name) in ["Grid", "Large", "List"].enumerated() {
            stack.addArrangedSubview(button(name, tabLayout == i ? "checkmark.circle.fill" : "circle") { [weak self] in self?.browser.defaults.set(i, forKey: "tabLayout"); self?.render() })
        }
        stack.addArrangedSubview(button("Reset tab appearance", "arrow.counterclockwise") { [weak self] in
            guard let s = self else { return }
            for key in ["tabFont", "tabHeight", "tabSpacing", "tabShade", "tabDomains", "tabPreviews", "tabContrast", "tabLayout", "compactTabList", "widePinnedCards", "expandedTabHeader", "compactPinnedSection", "tabListIcons", "tabSingleLine", "tabDragHaptics"] { s.browser.defaults.removeObject(forKey: key) }
            s.render()
        })
    }
}

extension Panel {
    func renderMarkAppearance() {
        for (key, title, fallback, low, high) in [("markFont", "Title size", 17, 12, 26), ("markSpacing", "Card spacing", 8, 4, 20), ("markShade", "Background brightness", 18, 8, 40), ("markIcon", "Icon size", 24, 16, 40)] {
            let l = UILabel(); l.textColor = .white
            let value = tabNumber(key, fallback, low, high); l.text = title + ": " + String(value); stack.addArrangedSubview(l)
            let slider = UISlider(); slider.minimumValue = Float(low); slider.maximumValue = Float(high); slider.value = Float(value); slider.accessibilityLabel = title
            slider.addAction(UIAction { [weak self, weak slider, weak l] _ in
                guard let s = self, let slider = slider else { return }; let n = Int(slider.value.rounded())
                s.browser.defaults.set(n, forKey: key); l?.text = title + ": " + String(n)
            }, for: .valueChanged); stack.addArrangedSubview(slider)
        }
        for (key, title, enabled) in [("markDomains", "Website domains", markFlag("markDomains")), ("markCounts", "Folder counts", markFlag("markCounts")), ("markContrast", "High contrast", browser.defaults.bool(forKey: "markContrast"))] {
            stack.addArrangedSubview(button(title + (enabled ? ": On" : ": Off"), enabled ? "checkmark.circle.fill" : "circle") { [weak self] in self?.browser.defaults.set(!enabled, forKey: key); self?.render() })
        }
        for (i, name) in ["Grid", "Large", "List"].enumerated() {
            stack.addArrangedSubview(button(name, markLayout == i ? "checkmark.circle.fill" : "circle") { [weak self] in self?.browser.defaults.set(i, forKey: "markLayout"); self?.render() })
        }
        stack.addArrangedSubview(button("Reset bookmark appearance", "arrow.counterclockwise") { [weak self] in
            guard let s = self else { return }
            for key in ["markFont", "markSpacing", "markShade", "markIcon", "markDomains", "markCounts", "markContrast", "markLayout", "compactMarkList", "expandedMarkHeader", "folderPickerLayout", "markSearchLocal", "markDragHaptics"] { s.browser.defaults.removeObject(forKey: key) }
            s.render()
        })
    }
}

extension Panel {
    func renderHistoryAppearance() {
        heading("History appearance")
        for (key, title, fallback, low, high) in [("historyFont", "Title size", 17, 12, 26), ("historySpacing", "Card spacing", 8, 4, 20), ("historyShade", "Background brightness", 18, 8, 40)] {
            let l = UILabel(); l.textColor = .white
            let value = tabNumber(key, fallback, low, high); l.text = title + ": " + String(value); stack.addArrangedSubview(l)
            let slider = UISlider(); slider.minimumValue = Float(low); slider.maximumValue = Float(high); slider.value = Float(value); slider.accessibilityLabel = title
            slider.addAction(UIAction { [weak self, weak slider, weak l] _ in
                guard let s = self, let slider = slider else { return }; let n = Int(slider.value.rounded())
                s.browser.defaults.set(n, forKey: key); l?.text = title + ": " + String(n)
            }, for: .valueChanged); stack.addArrangedSubview(slider)
        }
        let contrast = browser.defaults.bool(forKey: "historyContrast")
        stack.addArrangedSubview(button(contrast ? "High contrast: On" : "High contrast: Off", "circle.lefthalf.filled") { [weak self] in self?.browser.defaults.set(!contrast, forKey: "historyContrast"); self?.render() })
        stack.addArrangedSubview(button("Reset history appearance", "arrow.counterclockwise") { [weak self] in
            guard let s = self else { return }
            for key in ["historyFont", "historySpacing", "historyShade", "historyContrast", "compactHistoryRows", "expandedHistoryHeader"] { s.browser.defaults.removeObject(forKey: key) }; s.render()
        })
    }
}

extension Panel {
    func renderStartupLinks() {
        heading("On cold launch")
        for (value, title) in [("restore", "Restore all normal tabs"), ("home", "Start with homepage"), ("pinned", "Restore pinned tabs only")] {
            let current = browser.defaults.string(forKey: "startupMode") ?? "restore"
            stack.addArrangedSubview(button(title, current == value ? "checkmark.circle.fill" : "circle") { [weak self] in
                guard let s = self else { return }
                if value == "restore" { s.browser.defaults.set(value, forKey: "startupMode"); s.render(); return }
                let a = UIAlertController(title: title + "?", message: "On the next cold launch, tabs excluded by this setting will be saved in Previous session. Bookmarks and history are unchanged.", preferredStyle: .alert)
                a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                a.addAction(UIAlertAction(title: "Confirm", style: .default) { _ in s.browser.defaults.set(value, forKey: "startupMode"); s.render() }); s.present(a, animated: true)
            })
        }
        let first = browser.defaults.bool(forKey: "startupFirstTab")
        stack.addArrangedSubview(button(first ? "Select first restored tab" : "Select last active tab", "square.on.square") { [weak self] in self?.browser.defaults.set(!first, forKey: "startupFirstTab"); self?.render() })
        heading("Session recovery")
        stack.addArrangedSubview(button("Previous session (\(browser.archivedTabs.count))", "clock.arrow.circlepath") { [weak self] in self?.showArchivedTabs() })
        heading("Scroll restoration")
        aboutText("Restores approximate scroll offsets. Dynamic pages may change after loading.")
        let scroll = browser.defaults.bool(forKey: "restoreTabScroll")
        stack.addArrangedSubview(button(scroll ? "Duplicate scroll position: On" : "Duplicate scroll position: Off", "arrow.up.arrow.down") { [weak self] in self?.browser.defaults.set(!scroll, forKey: "restoreTabScroll"); self?.render() })
        let sessionScroll = browser.defaults.bool(forKey: "restoreSessionScroll")
        stack.addArrangedSubview(button(sessionScroll ? "Restore session scroll: On" : "Restore session scroll: Off", "arrow.up.arrow.down") { [weak self] in self?.browser.defaults.set(!sessionScroll, forKey: "restoreSessionScroll"); self?.render() })
        stack.addArrangedSubview(button("Reset startup preferences", "arrow.counterclockwise") { [weak self] in
            guard let s = self else { return }; for key in ["startupMode", "startupFirstTab", "restoreTabScroll", "restoreSessionScroll"] { s.browser.defaults.removeObject(forKey: key) }; s.render()
        })
    }
}
