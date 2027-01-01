import Foundation

struct WebsiteFontSettings: Codable, Equatable {
    var enabled = false
    var family = "OpenDyslexic"
    var size = 100
    var weight = 0
    var lineHeight = 0
    var letterSpacing = 0
    var wordSpacing = 0
    static let families = ["Website Original", "OpenDyslexic", "System", "Arial", "Helvetica Neue", "Georgia", "Times New Roman", "Verdana", "Trebuchet MS", "Palatino", "Courier New", "Menlo", "Serif", "Sans-serif", "Monospace"]
    var valid: Bool { Self.families.contains(family) && (50...200).contains(size) && [0,400,500,600,700].contains(weight) && (0...250).contains(lineHeight) && (0...5).contains(letterSpacing) && (0...10).contains(wordSpacing) }
    var cssFamily: String {
        switch family {
        case "System": return "-apple-system, sans-serif"
        case "Serif": return "serif"
        case "Sans-serif": return "sans-serif"
        case "Monospace": return "monospace"
        case "OpenDyslexic": return "'StayOpenDyslexic', sans-serif"
        default: return "'" + family + "', sans-serif"
        }
    }
    static func isYNStory(host: String?, path: String) -> Bool {
        host?.lowercased() == "yn.app" && (path == "/chat" || path.hasPrefix("/chat/"))
    }
    // Both controls contribute once; the old competing -webkit-text-size-adjust
    // rules could override one another. Explicit site rules take precedence over
    // the recommended Y/N default, including an explicit 100% reset.
    func textScale(reading: Int, ynStory: Bool, explicitSite: Bool) -> Int {
        let font = enabled && valid ? size : 100
        let read = (50...200).contains(reading) ? reading : 100
        if ynStory && !explicitSite && !enabled && read == 100 { return 120 }
        return min(200, max(50, Int((Double(font * read) / 100).rounded())))
    }
    func sizingCSS(scale: Int, ynStory: Bool) -> String {
        guard (50...200).contains(scale) else { return "" }
        if ynStory {
            // Observed CSS baseline: 17px / 24px story text, 15px / 20px names.
            // Declarative selectors also match messages added after navigation.
            let ratio = Double(scale) / 100
            let line = enabled && lineHeight != 0 ? "" : "line-height: \(24 * ratio)px !important;"
            let nameLine = enabled && lineHeight != 0 ? "" : "line-height: \(20 * ratio)px !important;"
            return """
            html{-webkit-text-size-adjust:100% !important;}
            p.text-base{font-size:\(17 * ratio)px !important;\(line)}
            p.text-base :is(span,em,strong,b,i,a){font-size:inherit !important;\(enabled && lineHeight != 0 ? "" : "line-height:inherit !important;")}
            span.text-sm.font-semibold{font-size:\(15 * ratio)px !important;\(nameLine)}
            [contenteditable="plaintext-only"].text-base{font-size:\(17 * ratio)px !important;}
            """
        }
        return scale == 100 ? "" : "html{-webkit-text-size-adjust:\(scale)% !important;}"
    }
    func css(fontFaces: String = "") -> String {
        guard enabled, valid else { return "" }
        let exclude = ":not([class*='icon' i]):not([class*='fa-' i]):not([class*='material-symbol' i]):not([aria-hidden='true'])"
        let selectors = ["p","h1","h2","h3","h4","h5","h6","li","blockquote","article","main","td","th","label","a","span","div","textarea","[contenteditable='plaintext-only']"].map { $0 + exclude }.joined(separator: ",")
        var declarations = family == "Website Original" ? "" : "font-family: \(cssFamily) !important;"
        if weight != 0 { declarations += "font-weight: \(weight) !important;" }
        if lineHeight != 0 { declarations += "line-height: \(Double(lineHeight)/100) !important;" }
        if letterSpacing != 0 { declarations += "letter-spacing: \(letterSpacing)px !important;" }
        if wordSpacing != 0 { declarations += "word-spacing: \(wordSpacing)px !important;" }
        guard !declarations.isEmpty else { return "" }
        return (family == "OpenDyslexic" ? fontFaces : "") + selectors + "{" + declarations + "}"
    }
}
struct WebsiteFontStore: Codable {
    var global = WebsiteFontSettings()
    var sites: [String: WebsiteFontSettings] = [:]
    func effective(host: String?) -> WebsiteFontSettings { if let host = host, let value = sites[host], value.valid { return value }; return global.valid ? global : WebsiteFontSettings() }
    static let key = "websiteFonts.v1"
    static func load(_ defaults: UserDefaults) -> Self { guard let data = defaults.data(forKey: key), let store = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }; return store }
    func save(_ defaults: UserDefaults) { if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) } }
}
