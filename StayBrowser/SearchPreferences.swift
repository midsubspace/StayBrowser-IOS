import Foundation

enum SearchEngine: String, CaseIterable {
    case google, duckduckgo, bing, brave, yahoo, custom
    var title: String {
        switch self {
        case .google: return "Google"
        case .duckduckgo: return "DuckDuckGo"
        case .bing: return "Bing"
        case .brave: return "Brave Search"
        case .yahoo: return "Yahoo"
        case .custom: return "Custom"
        }
    }
    var template: String {
        switch self {
        case .google: return "https://www.google.com/search?q={query}"
        case .duckduckgo: return "https://duckduckgo.com/?q={query}"
        case .bing: return "https://www.bing.com/search?q={query}"
        case .brave: return "https://search.brave.com/search?q={query}"
        case .yahoo: return "https://search.yahoo.com/search?p={query}"
        case .custom: return ""
        }
    }
}
struct SearchPreferences {
    let defaults: UserDefaults
    func key(_ privateMode: Bool) -> String { privateMode ? "privateSearchEngine" : "regularSearchEngine" }
    func engine(_ privateMode: Bool) -> SearchEngine {
        SearchEngine(rawValue: defaults.string(forKey: key(privateMode)) ?? "") ?? (privateMode ? .duckduckgo : .google)
    }
    static func validTemplate(_ template: String) -> Bool {
        guard template.contains("{query}"), let url = URLComponents(string: template.replacingOccurrences(of: "{query}", with: "test")), url.scheme == "https", let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else { return false }
        return !host.contains("test") || URLComponents(string: template)?.host == host
    }
    func template(_ privateMode: Bool) -> String {
        let e = engine(privateMode)
        if e != .custom { return e.template }
        let t = defaults.string(forKey: key(privateMode) + ".template") ?? ""
        return Self.validTemplate(t) ? t : (privateMode ? SearchEngine.duckduckgo.template : SearchEngine.google.template)
    }
    func url(_ query: String, privateMode: Bool) -> URL? {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))) else { return nil }
        return URL(string: template(privateMode).replacingOccurrences(of: "{query}", with: encoded))
    }
    func homepage(_ privateMode: Bool) -> String {
        guard let url = url("", privateMode: privateMode), let host = url.host else { return "https://duckduckgo.com/" }
        return "https://" + host + (url.port.map { ":\($0)" } ?? "") + "/"
    }
}
