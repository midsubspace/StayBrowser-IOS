import Foundation

struct ClipEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    var nickname = ""
    var note = ""
    var tags = ""
    var folderID: UUID?
    var saved = false
    var favorite = false
    var pinned = false
    var created = Date()
    var lastUsed = Date()
    var uses = 0
    var title: String {
        let value = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? String(text.replacingOccurrences(of: "\n", with: " ").prefix(80)) : value
    }
    var protected: Bool { saved || favorite || pinned }
}
struct ClipFolder: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var parentID: UUID?
    var icon = "folder"
    var color = "blue"
}
struct ClipState: Codable, Equatable {
    var version = 1
    var entries: [ClipEntry] = []
    var folders: [ClipFolder] = []
    var deduplicate = true
    // 0 = unlimited; limits apply only to unprotected history.
    var historyLimit = 0
    var retentionDays = 0
    var sort = "Recent"
    var layout = "List"
    static let maxBytes = 32 * 1024 * 1024
    static let maxTextBytes = 8192
    static let sorts = ["Recent", "Newest", "Oldest", "Name", "Most used", "Manual"]
    static let layouts = ["List", "Grid", "Cards"]
    static let colors = ["blue", "purple", "green", "orange", "pink", "gray"]
    static let icons = ["folder", "star", "book", "link", "briefcase", "text.document"]
    static func validText(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text.utf8.count <= maxTextBytes
    }
    func validate() throws {
        guard version == 1, entries.count <= 10000, folders.count <= 1000,
              Set(entries.map(\.id)).count == entries.count,
              Set(folders.map(\.id)).count == folders.count,
              [0,100,500,1000,5000].contains(historyLimit), [0,7,30,90,365].contains(retentionDays),
              Self.sorts.contains(sort), Self.layouts.contains(layout) else { throw ClipError.invalid }
        let lookup = Dictionary(uniqueKeysWithValues: folders.map { ($0.id,$0) })
        for folder in folders {
            guard !folder.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  folder.name.utf8.count <= 200, Self.colors.contains(folder.color),
                  Self.icons.contains(folder.icon) else { throw ClipError.invalid }
            var seen: Set<UUID> = [folder.id]
            var parent = folder.parentID
            while let id = parent {
                guard seen.insert(id).inserted, seen.count <= 12, let ancestor = lookup[id] else { throw ClipError.invalid }
                parent = ancestor.parentID
            }
        }
        for entry in entries {
            guard Self.validText(entry.text), entry.nickname.utf8.count <= 200, entry.note.utf8.count <= 4096,
                  entry.tags.utf8.count <= 512, entry.uses >= 0, entry.uses < Int.max,
                  entry.folderID == nil || lookup[entry.folderID!] != nil else { throw ClipError.invalid }
        }
    }
    func folderPath(_ id: UUID?) -> String {
        guard let id else { return "Unfiled" }
        var result: [String] = []
        var next: UUID? = id
        var seen = Set<UUID>()
        while let current = next, seen.insert(current).inserted, let folder = folders.first(where: { $0.id == current }) {
            result.insert(folder.name, at: 0); next = folder.parentID
        }
        return result.joined(separator: " / ")
    }
    func ordered(_ values: [ClipEntry], by sort: String? = nil) -> [ClipEntry] {
        let mode = sort ?? self.sort
        let positions = Dictionary(uniqueKeysWithValues: entries.enumerated().map { ($0.element.id, $0.offset) })
        return values.sorted { a,b in
            if a.pinned != b.pinned { return a.pinned }
            switch mode {
            case "Manual": return (positions[a.id] ?? 0) < (positions[b.id] ?? 0)
            case "Name":
                let c = a.title.localizedStandardCompare(b.title)
                if c != .orderedSame { return c == .orderedAscending }
            case "Newest": if a.created != b.created { return a.created > b.created }
            case "Oldest": if a.created != b.created { return a.created < b.created }
            case "Most used": if a.uses != b.uses { return a.uses > b.uses }
            default: break
            }
            if a.lastUsed != b.lastUsed { return a.lastUsed > b.lastUsed }
            return a.id.uuidString < b.id.uuidString
        }
    }
    mutating func capture(_ text: String, now: Date = Date()) throws {
        guard Self.validText(text) else { throw ClipError.text }
        if deduplicate, let index = entries.firstIndex(where: { $0.text == text }) {
            entries[index].lastUsed = now
        } else {
            entries.insert(ClipEntry(text: text, created: now, lastUsed: now), at: 0)
        }
        prune(now: now)
    }
    mutating func prune(now: Date = Date()) {
        if retentionDays > 0 {
            let cutoff = now.addingTimeInterval(-Double(retentionDays) * 86400)
            entries.removeAll { !$0.protected && $0.lastUsed < cutoff }
        }
        if historyLimit > 0 {
            let history = ordered(entries.filter { !$0.protected }, by: "Recent")
            let removed = Set(history.dropFirst(historyLimit).map(\.id))
            entries.removeAll { removed.contains($0.id) }
        }
    }
    mutating func markUsed(_ id: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        if entries[index].uses < Int.max - 1 { entries[index].uses += 1 }
        entries[index].lastUsed = Date()
    }
    mutating func removeFolder(_ id: UUID) {
        // Reparent direct children and entries; never silently delete contents.
        guard let folder = folders.first(where: { $0.id == id }) else { return }
        for i in folders.indices where folders[i].parentID == id { folders[i].parentID = folder.parentID }
        for i in entries.indices where entries[i].folderID == id { entries[i].folderID = folder.parentID }
        folders.removeAll { $0.id == id }
    }
    mutating func merge(_ incoming: ClipState) throws {
        try incoming.validate()
        // Existing identities and settings win; folder references remain valid.
        let oldFolderIDs = Set(folders.map(\.id))
        folders.append(contentsOf: incoming.folders.filter { !oldFolderIDs.contains($0.id) })
        let oldEntryIDs = Set(entries.map(\.id))
        entries.append(contentsOf: incoming.entries.filter { !oldEntryIDs.contains($0.id) })
        try validate()
    }
    func encoded() throws -> Data {
        try validate()
        let data = try JSONEncoder().encode(self)
        guard data.count <= Self.maxBytes else { throw ClipError.capacity }
        return data
    }
    static func decode(_ data: Data) throws -> Self {
        guard data.count <= maxBytes else { throw ClipError.capacity }
        let result = try JSONDecoder().decode(Self.self, from: data)
        try result.validate()
        return result
    }
}
enum ClipError: LocalizedError {
    case invalid, text, capacity, unavailable
    var errorDescription: String? {
        switch self {
        case .invalid: return "Invalid or unsupported clipboard data. Nothing was changed."
        case .text: return "Enter nonempty text up to 8 KB."
        case .capacity: return "Clipboard storage limit reached. Export or remove entries before adding more."
        case .unavailable: return "Clipboard storage is unavailable. Existing data has not been overwritten."
        }
    }
}
// Isolated, versioned state. Atomic writes preserve the previous file on failure.
// No recovery copy retaining deleted text; damaged files are left intact and writes fail closed.
final class ClipboardStore {
    private(set) var state = ClipState()
    private(set) var available = false
    let url: URL
    init(url: URL) {
        self.url = url
        reload()
    }
    static func defaultURL() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("StayBrowserClipboard", isDirectory: true)
            .appendingPathComponent("library-v1.json")
    }
    func reload() {
        do {
            do {
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= ClipState.maxBytes else { throw ClipError.capacity }
                state = try ClipState.decode(Data(contentsOf: url))
            } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
                state = ClipState()
            }
            available = true
        } catch {
            available = false
            state = ClipState()
        }
    }
    func update(_ change: (inout ClipState) throws -> Void) throws {
        guard available else { throw ClipError.unavailable }
        var candidate = state
        try change(&candidate)
        let data = try candidate.encoded()
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #if os(iOS)
        var excluded = directory
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try excluded.setResourceValues(values)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: .atomic)
        #endif
        state = candidate
    }
}
