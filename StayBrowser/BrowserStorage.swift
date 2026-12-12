import Foundation

struct BrowserTabRecord: Codable {
    var id: UUID = UUID()
    var url: String
    var title: String? = nil
    var customName: String? = nil
    var scrollX: Double? = nil
    var scrollY: Double? = nil
    var pinned: Bool = false
    var groupID: UUID? = nil
    var interactionState: Data? = nil
}

struct BrowserTabGroup: Codable {
    var id = UUID()
    var name: String
    var icon: String = "folder"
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

    private func decode<T: Decodable>(_ type: T.Type, key: String, valid: (T) -> Bool) -> T? {
        guard let data = defaults.data(forKey: key),
              let value = try? JSONDecoder().decode(type, from: data),
              valid(value) else { return nil }
        return value
    }

    private func recover<T: Decodable>(_ type: T.Type, key: String, valid: (T) -> Bool) -> T? {
        if let value = decode(type, key: key, valid: valid) { return value }
        return decode(type, key: key + ".previous", valid: valid)
    }

    private func write<T: Codable>(_ value: T, key: String, valid: (T) -> Bool) {
        guard valid(value), let data = try? JSONEncoder().encode(value) else { return }
        if let old = defaults.data(forKey: key), old != data {
            if decode(T.self, key: key, valid: valid) != nil {
                defaults.set(old, forKey: key + ".previous")
            } else if defaults.data(forKey: key + ".recovery") == nil {
                defaults.set(old, forKey: key + ".recovery")
            }
        }
        defaults.set(data, forKey: key)
    }

    static func validURL(_ value: String) -> Bool {
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), let host = url.host else { return false }
        return !host.isEmpty
    }

    static func persistentSession(tabs: [BrowserTabRecord], selectedID: UUID?, privateIDs: Set<UUID>) -> BrowserSessionRecord {
        let regular = tabs.filter { !privateIDs.contains($0.id) }
        let selection = regular.contains { $0.id == selectedID } ? selectedID : regular.last?.id
        return BrowserSessionRecord(tabs: regular, selectedID: selection)
    }

    static func validSession(_ record: BrowserSessionRecord) -> Bool {
        record.version == 1 &&
        Set(record.tabs.map { $0.id }).count == record.tabs.count &&
        record.tabs.allSatisfy { validURL($0.url) && ($0.scrollX?.isFinite ?? true) && ($0.scrollY?.isFinite ?? true) } &&
        (record.tabs.isEmpty ? record.selectedID == nil : record.tabs.contains { $0.id == record.selectedID })
    }

    func loadSession() -> BrowserSessionRecord {
        if let record = recover(BrowserSessionRecord.self, key: Self.sessionKey, valid: Self.validSession) {
            return record
        }
        let urls = defaults.stringArray(forKey: "sessionURLs") ?? []
        let selected = defaults.integer(forKey: "sessionSelected")
        let indexed = urls.enumerated().filter { Self.validURL($0.element) }
        let tabs = indexed.map { BrowserTabRecord(url: $0.element) }
        let index = indexed.firstIndex { $0.offset == selected } ?? 0
        return BrowserSessionRecord(tabs: tabs, selectedID: tabs.isEmpty ? nil : tabs[index].id)
    }

    func saveSession(_ record: BrowserSessionRecord) {
        write(record, key: Self.sessionKey, valid: Self.validSession)
    }

    static func validSites(_ record: WebsitePreferenceStore) -> Bool {
        record.version == 1 && record.sites.allSatisfy { entry in
            !entry.key.isEmpty && (entry.value.textScale.map { $0.isFinite && (50...200).contains($0) } ?? true)
        }
    }

    func loadWebsitePreferences() -> WebsitePreferenceStore {
        recover(WebsitePreferenceStore.self, key: Self.sitesKey, valid: Self.validSites) ?? WebsitePreferenceStore()
    }

    func saveWebsitePreferences(_ record: WebsitePreferenceStore) {
        write(record, key: Self.sitesKey, valid: Self.validSites)
    }

    func loadBookmarks<T: Codable>(_ type: T.Type) -> [T] {
        recover([T].self, key: "bookmarks", valid: { _ in true }) ?? []
    }

    func saveBookmarks<T: Codable>(_ bookmarks: [T]) {
        write(bookmarks, key: "bookmarks", valid: { _ in true })
    }

    static func validGroups(_ groups: [BrowserTabGroup]) -> Bool {
        Set(groups.map { $0.id }).count == groups.count &&
        groups.allSatisfy { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !$0.icon.isEmpty }
    }
    func loadGroups() -> [BrowserTabGroup] {
        recover([BrowserTabGroup].self, key: "tabGroups.v1", valid: Self.validGroups) ?? []
    }
    func saveGroups(_ groups: [BrowserTabGroup]) {
        write(groups, key: "tabGroups.v1", valid: Self.validGroups)
    }

    static func websiteKey(_ url: URL) -> String? {
        url.host?.lowercased()
    }
}
