import UIKit

extension Panel {
    func renameTab(_ id: UUID) {
        guard let i = browser.tabRecords.firstIndex(where: { $0.id == id }) else { return }
        let a = UIAlertController(title: "Rename tab", message: "Leave blank to use the webpage title.", preferredStyle: .alert)
        a.addTextField { $0.text = self.browser.tabRecords[i].customName; $0.placeholder = self.browser.tabName(i) }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak a] _ in
            guard let s = self, let j = s.browser.tabRecords.firstIndex(where: { $0.id == id }) else { return }
            let name = a?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            s.browser.tabRecords[j].customName = name.isEmpty ? nil : name; s.browser.persistSession(); s.render()
        }); present(a, animated: true)
    }
    func confirmBulkClose(_ mode: Bool, except: UUID?) {
        let count = browser.tabRecords.filter { browser.privateTabIDs.contains($0.id) == mode && !$0.pinned && $0.id != except }.count
        let a = UIAlertController(title: "Close \(count) tabs?", message: "Applies to all \(mode ? "private" : "normal") tabs, across groups. Pinned tabs are protected.", preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Close", style: .destructive) { [weak self] _ in self?.browser.bulkClose(privateMode: mode, except: except); self?.render() })
        present(a, animated: true)
    }
    func renderTabReorder(_ visible: [Int]) {
        heading("Drag a tab to reorder")
        for pinned in [true, false] {
            let indices = visible.filter { browser.tabRecords[$0].pinned == pinned }
            if indices.isEmpty { continue }
            heading(pinned ? "Pinned" : "Unpinned")
            for i in indices {
                let id = browser.tabRecords[i].id
                let row = TabReorderRow(id: id, title: browser.tabName(i))
                row.onMove = { [weak self] source, target in self?.browser.reorderTab(source, before: target); self?.render() }
                stack.addArrangedSubview(row)
            }
        }
    }
}

final class TabReorderRow: UIView, UIDragInteractionDelegate, UIDropInteractionDelegate {
    let id: UUID
    var onMove: ((UUID, UUID) -> Void)?
    init(id: UUID, title: String, content: UIView? = nil) {
        self.id = id; super.init(frame: .zero)
        backgroundColor = UIColor(white: 0.18, alpha: 1); layer.cornerRadius = 10
        if let content = content {
            content.translatesAutoresizingMaskIntoConstraints = false; addSubview(content)
            NSLayoutConstraint.activate([content.leadingAnchor.constraint(equalTo: leadingAnchor), content.trailingAnchor.constraint(equalTo: trailingAnchor), content.topAnchor.constraint(equalTo: topAnchor), content.bottomAnchor.constraint(equalTo: bottomAnchor)])
        } else {
        let label = UILabel(); label.text = title; label.textColor = .white; label.numberOfLines = 2
        let handle = UIImageView(image: UIImage(systemName: "line.3.horizontal")); handle.tintColor = .white
        handle.widthAnchor.constraint(equalToConstant: 30).isActive = true
        let row = UIStackView(arrangedSubviews: [label, handle]); row.spacing = 8; row.alignment = .center; row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12), row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12), row.topAnchor.constraint(equalTo: topAnchor, constant: 10), row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10), heightAnchor.constraint(greaterThanOrEqualToConstant: 54)])
        }
        let drag = UIDragInteraction(delegate: self); drag.isEnabled = true; addInteraction(drag); addInteraction(UIDropInteraction(delegate: self))
    }
    required init?(coder: NSCoder) { fatalError() }
    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: UIDragSession) -> [UIDragItem] {
        let item = UIDragItem(itemProvider: NSItemProvider(object: "Tab" as NSString)); item.localObject = id; return [item]
    }
    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool { session.localDragSession != nil && session.items.first?.localObject is UUID }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        var ancestor = superview
        while let v = ancestor {
            if let scroll = v as? UIScrollView {
                let y = session.location(in: scroll).y - scroll.contentOffset.y
                let delta: CGFloat = y < 65 ? -12 : y > scroll.bounds.height - 65 ? 12 : 0
                let low = -scroll.adjustedContentInset.top
                let high = max(low, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
                if delta != 0 { scroll.contentOffset.y = min(high, max(low, scroll.contentOffset.y + delta)) }
                break
            }
            ancestor = v.superview
        }
        return UIDropProposal(operation: .move)
    }
    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
        guard let source = session.items.first?.localObject as? UUID else { return }
        DispatchQueue.main.async { [weak self] in guard let s = self else { return }; s.onMove?(source, s.id) }
    }
}
