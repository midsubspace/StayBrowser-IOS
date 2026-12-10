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
            heading("Settings")
            stack.addArrangedSubview(button("Back to menu", "chevron.left") { [weak self] in self?.settingsOnly = false; self?.render() })
            for (title, icon) in [("General", "house"), ("Search engines", "magnifyingglass"), ("Tab manager", "square.on.square"), ("Startup and links", "arrow.up.right.square"), ("Bookmark manager", "bookmark"), ("Appearance", "paintbrush"), ("Toolbar appearance", "slider.horizontal.3"), ("Full screen", "arrow.up.left.and.arrow.down.right"), ("Gestures", "hand.tap"), ("Navigation bar", "rectangle.bottomthird.inset.filled"), ("Device controls", "sun.max"), ("History", "clock")] {
                stack.addArrangedSubview(button(title, icon) { [weak self] in self?.settingsCategory = title; self?.render() })
            }
            return
        }
        heading(category)
        stack.addArrangedSubview(button("Back to settings", "chevron.left") { [weak self] in self?.settingsCategory = nil; self?.render() })
        switch category {
        case "Bookmark manager":
            renderMarkAppearance()
        case "Startup and links":
            renderStartupLinks()
        case "Tab manager":
            renderTabAppearance()
            let expanded = browser.defaults.bool(forKey: "expandedTabHeader")
            stack.addArrangedSubview(button(expanded ? "Header: Expanded" : "Header: Compact", "rectangle.topthird.inset.filled") { [weak self] in self?.browser.defaults.set(!expanded, forKey: "expandedTabHeader"); self?.render() })
        case "Search engines":
            renderSearchSettings()
        case "General":
            stack.addArrangedSubview(button("Change homepage", "house") { [weak self] in self?.changeHome() })
        case "Appearance":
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
        case "Device controls":
            renderDeviceControls()
        case "History":
            renderHistoryAppearance()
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
            for key in ["tabFont", "tabHeight", "tabSpacing", "tabShade", "tabDomains", "tabPreviews", "tabContrast", "tabLayout"] { s.browser.defaults.removeObject(forKey: key) }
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
            for key in ["markFont", "markSpacing", "markShade", "markIcon", "markDomains", "markCounts", "markContrast", "markLayout"] { s.browser.defaults.removeObject(forKey: key) }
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
            for key in ["historyFont", "historySpacing", "historyShade", "historyContrast"] { s.browser.defaults.removeObject(forKey: key) }; s.render()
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
        stack.addArrangedSubview(button("Previous session", "clock.arrow.circlepath") { [weak self] in self?.showArchivedTabs() })
        let scroll = browser.defaults.bool(forKey: "restoreTabScroll")
        stack.addArrangedSubview(button(scroll ? "Duplicate scroll position: On" : "Duplicate scroll position: Off", "arrow.up.arrow.down") { [weak self] in self?.browser.defaults.set(!scroll, forKey: "restoreTabScroll"); self?.render() })
        for (key, title) in [("ordinaryLinkBehavior", "Ordinary hyperlinks"), ("externalLinkBehavior", "External website links"), ("bookmarkLinkBehavior", "Bookmark links"), ("historyLinkBehavior", "History links")] {
            heading(title)
            for (value, name) in [("current", "Current tab"), ("foreground", "New foreground tab"), ("background", "New background tab"), ("private", "New private tab"), ("ask", "Ask every time")] {
                let current = browser.defaults.string(forKey: key) ?? "current"
                stack.addArrangedSubview(button(name, current == value ? "checkmark.circle.fill" : "circle") { [weak self] in self?.browser.defaults.set(value, forKey: key); self?.render() })
            }
        }
        let sessionScroll = browser.defaults.bool(forKey: "restoreSessionScroll")
        stack.addArrangedSubview(button(sessionScroll ? "Restore session scroll: On" : "Restore session scroll: Off", "arrow.up.arrow.down") { [weak self] in self?.browser.defaults.set(!sessionScroll, forKey: "restoreSessionScroll"); self?.render() })
        heading("Links requesting a new window")
        for (value, title) in [("foreground", "New foreground tab"), ("background", "New background tab"), ("current", "Current tab"), ("private", "New private tab"), ("ask", "Ask every time")] {
            stack.addArrangedSubview(button(title, (browser.defaults.string(forKey: "popupBehavior") ?? "foreground") == value ? "checkmark.circle.fill" : "circle") { [weak self] in self?.browser.defaults.set(value, forKey: "popupBehavior"); self?.render() })
        }
        heading("Long-pressed links")
        for (value, title) in [("system", "Standard iOS menu"), ("current", "Current tab"), ("foreground", "New foreground tab"), ("background", "New background tab"), ("private", "New private tab"), ("ask", "Ask every time")] {
            stack.addArrangedSubview(button(title, (browser.defaults.string(forKey: "holdLinkBehavior") ?? "system") == value ? "checkmark.circle.fill" : "circle") { [weak self] in self?.browser.defaults.set(value, forKey: "holdLinkBehavior"); self?.render() })
        }
        stack.addArrangedSubview(button("Reset startup and link settings", "arrow.counterclockwise") { [weak self] in
            guard let s = self else { return }; for key in ["startupMode", "startupFirstTab", "popupBehavior", "ordinaryLinkBehavior", "externalLinkBehavior", "bookmarkLinkBehavior", "historyLinkBehavior", "restoreTabScroll", "restoreSessionScroll", "holdLinkBehavior"] { s.browser.defaults.removeObject(forKey: key) }; s.render()
        })
    }
}
