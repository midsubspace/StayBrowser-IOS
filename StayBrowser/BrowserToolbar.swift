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
        rebuildToolbar()
    }
    func rebuildToolbar() {
        for child in chrome.arrangedSubviews {
            chrome.removeArrangedSubview(child)
            child.removeFromSuperview()
        }
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.heightAnchor.constraint(equalToConstant: 48).isActive = true
        let row = UIStackView()
        row.distribution = .fillEqually
        row.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            row.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            row.widthAnchor.constraint(greaterThanOrEqualTo: scroll.frameLayoutGuide.widthAnchor)
        ])
        for binding in navigationConfiguration.buttons {
            let b = UIButton(type: .system)
            b.tintColor = .white
            b.setImage(UIImage(systemName: binding.button.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 21)), for: .normal)
            b.accessibilityLabel = binding.tap.title
            b.accessibilityHint = binding.hold == .none ? nil : "Hold: " + binding.hold.title
            b.tag = NavigationButton.allCases.firstIndex(of: binding.button) ?? 0
            b.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            b.addAction(UIAction { [weak self] _ in self?.performButton(binding.button) }, for: .touchUpInside)
            if binding.hold != .none {
                let hold = UILongPressGestureRecognizer(target: self, action: #selector(toolbarHold(_:)))
                hold.minimumPressDuration = 0.5
                hold.cancelsTouchesInView = true
                b.addGestureRecognizer(hold)
            }
            row.addArrangedSubview(b)
        }
        chrome.addArrangedSubview(scroll)
        updateChrome()
    }
    @objc func toolbarHold(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let index = gesture.view?.tag,
              NavigationButton.allCases.indices.contains(index) else { return }
        performButton(NavigationButton.allCases[index], hold: true)
    }
}
