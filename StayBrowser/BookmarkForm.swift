import UIKit

class BookmarkSheet: UIViewController {
    override var prefersStatusBarHidden: Bool { !UserDefaults.standard.bool(forKey: "showStatus") }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    let content = UIStackView()
    let footer = UIStackView()
    override func viewDidLoad() {
        super.viewDidLoad(); overrideUserInterfaceStyle = .dark; view.backgroundColor = .black
        let scroll = UIScrollView(); scroll.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(scroll)
        footer.axis = .horizontal; footer.spacing = 8; footer.distribution = .fillEqually; footer.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(footer)
        content.axis = .vertical; content.spacing = 12; content.translatesAutoresizingMaskIntoConstraints = false; scroll.addSubview(content)
        NSLayoutConstraint.activate([scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12), scroll.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -8), footer.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -8), footer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16), footer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16), scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor), content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -20), content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16), content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16), content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)])
    }
    func label(_ title: String) { let l = UILabel(); l.text = title; l.font = .systemFont(ofSize: content.arrangedSubviews.isEmpty ? 26 : 16, weight: .semibold); l.textColor = .white; l.numberOfLines = 0; content.addArrangedSubview(l) }
    @discardableResult func action(_ title: String, _ symbol: String, _ run: @escaping () -> Void) -> UIButton {
        var c = UIButton.Configuration.filled(); c.title = title; c.image = UIImage(systemName: symbol); c.imagePadding = 8; c.baseBackgroundColor = UIColor(red: 0.045, green: 0.075, blue: 0.12, alpha: 1); c.baseForegroundColor = .white; c.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)
        let b = UIButton(configuration: c, primaryAction: UIAction { _ in run() }); content.addArrangedSubview(b); return b
    }
    func error(_ message: String) { let a = UIAlertController(title: message, message: nil, preferredStyle: .alert); a.addAction(UIAlertAction(title: "OK", style: .default)); present(a, animated: true) }
}
final class BookmarkForm: BookmarkSheet {
    unowned let browser: Browser
    let index: Int?
    let nameField = UITextField(), urlField = UITextField()
    var destination = "", icon = "bookmark", favorite = false
    var onSave: (() -> Void)?
    init(browser: Browser, index: Int?, name: String, url: String) {
        self.browser = browser; self.index = index; super.init(nibName: nil, bundle: nil)
        nameField.text = name; urlField.text = url
        if let i = index, browser.bookmarks.indices.contains(i) { let m = browser.bookmarks[i]; destination = m.folder ?? ""; icon = m.icon ?? "bookmark"; favorite = m.favorite ?? false }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad(); label(index == nil ? "New bookmark" : "Edit bookmark")
        for (title, field) in [("Name", nameField), ("URL", urlField)] { label(title); field.borderStyle = .roundedRect; field.backgroundColor = UIColor(white: 0.18, alpha: 1); field.textColor = .white; field.placeholder = title; field.heightAnchor.constraint(equalToConstant: 44).isActive = true; content.addArrangedSubview(field) }
        urlField.keyboardType = .URL; urlField.autocapitalizationType = .none; urlField.autocorrectionType = .no
        label("Destination")
        let dest = action(destination.isEmpty ? "Root" : destination, "folder") {}
        dest.addAction(UIAction { [weak self, weak dest] _ in
            guard let s = self else { return }; s.view.endEditing(true)
            s.present(FolderBrowser(browser: s.browser, initial: s.destination) { [weak s, weak dest] path in s?.destination = path; dest?.configuration?.title = path.isEmpty ? "Root" : path }, animated: true)
        }, for: .touchUpInside)
        let icons = action("Icon: " + icon, icon) {}
        icons.menu = UIMenu(children: ["bookmark","globe","heart","book","film","star","gamecontroller","infinity"].map { value in UIAction(title: value, image: UIImage(systemName: value)) { [weak self, weak icons] _ in self?.icon = value; icons?.configuration?.title = "Icon: " + value; icons?.configuration?.image = UIImage(systemName: value) } }); icons.showsMenuAsPrimaryAction = true
        label("Favorite"); let toggle = UISwitch(); toggle.isOn = favorite; toggle.addAction(UIAction { [weak self, weak toggle] _ in self?.favorite = toggle?.isOn ?? false }, for: .valueChanged); content.addArrangedSubview(toggle)
        let save = action("Save", "checkmark") { [weak self] in self?.saveForm() }; let cancel = action("Cancel", "xmark") { [weak self] in self?.dismiss(animated: true) }; let row = UIStackView(arrangedSubviews: [cancel, save]); row.spacing = 8; row.distribution = .fillEqually; content.addArrangedSubview(row)
    }
    func saveForm() {
        let name = nameField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let raw = urlField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let url = raw.contains("://") ? raw : "https://" + raw
        guard !name.isEmpty, BrowserStorage.validURL(url) else { error("Enter a name and valid website URL"); return }
        var m = Browser.Bookmark(name: name, url: url, folder: destination, favorite: favorite, icon: icon, id: UUID(), created: Date(), modified: Date())
        if let i = index, browser.bookmarks.indices.contains(i) { m.id = browser.bookmarks[i].id; m.created = browser.bookmarks[i].created; browser.bookmarks[i] = m } else { browser.bookmarks.append(m) }
        browser.save(); dismiss(animated: true) { [onSave] in onSave?() }
    }
}
final class FolderBrowser: BookmarkSheet {
    unowned let browser: Browser
    var path: String
    let selected: (String) -> Void
    let excluded: String?
    var tree = false
    var expanded = Set<String>()
    var layout = 2
    let destinationLabel = UILabel()
    let results = UIStackView()
    let search = UISearchBar()
    init(browser: Browser, initial: String, excluding: String? = nil, selected: @escaping (String) -> Void) { self.browser = browser; path = initial; self.excluded = excluding; self.selected = selected; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }
    var folders: [String] { browser.defaults.stringArray(forKey: "folders") ?? [] }
    override func viewDidLoad() {
        super.viewDidLoad(); label("Choose destination"); layout = min(2, max(0, browser.defaults.object(forKey: "folderPickerLayout") as? Int ?? 2)); search.placeholder = "Search folders"; content.addArrangedSubview(search)
        search.searchTextField.addAction(UIAction { [weak self] _ in self?.refresh() }, for: .editingChanged)
        let layouts = UISegmentedControl(items: ["Grid","Large","List"]); layouts.selectedSegmentIndex = layout
        layouts.addAction(UIAction { [weak self, weak layouts] _ in guard let s = self else { return }; s.layout = layouts?.selectedSegmentIndex ?? 2; s.browser.defaults.set(s.layout, forKey: "folderPickerLayout"); s.refresh() }, for: .valueChanged); content.addArrangedSubview(layouts)
        let treeButton = action("Browse / Tree", "list.bullet.indent") { [weak self] in self?.tree.toggle(); self?.refresh() }
        treeButton.accessibilityHint = "Switch between folder browsing and expandable tree"
        destinationLabel.textColor = .white; destinationLabel.numberOfLines = 0; content.addArrangedSubview(destinationLabel)
        results.axis = .vertical; results.spacing = 8; content.addArrangedSubview(results)
        action("New folder", "folder.badge.plus") { [weak self] in self?.newFolder() }
        let select = action("Select here", "checkmark") { [weak self] in guard let s = self, s.allowed(s.path) else { return }; s.dismiss(animated: true) { s.selected(s.path) } }
        let cancel = action("Cancel", "xmark") { [weak self] in self?.dismiss(animated: true) }
        for b in [cancel, select] { content.removeArrangedSubview(b); b.removeFromSuperview(); footer.addArrangedSubview(b) }; refresh()
    }
    func allowed(_ target: String) -> Bool { guard let excluded = excluded else { return true }; return target != excluded && !target.hasPrefix(excluded + "/") }
    func refresh() {
        for v in results.arrangedSubviews { results.removeArrangedSubview(v); v.removeFromSuperview() }
        destinationLabel.text = "Destination: " + (path.isEmpty ? "Root" : "Root / " + path)
        let metadata = browser.defaults.dictionary(forKey: "folderMetadata") as? [String:String] ?? [:]
        func item(_ title: String, _ target: String, depth: Int = 0, branch: Bool = false) -> UIView {
            var c = UIButton.Configuration.filled(); c.title = title; c.image = UIImage(systemName: target == path ? "checkmark.circle.fill" : metadata["icon:" + target] ?? "folder.fill"); c.imagePadding = 8
            c.baseBackgroundColor = UIColor(white: 0.18, alpha: 1); c.baseForegroundColor = .white; c.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 10 + CGFloat(depth)*12, bottom: 12, trailing: 10)
            let b = UIButton(configuration: c, primaryAction: UIAction { [weak self] _ in guard let s = self, s.allowed(target) else { return }; s.path = target; s.search.text = ""; s.refresh() }); b.isEnabled = allowed(target); b.contentHorizontalAlignment = .leading; b.titleLabel?.numberOfLines = 0
            if layout == 1 && !tree { b.heightAnchor.constraint(greaterThanOrEqualToConstant: 85).isActive = true }
            if branch { let toggle = UIButton(type: .system); toggle.setImage(UIImage(systemName: expanded.contains(target) ? "chevron.down" : "chevron.right"), for: .normal); toggle.widthAnchor.constraint(equalToConstant: 44).isActive = true; toggle.addAction(UIAction { [weak self] _ in guard let s = self else { return }; if s.expanded.contains(target) { s.expanded.remove(target) } else { s.expanded.insert(target) }; s.refresh() }, for: .touchUpInside); return UIStackView(arrangedSubviews: [toggle,b]) }
            return b
        }
        results.addArrangedSubview(item("Root", ""))
        if !path.isEmpty { results.addArrangedSubview(item("Parent folder", path.split(separator: "/").dropLast().joined(separator: "/"))); var ancestor = ""; for part in path.split(separator: "/") { ancestor += (ancestor.isEmpty ? "" : "/") + String(part); results.addArrangedSubview(item("› " + ancestor, ancestor)) } }
        let q = search.text ?? ""
        func children(_ parent: String) -> [String] { folders.filter { $0.split(separator: "/").dropLast().joined(separator: "/") == parent && allowed($0) } }
        func card(_ f: String, depth: Int = 0) -> UIView {
            let count = browser.bookmarks.filter { ($0.folder ?? "") == f || ($0.folder ?? "").hasPrefix(f + "/") }.count
            let sub = children(f).count
            return item((q.isEmpty ? String(f.split(separator: "/").last ?? "") : f) + " · " + String(count) + " bookmarks · " + String(sub) + " folders", f, depth: depth, branch: tree && q.isEmpty && sub > 0)
        }
        func addTree(_ parent: String, depth: Int) { for f in children(parent) { results.addArrangedSubview(card(f, depth: depth)); if expanded.contains(f) { addTree(f, depth: depth+1) } } }
        if tree && q.isEmpty { addTree("", depth: 0); return }
        let visible = q.isEmpty ? children(path) : folders.filter { allowed($0) && $0.localizedCaseInsensitiveContains(q) }
        if visible.isEmpty { let l = UILabel(); l.text = q.isEmpty ? "No subfolders" : "No matching folders"; l.textColor = .lightGray; results.addArrangedSubview(l) }
        let columns = layout == 0 ? 2 : 1
        for i in stride(from: 0, to: visible.count, by: columns) { let row = UIStackView(); row.spacing = 8; row.distribution = .fillEqually; for f in visible[i..<min(i+columns,visible.count)] { row.addArrangedSubview(card(f)) }; if columns == 2 && row.arrangedSubviews.count == 1 { row.addArrangedSubview(UIView()) }; results.addArrangedSubview(row) }
    }
    func newFolder() {
        let a = UIAlertController(title: "New folder", message: nil, preferredStyle: .alert); a.addTextField()
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); a.addAction(UIAlertAction(title: "Create", style: .default) { [weak self, weak a] _ in
            guard let s = self, let n = a?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty, !n.contains("/") else { return }
            let p = s.path.isEmpty ? n : s.path + "/" + n; guard s.allowed(p), !s.folders.contains(p) else { return }; s.browser.defaults.set(s.folders + [p], forKey: "folders"); var metadata = s.browser.defaults.dictionary(forKey: "folderMetadata") as? [String:String] ?? [:]; metadata["id:" + p] = UUID().uuidString; metadata["date:" + p] = String(Date().timeIntervalSince1970); s.browser.defaults.set(metadata, forKey: "folderMetadata"); s.path = p; s.refresh()
        }); present(a, animated: true)
    }
}
