import UIKit

extension Panel {
    func applyToolbarConfiguration(_ config: NavigationConfiguration) {
        guard config.save(browser.defaults) else {
            let a = UIAlertController(title: "Keep menu access", message: "At least one visible button must open the menu on tap.", preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .default))
            present(a, animated: true)
            return
        }
        browser.rebuildToolbar()
        render()
    }
    func renderToolbarConfiguration() {
        heading("Toolbar buttons")
        let config = browser.navigationConfiguration
        for (index, binding) in config.buttons.enumerated() {
            stack.addArrangedSubview(button("\(index + 1). " + binding.button.action.title + " · " + binding.tap.title, binding.button.symbol) { [weak self] in
                self?.editToolbarButton(binding.button)
            })
        }
        stack.addArrangedSubview(button("Add button", "plus.circle") { [weak self] in
            guard let s = self else { return }
            let a = UIAlertController(title: "Add toolbar button", message: nil, preferredStyle: .alert)
            for item in NavigationButton.allCases where !config.buttons.contains(where: { $0.button == item }) {
                a.addAction(UIAlertAction(title: item.action.title, style: .default) { _ in
                    var next = s.browser.navigationConfiguration
                    next.buttons.append(NavigationBinding(button: item, tap: item.action, hold: .none))
                    s.applyToolbarConfiguration(next)
                })
            }
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            s.present(a, animated: true)
        })
    }
    func editToolbarButton(_ item: NavigationButton) {
        let config = browser.navigationConfiguration
        guard let index = config.buttons.firstIndex(where: { $0.button == item }) else { return }
        let binding = config.buttons[index]
        let a = UIAlertController(title: item.action.title, message: "Tap: " + binding.tap.title + "\nHold: " + binding.hold.title, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Change tap action", style: .default) { [weak self] _ in self?.chooseToolbarAction(item, hold: false) })
        a.addAction(UIAlertAction(title: "Change hold action", style: .default) { [weak self] _ in self?.chooseToolbarAction(item, hold: true) })
        if index > 0 {
            a.addAction(UIAlertAction(title: "Move left", style: .default) { [weak self] _ in
                var next = config; next.buttons.swapAt(index, index - 1); self?.applyToolbarConfiguration(next)
            })
        }
        if index + 1 < config.buttons.count {
            a.addAction(UIAlertAction(title: "Move right", style: .default) { [weak self] _ in
                var next = config; next.buttons.swapAt(index, index + 1); self?.applyToolbarConfiguration(next)
            })
        }
        a.addAction(UIAlertAction(title: "Remove button", style: .destructive) { [weak self] _ in
            var next = config; next.buttons.remove(at: index); self?.applyToolbarConfiguration(next)
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(a, animated: true)
    }
    func chooseToolbarAction(_ item: NavigationButton, hold: Bool) {
        let a = UIAlertController(title: hold ? "Hold action" : "Tap action", message: nil, preferredStyle: .alert)
        for action in NavigationAction.allCases {
            a.addAction(UIAlertAction(title: action.title, style: .default) { [weak self] _ in
                guard let s = self else { return }
                var next = s.browser.navigationConfiguration
                guard let index = next.buttons.firstIndex(where: { $0.button == item }) else { return }
                if hold { next.buttons[index].hold = action } else { next.buttons[index].tap = action }
                s.applyToolbarConfiguration(next)
            })
        }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(a, animated: true)
    }
}
