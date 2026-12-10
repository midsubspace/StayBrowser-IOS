import UIKit

extension Panel {
    func renderGestureSettings() {
        let note = UILabel()
        note.textColor = .lightGray
        note.numberOfLines = 0
        note.text = "The top-left triple tap always opens the menu when the toolbar is hidden. Other gestures are optional and may compete with website gestures."
        stack.addArrangedSubview(note)
        for kind in BrowserGesture.allCases {
            stack.addArrangedSubview(button(kind.title + ": " + browser.gestureAction(kind).title, "hand.tap") { [weak self] in
                guard let s = self else { return }
                let a = UIAlertController(title: kind.title, message: nil, preferredStyle: .alert)
                for action in NavigationAction.allCases {
                    a.addAction(UIAlertAction(title: action.title, style: .default) { [weak s] _ in
                        guard let s = s else { return }
                        s.browser.defaults.set(action.rawValue, forKey: "gesture." + kind.rawValue)
                        s.browser.installCustomGestures(); s.render()
                    })
                }
                a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                s.present(a, animated: true)
            })
        }
        for (title, key, value, minimum, maximum) in [
            ("Hold duration (seconds)", "gestureHoldDuration", browser.gestureHoldDuration, 0.25, 2.0),
            ("Corner detection size", "gestureCornerSize", Double(browser.gestureCornerSize), 32.0, 80.0)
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
                s.browser.rebuildToolbar()
            }, for: .valueChanged)
            stack.addArrangedSubview(slider)
        }
        stack.addArrangedSubview(button(browser.gestureHaptics ? "Gesture haptics: On" : "Gesture haptics: Off", "waveform") { [weak self] in
            guard let s = self else { return }
            s.browser.defaults.set(!s.browser.gestureHaptics, forKey: "gestureHaptics"); s.render()
        })
        stack.addArrangedSubview(button("Reset gestures", "arrow.counterclockwise") { [weak self] in
            guard let s = self else { return }
            for kind in BrowserGesture.allCases { s.browser.defaults.removeObject(forKey: "gesture." + kind.rawValue) }
            for key in ["gestureHoldDuration", "gestureCornerSize", "gestureHaptics"] { s.browser.defaults.removeObject(forKey: key) }
            s.browser.installCustomGestures(); s.browser.rebuildToolbar(); s.render()
        })
    }
}
