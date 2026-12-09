import Foundation

struct BrowserTabRecord: Codable {
    var id: UUID = UUID()
    var url: String
    var title: String? = nil
    var pinned: Bool = false
    var groupID: UUID? = nil
}

struct BrowserSessionRecord: Codable {
    var version: Int = 1
    var tabs: [BrowserTabRecord]
    var selectedID: UUID?
}

struct WebsitePreferences: Codable {
    var textScale: Double? = nil
    var desktopMode: Bool? = nil
    var keepAwake: Bool? = nil
    var restoreScroll: Bool? = nil
    var toolbarVisible: Bool? = nil
    var darkMode: Bool? = nil
    var autoScroll: Bool? = nil
}

struct WebsitePreferenceStore: Codable {
    var version: Int = 1
    var sites: [String: WebsitePreferences] = [:]
}

struct BrowserStorage {
    let defaults: UserDefaults
    static let sessionKey = "structuredSession.v1"
    static let sitesKey = "websitePreferences.v1"

    func loadSession() -> BrowserSessionRecord {
        if let data = defaults.data(forKey: Self.sessionKey),
           let record = try? JSONDecoder().decode(BrowserSessionRecord.self, from: data),
           record.version == 1, !record.tabs.isEmpty,
           Set(record.tabs.map { $0.id }).count == record.tabs.count {
            return record
        }
        let tabs = (defaults.stringArray(forKey: "sessionURLs") ?? []).map { BrowserTabRecord(url: $0) }
        let index = max(0, min(defaults.integer(forKey: "sessionSelected"), tabs.count - 1))
        return BrowserSessionRecord(tabs: tabs, selectedID: tabs.isEmpty ? nil : tabs[index].id)
    }

    func saveSession(_ record: BrowserSessionRecord) {
        if let data = try? JSONEncoder().encode(record) {
            defaults.set(data, forKey: Self.sessionKey)
        }
    }

    func loadWebsitePreferences() -> WebsitePreferenceStore {
        guard let data = defaults.data(forKey: Self.sitesKey),
              let record = try? JSONDecoder().decode(WebsitePreferenceStore.self, from: data),
              record.version == 1 else { return WebsitePreferenceStore() }
        return record
    }

    func saveWebsitePreferences(_ record: WebsitePreferenceStore) {
        if let data = try? JSONEncoder().encode(record) {
            defaults.set(data, forKey: Self.sitesKey)
        }
    }

    static func websiteKey(_ url: URL) -> String? {
        url.host?.lowercased()
    }
}
