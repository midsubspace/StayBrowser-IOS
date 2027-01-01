import UIKit
import WebKit
import UniformTypeIdentifiers

struct LocalBackup: Codable {
    var version = 1
    var created = Date()
    var appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    var preferences: Data
    var clipboard: ClipState
    static let limit = 64 * 1024 * 1024
    static let keys = Set("""
    bookmarks folders folderMetadata history historyDates historyTitles structuredSession.v1 tabGroups.v1 startupArchive.v1 recentlyClosed.v1 websitePreferences.v1 readingPositions.v1 websiteFonts.v1 websiteDark.v1 navigationConfiguration.v1 toolbarAppearance.v1 home showStatus toolbarVisible historyMode historyDays startupMode startupFirstTab restoreTabScroll restoreSessionScroll menuHoldAction regularSearchEngine privateSearchEngine regularSearchEngine.template privateSearchEngine.template tabFont tabHeight tabSpacing tabShade tabDomains tabPreviews tabContrast tabLayout compactTabList widePinnedCards expandedTabHeader compactPinnedSection tabListIcons tabSingleLine tabDragHaptics markFont markSpacing markShade markIcon markDomains markCounts markContrast markLayout compactMarkList expandedMarkHeader folderPickerLayout markSearchLocal markDragHaptics markSort historyFont historySpacing historyShade historyContrast compactHistoryRows expandedHistoryHeader keepAwake orientationLock customBrightness clock24 autoHideToolbar floatingEnabled toolbarHideDelay floatingSize floatingOpacity floatingHoldAction floatingX floatingY gestureHoldDuration gestureCornerSize gestureHaptics quickItems popupBehavior externalLinkBehavior linkBehavior translationCacheDays translationCacheMB translationCacheEnabled translationPrefetch translationTarget translationDynamic translationExcludedLanguages translationRules autoTranslation
    """.split(whereSeparator: { $0.isWhitespace }).map(String.init)).union(BrowserGesture.allCases.map { "gesture." + $0.rawValue })
    static let structured = Set(["bookmarks","structuredSession.v1","tabGroups.v1","startupArchive.v1","recentlyClosed.v1","websitePreferences.v1","readingPositions.v1","websiteFonts.v1","websiteDark.v1","navigationConfiguration.v1","toolbarAppearance.v1"])
    static func invalid() -> NSError { NSError(domain: "AeternumBackup", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid, oversized or unsupported backup."]) }
    static func strip(_ record: BrowserTabRecord) -> BrowserTabRecord {
        var copy = record; copy.interactionState = nil; return copy
    }
    @MainActor static func capture(_ browser: Browser) throws -> Self {
        browser.persistSession()
        browser.save()
        guard browser.clipboardPrototype.available else { throw ClipError.unavailable }
        let d = browser.defaults
        var values: [String: Any] = [:]
        for key in keys { if let value = d.object(forKey: key) { values[key] = value } }
        var session = browser.storage.loadSession()
        session.tabs = session.tabs.map(strip)
        values["structuredSession.v1"] = try JSONEncoder().encode(session)
        values["startupArchive.v1"] = try JSONEncoder().encode(browser.archivedTabs.map(strip))
        values["recentlyClosed.v1"] = try JSONEncoder().encode(browser.closedTabs.map { item in
            var copy = item; copy.record = strip(item.record); return copy
        })
        let data = try PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0)
        return Self(preferences: data, clipboard: browser.clipboardPrototype.state)
    }
    func validated() throws -> [String: Any] {
        guard version == 1, preferences.count <= Self.limit else { throw Self.invalid() }
        try clipboard.validate()
        guard let values = try PropertyListSerialization.propertyList(from: preferences, options: [], format: nil) as? [String: Any],
              Set(values.keys).isSubset(of: Self.keys) else { throw Self.invalid() }
        let decoder = JSONDecoder()
        func decode<T: Decodable>(_ type: T.Type, _ key: String) throws -> T? {
            guard let value = values[key] else { return nil }
            guard let data = value as? Data else { throw Self.invalid() }
            do { return try decoder.decode(type, from: data) }
            catch { throw NSError(domain: "AeternumBackup", code: 2, userInfo: [NSLocalizedDescriptionKey: "Backup validation failed for " + key + ". Existing data has not been replaced."]) }
        }
        if let session = try decode(BrowserSessionRecord.self, "structuredSession.v1") {
            guard BrowserStorage.validSession(session), session.tabs.count <= 500, session.tabs.allSatisfy({ $0.interactionState == nil }) else { throw Self.invalid() }
        }
        if let items = try decode([Browser.Bookmark].self, "bookmarks") {
            guard items.count <= 20000, items.allSatisfy({ BrowserStorage.validURL($0.url) }) else { throw Self.invalid() }
        }
        if let groups = try decode([BrowserTabGroup].self, "tabGroups.v1"), !BrowserStorage.validGroups(groups) { throw Self.invalid() }
        if let sites = try decode(WebsitePreferenceStore.self, "websitePreferences.v1"), !BrowserStorage.validSites(sites) { throw Self.invalid() }
        if let items = try decode([BrowserTabRecord].self, "startupArchive.v1"), !items.allSatisfy({ BrowserStorage.validURL($0.url) && $0.interactionState == nil }) { throw Self.invalid() }
        if let items = try decode([ClosedTab].self, "recentlyClosed.v1"), !items.allSatisfy({ BrowserStorage.validURL($0.record.url) && $0.record.interactionState == nil }) { throw Self.invalid() }
        if let reading = try decode(ReadingStore.self, "readingPositions.v1"), !reading.global.valid || !reading.sites.values.allSatisfy({ $0.valid }) || !reading.positions.allSatisfy({ $0.valid }) { throw Self.invalid() }
        if let fonts = try decode(WebsiteFontStore.self, "websiteFonts.v1"), !fonts.global.valid || !fonts.sites.values.allSatisfy({ $0.valid }) { throw Self.invalid() }
        if let dark = try decode(WebsiteDarkStore.self, "websiteDark.v1"), !dark.global.valid || !dark.sites.values.allSatisfy({ $0.valid }) { throw Self.invalid() }
        _ = try decode(NavigationConfiguration.self, "navigationConfiguration.v1")
        _ = try decode(ToolbarAppearance.self, "toolbarAppearance.v1")
        if let home = values["home"], !(home is String && BrowserStorage.validURL(home as! String)) { throw Self.invalid() }
        if let history = values["history"], !(history is [String] && (history as! [String]).allSatisfy(BrowserStorage.validURL)) { throw Self.invalid() }
        for (key,value) in values where !Self.structured.contains(key) {
            if let n = value as? NSNumber {
                guard n.doubleValue.isFinite, abs(n.doubleValue) <= 100000 else { throw Self.invalid() }
            } else if !(value is String || value is [String] || value is [Double] || value is [String:String] || value is [String:Double]) { throw Self.invalid() }
        }
        return values
    }
    func encoded() throws -> Data {
        _ = try validated()
        let data = try JSONEncoder().encode(self)
        guard data.count <= Self.limit else { throw Self.invalid() }
        return data
    }
    static func read(_ url: URL) throws -> Self {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: limit + 1) ?? Data()
        guard data.count <= limit else { throw invalid() }
        let backup = try JSONDecoder().decode(Self.self, from: data)
        _ = try backup.validated()
        return backup
    }
    static var pending: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AeternumPendingDataOperation.json")
    }
    struct Operation: Codable { var wipe: Bool; var backup: LocalBackup? }
    static func stage(_ operation: Operation) throws {
        if let backup = operation.backup { _ = try backup.encoded() }
        try FileManager.default.createDirectory(at: pending.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(operation).write(to: pending, options: [.atomic, .completeFileProtection])
    }
    // Run only before constructing Browser or any persistent web view.
    @MainActor static func applyPending(completion: @escaping (String?) -> Void) {
        guard FileManager.default.fileExists(atPath: pending.path) else { completion(nil); return }
        do {
            let operation = try JSONDecoder().decode(Operation.self, from: Data(contentsOf: pending))
            let d = UserDefaults.standard
            let fm = FileManager.default
            if operation.wipe {
                guard !AppLock.shared.enabled else { throw invalid() }
                let clipboard = ClipboardStore.defaultURL().deletingLastPathComponent()
                if fm.fileExists(atPath: clipboard.path) { try fm.removeItem(at: clipboard) }
                if let id = Bundle.main.bundleIdentifier { d.removePersistentDomain(forName: id) }
                PageTranslationCache.shared.clear()
                let store = WKWebsiteDataStore.default()
                store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {
                    do { try fm.removeItem(at: pending); completion("Browser data wiped. Exported files outside the app were not deleted.") }
                    catch { completion("Wipe finished, but the pending marker could not be removed. Contact support before restarting.") }
                }
            } else {
                guard let backup = operation.backup else { throw invalid() }
                let values = try backup.validated()
                let clips = ClipboardStore(url: ClipboardStore.defaultURL())
                try clips.update { $0 = backup.clipboard }
                for key in keys {
                    for suffix in ["", ".previous", ".recovery"] { d.removeObject(forKey: key + suffix) }
                }
                for key in ["sessionURLs","sessionSelected"] { d.removeObject(forKey: key) }
                for (key,value) in values { d.set(value, forKey: key) }
                try fm.removeItem(at: pending)
                completion("Backup restored. Website logins and App Lock were not imported.")
            }
        } catch { completion("Data operation could not finish: " + error.localizedDescription + ". Pending operation retained for retry or cancellation.") }
    }
}

extension Panel: UIDocumentPickerDelegate {
    func renderBackupSettings() {
        aboutText("Portable local backup of supported normal browser data and clipboard. Files are NOT encrypted. Cookies, passwords, private tabs, App Lock and WebKit navigation archives are excluded.")
        if FileManager.default.fileExists(atPath: LocalBackup.pending.path) {
            aboutText("A data operation is queued. Fully close and reopen Aeternum to apply it.")
            stack.addArrangedSubview(button("Cancel queued operation", "xmark.circle") { [weak self] in
                do { try FileManager.default.removeItem(at: LocalBackup.pending); self?.render() }
                catch { self?.backupNotice(error.localizedDescription) }
            })
        }
        stack.addArrangedSubview(button("Create local backup", "square.and.arrow.up") { [weak self] in self?.exportLocalBackup() })
        stack.addArrangedSubview(button("Restore local backup", "square.and.arrow.down") { [weak self] in
            guard let self else { return }
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: true)
            picker.delegate = self; self.present(picker, animated: true)
        })
        stack.addArrangedSubview(button("Wipe all browser data", "trash") { [weak self] in self?.confirmLocalWipe() })
    }
    func backupNotice(_ message: String) {
        let a = UIAlertController(title: "Backup & Restore", message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default)); present(a, animated: true)
    }
    func exportLocalBackup() {
        do {
            let data = try LocalBackup.capture(browser).encoded()
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Aeternum-" + UUID().uuidString + ".aeternumbackup")
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            backupExportURL = url
            let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
            picker.delegate = self; present(picker, animated: true)
        } catch { backupNotice(error.localizedDescription) }
    }
    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { cleanBackupExport() }
    func cleanBackupExport() {
        if let url = backupExportURL { try? FileManager.default.removeItem(at: url); backupExportURL = nil }
    }
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        if backupExportURL != nil { cleanBackupExport(); return }
        guard let url = urls.first else { return }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let backup = try LocalBackup.read(url)
            let message = "Created \(backup.created.formatted()), version \(backup.appVersion). \(backup.clipboard.entries.count) clipboard entries and \(backup.clipboard.folders.count) clipboard folders. Supported destination data will be replaced. Export a separate safety backup first. Existing website cookies and App Lock remain unchanged."
            let a = UIAlertController(title: "Restore backup?", message: message, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            a.addAction(UIAlertAction(title: "Queue restore", style: .destructive) { [weak self] _ in
                do { try LocalBackup.stage(.init(wipe: false, backup: backup)); self?.render(); self?.backupNotice("Fully close and reopen Aeternum to restore. Changes made before restarting will be replaced.") }
                catch { self?.backupNotice(error.localizedDescription) }
            })
            present(a, animated: true)
        } catch { backupNotice(error.localizedDescription) }
    }
    func confirmLocalWipe() {
        guard !AppLock.shared.enabled else { backupNotice("Disable App Lock with your existing password before wiping."); return }
        let a = UIAlertController(title: "Permanently wipe browser data?", message: "Deletes tabs, bookmarks, history, clipboard, preferences, cookies and website storage on next cold launch. Export a backup first. Type WIPE to confirm.", preferredStyle: .alert)
        a.addTextField { $0.placeholder = "WIPE"; $0.autocapitalizationType = .allCharacters }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Wipe", style: .destructive) { [weak self, weak a] _ in
            guard a?.textFields?.first?.text == "WIPE" else { self?.backupNotice("Confirmation did not match. Nothing was queued."); return }
            do { try LocalBackup.stage(.init(wipe: true, backup: nil)); self?.render(); self?.backupNotice("Fully close and reopen Aeternum to wipe its data.") }
            catch { self?.backupNotice(error.localizedDescription) }
        })
        present(a, animated: true)
    }
}
