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
                configureTabDrag(row, id: id)
                row.onMove = { [weak self] source, target in self?.browser.reorderTab(source, before: target); self?.render() }
                stack.addArrangedSubview(row)
            }
        }
    }
}

final class TabReorderRow: UIView, UIDragInteractionDelegate, UIDropInteractionDelegate {
    let id: UUID
    var onMove: ((UUID, UUID) -> Void)?
    var onDrag: ((Bool) -> Void)?
    var accepts: ((UUID) -> Bool)?
    var haptics = false
    private var edgeTimer: Timer?
    private weak var edgeScroll: UIScrollView?
    private var edgeDelta: CGFloat = 0
    deinit { edgeTimer?.invalidate() }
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
        onDrag?(true)
        let item = UIDragItem(itemProvider: NSItemProvider(object: "Tab" as NSString)); item.localObject = id; return [item]
    }
    func dragInteraction(_ interaction: UIDragInteraction, session: UIDragSession, didEndWith operation: UIDropOperation) { onDrag?(false); stopEdge() }
    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool { guard session.localDragSession != nil, let source = session.items.first?.localObject as? UUID else { return false }; return accepts?(source) ?? (source != id) }
    func stopEdge() { edgeTimer?.invalidate(); edgeTimer = nil; edgeScroll = nil; edgeDelta = 0; layer.borderWidth = 0 }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidExit session: UIDropSession) { stopEdge() }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnd session: UIDropSession) { stopEdge() }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnter session: UIDropSession) { layer.borderColor = UIColor.systemBlue.cgColor; layer.borderWidth = 2; if haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        var ancestor = superview
        while let v = ancestor {
            if let scroll = v as? UIScrollView {
                let y = session.location(in: scroll).y - scroll.contentOffset.y
                let edge: CGFloat = 75
                edgeDelta = y < edge ? -min(24, max(0, (edge-y)/edge*24)) : y > scroll.bounds.height-edge ? min(24, max(0, (y-scroll.bounds.height+edge)/edge*24)) : 0
                edgeScroll = scroll
                if edgeDelta == 0 { edgeTimer?.invalidate(); edgeTimer = nil }
                else if edgeTimer == nil {
                    let timer = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in
                        guard let s = self, let scroll = s.edgeScroll else { return }
                        let low = -scroll.adjustedContentInset.top
                        let high = max(low, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
                        scroll.contentOffset.y = min(high, max(low, scroll.contentOffset.y + s.edgeDelta))
                    }
                    edgeTimer = timer; RunLoop.main.add(timer, forMode: .common)
                }
                break
            }
            ancestor = v.superview
        }
        return UIDropProposal(operation: .move)
    }
    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
        stopEdge()
        guard let source = session.items.first?.localObject as? UUID, accepts?(source) ?? (source != id) else { return }
        DispatchQueue.main.async { [weak self] in guard let s = self else { return }; s.onMove?(source, s.id) }
    }
}
