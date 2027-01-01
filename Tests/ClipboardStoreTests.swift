import Foundation

@main
struct ClipboardStoreTests {
    static func check(_ test: Bool, _ message: String) {
        precondition(test, message)
    }
    static func main() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("library.json")
        let first = ClipboardStore(url: url)
        check(first.available, "first launch")
        let parent = ClipFolder(name: "Work")
        let child = ClipFolder(name: "Templates", parentID: parent.id)
        try first.update {
            try $0.capture("Café 🌈\nsecond line")
            $0.entries[0].nickname = "Greeting"
            $0.entries[0].saved = true
            $0.entries[0].favorite = true
            $0.entries[0].folderID = child.id
            $0.folders = [parent,child]
            $0.entries[0].tags = "test"
            $0.entries[0].note = "Description"
            $0.markUsed($0.entries[0].id)
        }
        let reopened = ClipboardStore(url: url)
        check(reopened.available && reopened.state == first.state, "persistent round trip")
        check(reopened.state.folderPath(child.id) == "Work / Templates", "nested path")
        try reopened.update { try $0.capture("Café 🌈\nsecond line") }
        check(reopened.state.entries.count == 1 && reopened.state.entries[0].nickname == "Greeting", "dedup preserves metadata")
        try reopened.update {
            $0.deduplicate = false
            try $0.capture("Café 🌈\nsecond line")
            $0.entries[0].lastUsed = Date(timeIntervalSince1970: 0)
            $0.retentionDays = 7
            $0.prune()
        }
        check(reopened.state.entries.count == 1 && reopened.state.entries[0].protected, "protected cleanup")
        let prior = reopened.state
        do {
            try reopened.update { $0.folders[0].parentID = child.id }
            fatalError("cycle accepted")
        } catch {}
        check(reopened.state == prior && ClipboardStore(url: url).state == prior, "invalid write atomic")
        let backup = try prior.encoded()
        let imported = try ClipState.decode(backup)
        try reopened.update { try $0.merge(imported) }
        check(reopened.state == prior, "same backup does not duplicate IDs")
        var incoming = ClipState()
        try incoming.capture("Different entry")
        try reopened.update { try $0.merge(incoming) }
        check(reopened.state.entries.count == 2, "merge preserves existing and adds new")
        try reopened.update { $0.removeFolder(child.id) }
        check(reopened.state.entries.first(where: { $0.saved })?.folderID == parent.id, "folder delete reparents entries")
        do {
            try reopened.update { try $0.capture(String(repeating: "x", count: 8193)) }
            fatalError("oversized text accepted")
        } catch {}
        do {
            _ = try ClipState.decode(Data("invalid".utf8))
            fatalError("bad JSON accepted")
        } catch {}
        let damaged = Data("not-json".utf8)
        try damaged.write(to: url)
        let corrupt = ClipboardStore(url: url)
        check(!corrupt.available, "corrupt file unavailable")
        do {
            try corrupt.update { try $0.capture("Do not overwrite") }
            fatalError("corrupt file overwritten")
        } catch {}
        let actual = try Data(contentsOf: url)
        check(actual == damaged, "corrupt file preserved")
        var limited = ClipState()
        limited.historyLimit = 100
        for i in 0..<101 { try limited.capture("History \(i)", now: Date(timeIntervalSince1970: Double(i))) }
        check(limited.entries.count == 100 && !limited.entries.contains(where: { $0.text == "History 0" }), "count limit")
        print("Clipboard store tests passed")
    }
}
