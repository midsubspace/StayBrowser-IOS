import Foundation

struct WebsiteFontSettings: Codable, Equatable {
    var enabled = false
    var family = "OpenDyslexic"
    var size = 100
    var weight = 0
    var lineHeight = 0
    var letterSpacing = 0
    var wordSpacing = 0
    static let families = ["OpenDyslexic", "System", "Arial", "Helvetica Neue", "Georgia", "Times New Roman", "Verdana", "Trebuchet MS", "Palatino", "Courier New", "Menlo", "Serif", "Sans-serif", "Monospace"]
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
    func css(fontFaces: String = "") -> String {
        guard enabled, valid else { return "" }
        let exclude = ":not([class*='icon' i]):not([class*='fa-' i]):not([class*='material-symbol' i]):not([aria-hidden='true'])"
        let selectors = ["p","h1","h2","h3","h4","h5","h6","li","blockquote","article","main","td","th","label","a","span","div"].map { $0 + exclude }.joined(separator: ",")
        var declarations = "font-family: \(cssFamily) !important;"
        if weight != 0 { declarations += "font-weight: \(weight) !important;" }
        if lineHeight != 0 { declarations += "line-height: \(Double(lineHeight)/100) !important;" }
        if letterSpacing != 0 { declarations += "letter-spacing: \(letterSpacing)px !important;" }
        if wordSpacing != 0 { declarations += "word-spacing: \(wordSpacing)px !important;" }
        return (family == "OpenDyslexic" ? fontFaces : "") + selectors + "{" + declarations + "}html{-webkit-text-size-adjust:\(size)% !important;}"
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
