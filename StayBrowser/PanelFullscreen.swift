import UIKit

extension Panel {
    func renderFullscreenSettings() {
        stack.addArrangedSubview(button(browser.toolbarVisible ? "Toolbar: Visible" : "Toolbar: Hidden", "rectangle.bottomthird.inset.filled") { [weak self] in
            guard let s = self else { return }
            s.browser.setToolbar(!s.browser.toolbarVisible); s.render()
        })
        stack.addArrangedSubview(button(browser.autoHideToolbar ? "Auto-hide on scroll: On" : "Auto-hide on scroll: Off", "arrow.up.arrow.down") { [weak self] in
            guard let s = self else { return }
            s.browser.defaults.set(!s.browser.autoHideToolbar, forKey: "autoHideToolbar")
            s.browser.setToolbar(s.browser.toolbarVisible); s.render()
        })
        stack.addArrangedSubview(button(browser.floatingEnabled ? "Floating menu: On" : "Floating menu: Off", "ellipsis.circle") { [weak self] in
            guard let s = self else { return }
            s.browser.defaults.set(!s.browser.floatingEnabled, forKey: "floatingEnabled")
            s.browser.updateFloatingNavigation(); s.render()
        })
        stack.addArrangedSubview(button("Floating hold: " + browser.floatingHoldAction.title, "hand.tap") { [weak self] in
            guard let s = self else { return }
            let a = UIAlertController(title: "Floating menu long press", message: nil, preferredStyle: .alert)
            for action in NavigationAction.allCases {
                a.addAction(UIAlertAction(title: action.title, style: .default) { _ in
                    s.browser.defaults.set(action.rawValue, forKey: "floatingHoldAction"); s.browser.configureFloatingHold(); s.render()
                })
            }
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); s.present(a, animated: true)
        })
        for (title, key, value, minimum, maximum) in [
            ("Hide delay (seconds)", "toolbarHideDelay", browser.hideDelay, 0.0, 3.0),
            ("Floating size", "floatingSize", Double(browser.floatingSize), 36.0, 80.0),
            ("Floating opacity", "floatingOpacity", Double(browser.floatingOpacity), 0.2, 1.0)
        ] {
            let label = UILabel()
            label.textColor = .white
            label.text = title + ": " + String(format: "%.2f", value)
            stack.addArrangedSubview(label)
            let slider = UISlider()
            slider.minimumValue = Float(minimum); slider.maximumValue = Float(maximum); slider.value = Float(value)
            slider.accessibilityLabel = title
            slider.addAction(UIAction { [weak self, weak slider, weak label] _ in
                guard let s = self, let slider = slider else { return }
                s.browser.defaults.set(Double(slider.value), forKey: key)
                label?.text = title + ": " + String(format: "%.2f", slider.value)
                s.browser.cancelAutoHide()
                s.browser.updateFloatingNavigation()
            }, for: .valueChanged)
            stack.addArrangedSubview(slider)
        }
        stack.addArrangedSubview(button("Reset floating position", "arrow.counterclockwise") { [weak self] in
            guard let s = self else { return }
            s.browser.defaults.removeObject(forKey: "floatingX")
            s.browser.defaults.removeObject(forKey: "floatingY")
            s.browser.updateFloatingNavigation()
        })
        let note = UILabel()
        note.textColor = .lightGray
        note.numberOfLines = 0
        note.text = "Scroll down to hide and up to reveal when auto-hide is enabled. Drag the floating menu to move it. The top-left triple tap always opens the menu when the toolbar is hidden."
        stack.addArrangedSubview(note)
    }
}
