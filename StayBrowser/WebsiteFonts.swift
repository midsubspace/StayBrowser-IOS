import UIKit
import WebKit

extension Browser {
    static let bundledFontFaces: String = {
        [("Regular","400","normal"),("Bold","700","normal"),("Italic","400","italic"),("BoldItalic","700","italic")].compactMap { name, weight, style in
            guard let url = Bundle.main.url(forResource: "OpenDyslexic-" + name, withExtension: "base64", subdirectory: "Documentation"), let data = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            return "@font-face{font-family:StayOpenDyslexic;src:url(data:font/otf;base64,\(data)) format('opentype');font-weight:\(weight);font-style:\(style);}"
        }.joined()
    }()
    static let appearanceWorld = WKContentWorld.world(name: "StayBrowser.WebsiteAppearance")
    // Constructed sheets keep overrides at the end of the author cascade,
    // avoid duplicating style tags, and work for dynamically rendered nodes.
    // Fall back to a normal style element if the CSSOM API is unavailable.
    static let installAppearanceCSS = """
        const registry = globalThis.stayAppearanceSheets ??= new Map();
        const previous = registry.get(key);
        try {
            if (previous) document.adoptedStyleSheets = document.adoptedStyleSheets.filter(sheet => sheet !== previous);
        } catch {}
        registry.delete(key);
        document.getElementById(key)?.remove();
        if (!css || !document.documentElement) return;
        try {
            const sheet = new CSSStyleSheet();
            sheet.replaceSync(css);
            document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet];
            registry.set(key, sheet);
        } catch {
            const style = document.createElement("style");
            style.id = key;
            style.textContent = css;
            (document.head || document.documentElement).appendChild(style);
        }
        """
    func applyWebsiteFont(_ web: WKWebView) {
        let host = web.url?.host?.lowercased()
        let fonts = WebsiteFontStore.load(defaults)
        let reading = ReadingStore.load(defaults)
        let settings = fonts.effective(host: host)
        let ynStory = WebsiteFontSettings.isYNStory(host: host, path: web.url?.path ?? "")
        let explicitSite = host.map { fonts.sites[$0] != nil || reading.sites[$0] != nil } ?? false
        let scale = settings.textScale(reading: readingPrefs(web).text, ynStory: ynStory, explicitSite: explicitSite || privateReadingPrefs[ObjectIdentifier(web)] != nil)
        let css = settings.css(fontFaces: settings.enabled && settings.family == "OpenDyslexic" ? Self.bundledFontFaces : "") + settings.sizingCSS(scale: scale, ynStory: ynStory)
        web.callAsyncJavaScript(Self.installAppearanceCSS, arguments: ["key": "stay-browser-font-style", "css": css],
                                in: nil, in: Self.appearanceWorld, completionHandler: nil)
    }
    func refreshWebsiteFonts() { for web in tabs { applyReadingSize(web) } }
}

extension Panel {
    func renderWebsiteFonts() {
        let host = browser.tabs.isEmpty ? nil : browser.current.url?.host?.lowercased()
        let store = WebsiteFontStore.load(browser.defaults)
        let privateMode = !browser.tabs.isEmpty && browser.currentIsPrivate
        let local = fontSiteScope && host != nil && !privateMode
        let value = local ? store.effective(host: host) : store.global
        let update: ((inout WebsiteFontSettings) -> Void) -> Void = { [weak browser = self.browser] change in
            guard let browser = browser else { return }
            var next = WebsiteFontStore.load(browser.defaults)
            var setting = local ? next.effective(host: host) : next.global
            change(&setting)
            guard setting.valid else { return }
            if local, let host = host { next.sites[host] = setting } else { next.global = setting }
            next.save(browser.defaults); browser.refreshWebsiteFonts()
        }
        aboutText("Customize website text without reloading. Font size and Website sizing combine (50–200%). Website Original preserves the site's font. A site rule overrides global font settings. Private browsing does not save new site rules.")
        if !privateMode, let host, WebsiteFontSettings.isYNStory(host: host, path: browser.current.url?.path ?? "") {
            stack.addArrangedSubview(button("Y/N reading preset · 120%", "textformat.size") { [weak self] in
                guard let self else { return }
                var next = WebsiteFontStore.load(self.browser.defaults)
                var setting = WebsiteFontSettings()
                setting.enabled = true; setting.family = "Website Original"; setting.size = 120
                next.sites[host] = setting
                next.save(self.browser.defaults)
                var reading = ReadingStore.load(self.browser.defaults)
                var preferences = reading.effective(host)
                preferences.text = 100
                reading.sites[host] = preferences
                reading.save(self.browser.defaults)
                self.fontSiteScope = true
                self.browser.refreshWebsiteFonts()
                self.render()
            })
        }
        if !local, let host, store.sites[host] != nil { aboutText("This website has its own font rule. Switch scope to the current website to change the active rule.") }
        stack.addArrangedSubview(button("Scope: " + (local ? (host ?? "") : "All websites"), "globe") { [weak self] in
            guard let s = self, host != nil, !privateMode else { return }; s.fontSiteScope.toggle(); s.render()
        })
        stack.addArrangedSubview(button(value.enabled ? "Custom fonts: On" : "Custom fonts: Off", value.enabled ? "checkmark.circle.fill" : "circle") { [weak self] in update { $0.enabled.toggle() }; self?.render() })
        let picker = button("Font: " + value.family, "textformat") {}
        picker.menu = UIMenu(children: WebsiteFontSettings.families.map { name in
            UIAction(title: name, state: value.family == name ? .on : .off) { [weak self] _ in update { $0.family = name }; self?.render() }
        }); picker.showsMenuAsPrimaryAction = true; stack.addArrangedSubview(picker)
        if isViewLoaded {
        let preview = WKWebView(frame: .zero, configuration: { let c = WKWebViewConfiguration(); c.websiteDataStore = .nonPersistent(); return c }())
        preview.isUserInteractionEnabled = false; preview.heightAnchor.constraint(equalToConstant: 160).isActive = true
        let css = value.css(fontFaces: value.enabled && value.family == "OpenDyslexic" ? Browser.bundledFontFaces : "") + "body{font-size:\(Double(value.enabled ? value.size : 100) * 0.16)px;}"
        preview.loadHTMLString("<meta name='viewport' content='width=device-width,initial-scale=1'><style>body{background:#222;color:white;padding:10px}" + css + "</style><p>The quick brown fox jumps over the lazy dog.</p><p><b>Bold text</b> and <i>italic text</i>. 0123456789</p>", baseURL: nil)
        stack.addArrangedSubview(preview)
        }
        let weight = button("Font weight: " + (value.weight == 0 ? "Original" : String(value.weight)), "bold") {}
        weight.menu = UIMenu(children: [0,400,500,600,700].map { n in UIAction(title: n == 0 ? "Original" : String(n), state: value.weight == n ? .on : .off) { [weak self] _ in update { $0.weight = n }; self?.render() } }); weight.showsMenuAsPrimaryAction = true; stack.addArrangedSubview(weight)
        for (title, current, low, high, change) in [
            ("Font size (%)", value.size, 50, 200, { (v: inout WebsiteFontSettings, n: Int) in v.size = n }),
            ("Line height (%) · 0 = original", value.lineHeight, 0, 250, { (v: inout WebsiteFontSettings, n: Int) in v.lineHeight = n == 0 ? 0 : max(80,n) }),
            ("Letter spacing (px)", value.letterSpacing, 0, 5, { (v: inout WebsiteFontSettings, n: Int) in v.letterSpacing = n }),
            ("Word spacing (px)", value.wordSpacing, 0, 10, { (v: inout WebsiteFontSettings, n: Int) in v.wordSpacing = n })
        ] {
            let label = UILabel(); label.textColor = .white; label.numberOfLines = 0; label.text = "\(title): \(current)"; stack.addArrangedSubview(label)
            let slider = UISlider(); slider.minimumValue = Float(low); slider.maximumValue = Float(high); slider.value = Float(current); slider.accessibilityLabel = title
            slider.addAction(UIAction { [weak slider, weak label] _ in guard let slider = slider else { return }; label?.text = "\(title): \(Int(slider.value.rounded()))" }, for: .valueChanged)
            slider.addAction(UIAction { [weak self, weak slider] _ in guard let slider = slider else { return }; update { setting in change(&setting, Int(slider.value.rounded())) }; self?.render() }, for: [.touchUpInside,.touchUpOutside,.touchCancel])
            stack.addArrangedSubview(slider)
        }
        stack.addArrangedSubview(button(local ? "Use global font settings" : "Reset global font settings", "arrow.counterclockwise") { [weak self] in
            guard let s = self else { return }; var next = WebsiteFontStore.load(s.browser.defaults)
            if local, let host = host { next.sites.removeValue(forKey: host) } else { next.global = WebsiteFontSettings() }
            next.save(s.browser.defaults); s.browser.refreshWebsiteFonts(); s.render()
        })
    }
}
