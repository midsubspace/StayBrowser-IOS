import UIKit
import WebKit
import SwiftUI
import Translation
import NaturalLanguage

struct PageTranslationWorker: View {
    let texts: [String]
    let target: String
    let source: String?
    let finish: (Result<[String], Error>) -> Void
    @State private var configuration: TranslationSession.Configuration?
    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text("Translating website…")
            Text("Apple may ask to download language models.").font(.footnote)
        }.padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.regularMaterial)
            .translationTask(configuration) { session in
                do {
                    try await session.prepareTranslation()
                    let requests = texts.enumerated().map { TranslationSession.Request(sourceText: $0.element, clientIdentifier: String($0.offset)) }
                    let responses = try await session.translations(from: requests)
                    let ordered = responses.sorted { (Int($0.clientIdentifier ?? "") ?? 0) < (Int($1.clientIdentifier ?? "") ?? 0) }
                    finish(.success(ordered.map(\.targetText)))
                } catch { finish(.failure(error)) }
            }
            .onAppear { configuration = .init(source: source.map { Locale.Language(identifier: $0) }, target: Locale.Language(identifier: target)) }
    }
}

extension Browser {
    func translatePage(_ web: WKWebView, automatic: Bool = false) {
        guard !tabs.isEmpty, web === current, translationHost == nil else { if !automatic { translationMessage("Translation is already running or no page is selected.") }; return }
        let target = defaults.string(forKey: "translationTarget") ?? "en"
        let url = web.url
        Task { @MainActor in
            do {
                let result = try await web.callAsyncJavaScript("""
                    if (!document.body) return [];
                    const previous = window.__stayTranslation;
                    if (previous) { previous.nodes.forEach((n,i)=>{if(n.isConnected && n.data===previous.applied[i]) n.data=previous.originals[i];}); delete window.__stayTranslation; }
                    const story = location.hostname.endsWith("archiveofourown.org") ? document.querySelector("#workskin") : null;
                    const walker = document.createTreeWalker(story || document.body, NodeFilter.SHOW_TEXT);
                    const nodes = []; let n;
                    while ((n = walker.nextNode()) && nodes.length < 400) {
                        const p = n.parentElement;
                        if (!p || p.closest('script,style,noscript,textarea,input,select,button,code,pre,[contenteditable],[translate=no],[hidden],[aria-hidden=true]') || !n.data.trim() || n.data.trim().length < 3 || n.data.length > 5000 || !p.getClientRects().length) continue;
                        nodes.push(n);
                    }
                    window.__stayTranslation = {nodes, originals:nodes.map(n=>n.data), applied:[]};
                    return {texts:window.__stayTranslation.originals, language:story ? (document.querySelector("dd.language")?.textContent.trim() || "") : ""};
                    """, arguments: [:], in: nil, contentWorld: .defaultClient)
                guard let payload = result as? [String:Any], let texts = payload["texts"] as? [String], !texts.isEmpty else { if !automatic { translationMessage("No eligible page text found. Wait for the page to load and try again.") }; return }
                let recognizer = NLLanguageRecognizer()
                recognizer.processString(texts.joined(separator: " ").prefix(4000).description)
                let declared = (payload["language"] as? String ?? "").lowercased()
                let declaredCodes = ["español":"es","spanish":"es","français":"fr","french":"fr","deutsch":"de","german":"de","english":"en","italiano":"it","português":"pt","日本語":"ja","中文":"zh","한국어":"ko"]
                let source = declaredCodes[declared] ?? recognizer.dominantLanguage?.rawValue
                if source == target {
                    restoreTranslation(web); if !automatic { translationMessage("Detected language already matches the target: " + target) }; return
                }
                guard web === current, web.url == url, translationHost == nil else { restoreTranslation(web); return }
                let worker = PageTranslationWorker(texts: texts, target: target, source: source) { [weak self, weak web] result in
                    Task { @MainActor in
                        guard let self = self else { return }
                        self.translationHost?.willMove(toParent: nil)
                        self.translationHost?.view.removeFromSuperview()
                        self.translationHost?.removeFromParent()
                        self.translationHost = nil
                        guard let web = web, web.url == url else { return }
                        switch result {
                        case .success(let translated):
                            let applied = try? await web.callAsyncJavaScript("""
                                const s=window.__stayTranslation;
                                if (!s || s.nodes.length !== translated.length) return 0;
                                let count=0;
                                s.nodes.forEach((n,i)=>{if(n.isConnected && n.data===s.originals[i]) {n.data=translated[i];s.applied[i]=translated[i];count++;}}); return count;
                                """, arguments: ["translated": translated], in: nil, contentWorld: .defaultClient)
                            if !automatic { self.translationMessage("Translated \(applied as? Int ?? 0) text segments.") }
                        case .failure(let error):
                            self.restoreTranslation(web)
                            if !automatic && self.presentedViewController == nil {
                                let a = UIAlertController(title: "Translation unavailable", message: error.localizedDescription, preferredStyle: .alert)
                                a.addAction(UIAlertAction(title: "OK", style: .default)); self.present(a, animated: true)
                            }
                        }
                    }
                }
                let host = UIHostingController(rootView: worker)
                translationHost = host
                addChild(host); host.view.backgroundColor = .clear; host.view.frame = view.bounds; host.view.autoresizingMask = [.flexibleWidth,.flexibleHeight]; host.view.isUserInteractionEnabled = true
                view.addSubview(host.view); host.didMove(toParent: self)
            } catch { restoreTranslation(web); if !automatic { translationMessage(error.localizedDescription) } }
        }
    }
    func translationMessage(_ message: String) {
        guard presentedViewController == nil else { return }
        let a = UIAlertController(title: "Website translation", message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default)); present(a, animated: true)
    }
    func restoreTranslation(_ web: WKWebView) {
        web.evaluateJavaScript("""
            const s=window.__stayTranslation;
            if(s){s.nodes.forEach((n,i)=>{if(n.isConnected && n.data===s.applied[i]) n.data=s.originals[i];});delete window.__stayTranslation;}
            """, completionHandler: nil)
    }
    func autoTranslate(_ web: WKWebView) {
        guard !tabs.isEmpty, web === current, !currentIsPrivate, let host = web.url?.host else { return }
        let rules = defaults.dictionary(forKey: "translationRules") as? [String:String] ?? [:]
        if rules[host] == "never" { return }
        if rules[host] == "always" || defaults.bool(forKey: "autoTranslation") { translatePage(web, automatic: true) }
    }
}

extension Panel {
    func renderTranslationSettings() {
        aboutText("Apple on-device translation. Language downloads may be required. Automatic translation is disabled in private tabs. Initial candidate translates up to 400 text nodes in the main document.")
        managerToggle("Automatic translation", key: "autoTranslation")
        let target = browser.defaults.string(forKey: "translationTarget") ?? "en"
        let picker = button("Target language: " + (Locale.current.localizedString(forLanguageCode: target) ?? target), "globe") {}
        picker.menu = UIMenu(children: ["en","es","fr","de","it","pt","ja","ko","zh","ar","ru","hi","nl","tr","pl","uk"].map { code in
            UIAction(title: Locale.current.localizedString(forLanguageCode: code) ?? code, state: code == target ? .on : .off) { [weak self] _ in self?.browser.defaults.set(code, forKey: "translationTarget"); self?.render() }
        }); picker.showsMenuAsPrimaryAction = true; stack.addArrangedSubview(picker)
        if !browser.currentIsPrivate, let host = browser.current.url?.host {
            let rules = browser.defaults.dictionary(forKey: "translationRules") as? [String:String] ?? [:]
            for (key,title) in [("default","Follow global"),("always","Always translate"),("never","Never translate")] {
                stack.addArrangedSubview(button(title + ": " + host, (rules[host] ?? "default") == key ? "checkmark.circle.fill" : "circle") { [weak self] in
                    guard let self = self else { return }; var next = rules; next[host] = key == "default" ? nil : key; self.browser.defaults.set(next, forKey: "translationRules"); self.render()
                })
            }
        }
    }
}
