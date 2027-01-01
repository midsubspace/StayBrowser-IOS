import UIKit
import WebKit

extension Browser {
    func readingPrefs(_ web:WKWebView, host:String? = nil) -> ReadingPreferences {
        privateReadingPrefs[ObjectIdentifier(web)] ?? ReadingStore.load(defaults).effective(host ?? web.url?.host)
    }
    func isPrivateReading(_ web:WKWebView) -> Bool {web.configuration.websiteDataStore.isPersistent == false}
    func startReadingTimer() {
        readingTimer?.invalidate()
        readingTimer = Timer.scheduledTimer(withTimeInterval:1,repeats:true){[weak self] _ in
            guard let self,!self.tabs.isEmpty else{return}
            let web=self.current, prefs=self.readingPrefs(web)
            guard prefs.automatic, Date().timeIntervalSince(self.lastReadingSave) >= Double(prefs.interval) else{return}
            self.lastReadingSave=Date();self.captureReading(web)
        }
    }
    func captureReading(_ web:WKWebView, name:String? = nil) {
        guard let url=web.url?.absoluteString, BrowserStorage.validURL(url), !web.isLoading, !readingRestoring.contains(ObjectIdentifier(web)), name != nil || readingPrefs(web).automatic else{return}
        let scroll=web.scrollView
        let y=max(0,Double(scroll.contentOffset.y+scroll.adjustedContentInset.top))
        let range=max(1,Double(scroll.contentSize.height-scroll.bounds.height+scroll.adjustedContentInset.top+scroll.adjustedContentInset.bottom))
        let p=ReadingPosition(url:url,name:name ?? web.title ?? url,y:y,fraction:min(1,y/range),manual:name != nil)
        let privateMode=isPrivateReading(web), key=ObjectIdentifier(web)
        func store(_ value:ReadingPosition) {
            if privateMode {
                guard self.tabs.contains(where:{$0 === web}) else{return}
                var s=self.privateReadingPositions[key] ?? ReadingStore();s.put(value);self.privateReadingPositions[key]=s
            }else{var s=ReadingStore.load(self.defaults);s.put(value);s.prune();s.save(self.defaults)}
        }
        store(p)
        web.callAsyncJavaScript("""
        const candidates=document.querySelectorAll('p,h1,h2,h3,li,blockquote');
        for(const el of candidates){const r=el.getBoundingClientRect();if(r.bottom>0&&r.top<innerHeight){return (el.textContent||'').trim().slice(0,160);}}
        return '';
        """,arguments:[:],in:nil,in:.defaultClient){result in
            guard web.url?.absoluteString == url,case .success(let raw)=result,let anchor=raw as? String,!anchor.isEmpty else{return}
            if privateMode {
                guard var s=self.privateReadingPositions[key],let i=s.positions.firstIndex(where:{$0.id==p.id}) else{return}
                s.positions[i].anchor=anchor;self.privateReadingPositions[key]=s
            }else{var s=ReadingStore.load(self.defaults);guard let i=s.positions.firstIndex(where:{$0.id==p.id}) else{return};s.positions[i].anchor=anchor;s.save(self.defaults)}
        }
    }
    func readingItems(_ web:WKWebView) -> [ReadingPosition] {
        if isPrivateReading(web){return privateReadingPositions[ObjectIdentifier(web)]?.positions ?? []}
        var s=ReadingStore.load(defaults);let count=s.positions.count;s.prune();if count != s.positions.count{s.save(defaults)};return s.positions
    }
    func restoreReading(_ p:ReadingPosition,on web:WKWebView) {
        guard web.url?.absoluteString == p.url else{return}
        let method=readingPrefs(web).method
        let scroll=web.scrollView
        let range=max(0,scroll.contentSize.height-scroll.bounds.height+scroll.adjustedContentInset.top+scroll.adjustedContentInset.bottom)
        let fallback=method == "pixel" ? CGFloat(p.y) : CGFloat(p.fraction)*range
        scroll.setContentOffset(CGPoint(x:scroll.contentOffset.x,y:min(range,max(0,fallback))-scroll.adjustedContentInset.top),animated:false)
        if method == "intelligent",!p.anchor.isEmpty {
            web.callAsyncJavaScript("""
            for(const el of document.querySelectorAll('p,h1,h2,h3,li,blockquote')){if((el.textContent||'').trim().startsWith(anchor)){el.scrollIntoView({block:'start'});return true;}}return false;
            """,arguments:["anchor":p.anchor],in:nil,in:.defaultClient,completionHandler:nil)
        }
    }
    func finishReadingNavigation(_ web:WKWebView) {
        let key=ObjectIdentifier(web);readingRestoring.insert(key)
        applyReadingSize(web)
        let p=pendingReading.removeValue(forKey:key) ?? readingItems(web).filter{!$0.manual && $0.url==web.url?.absoluteString}.max(by:{$0.date<$1.date})
        let explicit=readingExplicit.remove(key) != nil
        let mode=readingPrefs(web).restore
        DispatchQueue.main.asyncAfter(deadline:.now()+0.7){[weak self,weak web] in
            guard let self,let web else{return};self.readingRestoring.remove(key)
            guard self.tabs.contains(where:{$0 === web}),!web.isLoading,let p,web.url?.absoluteString==p.url else{return}
            if explicit || mode=="always"{self.restoreReading(p,on:web)}
            else if mode=="ask",web === self.current,self.presentedViewController==nil {
                let a=UIAlertController(title:"Restore reading position?",message:p.name,preferredStyle:.alert)
                a.addAction(UIAlertAction(title:"Start at top",style:.cancel));a.addAction(UIAlertAction(title:"Restore",style:.default){[weak self,weak web] _ in if let web{self?.restoreReading(p,on:web)}});self.present(a,animated:true)
            }
        }
    }
    func openReading(_ p:ReadingPosition) {
        guard !tabs.isEmpty,p.valid else{return}
        if current.url?.absoluteString==p.url{restoreReading(p,on:current)}
        else{let key=ObjectIdentifier(current);pendingReading[key]=p;readingExplicit.insert(key);navigate(current,p.url)}
    }
    func applyReadingSize(_ web:WKWebView) {
        let p=readingPrefs(web); let zoom = CGFloat(p.zoom)/100
        if web.pageZoom != zoom { web.pageZoom = zoom }
        applyWebsiteFont(web)
    }
    func applyDesktopPreference(_ web:WKWebView,host:String?) {
        web.configuration.defaultWebpagePreferences.preferredContentMode=readingPrefs(web,host:host).desktop ? .desktop : .recommended
    }
    func changeReadingPrefs(_ web:WKWebView,site:Bool,change:(inout ReadingPreferences)->Void) {
        if isPrivateReading(web){var p=readingPrefs(web);change(&p);if p.valid{privateReadingPrefs[ObjectIdentifier(web)]=p};return}
        var s=ReadingStore.load(defaults)
        if site,let host=web.url?.host?.lowercased(){var p=s.effective(host);change(&p);if p.valid{s.sites[host]=p}}
        else{var p=s.global;change(&p);if p.valid{s.global=p}}
        s.save(defaults)
    }
    func showReadingSettings(_ category:String) {
        let p=Panel(browser:self);p.settingsOnly=true;p.settingsCategory=category;p.modalPresentationStyle = .fullScreen;present(p,animated:true)
    }
    func saveNamedReading() {
        let a=UIAlertController(title:"Save reading position",message:nil,preferredStyle:.alert)
        a.addTextField{$0.placeholder="Marker name"}
        a.addAction(UIAlertAction(title:"Cancel",style:.cancel))
        a.addAction(UIAlertAction(title:"Save",style:.default){[weak self,weak a] _ in guard let self,!self.tabs.isEmpty else{return};let n=a?.textFields?.first?.text ?? "";self.captureReading(self.current,name:n.isEmpty ? "Reading marker" : n)})
        present(a,animated:true)
    }
}
extension Panel {
    func renderReadingSettings(_ category:String) {
        guard !browser.tabs.isEmpty else{return}
        let web=browser.current,priv=browser.isPrivateReading(web)
        let store=ReadingStore.load(browser.defaults)
        let p=priv ? browser.readingPrefs(web) : readingSiteScope ? store.effective(web.url?.host) : store.global
        func update(reload:Bool=false,_ change:(inout ReadingPreferences)->Void) {
            browser.changeReadingPrefs(web,site:readingSiteScope,change:change)
            for w in browser.tabs{browser.applyReadingSize(w)}
            if reload{browser.captureReading(web);browser.applyDesktopPreference(web,host:web.url?.host);web.reload()}
            self.render()
        }
        if !priv, !readingSiteScope, let host = web.url?.host?.lowercased(), store.sites[host] != nil { aboutText("This website has its own reading preferences. Switch scope to change the active rule.") }
        stack.addArrangedSubview(button(priv ? "Scope: Private tab (temporary)" : readingSiteScope ? "Scope: Current website" : "Scope: Global","globe"){[weak self] in guard let self,!priv else{return};self.readingSiteScope.toggle();self.render()})
        if category=="Reading positions" {
            stack.addArrangedSubview(button(p.automatic ? "Automatic saving: On" : "Automatic saving: Off","clock"){update{$0.automatic.toggle()}})
            for mode in ["always","ask","never"]{stack.addArrangedSubview(button("Restore: "+mode,p.restore==mode ? "checkmark.circle.fill":"circle"){update{$0.restore=mode}})}
            for method in ["intelligent","pixel","percentage"]{stack.addArrangedSubview(button("Method: "+method,p.method==method ? "checkmark.circle.fill":"circle"){update{$0.method=method}})}
            for n in [1,3,5,10]{stack.addArrangedSubview(button("Save every "+String(n)+" seconds",p.interval==n ? "checkmark.circle.fill":"circle"){update{$0.interval=n}})}
            for n in [7,30,90,365,0]{stack.addArrangedSubview(button(n==0 ? "Keep forever":"Keep "+String(n)+" days",p.days==n ? "checkmark.circle.fill":"circle"){update{$0.days=n}})}
            stack.addArrangedSubview(button("Saved positions manager","bookmark"){[weak self] in self?.settingsCategory="Saved positions";self?.render()})
        }else if category=="Website sizing" {
            aboutText("Text scaling combines with Website fonts (50–200% total). Y/N story pages use a larger default when no custom site rule is set. Page zoom is separate.")
            for (title,value,isZoom) in [("Text scaling",p.text,false),("Page zoom",p.zoom,true)] {
                let label=UILabel();label.textColor = .white;label.text=title+": "+String(value)+"%";stack.addArrangedSubview(label)
                let slider=UISlider();slider.minimumValue=50;slider.maximumValue=200;slider.value=Float(value);slider.accessibilityLabel=title
                slider.addAction(UIAction{[weak slider,weak label] _ in if let slider{label?.text=title+": "+String(Int(slider.value))+"%"}},for:.valueChanged)
                slider.addAction(UIAction{[weak slider] _ in if let slider{update{if isZoom{$0.zoom=Int(slider.value)}else{$0.text=Int(slider.value)}}}},for:[.touchUpInside,.touchUpOutside]);stack.addArrangedSubview(slider)
            }
            stack.addArrangedSubview(button("Reset sizing","arrow.counterclockwise"){update{$0.text=100;$0.zoom=100}})
        }else{
            stack.addArrangedSubview(button(p.desktop ? "Desktop mode: On" : "Desktop mode: Off","desktopcomputer"){update(reload:true){$0.desktop.toggle()}})
            aboutText("Changing the requested website mode reloads the current page. Websites may ignore this preference.")
        }
        if !priv,readingSiteScope,let host=web.url?.host?.lowercased(){stack.addArrangedSubview(button("Use global preferences","arrow.counterclockwise"){[weak self] in guard let self else{return};var s=ReadingStore.load(self.browser.defaults);s.sites.removeValue(forKey:host);s.save(self.browser.defaults);self.browser.applyReadingSize(web);self.render()})}
    }
    func renderSavedReading() {
        guard !browser.tabs.isEmpty else{return}
        let web=browser.current
        let field=UITextField();field.placeholder="Search saved positions";field.text=readingQuery;field.textColor = .white;field.borderStyle = .roundedRect
        field.addAction(UIAction{[weak self,weak field] _ in self?.readingQuery=field?.text ?? "";self?.render()},for:.editingDidEndOnExit);stack.addArrangedSubview(field)
        stack.addArrangedSubview(button("Save named marker","plus"){[weak self] in guard let self else{return};let b=self.browser;self.dismiss(animated:true){b.saveNamedReading()}})
        for p in browser.readingItems(web).sorted(by:{$0.date>$1.date}) where readingQuery.isEmpty || (p.name+" "+p.url).localizedCaseInsensitiveContains(readingQuery) {
            let title=(p.manual ? "Marker: ":"Automatic: ")+p.name+" · "+String(Int(p.fraction*100))+"%"
            stack.addArrangedSubview(button(title,"bookmark"){[weak self] in guard let self else{return};let b=self.browser;self.dismiss(animated:true){b.openReading(p)}})
            if p.manual { stack.addArrangedSubview(button("Rename "+p.name,"pencil"){[weak self] in
                guard let self else{return}
                let a=UIAlertController(title:"Rename marker",message:nil,preferredStyle:.alert);a.addTextField{$0.text=p.name}
                a.addAction(UIAlertAction(title:"Cancel",style:.cancel))
                a.addAction(UIAlertAction(title:"Save",style:.default){[weak self,weak a] _ in
                    guard let self,let n=a?.textFields?.first?.text,!n.isEmpty else{return}
                    if self.browser.isPrivateReading(web){let key=ObjectIdentifier(web);if var store=self.browser.privateReadingPositions[key],let i=store.positions.firstIndex(where:{$0.id==p.id}){store.positions[i].name=n;self.browser.privateReadingPositions[key]=store}}
                    else{var store=ReadingStore.load(self.browser.defaults);if let i=store.positions.firstIndex(where:{$0.id==p.id}){store.positions[i].name=n;store.save(self.browser.defaults)}}
                    self.render()
                });self.present(a,animated:true)
            }) }
            stack.addArrangedSubview(button("Delete "+p.name,"trash"){[weak self] in guard let self else{return};if self.browser.isPrivateReading(web){self.browser.privateReadingPositions[ObjectIdentifier(web)]?.positions.removeAll{$0.id==p.id}}else{var s=ReadingStore.load(self.browser.defaults);s.positions.removeAll{$0.id==p.id};s.save(self.browser.defaults)};self.render()})
        }
    }
}
