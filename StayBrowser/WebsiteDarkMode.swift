import UIKit
import WebKit

extension Browser {
    var websiteSystemStyle: UIUserInterfaceStyle { view.window?.windowScene?.traitCollection.userInterfaceStyle ?? UIScreen.main.traitCollection.userInterfaceStyle }
    @objc func refreshWebsiteAppearanceOnActivation() { lastWebsiteSystemStyle = websiteSystemStyle; refreshWebsiteDarkMode() }
    func appearanceSettings(_ web: WKWebView) -> WebsiteDarkSettings {
        privateAppearance[ObjectIdentifier(web)] ?? WebsiteDarkStore.load(defaults).effective(host:web.url?.host)
    }
    func applyWebsiteDarkMode(_ web: WKWebView) {
        let settings=appearanceSettings(web)
        let systemDark=websiteSystemStyle == .dark
        web.overrideUserInterfaceStyle = settings.mode == .nativeDark ? .dark : settings.mode == .automatic ? (systemDark ? .dark : .light) : (systemDark ? .dark : .light)
        let nativeCSS=settings.css(systemDark:systemDark,nativeSupported:true)
        let forcedCSS=settings.css(systemDark:systemDark,nativeSupported:false)
        web.callAsyncJavaScript("""
            document.getElementById('stay-browser-dark-style')?.remove();
            let native=false;
            if(automatic){
                const meta=document.querySelector('meta[name="color-scheme"]');
                native=!!meta?.content.includes('dark');
                for(const sheet of document.styleSheets){
                    try{for(const rule of sheet.cssRules){if(rule.conditionText?.includes('prefers-color-scheme')&&rule.conditionText.includes('dark'))native=true;}}catch{}
                }
            }
            const css=native?nativeCSS:forcedCSS;
            if(css&&document.documentElement){
                const style=document.createElement('style');style.id='stay-browser-dark-style';style.textContent=css;
                (document.head||document.documentElement).appendChild(style);
            }
            """,arguments:["automatic":settings.mode == .automatic,"nativeCSS":nativeCSS,"forcedCSS":forcedCSS],in:nil,in:.defaultClient,completionHandler:nil)
    }
    func refreshWebsiteDarkMode() { for web in tabs { applyWebsiteDarkMode(web) } }
    func toggleWebsiteDarkMode() {
        guard !tabs.isEmpty else { return }
        if currentIsPrivate {
            var value=appearanceSettings(current); value.mode=value.mode == .original ? .forcedDark : .original
            privateAppearance[ObjectIdentifier(current)]=value; applyWebsiteDarkMode(current); return
        }
        var store=WebsiteDarkStore.load(defaults)
        if !currentIsPrivate, let host=current.url?.host?.lowercased() {
            var value=store.effective(host:host); value.mode=value.mode == .original ? .forcedDark : .original; store.sites[host]=value
        } else {
            store.global.mode=store.global.mode == .original ? .forcedDark : .original
        }
        store.save(defaults); refreshWebsiteDarkMode()
    }
}

extension Panel {
    func renderWebsiteDarkMode() {
        let host=browser.tabs.isEmpty ? nil : browser.current.url?.host?.lowercased()
        let privateMode = !browser.tabs.isEmpty && browser.currentIsPrivate
        let local=darkSiteScope && host != nil && !privateMode
        let store=WebsiteDarkStore.load(browser.defaults)
        let value=privateMode ? browser.appearanceSettings(browser.current) : local ? store.effective(host:host) : store.global
        let update: ((inout WebsiteDarkSettings)->Void)->Void = { [weak browser = self.browser] change in
            guard let browser else { return }
            if privateMode, !browser.tabs.isEmpty, browser.currentIsPrivate {
                var setting=browser.appearanceSettings(browser.current); change(&setting); guard setting.valid else {return}
                browser.privateAppearance[ObjectIdentifier(browser.current)]=setting;browser.applyWebsiteDarkMode(browser.current);return
            }
            var next=WebsiteDarkStore.load(browser.defaults)
            var setting=local ? next.effective(host:host) : next.global
            change(&setting); guard setting.valid else { return }
            if local,let host { next.sites[host]=setting } else { next.global=setting }
            next.save(browser.defaults); browser.refreshWebsiteDarkMode()
        }
        aboutText("Change website appearance without reloading. Native dark depends on website support. Forced colors may affect complex layouts; use Original to remove the injected styling. Private tabs do not save new site rules.")
        stack.addArrangedSubview(button("Scope: " + (privateMode ? "Private tab (temporary)" : local ? host ?? "" : "All websites"),"globe") { [weak self] in
            guard let self,host != nil,!privateMode else { return }; self.darkSiteScope.toggle();self.render()
        })
        let picker=button("Website appearance: "+value.mode.title,"moon") {}
        picker.menu=UIMenu(children:WebsiteAppearanceMode.allCases.map { mode in UIAction(title:mode.title,state:mode == value.mode ? .on : .off) { [weak self] _ in update{$0.mode=mode};self?.render() } })
        picker.showsMenuAsPrimaryAction=true;stack.addArrangedSubview(picker)
        for (title,color,change) in [
            ("Background",value.background,{(v:inout WebsiteDarkSettings,s:String) in v.background=s}),
            ("Text",value.text,{(v:inout WebsiteDarkSettings,s:String) in v.text=s}),
            ("Links",value.link,{(v:inout WebsiteDarkSettings,s:String) in v.link=s})
        ] {
            stack.addArrangedSubview(button(title+" color: "+color,"paintpalette") { [weak self] in
                guard let self else { return }
                let a=UIAlertController(title:title+" color",message:"Enter a six-digit hex color, e.g. #121212",preferredStyle:.alert)
                a.addTextField{$0.text=color;$0.autocapitalizationType = .allCharacters}
                a.addAction(UIAlertAction(title:"Cancel",style:.cancel))
                a.addAction(UIAlertAction(title:"Save",style:.default){[weak self,weak a] _ in
                    guard let raw=a?.textFields?.first?.text?.trimmingCharacters(in:.whitespacesAndNewlines) else {return}
                    let hex=raw.hasPrefix("#") ? raw : "#"+raw
                    guard WebsiteDarkSettings.validColor(hex) else {return}
                    update{change(&$0,hex);$0.mode = .custom};self?.render()
                });self.present(a,animated:true)
            })
        }
        for (title,current,low,high,change) in [
            ("Website brightness (%)",value.brightness,50,150,{(v:inout WebsiteDarkSettings,n:Int) in v.brightness=n}),
            ("Website contrast (%)",value.contrast,50,150,{(v:inout WebsiteDarkSettings,n:Int) in v.contrast=n}),
            ("Image dimming (%)",value.imageDimming,0,80,{(v:inout WebsiteDarkSettings,n:Int) in v.imageDimming=n})
        ] {
            let label=UILabel();label.textColor = .white;label.text="\(title): \(current)";stack.addArrangedSubview(label)
            let slider=UISlider();slider.minimumValue=Float(low);slider.maximumValue=Float(high);slider.value=Float(current);slider.accessibilityLabel=title
            slider.addAction(UIAction{[weak slider,weak label] _ in guard let slider else{return};label?.text="\(title): \(Int(slider.value.rounded()))"},for:.valueChanged)
            slider.addAction(UIAction{[weak slider,weak self] _ in guard let slider else{return};update{change(&$0,Int(slider.value.rounded()))};self?.render()},for:[.touchUpInside,.touchUpOutside,.touchCancel])
            stack.addArrangedSubview(slider)
        }
        stack.addArrangedSubview(button(privateMode ? "Reset temporary appearance" : local ? "Use global appearance" : "Reset global website appearance","arrow.counterclockwise"){[weak self] in
            guard let self else{return};if privateMode, !self.browser.tabs.isEmpty { self.browser.privateAppearance.removeValue(forKey:ObjectIdentifier(self.browser.current));self.browser.applyWebsiteDarkMode(self.browser.current);self.render();return };var next=WebsiteDarkStore.load(self.browser.defaults)
            if local,let host {next.sites.removeValue(forKey:host)}else{next.global=WebsiteDarkSettings()}
            next.save(self.browser.defaults);self.browser.refreshWebsiteDarkMode();self.render()
        })
    }
}
