import UIKit

extension Browser {
    var searchPreferences: SearchPreferences { SearchPreferences(defaults: defaults) }
    var currentIsPrivate: Bool { tabRecords.indices.contains(selected) && privateTabIDs.contains(tabRecords[selected].id) }
    func searchOrNavigate(_ input: String) {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        if value.contains("://") || (value.contains(".") && !value.contains(" ")) { navigate(current, value) }
        else if let url = searchPreferences.url(value, privateMode: currentIsPrivate) { navigate(current, url.absoluteString) }
    }
    func newPrivateTab() { addTab(searchPreferences.homepage(true), isPrivate: true) }
}
extension Panel {
    func renderSearchSettings() {
        for mode in [false, true] {
            heading(mode ? "Private tabs" : "Normal tabs")
            for engine in SearchEngine.allCases {
                stack.addArrangedSubview(button(engine.title, browser.searchPreferences.engine(mode) == engine ? "checkmark.circle.fill" : "circle") { [weak self] in
                    guard let s = self else { return }
                    if engine == .custom { s.customSearch(mode); return }
                    s.browser.defaults.set(engine.rawValue, forKey: s.browser.searchPreferences.key(mode)); s.render()
                })
            }
        }
    }
    func customSearch(_ mode: Bool) {
        let a = UIAlertController(title: "Custom search engine", message: "Enter an HTTPS search URL containing {query}.", preferredStyle: .alert)
        a.addTextField { $0.text = self.browser.searchPreferences.template(mode); $0.autocapitalizationType = .none; $0.autocorrectionType = .no }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak a] _ in
            guard let s = self, let value = a?.textFields?.first?.text else { return }
            guard SearchPreferences.validTemplate(value) else {
                let error = UIAlertController(title: "Invalid search URL", message: "Use HTTPS and include {query}.", preferredStyle: .alert)
                error.addAction(UIAlertAction(title: "OK", style: .default)); s.present(error, animated: true); return
            }
            let key = s.browser.searchPreferences.key(mode)
            s.browser.defaults.set(value, forKey: key + ".template"); s.browser.defaults.set("custom", forKey: key); s.render()
        })
        present(a, animated: true)
    }
}
