import UIKit
import WebKit
import SwiftUI
import Translation
import NaturalLanguage
import CryptoKit

// Local, bounded, per-segment cache. No private browsing writes.
@MainActor final class PageTranslationCache {
    static let shared = PageTranslationCache()
    private let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("StayTranslation", isDirectory: true)
    private func file(_ key: String) -> URL { folder.appendingPathComponent(SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()) }
    func read(_ key: String) -> String? { try? String(contentsOf: file(key), encoding: .utf8) }
    func write(_ value: String, key: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? Data(value.utf8).write(to: file(key), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    func trim() {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        let entries = files.compactMap { url -> (URL, Int, Date)? in
            guard let v = try? url.resourceValues(forKeys: keys) else { return nil }
            return (url, v.fileSize ?? 0, v.contentModificationDate ?? .distantPast)
        }.sorted { $0.2 < $1.2 }
        var size = entries.reduce(0) { $0 + $1.1 }
        for entry in entries where size > 50 * 1024 * 1024 { try? FileManager.default.removeItem(at: entry.0); size -= entry.1 }
    }
    func clear() { try? FileManager.default.removeItem(at: folder) }
}

struct PageTranslationWorker: View {
    let texts: [String]
    let cached: [Int: String]
    let order: [Int]
    let target: String
    let sources: [Int: String]
    let apply: (Int, String) async throws -> Void
    let finish: (Result<Int, Error>) -> Void
    @State private var completed = 0
    @State private var cursor = 0
    @State private var preparedSource: String?
    @State private var configuration: TranslationSession.Configuration?
    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text("Translating \(completed)/\(order.count)").font(.caption)
        }.padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.regularMaterial)
            .translationTask(configuration) { session in
                do {
                    var sessionPrepared = false
                    while cursor < order.count {
                        try Task.checkCancellation()
                        let index = order[cursor]
                        if let value = cached[index] {
                            try await apply(index, value)
                            cursor += 1; completed = cursor
                            continue
                        }
                        let language = sources[index] ?? "und"
                        if preparedSource != language {
                            preparedSource = language
                            configuration = .init(source: language == "und" ? nil : Locale.Language(identifier: language), target: Locale.Language(identifier: target))
                            return
                        }
                        if !sessionPrepared { try await session.prepareTranslation(); sessionPrepared = true }
                        // Single visible segment first; subsequent contiguous same-language segments in small batches.
                        var indices = [index]
                        let limit = cursor == 0 ? 1 : 6
                        while indices.count < limit && cursor + indices.count < order.count {
                            let next = order[cursor + indices.count]
                            guard cached[next] == nil, (sources[next] ?? "und") == language else { break }
                            indices.append(next)
                        }
                        let requests = indices.map { TranslationSession.Request(sourceText: texts[$0], clientIdentifier: String($0)) }
                        var results: [Int:String] = [:]
                        for try await response in session.translate(batch: requests) {
                            try Task.checkCancellation()
                            if let i = Int(response.clientIdentifier ?? "") { results[i] = response.targetText }
                        }
                        for i in indices {
                            guard let value = results[i] else { throw NSError(domain: "StayTranslation", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing translation response"]) }
                            try await apply(i, value)
                            cursor += 1; completed = cursor
                        }
                    }
                    finish(.success(cursor))
                } catch { if !Task.isCancelled { finish(.failure(error)) } }
            }
            .onAppear {
                let language = order.first(where: { cached[$0] == nil }).flatMap { sources[$0] } ?? "und"
                preparedSource = language
                configuration = .init(source: language == "und" ? nil : Locale.Language(identifier: language), target: Locale.Language(identifier: target))
            }
    }
}

extension Browser {
    func cancelPageTranslation() {
        translationToken = nil
        translationHost?.willMove(toParent: nil)
        translationHost?.view.removeFromSuperview()
        translationHost?.removeFromParent()
        translationHost = nil
    }
    func translatePage(_ web: WKWebView, automatic: Bool = false) {
        guard !tabs.isEmpty, web === current, translationToken == nil else { if !automatic { translationMessage("Translation is already running or no page is selected.") }; return }
        let target = defaults.string(forKey: "translationTarget") ?? "en"
        let url = web.url
        let useCache = !currentIsPrivate && (defaults.object(forKey: "translationCacheEnabled") as? Bool ?? true)
        let token = UUID().uuidString
        translationToken = token
        Task { @MainActor in
            do {
                let result = try await web.callAsyncJavaScript("""
                    if (!document.body) return {texts:[],order:[]};
                    const previous = window.__stayTranslation;
                    if (previous) { previous.nodes.forEach((n,i)=>{if(n.isConnected && n.data===previous.applied[i]) n.data=previous.originals[i];}); delete window.__stayTranslation; }
                    const story = location.hostname.endsWith("archiveofourown.org") ? document.querySelector("#workskin") : null;
                    const walker = document.createTreeWalker(story || document.body, NodeFilter.SHOW_TEXT);
                    const nodes = []; let n;
                    while ((n = walker.nextNode())) {
                        const p = n.parentElement;
                        if (!p || p.closest('script,style,noscript,textarea,input,select,button,code,pre,[contenteditable],[translate=no],[hidden],[aria-hidden=true]') || !n.data.trim() || n.data.trim().length < 3 || !p.getClientRects().length) continue;
                        nodes.push(n);
                    }
                    const originals=nodes.map(n=>n.data), segments=[], owners=[], distances=[], groups=[];
                    const viewport=window.visualViewport;
                    const top=viewport ? viewport.offsetTop : 0, bottom=top+(viewport ? viewport.height : innerHeight);
                    nodes.forEach((n,i)=>{
                        let offset=0; groups[i]=[];
                        for(const part of n.data.match(/[\\s\\S]{1,4000}/gu)||[]){
                            const range=document.createRange();range.setStart(n,offset);range.setEnd(n,offset+part.length);offset+=part.length;
                            const rects=Array.from(range.getClientRects());
                            const d=Math.min(...rects.map(r=>r.bottom<top ? top-r.bottom : r.top>bottom ? r.top-bottom : 0));
                            groups[i].push(segments.length);segments.push(part);owners.push(i);distances.push(Number.isFinite(d)?d:1e9);
                        }
                    });
                    window.__stayTranslation = {token,nodes,originals,applied:[],segments,owners,groups,translated:[]};
                    const order=segments.map((_,i)=>i).sort((a,b)=>distances[a]-distances[b]||a-b);
                    return {order,texts:segments, language:story ? (document.querySelector("dd.language")?.textContent.trim() || "") : ""};
                    """, arguments: ["token": token], in: nil, contentWorld: .defaultClient)
                guard translationToken == token else { return }
                guard let payload = result as? [String:Any], let texts = payload["texts"] as? [String], !texts.isEmpty else { cancelPageTranslation(); if !automatic { translationMessage("No eligible page text found. Wait for the page to load and try again.") }; return }
                let recognizer = NLLanguageRecognizer()
                recognizer.processString(texts.joined(separator: " ").prefix(4000).description)
                let declared = (payload["language"] as? String ?? "").lowercased()
                let declaredCodes = ["español":"es","spanish":"es","français":"fr","french":"fr","deutsch":"de","german":"de","english":"en","italiano":"it","português":"pt","日本語":"ja","中文":"zh","한국어":"ko"]
                let source = declaredCodes[declared] ?? recognizer.dominantLanguage?.rawValue
                var sources: [Int:String] = [:]
                let targetBase = target.split(separator: "-").first.map(String.init) ?? target
                for i in texts.indices {
                    let sample = texts[i].trimmingCharacters(in: .whitespacesAndNewlines)
                    guard sample.rangeOfCharacter(from: .letters) != nil else { continue }
                    let local = NLLanguageRecognizer()
                    local.processString(String(sample.prefix(4000)))
                    let best = local.languageHypotheses(withMaximum: 1).first
                    let detected = (sample.count >= 20 && (best?.value ?? 0) >= 0.65) ? best?.key.rawValue : source
                    let language = detected ?? "und"
                    if language.split(separator: "-").first.map(String.init) != targetBase { sources[i] = language }
                }
                if sources.isEmpty { restoreTranslation(web); if !automatic { translationMessage("No foreign-language text detected.") }; return }
                guard web === current, web.url == url, translationToken == token else { if translationToken == token { cancelPageTranslation() }; return }
                let order = (payload["order"] as? [Int] ?? Array(texts.indices)).filter { sources[$0] != nil }
                let cache = PageTranslationCache.shared
                let keys = texts.enumerated().map { (url?.absoluteString ?? "") + "\u{1F}" + (sources[$0.offset] ?? "auto") + "\u{1F}" + target + "\u{1F}" + $0.element }
                var cached: [Int:String] = [:]
                if useCache { cache.trim(); for i in order { cached[i] = cache.read(keys[i]) } }
                let worker = PageTranslationWorker(texts: texts, cached: cached, order: order, target: target, sources: sources, apply: { [weak self, weak web] index, translated in
                    guard self?.translationToken == token, let web = web, web.url == url else { throw CancellationError() }
                    let applied = try await web.callAsyncJavaScript("""
                        const s=window.__stayTranslation;
                        if(!s || s.token !== token) return false;
                        const owner=s.owners[index], n=s.nodes[owner];
                        if(!n || !n.isConnected || (n.data!==s.originals[owner] && n.data!==s.applied[owner])) return false;
                        s.translated[index]=translated;
                        n.data=s.groups[owner].map(i=>s.translated[i]??s.segments[i]).join("");
                        s.applied[owner]=n.data;
                        return true;
                        """, arguments: ["token":token,"index":index,"translated":translated], in:nil, contentWorld:.defaultClient)
                    guard applied as? Bool == true else { throw CancellationError() }
                    if useCache && cached[index] == nil { cache.write(translated, key: keys[index]) }
                }) { [weak self, weak web] result in
                    Task { @MainActor in
                        guard let self = self, self.translationToken == token else { return }
                        self.cancelPageTranslation()
                        guard let web = web, web.url == url else { return }
                        switch result {
                        case .success:
                            break
                        case .failure(let error):
                            if error is CancellationError { return }
                            if !automatic && self.presentedViewController == nil {
                                let a = UIAlertController(title: "Translation unavailable", message: error.localizedDescription, preferredStyle: .alert)
                                a.addAction(UIAlertAction(title: "OK", style: .default)); self.present(a, animated: true)
                            }
                        }
                    }
                }
                let host = UIHostingController(rootView: worker)
                translationHost = host
                addChild(host); host.view.backgroundColor = .clear; host.view.frame = CGRect(x: max(0, view.bounds.width - 190), y: view.safeAreaInsets.top + 8, width: 182, height: 44); host.view.autoresizingMask = [.flexibleLeftMargin,.flexibleBottomMargin]; host.view.isUserInteractionEnabled = false
                view.addSubview(host.view); host.didMove(toParent: self)
            } catch { guard translationToken == token else { return }; cancelPageTranslation(); if !automatic { translationMessage(error.localizedDescription) } }
        }
    }
    func translationMessage(_ message: String) {
        guard presentedViewController == nil else { return }
        let a = UIAlertController(title: "Website translation", message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default)); present(a, animated: true)
    }
    func restoreTranslation(_ web: WKWebView) {
        cancelPageTranslation()
        Task { @MainActor in
            do {
                _ = try await web.callAsyncJavaScript("""
                    const s=window.__stayTranslation;
                    if(s){s.nodes.forEach((n,i)=>{if(n.isConnected && n.data===s.applied[i]) n.data=s.originals[i];});delete window.__stayTranslation;}
                    return true;
                    """, arguments: [:], in: nil, contentWorld: .defaultClient)
            } catch { translationMessage("Unable to restore original text: " + error.localizedDescription) }
        }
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
        aboutText("Apple on-device translation. Language downloads may be required. Automatic translation is disabled in private tabs. Translation prioritizes visible text and processes long pages in small batches.")
        managerToggle("Automatic translation", key: "autoTranslation")
        if browser.defaults.object(forKey: "translationCacheEnabled") == nil { browser.defaults.set(true, forKey: "translationCacheEnabled") }
        managerToggle("Save translated text locally", key: "translationCacheEnabled")
        stack.addArrangedSubview(button("Clear translation cache", "trash") { PageTranslationCache.shared.clear() })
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
