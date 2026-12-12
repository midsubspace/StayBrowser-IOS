import Foundation

// Foundation only. No runtime routing or migration until later substages.
enum BrowserProfile: Equatable {
    case personal
    case disposable
}
final class ProfileMemoryStore {
    private var values: [String: Data] = [:]
    private(set) var generation = UUID()
    func read(_ key: String) -> Data? { values[key] }
    @discardableResult
    func write(_ data: Data, key: String, generation expected: UUID) -> Bool {
        guard expected == generation else { return false }
        values[key] = data
        return true
    }
    func reset() {
        values.removeAll()
        generation = UUID()
    }
}
struct ProfileStorageFoundation {
    let personal: BrowserStorage
    let disposable = ProfileMemoryStore()
    init(existingDefaults: UserDefaults) {
        personal = BrowserStorage(defaults: existingDefaults)
    }
}
