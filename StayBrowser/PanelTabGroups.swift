import UIKit

extension Panel {
    func renderTabGroups() {
        let groups = browser.storage.loadGroups()
        row([button("All tabs", tabGroupFilter == nil && !ungroupedTabsOnly ? "checkmark.circle.fill" : "square.on.square") { [weak self] in
            self?.tabGroupFilter = nil; self?.ungroupedTabsOnly = false; self?.render()
        }, button("Ungrouped", ungroupedTabsOnly ? "checkmark.circle.fill" : "folder") { [weak self] in
            self?.tabGroupFilter = nil; self?.ungroupedTabsOnly = true; self?.render()
        }])
        for group in groups {
            let count = browser.tabRecords.filter { $0.groupID == group.id }.count
            row([button(group.name + " (\(count))", tabGroupFilter == group.id ? "checkmark.circle.fill" : group.icon) { [weak self] in
                self?.tabGroupFilter = group.id; self?.ungroupedTabsOnly = false; self?.render()
            }, button("Options", "ellipsis") { [weak self] in self?.groupOptions(group) }])
        }
        stack.addArrangedSubview(button("New group", "folder.badge.plus") { [weak self] in self?.editTabGroup(nil) })
    }
    func editTabGroup(_ existing: BrowserTabGroup?) {
        let a = UIAlertController(title: existing == nil ? "New tab group" : "Rename group", message: nil, preferredStyle: .alert)
        a.addTextField { $0.placeholder = "Group name"; $0.text = existing?.name }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak a] _ in
            guard let s = self, let name = a?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return }
            var groups = s.browser.storage.loadGroups()
            if let existing = existing, let i = groups.firstIndex(where: { $0.id == existing.id }) { groups[i].name = name }
            else { let group = BrowserTabGroup(name: name); groups.append(group); s.tabGroupFilter = group.id; s.ungroupedTabsOnly = false }
            s.browser.storage.saveGroups(groups); s.render()
        })
        present(a, animated: true)
    }
    func groupOptions(_ group: BrowserTabGroup) {
        let a = UIAlertController(title: group.name, message: nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Rename", style: .default) { [weak self] _ in self?.editTabGroup(group) })
        a.addAction(UIAlertAction(title: "Change icon", style: .default) { [weak self] _ in self?.chooseGroupIcon(group) })
        a.addAction(UIAlertAction(title: "Delete group (keep tabs)", style: .destructive) { [weak self] _ in
            guard let s = self else { return }
            for i in s.browser.tabRecords.indices where s.browser.tabRecords[i].groupID == group.id { s.browser.tabRecords[i].groupID = nil }
            s.browser.persistSession()
            s.browser.storage.saveGroups(s.browser.storage.loadGroups().filter { $0.id != group.id })
            if s.tabGroupFilter == group.id { s.tabGroupFilter = nil }
            s.render()
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); present(a, animated: true)
    }
    func chooseGroupIcon(_ group: BrowserTabGroup) {
        let a = UIAlertController(title: "Group icon", message: "Enter an SF Symbol name or select a preset.", preferredStyle: .alert)
        a.addTextField { $0.text = group.icon; $0.autocapitalizationType = .none; $0.autocorrectionType = .no }
        func save(_ icon: String) {
            guard UIImage(systemName: icon) != nil else { return }
            var groups = browser.storage.loadGroups()
            guard let i = groups.firstIndex(where: { $0.id == group.id }) else { return }
            groups[i].icon = icon; browser.storage.saveGroups(groups); render()
        }
        for icon in ["folder","book","star","briefcase","house","gamecontroller","film","heart"] {
            a.addAction(UIAlertAction(title: icon, style: .default) { _ in save(icon) })
        }
        a.addAction(UIAlertAction(title: "Save custom", style: .default) { [weak a] _ in save(a?.textFields?.first?.text ?? "folder") })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); present(a, animated: true)
    }
    func moveTabToGroup(_ id: UUID) {
        let a = UIAlertController(title: "Move tab to group", message: nil, preferredStyle: .alert)
        func move(_ groupID: UUID?) {
            guard let i = browser.tabRecords.firstIndex(where: { $0.id == id }) else { return }
            browser.tabRecords[i].groupID = groupID; browser.persistSession(); render()
        }
        a.addAction(UIAlertAction(title: "Ungrouped", style: .default) { _ in move(nil) })
        for group in browser.storage.loadGroups() {
            a.addAction(UIAlertAction(title: group.name, style: .default) { _ in move(group.id) })
        }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); present(a, animated: true)
    }
}
