import Foundation

enum WebsiteAppearanceMode: String, Codable, CaseIterable {
    case original, automatic, nativeDark, forcedDark, amoled, sepia, custom
    var title: String {
        switch self {
        case .original: return "Original"
        case .automatic: return "Automatic"
        case .nativeDark: return "Native dark"
        case .forcedDark: return "Forced dark"
        case .amoled: return "AMOLED"
        case .sepia: return "Sepia"
        case .custom: return "Custom"
        }
    }
}
struct WebsiteDarkSettings: Codable, Equatable {
    var mode: WebsiteAppearanceMode = .original
    var background = "#121212"
    var text = "#E8E8E8"
    var link = "#8AB4F8"
    var brightness = 100
    var contrast = 100
    var imageDimming = 0
    static func validColor(_ value: String) -> Bool {
        value.count == 7 && value.first == "#" && value.dropFirst().allSatisfy { "0123456789abcdefABCDEF".contains($0) }
    }
    var valid: Bool {
        [background,text,link].allSatisfy(Self.validColor) && (50...150).contains(brightness) && (50...150).contains(contrast) && (0...80).contains(imageDimming)
    }
    func css(systemDark: Bool, nativeSupported: Bool) -> String {
        guard valid else { return "" }
        let effective = mode == .automatic ? (systemDark ? (nativeSupported ? WebsiteAppearanceMode.nativeDark : .forcedDark) : .original) : mode
        guard effective != .original else { return "" }
        if effective == .nativeDark { return ":root{color-scheme:dark!important;}" }
        let bg = effective == .amoled ? "#000000" : effective == .sepia ? "#F4ECD8" : effective == .custom ? background : "#121212"
        let fg = effective == .sepia ? "#493B2B" : effective == .custom ? text : "#E8E8E8"
        let ln = effective == .sepia ? "#79542A" : effective == .custom ? link : "#8AB4F8"
        let scheme = effective == .sepia ? "light" : "dark"
        return """
        :root{color-scheme:\(scheme)!important;background-color:\(bg)!important;color:\(fg)!important;}
        body,main,article,section,header,footer,nav,aside,div,table,thead,tbody,tr,td,th,form,dialog,details,summary,blockquote,pre,code,input,textarea,select,button{background-color:\(bg)!important;color:\(fg)!important;border-color:\(fg)55!important;}
        p,span,h1,h2,h3,h4,h5,h6,li,label,dt,dd,strong,em,b,i{color:\(fg)!important;}
        a,a *{color:\(ln)!important;}
        \(imageDimming == 0 ? "" : "img,video,canvas{filter:brightness(\(100-imageDimming)%)!important;}")
        \(brightness == 100 && contrast == 100 ? "" : "html{filter:brightness(\(brightness)%) contrast(\(contrast)%);}")
        """
    }
}
struct WebsiteDarkStore: Codable {
    var global = WebsiteDarkSettings()
    var sites: [String:WebsiteDarkSettings] = [:]
    static let key = "websiteDark.v1"
    static func load(_ defaults: UserDefaults) -> Self {
        guard let data=defaults.data(forKey:key), let value=try? JSONDecoder().decode(Self.self,from:data) else { return Self() }
        var result=value
        if !result.global.valid { result.global=WebsiteDarkSettings() }
        result.sites=result.sites.filter { $0.value.valid }
        return result
    }
    func effective(host: String?) -> WebsiteDarkSettings { host.flatMap { sites[$0.lowercased()] } ?? global }
    func save(_ defaults: UserDefaults) {
        guard global.valid, sites.values.allSatisfy({$0.valid}), let data=try? JSONEncoder().encode(self) else { return }
        defaults.set(data,forKey:Self.key)
    }
}
