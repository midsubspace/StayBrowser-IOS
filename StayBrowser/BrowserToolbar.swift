import UIKit
import WebKit

extension Browser {
    func setToolbar(_ visible: Bool) {
        defaults.set(visible, forKey: "toolbarVisible")
        chrome.isHidden = !visible
        corner.isHidden = visible
        for c in pageBottoms { c.isActive = false }
        pageBottoms = tabs.map { $0.bottomAnchor.constraint(equalTo: visible ? chrome.topAnchor : view.bottomAnchor) }
        NSLayoutConstraint.activate(pageBottoms)
        updateChrome()
    }
    func updateChrome() {
        guard !tabs.isEmpty else { return }
        if !addressField.isFirstResponder { addressField.text = current.url?.absoluteString ?? "" }
        tabButton.setTitle(" \(tabs.count)", for: .normal)
    }
    @objc func goAddress() {
        navigate(current, addressField.text ?? "")
        addressField.resignFirstResponder()
    }
    func setupChrome() {
        chrome.axis = .vertical
        chrome.spacing = 6
        chrome.backgroundColor = UIColor(red: 0.025, green: 0.055, blue: 0.09, alpha: 1)
        chrome.isLayoutMarginsRelativeArrangement = true
        chrome.layoutMargins = UIEdgeInsets(top: 8, left: 12, bottom: 4, right: 12)
        chrome.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(chrome)
        NSLayoutConstraint.activate([chrome.leadingAnchor.constraint(equalTo: view.leadingAnchor), chrome.trailingAnchor.constraint(equalTo: view.trailingAnchor), chrome.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)])
        addressField.backgroundColor = UIColor(white: 0.18, alpha: 1)
        addressField.layer.cornerRadius = 20
        addressField.textColor = .white
        addressField.placeholder = "Website address"
        addressField.keyboardType = .URL
        addressField.autocapitalizationType = .none
        addressField.autocorrectionType = .no
        addressField.returnKeyType = .go
        addressField.clearButtonMode = .whileEditing
        addressField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        addressField.leftViewMode = .always
        addressField.heightAnchor.constraint(equalToConstant: 44).isActive = true
        addressField.addTarget(self, action: #selector(goAddress), for: .editingDidEndOnExit)
        // URL field is in the menu.
        let row = UIStackView()
        row.distribution = .fillEqually
        row.heightAnchor.constraint(equalToConstant: 48).isActive = true
        func icon(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> UIButton {
            let b = UIButton(type: .system)
            b.tintColor = .white
            b.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 21)), for: .normal)
            b.accessibilityLabel = label
            b.addAction(UIAction { _ in action() }, for: .touchUpInside)
            return b
        }
        row.addArrangedSubview(icon("chevron.left", "Back") { [weak self] in self?.performButton(.back) })
        row.addArrangedSubview(icon("chevron.right", "Forward") { [weak self] in self?.performButton(.forward) })
        let bookmarkButton = icon("bookmark", "Bookmarks") { [weak self] in self?.performButton(.bookmarks) }
        bookmarkButton.accessibilityHint = "Hold to bookmark the current page"
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(bookmarkCurrentPage(_:)))
        hold.minimumPressDuration = 0.5
        hold.cancelsTouchesInView = true
        bookmarkButton.addGestureRecognizer(hold)
        row.addArrangedSubview(bookmarkButton)
        tabButton.tintColor = .white
        tabButton.setImage(UIImage(systemName: "square.on.square"), for: .normal)
        tabButton.accessibilityLabel = "Tabs"
        tabButton.addAction(UIAction { [weak self] _ in self?.performButton(.tabs) }, for: .touchUpInside)
        row.addArrangedSubview(tabButton)
        let menuButton = icon("ellipsis", "Menu") { [weak self] in self?.performButton(.menu) }
        menuButton.accessibilityHint = "Hold for configurable quick action"
        let menuHold = UILongPressGestureRecognizer(target: self, action: #selector(menuLongPress(_:)))
        menuHold.minimumPressDuration = 0.5
        menuHold.cancelsTouchesInView = true
        menuButton.addGestureRecognizer(menuHold)
        row.addArrangedSubview(menuButton)
        chrome.addArrangedSubview(row)
    }
}
