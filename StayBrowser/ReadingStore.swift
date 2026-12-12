import Foundation

struct ReadingPosition: Codable, Equatable {
    var id = UUID()
    var url: String
    var name: String
    var y: Double
    var fraction: Double
    var anchor: String = ""
    var date = Date()
    var manual = false
    var valid: Bool { BrowserStorage.validURL(url) && y.isFinite && y >= 0 && fraction.isFinite && (0...1).contains(fraction) }
}
struct ReadingPreferences: Codable {
    var automatic = false
    var restore = "never"
    var method = "intelligent"
    var interval = 3
    var days = 90
    var text = 100
    var zoom = 100
    var desktop = false
    var valid: Bool { ["always","ask","never"].contains(restore) && ["intelligent","pixel","percentage"].contains(method) && [1,3,5,10].contains(interval) && [0,7,30,90,365].contains(days) && (50...200).contains(text) && (50...200).contains(zoom) }
}
struct ReadingStore: Codable {
    var global = ReadingPreferences()
    var sites: [String:ReadingPreferences] = [:]
    var positions: [ReadingPosition] = []
    static let key = "readingPositions.v1"
    static func load(_ defaults: UserDefaults) -> Self {
        guard let data=defaults.data(forKey:key), var s=try? JSONDecoder().decode(Self.self,from:data) else{return Self()}
        if !s.global.valid {s.global=ReadingPreferences()}
        s.sites=s.sites.filter{$0.value.valid};s.positions=s.positions.filter{$0.valid};return s
    }
    func effective(_ host:String?) -> ReadingPreferences {host.flatMap{sites[$0.lowercased()]} ?? global}
    mutating func put(_ p:ReadingPosition) {
        guard p.valid else{return}
        if !p.manual {positions.removeAll{!$0.manual && $0.url == p.url}}
        positions.append(p)
    }
    mutating func prune(now:Date = Date()) {
        let preferences = self
        positions.removeAll{p in
            let days=preferences.effective(URL(string:p.url)?.host).days
            return !p.manual && days > 0 && now.timeIntervalSince(p.date) > Double(days)*86400
        }
    }
    func save(_ defaults:UserDefaults) {if let data=try? JSONEncoder().encode(self){defaults.set(data,forKey:Self.key)}}
}
