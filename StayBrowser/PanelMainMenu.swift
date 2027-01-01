import UIKit
import WebKit

extension Panel {
    func renderMainMenu() {
        heading(browser.currentIsPrivate ? "Aeternum Browser · Private" : "Aeternum Browser")
        let field = UITextField(); field.text = browser.current.url?.absoluteString; field.placeholder = "Search or enter address"
        field.delegate = browser
        field.textColor = .white; field.backgroundColor = UIColor(white: 0.18, alpha: 1); field.borderStyle = .roundedRect
        field.keyboardType = .URL; field.autocapitalizationType = .none; field.autocorrectionType = .no; field.returnKeyType = .go
        field.heightAnchor.constraint(equalToConstant: 48).isActive = true
        let go: () -> Void = { [weak self, weak field] in guard let s = self else { return }; s.browser.searchOrNavigate(field?.text ?? ""); s.dismiss(animated: true) }
        field.addAction(UIAction { _ in go() }, for: .editingDidEndOnExit); stack.addArrangedSubview(field)
        row([button("Go", "arrow.right", go), button("Done", "checkmark") { [weak self] in self?.dismiss(animated: true) }])
        row([button("Back", "chevron.left") { [weak self] in self?.browser.current.goBack(); self?.dismiss(animated: true) }, button("Forward", "chevron.right") { [weak self] in self?.browser.current.goForward(); self?.dismiss(animated: true) }])
        row([button("Home", "house") { [weak self] in guard let s = self else { return }; s.browser.navigate(s.browser.current, s.browser.currentIsPrivate ? s.browser.searchPreferences.homepage(true) : s.browser.home); s.dismiss(animated: true) }, button("Refresh", "arrow.clockwise") { [weak self] in self?.browser.current.reload(); self?.dismiss(animated: true) }])
        heading("Browse")
        row([button("Tabs", "square.on.square") { [weak self] in self?.tabsOnly = true; self?.render() }, button("Bookmarks", "bookmark") { [weak self] in self?.bookmarksOnly = true; self?.render() }])
        row([button("History", "clock") { [weak self] in self?.bookmarksOnly = true; self?.historyOnly = true; self?.render() }, button("Closed tabs", "clock.arrow.circlepath") { [weak self] in self?.tabsOnly = true; self?.closedOnly = true; self?.render() }])
        row([button("New tab", "plus") { [weak self] in guard let s = self else { return }; if s.browser.currentIsPrivate { s.browser.newPrivateTab() } else { s.browser.addTab(s.browser.home) }; s.dismiss(animated: true) }, button("Private tab", "eye.slash") { [weak self] in self?.browser.newPrivateTab(); self?.dismiss(animated: true) }])
        row([button("Translate page", "globe") { [weak self] in guard let s = self else { return }; let b = s.browser; s.dismiss(animated: true) { b.translatePage(b.current) } }, button("Original text", "arrow.counterclockwise") { [weak self] in guard let s = self else { return }; let b = s.browser; let web = b.current; s.dismiss(animated: true) { b.restoreTranslation(web) } }])
        if !browser.currentIsPrivate {
            stack.addArrangedSubview(button("Clipboard Library", "clipboard") { [weak self] in
                guard let self else { return }; self.browser.showClipboardLibrary(from: self)
            })
        }
        heading("Controls")
        row([button("Quick controls", "switch.2") { [weak self] in self?.quickOnly = true; self?.render() }, button("Settings", "gearshape") { [weak self] in self?.settingsOnly = true; self?.render() }])
        stack.addArrangedSubview(button("Bookmark current page", "star") { [weak self] in guard let s = self, let url = s.browser.current.url else { return }; s.edit(nil, name: "", url: url.absoluteString) })
        stack.addArrangedSubview(button("Add bookmark", "plus") { [weak self] in self?.edit(nil, name: "", url: "") })
    }
}
