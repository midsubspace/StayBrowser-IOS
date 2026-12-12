import UIKit
import WebKit

// Deliberately separate controller: never instantiates Browser or reads its stores.
final class TemporaryBrowser: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private let store = WKWebsiteDataStore.nonPersistent()
    private var web: WKWebView!
    private let address = UITextField()
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        overrideUserInterfaceStyle = .dark
        let config = WKWebViewConfiguration(); config.websiteDataStore = store
        web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = self; web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        address.borderStyle = .roundedRect; address.placeholder = "Website address or search"
        address.autocorrectionType = .no; address.autocapitalizationType = .none
        address.keyboardType = .URL; address.returnKeyType = .go
        address.addTarget(self, action: #selector(go), for: .editingDidEndOnExit)
        let row = UIStackView(); row.distribution = .fillEqually
        for (title, action) in [("Back", { [weak self] in self?.web.goBack(); }), ("Forward", { [weak self] in self?.web.goForward(); }), ("Home", { [weak self] in self?.home(); }), ("Reload", { [weak self] in self?.web.reload(); })] as [(String, () -> Void)] {
            let button = UIButton(type: .system); button.setTitle(title, for: .normal)
            button.addAction(UIAction { _ in action() }, for: .touchUpInside); row.addArrangedSubview(button)
        }
        let stack = UIStackView(arrangedSubviews: [address,row,web]); stack.axis = .vertical; stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(stack)
        NSLayoutConstraint.activate([stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),stack.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),stack.trailingAnchor.constraint(equalTo: view.trailingAnchor),address.heightAnchor.constraint(equalToConstant:44),row.heightAnchor.constraint(equalToConstant:44)])
        home()
    }
    private func home() { if let url = URL(string:"https://midsubspace.com/phone") { web.load(URLRequest(url:url)) } }
    @objc private func go() {
        let input = address.text ?? ""; address.text = ""; address.resignFirstResponder()
        guard let app = UIApplication.shared.delegate as? AppDelegate else { return }
        let prefix = UserDefaults.standard.string(forKey:"hiddenPrefix") ?? "q"
        if input.hasPrefix(prefix), AppLock.shared.verify(String(input.dropFirst(prefix.count))) {
            app.openPersonalSession(); return
        }
        let value = input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        let candidate = value.contains("://") ? value : "https://" + value
        if !value.contains(where: { $0.isWhitespace }), value.contains("."), BrowserStorage.validURL(candidate), let url = URL(string:candidate) { web.load(URLRequest(url:url)); return }
        var search = URLComponents(string:"https://duckduckgo.com/")!
        search.queryItems = [URLQueryItem(name:"q",value:value)]
        if let url = search.url { web.load(URLRequest(url:url)) }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { if !address.isFirstResponder { address.text = webView.url?.absoluteString } }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.request.httpMethod == "GET" { webView.load(navigationAction.request) }; return nil
    }
    func discard() { if isViewLoaded { address.text = ""; web.stopLoading(); web.navigationDelegate = nil; web.uiDelegate = nil; web.removeFromSuperview(); web = nil } }
}
extension Panel {
    func renderHiddenCandidate() {
        aboutText("Experimental hidden session. Uses your existing app-lock credential. Temporary browser is single-tab and does not have the full settings interface. Incorrect codes are sent to search. No recovery or encryption yet.")
        let enabled = browser.defaults.bool(forKey:"hiddenMode")
        stack.addArrangedSubview(button("Unlock prefix: " + (browser.defaults.string(forKey:"hiddenPrefix") ?? "q"),"key") { [weak self] in
            guard let self else { return }
            let a = UIAlertController(title:"Secret prefix",message:"Use 1–8 ASCII letters.",preferredStyle:.alert)
            a.addTextField { $0.text = self.browser.defaults.string(forKey:"hiddenPrefix") ?? "q"; $0.autocapitalizationType = .none; $0.autocorrectionType = .no }
            a.addAction(UIAlertAction(title:"Cancel",style:.cancel))
            a.addAction(UIAlertAction(title:"Save",style:.default) { [weak self, weak a] _ in
                guard let self, let p = a?.textFields?.first?.text, (1...8).contains(p.utf8.count), p.utf8.allSatisfy({ (65...90).contains($0) || (97...122).contains($0) }) else { return }
                self.browser.defaults.set(p,forKey:"hiddenPrefix"); self.render()
            }); self.present(a,animated:true)
        })
        stack.addArrangedSubview(button(enabled ? "Disable hidden mode" : "Enable hidden mode","lock") { [weak self] in
            guard let self else { return }
            let a = UIAlertController(title:enabled ? "Disable hidden mode?" : "Enable experimental hidden mode?",message:enabled ? "Personal browsing remains intact. Standard app lock stays enabled." : "Set an app-lock PIN/password first. Remember the prefix and credential; recovery is not available.",preferredStyle:.alert)
            a.addAction(UIAlertAction(title:"Cancel",style:.cancel))
            a.addAction(UIAlertAction(title:"Confirm",style:.default) { [weak self] _ in
                guard let self else { return }
                guard enabled || AppLock.shared.enabled else { return }
                self.browser.defaults.set(!enabled,forKey:"hiddenMode"); self.render()
            }); self.present(a,animated:true)
        })
        if enabled { stack.addArrangedSubview(button("Return to default browser","lock.fill") { (UIApplication.shared.delegate as? AppDelegate)?.openTemporarySession() }) }
    }
}
