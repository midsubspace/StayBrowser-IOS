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
    func read(_ key: String) -> String? {
        let url=file(key)
        let days=UserDefaults.standard.integer(forKey:"translationCacheDays")
        if days > 0, let date=try? url.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate, Date().timeIntervalSince(date) > Double(days)*86400 { try? FileManager.default.removeItem(at:url); return nil }
        return try? String(contentsOf:url,encoding:.utf8)
    }
    func write(_ value: String, key: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? Data(value.utf8).write(to: file(key), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        trim()
    }
    func trim() {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        let entries = files.compactMap { url -> (URL, Int, Date)? in
            guard let v = try? url.resourceValues(forKeys: keys) else { return nil }
            return (url, v.fileSize ?? 0, v.contentModificationDate ?? .distantPast)
        }.sorted { $0.2 < $1.2 }
        let defaults = UserDefaults.standard
        let limit = max(10, defaults.object(forKey: "translationCacheMB") as? Int ?? 50) * 1024 * 1024
        let days = defaults.object(forKey: "translationCacheDays") as? Int ?? 0
        var size = entries.reduce(0) { $0 + $1.1 }
        for entry in entries where size > limit || (days > 0 && Date().timeIntervalSince(entry.2) > Double(days) * 86400) { try? FileManager.default.removeItem(at: entry.0); size -= entry.1 }
    }
    func statistics() -> (Int, Int) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return (files.count, files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) })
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
    @State private var paused = false
    @State private var completed = 0
    let cancel: () -> Void
    @State private var cursor = 0
    @State private var preparedSource: String?
    @State private var configuration: TranslationSession.Configuration?
    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
            VStack { Text("\(completed)/\(order.count) translated").font(.caption); Text("\(order.count-completed) remaining").font(.caption2) }
            Button { paused.toggle() } label: { Image(systemName: paused ? "play.fill" : "pause.fill") }.accessibilityLabel(paused ? "Resume" : "Pause")
            Button(action: cancel) { Image(systemName: "xmark") }.accessibilityLabel("Cancel translation")
        }.padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.regularMaterial)
            .translationTask(configuration) { session in
                do {
                    var sessionPrepared = false
                    while cursor < order.count {
                        while paused { try await Task.sleep(for: .milliseconds(200)) }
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
                            while paused { try await Task.sleep(for: .milliseconds(200)) }
                            try Task.checkCancellation()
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

@MainActor final class TranslationPrefetchDelegate: NSObject, WKNavigationDelegate {
    weak var browser: Browser?
    weak var origin: WKWebView?
    let originURL: URL?
    let destination: URL
    init(browser: Browser, origin: WKWebView, destination: URL) {
        self.browser=browser; self.origin=origin; self.originURL=origin.url; self.destination=destination
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let b=browser, let origin, !b.tabs.isEmpty, b.current === origin, origin.url == originURL, !b.currentIsPrivate, b.translationToken == nil, webView.url == destination else { browser?.stopTranslationPrefetch(); return }
        b.translatePage(webView, automatic:true, prefetch:true)
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { browser?.stopTranslationPrefetch() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { browser?.stopTranslationPrefetch() }
}
extension Browser {
    func stopTranslationPrefetch() {
        translationPrefetchWeb?.stopLoading()
        translationPrefetchWeb?.removeFromSuperview()
        translationPrefetchWeb=nil; translationPrefetchDelegate=nil
    }
    func pretranslateNextChapter(_ web: WKWebView) {
        guard defaults.bool(forKey:"translationPrefetch"), (defaults.object(forKey:"translationCacheEnabled") as? Bool ?? true), !currentIsPrivate, web.url?.host == "archiveofourown.org", translationPrefetchWeb == nil else { return }
        let original=web.url
        Task { @MainActor [weak self, weak web] in
            guard let self, let web else { return }
            let next=try? await web.callAsyncJavaScript("""
                return document.querySelector('li.chapter.next a, li.next a[href*="/chapters/"]')?.href || "";
                """,arguments:[:],in:nil,contentWorld:.defaultClient)
            guard !self.tabs.isEmpty, self.current === web, web.url == original, !self.currentIsPrivate, self.translationToken == nil, self.translationPrefetchWeb == nil, let raw=next as? String, let url=URL(string:raw), url.scheme=="https",url.host=="archiveofourown.org",url.path.contains("/chapters/"),url != original else { return }
            let config=WKWebViewConfiguration(); config.websiteDataStore=web.configuration.websiteDataStore
            let hidden=WKWebView(frame:web.bounds,configuration:config)
            hidden.alpha=0.01; hidden.isUserInteractionEnabled=false
            self.view.insertSubview(hidden,at:0)
            let delegate=TranslationPrefetchDelegate(browser:self,origin:web,destination:url)
            self.translationPrefetchWeb=hidden; self.translationPrefetchDelegate=delegate; hidden.navigationDelegate=delegate
            hidden.load(URLRequest(url:url))
        }
    }
    func cancelPageTranslation() {
        translationToken = nil
        translationHost?.willMove(toParent: nil)
        translationHost?.view.removeFromSuperview()
        translationHost?.removeFromParent()
        translationHost = nil
        stopTranslationPrefetch()
    }
    func translatePage(_ web: WKWebView, automatic: Bool = false, incremental: Bool = false, selectionOnly: Bool = false, prefetch: Bool = false) {
        if !prefetch && translationPrefetchWeb != nil { cancelPageTranslation() }
        guard !tabs.isEmpty, (web === current || (prefetch && web === translationPrefetchWeb && !currentIsPrivate)), translationToken == nil else { if !automatic { translationMessage("Translation is already running or no page is selected.") }; return }
        if !prefetch { stopTranslationPrefetch() }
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
                    if (previous && !incremental && !selectionOnly) { [...(previous.prior||[]),previous].reverse().forEach(p=>p.nodes.forEach((n,i)=>{if(n.isConnected && n.data===p.applied[i]) n.data=p.originals[i];})); delete window.__stayTranslation; window.__stayTranslationDisabled=false; }
                    const story = location.hostname.endsWith("archiveofourown.org") ? document.querySelector("#workskin") : null;
                    const walker = document.createTreeWalker(story || document.body, NodeFilter.SHOW_TEXT);
                    const nodes = []; let n; const selection=window.getSelection();
                    while ((n = walker.nextNode())) {
                        const p = n.parentElement;
                        if (!p || p.closest('script,style,noscript,textarea,input,select,button,code,pre,[contenteditable],[translate=no],[hidden],[aria-hidden=true]') || !n.data.trim() || n.data.trim().length < 3 || !p.getClientRects().length) continue;
                        if(selectionOnly && (!selection || selection.isCollapsed || !selection.containsNode(n,true))) continue;
                        if((incremental || selectionOnly) && previous && [...(previous.prior||[]),previous].some(p=>p.nodes.some((old,i)=>old===n && p.applied[i]===n.data))) continue;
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
                    const prior=(incremental||selectionOnly)&&previous ? (previous.prior||[]).concat([{nodes:previous.nodes,originals:previous.originals,applied:previous.applied}]) : [];
                    window.__stayTranslation = {token,nodes,originals,applied:[],segments,owners,groups,translated:[],prior};
                    const order=segments.map((_,i)=>i).sort((a,b)=>distances[a]-distances[b]||a-b);
                    return {order,texts:segments, language:story ? (document.querySelector("dd.language")?.textContent.trim() || "") : ""};
                    """, arguments: ["token": token, "incremental":incremental, "selectionOnly":selectionOnly], in: nil, contentWorld: .defaultClient)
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
                    if automatic && (defaults.stringArray(forKey: "translationExcludedLanguages") ?? []).contains(language) { continue }
                    if language.split(separator: "-").first.map(String.init) != targetBase { sources[i] = language }
                }
                if sources.isEmpty { cancelPageTranslation(); if incremental { scheduleDynamicTranslation(web) }; if !automatic { translationMessage("No foreign-language text detected.") }; return }
                guard (web === current || (prefetch && web === translationPrefetchWeb)), web.url == url, translationToken == token else { if translationToken == token { cancelPageTranslation() }; return }
                let order = (payload["order"] as? [Int] ?? Array(texts.indices)).filter { sources[$0] != nil }
                let cache = PageTranslationCache.shared
                let keys = texts.enumerated().map { (url?.absoluteString ?? "") + "\u{1F}" + (sources[$0.offset] ?? "auto") + "\u{1F}" + target + "\u{1F}" + $0.element }
                var cached: [Int:String] = [:]
                if useCache { cache.trim(); for i in order { cached[i] = cache.read(keys[i]) } }
                let worker = PageTranslationWorker(texts: texts, cached: cached, order: order, target: target, sources: sources, apply: { [weak self, weak web] index, translated in
                    guard self?.translationToken == token, let web = web, web.url == url else { throw CancellationError() }
                    if prefetch { guard let self, !self.tabs.isEmpty, !self.currentIsPrivate, self.translationPrefetchDelegate?.origin === self.current else { throw CancellationError() }; if useCache && cached[index] == nil { cache.write(translated,key:keys[index]) }; return }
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
                    if useCache && cached[index] == nil && self?.translationToken == token { cache.write(translated, key: keys[index]) }
                }, finish: { [weak self, weak web] result in
                    Task { @MainActor in
                        guard let self = self, self.translationToken == token else { return }
                        self.cancelPageTranslation()
                        guard let web = web, web.url == url else { return }
                        switch result {
                        case .success:
                            if useCache { cache.trim() }
                            if !prefetch { self.scheduleDynamicTranslation(web); self.pretranslateNextChapter(web) }
                        case .failure(let error):
                            if error is CancellationError { return }
                            if !automatic && self.presentedViewController == nil {
                                let a = UIAlertController(title: "Translation unavailable", message: error.localizedDescription, preferredStyle: .alert)
                                a.addAction(UIAlertAction(title: "OK", style: .default)); self.present(a, animated: true)
                            }
                        }
                    }
                }, cancel: { [weak self] in self?.cancelPageTranslation() })
                let host = UIHostingController(rootView: worker)
                translationHost = host
                addChild(host); host.view.backgroundColor = .clear; host.view.frame = CGRect(x: max(0, view.bounds.width - 270), y: view.safeAreaInsets.top + 8, width: 262, height: 52); host.view.autoresizingMask = [.flexibleLeftMargin,.flexibleBottomMargin]; host.view.isUserInteractionEnabled = true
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
                    if(s){[...(s.prior||[]),s].reverse().forEach(p=>p.nodes.forEach((n,i)=>{if(n.isConnected && n.data===p.applied[i]) n.data=p.originals[i];}));delete window.__stayTranslation; window.__stayTranslationDisabled=true;}
                    return true;
                    """, arguments: [:], in: nil, contentWorld: .defaultClient)
            } catch { translationMessage("Unable to restore original text: " + error.localizedDescription) }
        }
    }
    func scheduleDynamicTranslation(_ web: WKWebView) {
        guard !tabs.isEmpty, web === current, defaults.bool(forKey: "translationDynamic"), !currentIsPrivate else { return }
        let url = web.url
        Task { @MainActor [weak self, weak web] in
            try? await Task.sleep(for: .seconds(3))
            guard let self, let web, !self.tabs.isEmpty, web === self.current, web.url == url, self.defaults.bool(forKey: "translationDynamic"), !self.currentIsPrivate, self.translationToken == nil else { return }
            let changed = try? await web.callAsyncJavaScript("""
                if(window.__stayTranslationDisabled) return null;
                const s=window.__stayTranslation;if(!s)return false;
                const known=new Set([...(s.prior||[]),s].flatMap(p=>p.nodes));
                const walker=document.createTreeWalker(document.querySelector('#workskin')||document.body,NodeFilter.SHOW_TEXT);let n;
                while(n=walker.nextNode()){if(!known.has(n)&&n.data.trim().length>=3&&n.parentElement?.getClientRects().length&&!n.parentElement.closest('script,style,textarea,input,button,code,pre,[contenteditable],[translate=no],[hidden],[aria-hidden=true]'))return true;}
                return false;
                """, arguments: [:], in:nil, contentWorld:.defaultClient)
            if changed as? Bool == true { self.translatePage(web, automatic:true, incremental:true) } else if changed as? Bool == false { self.scheduleDynamicTranslation(web) }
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
        managerToggle("Pretranslate next AO3 chapter", key: "translationPrefetch")
        managerToggle("Translate dynamically loaded content", key: "translationDynamic")
        let stats = PageTranslationCache.shared.statistics()
        aboutText("Cache: \(stats.0) segments, \(stats.1 / 1024) KB")
        for (key,title,values) in [("translationCacheMB","Cache limit (MB)",[10,50,100,250]),("translationCacheDays","Cache expiration (days; 0 = never)",[0,7,30,90])] {
            let selected = browser.defaults.object(forKey:key) as? Int ?? (key == "translationCacheMB" ? 50 : 0)
            let control = button(title + ": \(selected)", "internaldrive") {}
            control.menu = UIMenu(children: values.map { value in UIAction(title:String(value),state:value == selected ? .on : .off) { [weak self] _ in self?.browser.defaults.set(value,forKey:key); PageTranslationCache.shared.trim(); self?.render() } }); control.showsMenuAsPrimaryAction=true; stack.addArrangedSubview(control)
        }
        if browser.defaults.object(forKey: "translationCacheEnabled") == nil { browser.defaults.set(true, forKey: "translationCacheEnabled") }
        managerToggle("Save translated text locally", key: "translationCacheEnabled")
        stack.addArrangedSubview(button("Clear translation cache", "trash") { [weak self] in self?.browser.cancelPageTranslation(); PageTranslationCache.shared.clear(); self?.render() })
        let target = browser.defaults.string(forKey: "translationTarget") ?? "en"
        let picker = button("Target language: " + (Locale.current.localizedString(forLanguageCode: target) ?? target), "globe") {}
        picker.menu = UIMenu(children: ["en","es","fr","de","it","pt","ja","ko","zh","ar","ru","hi","nl","tr","pl","uk"].map { code in
            UIAction(title: Locale.current.localizedString(forLanguageCode: code) ?? code, state: code == target ? .on : .off) { [weak self] _ in self?.browser.defaults.set(code, forKey: "translationTarget"); self?.render() }
        }); picker.showsMenuAsPrimaryAction = true; stack.addArrangedSubview(picker)
        let excluded = Set(browser.defaults.stringArray(forKey:"translationExcludedLanguages") ?? [])
        let exclusion = button("Excluded automatic languages (\(excluded.count))", "globe") {}
        exclusion.menu = UIMenu(children:["en","es","fr","de","it","pt","ja","ko","zh","ar","ru","hi","nl","tr","pl","uk"].map { code in UIAction(title:Locale.current.localizedString(forLanguageCode:code) ?? code,state:excluded.contains(code) ? .on : .off) { [weak self] _ in var next=excluded; if next.contains(code) { next.remove(code) } else { next.insert(code) }; self?.browser.defaults.set(Array(next),forKey:"translationExcludedLanguages"); self?.render() } }); exclusion.showsMenuAsPrimaryAction=true; stack.addArrangedSubview(exclusion)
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
