import Foundation

enum NavigationAction: String, Codable, CaseIterable {
    case back, forward, bookmarks, tabs, menu, brightness, settings, history, save, refresh, home, newtab, none
    var title: String {
        switch self {
        case .back: return "Back"
        case .forward: return "Forward"
        case .bookmarks: return "Bookmarks"
        case .tabs: return "Tabs"
        case .menu: return "Menu"
        case .brightness: return "Screen brightness"
        case .settings: return "Settings"
        case .history: return "Browsing history"
        case .save: return "Bookmark current page"
        case .refresh: return "Refresh page"
        case .home: return "Homepage"
        case .newtab: return "New tab"
        case .none: return "Disabled"
        }
    }
}
enum NavigationButton: String, Codable, CaseIterable {
    case back, forward, bookmarks, tabs, menu
}
struct NavigationBinding: Codable {
    var button: NavigationButton
    var tap: NavigationAction
    var hold: NavigationAction
}
struct NavigationConfiguration: Codable {
    var version = 1
    var buttons: [NavigationBinding]
    static let key = "navigationConfiguration.v1"
    static func standard(menuHold: NavigationAction = .brightness) -> Self {
        Self(buttons: [
            .init(button: .back, tap: .back, hold: .none),
            .init(button: .forward, tap: .forward, hold: .none),
            .init(button: .bookmarks, tap: .bookmarks, hold: .save),
            .init(button: .tabs, tap: .tabs, hold: .none),
            .init(button: .menu, tap: .menu, hold: menuHold)
        ])
    }
    var valid: Bool {
        version == 1 && buttons.count == NavigationButton.allCases.count &&
        Set(buttons.map { $0.button }).count == buttons.count &&
        buttons.contains { $0.tap == .menu }
    }
    func binding(_ button: NavigationButton) -> NavigationBinding {
        buttons.first { $0.button == button } ?? Self.standard().buttons.first { $0.button == button }!
    }
    static func load(_ defaults: UserDefaults) -> Self {
        if let data = defaults.data(forKey: key),
           let value = try? JSONDecoder().decode(Self.self, from: data), value.valid { return value }
        return standard(menuHold: NavigationAction(rawValue: defaults.string(forKey: "menuHoldAction") ?? "") ?? .brightness)
    }
    @discardableResult func save(_ defaults: UserDefaults) -> Bool {
        guard valid, let data = try? JSONEncoder().encode(self) else { return false }
        defaults.set(data, forKey: Self.key)
        defaults.set(binding(.menu).hold.rawValue, forKey: "menuHoldAction")
        return true
    }
}
