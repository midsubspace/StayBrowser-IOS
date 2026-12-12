import Foundation

// Read-only migration preflight. Never copies, deletes or activates legacy data.
struct PersonalMigrationPlan: Codable, Equatable {
    let version: Int
    let keys: [String]
    let sessionValid: Bool
    let groupsValid: Bool
    var ready: Bool { version == 1 && sessionValid && groupsValid }
    static func inspect(defaults: UserDefaults, domain: String) -> PersonalMigrationPlan {
        let values = defaults.persistentDomain(forName: domain) ?? [:]
        let decoder = JSONDecoder()
        func valid<T: Decodable>(_ key: String, _ type: T.Type, _ validate: (T) -> Bool) -> Bool {
            guard let raw = values[key] else { return true }
            guard let data = raw as? Data, let decoded = try? decoder.decode(type, from: data) else { return false }
            return validate(decoded)
        }
        return PersonalMigrationPlan(version: 1, keys: values.keys.sorted(),
            sessionValid: valid(BrowserStorage.sessionKey, BrowserSessionRecord.self, BrowserStorage.validSession),
            groupsValid: valid("tabGroups.v1", [BrowserTabGroup].self, BrowserStorage.validGroups))
    }
}
