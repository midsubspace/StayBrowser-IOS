import UIKit

extension Panel {
    func renderToolbarAppearance() {
        let preview = UIStackView()
        preview.distribution = .fillEqually
        preview.heightAnchor.constraint(equalToConstant: browser.toolbarAppearance.height).isActive = true
        stack.addArrangedSubview(preview)
        func refreshPreview() {
            let style = browser.toolbarAppearance
            style.style(preview)
            preview.spacing = style.spacing
            for child in preview.arrangedSubviews { preview.removeArrangedSubview(child); child.removeFromSuperview() }
            for binding in browser.navigationConfiguration.buttons.prefix(5) {
                let b = UIButton(type: .system)
                style.style(b, binding: binding, count: browser.tabs.count)
                b.isUserInteractionEnabled = false
                preview.addArrangedSubview(b)
            }
        }
        refreshPreview()
        let style = browser.toolbarAppearance
        stack.addArrangedSubview(button(style.top ? "Position: Top" : "Position: Bottom", "arrow.up.arrow.down") { [weak self] in
            guard let s = self else { return }
            var next = s.browser.toolbarAppearance; next.top.toggle(); next.save(s.browser.defaults); s.browser.rebuildToolbar(); s.render()
        })
        func slider(_ title: String, _ key: WritableKeyPath<ToolbarAppearance, Double>, _ min: Float, _ max: Float) {
            let label = UILabel()
            label.textColor = .white
            label.text = title + ": " + String(format: "%.2f", style[keyPath: key])
            stack.addArrangedSubview(label)
            let control = UISlider()
            control.minimumValue = min; control.maximumValue = max; control.value = Float(style[keyPath: key])
            control.accessibilityLabel = title
            control.addAction(UIAction { [weak self, weak control, weak label, weak preview] _ in
                guard let s = self, let control = control else { return }
                var next = s.browser.toolbarAppearance
                next[keyPath: key] = Double(control.value)
                next.save(s.browser.defaults)
                label?.text = title + ": " + String(format: "%.2f", control.value)
                s.browser.rebuildToolbar()
                if let preview = preview {
                    next.style(preview); preview.spacing = next.spacing
                    for (view, binding) in zip(preview.arrangedSubviews, s.browser.navigationConfiguration.buttons) {
                        if let b = view as? UIButton { next.style(b, binding: binding, count: s.browser.tabs.count) }
                    }
                    preview.constraints.first(where: { $0.firstAttribute == .height && $0.secondItem == nil })?.constant = next.height
                }
            }, for: .valueChanged)
            stack.addArrangedSubview(control)
        }
        slider("Height", \.height, 35, 80)
        slider("Icon size", \.iconSize, 12, 32)
        slider("Spacing", \.spacing, 0, 20)
        slider("Background opacity", \.backgroundOpacity, 0, 1)
        slider("Icon opacity", \.iconOpacity, 0.15, 1)
        slider("Corner rounding", \.rounding, 0, 30)
        for (title, key) in [("Labels", \ToolbarAppearance.labels), ("Blur", \ToolbarAppearance.blur), ("Border", \ToolbarAppearance.border), ("Haptics", \ToolbarAppearance.haptics)] {
            stack.addArrangedSubview(button(title + (style[keyPath: key] ? ": On" : ": Off"), "switch.2") { [weak self] in
                guard let s = self else { return }
                var next = s.browser.toolbarAppearance; next[keyPath: key].toggle(); next.save(s.browser.defaults); s.browser.rebuildToolbar(); s.render()
            })
        }
        for (title, key) in [("Background color", \ToolbarAppearance.background), ("Icon color", \ToolbarAppearance.foreground)] {
            stack.addArrangedSubview(button(title + ": #" + style[keyPath: key], "paintpalette") { [weak self] in
                guard let s = self else { return }
                let a = UIAlertController(title: title, message: "Enter a six-digit RGB hex color.", preferredStyle: .alert)
                a.addTextField { $0.text = style[keyPath: key] }
                a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                a.addAction(UIAlertAction(title: "Save", style: .default) { [weak s, weak a] _ in
                    guard let s = s, let raw = a?.textFields?.first?.text else { return }
                    let hex = raw.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "#")))
                    guard hex.count == 6, UInt32(hex, radix: 16) != nil else { return }
                    var next = s.browser.toolbarAppearance; next[keyPath: key] = hex.uppercased(); next.save(s.browser.defaults); s.browser.rebuildToolbar(); s.render()
                })
                s.present(a, animated: true)
            })
        }
        for binding in browser.navigationConfiguration.buttons {
            stack.addArrangedSubview(button("Icon: " + binding.button.action.title, binding.button.symbol) { [weak self] in
                guard let s = self else { return }
                let a = UIAlertController(title: "Choose icon", message: nil, preferredStyle: .alert)
                for symbol in [binding.button.symbol, "star", "heart", "circle", "bolt", "house", "bookmark", "gearshape", "ellipsis", "arrow.clockwise", "sun.max", "globe"] {
                    a.addAction(UIAlertAction(title: symbol, style: .default) { [weak s] _ in
                        guard let s = s else { return }
                        var next = s.browser.toolbarAppearance; next.icons[binding.button.rawValue] = symbol; next.save(s.browser.defaults); s.browser.rebuildToolbar(); s.render()
                    })
                }
                a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                s.present(a, animated: true)
            })
        }
        stack.addArrangedSubview(button("Reset appearance", "arrow.counterclockwise") { [weak self] in
            guard let s = self else { return }
            ToolbarAppearance().save(s.browser.defaults); s.browser.rebuildToolbar(); s.render()
        })
    }
}
