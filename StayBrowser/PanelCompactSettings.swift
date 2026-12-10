import UIKit

extension Panel {
    func managerToggle(_ title: String, key: String) {
        let on = browser.defaults.bool(forKey: key)
        stack.addArrangedSubview(button(title + (on ? ": On" : ": Off"), on ? "checkmark.circle.fill" : "circle") { [weak self] in self?.browser.defaults.set(!on, forKey: key); self?.render() })
    }
    func renderCompactLinks() {
        let options = [("current","Current tab"),("foreground","Foreground tab"),("background","Background tab"),("private","Private tab"),("ask","Ask every time")]
        let rows = [("ordinaryLinkBehavior","Ordinary hyperlinks","current"),("externalLinkBehavior","External website links","current"),("popupBehavior","New-window links","foreground"),("bookmarkLinkBehavior","Bookmark links","current"),("historyLinkBehavior","History links","current"),("holdLinkBehavior","Long-pressed links","system")]
        for (key,title,fallback) in rows {
            let choices = options + (key == "holdLinkBehavior" ? [("system","Standard iOS menu")] : [])
            let current = browser.defaults.string(forKey: key) ?? fallback
            let display = key == "externalLinkBehavior" && browser.defaults.object(forKey: key) == nil ? "Follow ordinary rule" : (choices.first { $0.0 == current }?.1 ?? current)
            let b = button(title + ": " + display, "chevron.down") {}
            b.menu = UIMenu(children: choices.map { value,name in UIAction(title: name, state: current == value && !(key == "externalLinkBehavior" && self.browser.defaults.object(forKey: key) == nil) ? .on : .off) { [weak self] _ in self?.browser.defaults.set(value, forKey: key); self?.render() } } + [UIAction(title: key == "externalLinkBehavior" ? "Follow ordinary rule" : "Reset to default") { [weak self] _ in self?.browser.defaults.removeObject(forKey: key); self?.render() }]); b.showsMenuAsPrimaryAction = true; stack.addArrangedSubview(b)
        }
        aboutText("Private tabs inherit private browsing when opening ordinary foreground or background tabs. Long-press settings control the menu choices, not automatic navigation. New-window links are separate from ordinary links.")
        aboutText("An explicitly selected external website rule overrides the ordinary hyperlink rule when the host changes.")
        stack.addArrangedSubview(button("Reset link preferences", "arrow.counterclockwise") { [weak self] in guard let s = self else { return }; for (key,_,_) in rows { s.browser.defaults.removeObject(forKey: key) }; s.render() })
    }
}
