import Foundation

enum NavigationAction: String, Codable, CaseIterable {
    case back, forward, bookmarks, tabs, menu, brightness, settings, history, save, refresh, home, newtab, fullscreen, closeTab, share, copyURL, favorite, search, volume, quick, privateTab, translate, originalText, translateSelection, cancelTranslation, darkMode, darkSettings, saveReading, restoreReading, readingManager, websiteSizing, desktopMode, clipboard, none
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
        case .fullscreen: return "Full screen"
        case .closeTab: return "Close tab"
        case .share: return "Share"
        case .copyURL: return "Copy URL"
        case .favorite: return "Favorite page"
        case .search: return "Search / address"
        case .volume: return "Media volume"
        case .quick: return "Quick controls"
        case .privateTab: return "New private tab"
        case .translate: return "Translate page"
        case .originalText: return "Original text"
        case .translateSelection: return "Translate selection"
        case .cancelTranslation: return "Cancel translation"
        case .darkMode: return "Toggle website dark mode"
        case .darkSettings: return "Website dark mode settings"
        case .saveReading: return "Save reading marker"
        case .restoreReading: return "Restore reading position"
        case .readingManager: return "Saved positions"
        case .websiteSizing: return "Website sizing"
        case .desktopMode: return "Toggle desktop mode"
        case .clipboard: return "Clipboard Library"
        case .none: return "Disabled"
        }
    }
}
enum NavigationButton: String, Codable, CaseIterable {
    case back, forward, bookmarks, tabs, menu, home, refresh, search, brightness, fullscreen, history, save, favorite, closeTab, newtab, share, copyURL, volume, quick, privateTab, translate, originalText, translateSelection, cancelTranslation, darkMode, darkSettings, saveReading, restoreReading, readingManager, websiteSizing, desktopMode, clipboard
    var action: NavigationAction { NavigationAction(rawValue: rawValue) ?? .none }
    var symbol: String {
        switch self {
        case .back: return "chevron.left"
        case .forward: return "chevron.right"
        case .bookmarks: return "bookmark"
        case .tabs: return "square.on.square"
        case .menu: return "ellipsis"
        case .home: return "house"
        case .refresh: return "arrow.clockwise"
        case .search: return "magnifyingglass"
        case .brightness: return "sun.max"
        case .fullscreen: return "arrow.up.left.and.arrow.down.right"
        case .history: return "clock"
        case .save: return "bookmark.fill"
        case .favorite: return "star"
        case .closeTab: return "xmark"
        case .newtab: return "plus"
        case .share: return "square.and.arrow.up"
        case .copyURL: return "doc.on.doc"
        case .volume: return "speaker.wave.2"
        case .quick: return "switch.2"
        case .privateTab: return "eye.slash"
        case .translate: return "globe"
        case .originalText: return "arrow.counterclockwise"
        case .translateSelection: return "text.cursor"
        case .cancelTranslation: return "xmark.circle"
        case .darkMode: return "moon.fill"
        case .darkSettings: return "moon.circle"
        case .saveReading: return "bookmark.fill"
        case .restoreReading: return "arrow.uturn.backward"
        case .readingManager: return "list.bullet"
        case .websiteSizing: return "textformat.size"
        case .desktopMode: return "desktopcomputer"
        case .clipboard: return "clipboard"
        }
    }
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
        version == 1 && !buttons.isEmpty && buttons.count <= NavigationButton.allCases.count &&
        Set(buttons.map { $0.button }).count == buttons.count &&
        buttons.contains { $0.tap == .menu }
    }
    func binding(_ button: NavigationButton) -> NavigationBinding {
        buttons.first { $0.button == button } ?? NavigationBinding(button: button, tap: button.action, hold: .none)
    }
    static func load(_ defaults: UserDefaults) -> Self {
        if let data = defaults.data(forKey: key),
           let value = try? JSONDecoder().decode(Self.self, from: data), value.valid { return value }
        return standard(menuHold: NavigationAction(rawValue: defaults.string(forKey: "menuHoldAction") ?? "") ?? .brightness)
    }
    @discardableResult func save(_ defaults: UserDefaults) -> Bool {
        guard valid, let data = try? JSONEncoder().encode(self) else { return false }
        defaults.set(data, forKey: Self.key)
        if buttons.contains(where: { $0.button == .menu }) { defaults.set(binding(.menu).hold.rawValue, forKey: "menuHoldAction") }
        return true
    }
}
