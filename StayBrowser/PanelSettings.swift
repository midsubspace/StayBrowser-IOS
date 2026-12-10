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
            for (title, icon) in [("General", "house"), ("Appearance", "paintbrush"), ("Navigation bar", "rectangle.bottomthird.inset.filled"), ("Device controls", "sun.max"), ("History", "clock")] {
                stack.addArrangedSubview(button(title, icon) { [weak self] in self?.settingsCategory = title; self?.render() })
            }
            return
        }
        heading(category)
        stack.addArrangedSubview(button("Back to settings", "chevron.left") { [weak self] in self?.settingsCategory = nil; self?.render() })
        switch category {
        case "General":
            stack.addArrangedSubview(button("Change homepage", "house") { [weak self] in self?.changeHome() })
        case "Appearance":
            stack.addArrangedSubview(button(browser.showStatus ? "Status bar: On" : "Status bar: Off", "iphone") { [weak self] in
                guard let s = self else { return }
                s.browser.defaults.set(!s.browser.showStatus, forKey: "showStatus")
                s.setNeedsStatusBarAppearanceUpdate(); s.browser.setNeedsStatusBarAppearanceUpdate(); s.render()
            })
        case "Navigation bar":
            stack.addArrangedSubview(button(browser.toolbarVisible ? "Browser toolbar: On" : "Browser toolbar: Off", "rectangle.bottomthird.inset.filled") { [weak self] in guard let s = self else { return }; s.browser.setToolbar(!s.browser.toolbarVisible); s.render() })
            let actions = [("brightness", "Screen brightness"), ("settings", "Settings"), ("bookmarks", "Bookmarks"), ("history", "Browsing history"), ("save", "Bookmark current page"), ("refresh", "Refresh page"), ("home", "Homepage"), ("newtab", "New tab"), ("none", "Disabled")]
            let selectedAction = actions.first { $0.0 == browser.menuHoldAction }?.1 ?? "Screen brightness"
            stack.addArrangedSubview(button("Menu long press: " + selectedAction, "hand.tap") { [weak self] in
                guard let s = self else { return }
                let a = UIAlertController(title: "Menu long press", message: "Choose what holding the three-dot button does.", preferredStyle: .alert)
                for (key, title) in actions {
                    a.addAction(UIAlertAction(title: title, style: .default) { _ in if let action = NavigationAction(rawValue: key) { s.browser.setMenuHoldAction(action) }; s.render() })
                }
                a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                s.present(a, animated: true)
            })
            stack.addArrangedSubview(button("Reset navigation defaults", "arrow.counterclockwise") { [weak self] in
                guard let s = self else { return }
                let a = UIAlertController(title: "Reset navigation?", message: "Bookmarks, history and tabs will not be deleted.", preferredStyle: .alert)
                a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                a.addAction(UIAlertAction(title: "Reset", style: .destructive) { _ in s.browser.resetNavigationConfiguration(); s.render() })
                s.present(a, animated: true)
            })
        case "Device controls":
            heading("Screen brightness")
            let brightnessLabel = UILabel()
            brightnessLabel.textColor = .white
            brightnessLabel.font = .monospacedDigitSystemFont(ofSize: 16, weight: .medium)
            brightnessLabel.text = "\(Int((UIScreen.main.brightness * 100).rounded()))%"
            stack.addArrangedSubview(brightnessLabel)
            let brightness = UISlider()
            brightness.minimumValue = 0
            brightness.maximumValue = 1
            brightness.value = Float(UIScreen.main.brightness)
            brightness.minimumTrackTintColor = .systemBlue
            brightness.accessibilityLabel = "Screen brightness"
            brightness.addAction(UIAction { [weak brightness, weak brightnessLabel] _ in
                guard let value = brightness?.value else { return }
                UIScreen.main.brightness = CGFloat(value)
                brightnessLabel?.text = "\(Int((value * 100).rounded()))%"
            }, for: .valueChanged)
            stack.addArrangedSubview(brightness)
        case "History":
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
