import SwiftUI
import UIKit
import UniformTypeIdentifiers

private struct ClipboardBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents, bytes.count <= ClipState.maxBytes else { throw ClipError.capacity }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

private struct ClipEntryDraft: Identifiable {
    var entry: ClipEntry
    var isNew: Bool
    var id: UUID { entry.id }
}
private struct ClipFolderDraft: Identifiable {
    var folder: ClipFolder
    var isNew: Bool
    var id: UUID { folder.id }
}
private enum ClipFilter: String, CaseIterable {
    case all = "All", history = "History", saved = "Saved", favorites = "Favorites", pinned = "Pinned", folders = "Folders"
}

@MainActor
struct ClipboardLibraryView: View {
    @ObservedObject var library: ClipboardMenuPrototype
    var close: () -> Void
    @State private var query = ""
    @State private var filter = ClipFilter.all
    @State private var folderID: UUID?
    @State private var selectedEntry: ClipEntryDraft?
    @State private var selectedFolder: ClipFolderDraft?
    @State private var deletingEntry: ClipEntry?
    @State private var deletingFolder: ClipFolder?
    @State private var settings = false
    @State private var clearHistory = false
    @State private var exportWarning = false
    @State private var importWarning = false
    @State private var importing = false
    @State private var exporting = false
    @State private var backup: ClipboardBackupDocument?
    @State private var copied = false
    @Environment(\.scenePhase) private var scenePhase

    private var state: ClipState { library.state }
    private var entries: [ClipEntry] {
        let filtered = state.entries.filter { entry in
            let scope: Bool
            switch filter {
            case .all: scope = true
            case .history: scope = !entry.saved
            case .saved: scope = entry.saved
            case .favorites: scope = entry.favorite
            case .pinned: scope = entry.pinned
            case .folders: scope = entry.folderID == folderID
            }
            let haystack = [entry.text,entry.nickname,entry.note,entry.tags,state.folderPath(entry.folderID)].joined(separator: " ")
            return scope && (query.isEmpty || haystack.localizedCaseInsensitiveContains(query))
        }
        return state.ordered(filtered)
    }
    private var visibleFolders: [ClipFolder] {
        state.folders.filter { query.isEmpty ? $0.parentID == folderID : state.folderPath($0.id).localizedCaseInsensitiveContains(query) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            finalContent
        }
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { copied = false }
        }
    }
    @ViewBuilder private var libraryContent: some View {
        if !library.available {
            ContentUnavailableView("Clipboard unavailable", systemImage: "externaldrive.badge.exclamationmark",
                description: Text("Existing data has not been overwritten. Close and reopen Stay Browser after unlocking your device."))
        } else {
            VStack(spacing: 8) {
                filterBar
                if filter == .folders { folderBar }
                if state.layout == "List" { entryList } else { entryGrid }
                Text("\(entries.count) shown · \(state.entries.count) total")
                    .font(.caption).foregroundStyle(.secondary).padding(.bottom, 4)
            }
            .searchable(text: $query, prompt: "Search text, names, tags or folders")
        }
    }
    private var entryList: some View {
        List {
            if filter == .folders {
                ForEach(visibleFolders) { folder in folderRow(folder) }
            }
            ForEach(entries) { entry in entryRow(entry) }
            if entries.isEmpty && (filter != .folders || visibleFolders.isEmpty) { emptyView }
        }.listStyle(.plain)
    }
    private var gridColumns: [GridItem] {
        if state.layout == "Grid" { return [GridItem(.adaptive(minimum: 150), spacing: 12)] }
        return [GridItem(.flexible())]
    }
    private var entryGrid: some View {
        ScrollView {
            if filter == .folders {
                ForEach(visibleFolders) { folder in folderRow(folder).padding(.horizontal) }
            }
            LazyVGrid(columns: gridColumns, spacing: 12) {
                ForEach(entries) { entry in entryCard(entry) }
            }.padding()
            if entries.isEmpty && (filter != .folders || visibleFolders.isEmpty) { emptyView }
        }
    }
    private var navigationContent: some View {
        libraryContent
            .navigationTitle("Clipboard Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Done", action: close) }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if library.available {
                        Button { selectedEntry = ClipEntryDraft(entry: ClipEntry(text: "", folderID: filter == .folders ? folderID : nil, saved: true), isNew: true) } label: { Image(systemName: "plus") }
                            .accessibilityLabel("New entry")
                        Menu {
                            Button("New folder", systemImage: "folder.badge.plus") { newFolder() }
                            Button("Library settings", systemImage: "gearshape") { settings = true }
                            Button("Import backup", systemImage: "square.and.arrow.down") { importWarning = true }
                            Button("Export backup", systemImage: "square.and.arrow.up") { exportWarning = true }
                            Button(role: .destructive) { clearHistory = true } label: { Label("Clear unprotected history", systemImage: "trash") }
                        } label: { Image(systemName: "ellipsis.circle") }
                        .accessibilityLabel("Library options")
                    }
                }
            }
    }
    private var editorContent: some View {
        navigationContent
            .sheet(item: $selectedEntry) { draft in
                ClipEntryEditor(library: library, draft: draft)
            }
            .sheet(item: $selectedFolder) { draft in
                ClipFolderEditor(library: library, draft: draft)
            }
            .sheet(isPresented: $settings) { retentionView }
    }
    private var deletionContent: some View {
        editorContent
            .alert("Delete entry?", isPresented: Binding(get: { deletingEntry != nil }, set: { if !$0 { deletingEntry = nil } }), presenting: deletingEntry) { entry in
                Button("Delete", role: .destructive) { library.update { $0.entries.removeAll { $0.id == entry.id } }; deletingEntry = nil }
                Button("Cancel", role: .cancel) { deletingEntry = nil }
            } message: { _ in Text("This removes the entry from the library.") }
            .alert("Delete folder?", isPresented: Binding(get: { deletingFolder != nil }, set: { if !$0 { deletingFolder = nil } }), presenting: deletingFolder) { folder in
                Button("Delete folder", role: .destructive) { library.update { $0.removeFolder(folder.id) }; if folderID == folder.id { folderID = folder.parentID }; deletingFolder = nil }
                Button("Cancel", role: .cancel) { deletingFolder = nil }
            } message: { _ in Text("Entries and subfolders move to the parent folder. No entries are deleted.") }
            .alert("Clear history?", isPresented: $clearHistory) {
                Button("Clear", role: .destructive) { library.update { $0.entries.removeAll { !$0.protected } } }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Saved, favorited and pinned entries will be kept.") }
    }
    private var backupContent: some View {
        deletionContent
            .alert("Export contains clipboard text", isPresented: $exportWarning) {
                Button("Export JSON") {
                    do { backup = ClipboardBackupDocument(data: try state.encoded()); exporting = true }
                    catch { library.errorMessage = "Could not create backup." }
                }
                Button("Cancel", role: .cancel) {}
            } message: { Text("The file is unencrypted and may contain sensitive text. Choose a destination you trust.") }
            .alert("Import clipboard backup?", isPresented: $importWarning) {
                Button("Choose JSON file") { importing = true }
                Button("Cancel", role: .cancel) {}
            } message: { Text("The file will merge with your library. Existing IDs and settings win; invalid files are rejected.") }
    }
    private var fileContent: some View {
        backupContent
            .fileExporter(isPresented: $exporting, document: backup, contentType: .json, defaultFilename: "StayBrowser-Clipboard") { result in
                backup = nil
                if case .failure = result { library.errorMessage = "Could not export clipboard backup." }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max
                    guard size <= ClipState.maxBytes else { throw ClipError.capacity }
                    let imported = try ClipState.decode(Data(contentsOf: url))
                    library.update { try $0.merge(imported) }
                } catch { library.errorMessage = "Could not import this backup. Existing data is unchanged." }
            }
    }
    private var finalContent: some View {
        fileContent
            .alert("Clipboard Library", isPresented: Binding(get: { library.errorMessage != nil }, set: { if !$0 { library.errorMessage = nil } })) {
                Button("OK", role: .cancel) { library.errorMessage = nil }
            } message: { Text(library.errorMessage ?? "") }
            .overlay(alignment: .bottom) {
                if copied { Text("Copied. Use Paste in your field.").font(.subheadline).padding(12).background(.regularMaterial, in: Capsule()).padding(.bottom, 24) }
            }
    }
    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(ClipFilter.allCases, id: \.self) { item in
                    Button(item.rawValue) { filter = item; if item == .folders { folderID = nil } }
                        .buttonStyle(.borderedProminent)
                        .tint(filter == item ? .blue : .gray.opacity(0.45))
                }
            }.padding(.horizontal)
        }
    }
    private var folderBar: some View {
        HStack {
            if let id = folderID {
                Button { folderID = state.folders.first { $0.id == id }?.parentID } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Parent folder")
            }
            Text(folderID == nil ? "Folders / Unfiled" : state.folderPath(folderID)).font(.subheadline).lineLimit(2)
            Spacer()
            Button(action: newFolder) { Image(systemName: "folder.badge.plus") }.accessibilityLabel("New folder")
        }.padding(.horizontal)
    }
    private var emptyView: some View {
        ContentUnavailableView(query.isEmpty ? "No entries" : "No results", systemImage: "clipboard",
            description: Text(query.isEmpty ? "Select text in a website and choose Save to Clipboard Library, or tap + to add text." : "Try another search."))
    }
    private func newFolder() {
        selectedFolder = ClipFolderDraft(folder: ClipFolder(name: "", parentID: filter == .folders ? folderID : nil), isNew: true)
    }
    private func tint(_ color: String) -> Color {
        switch color {
        case "purple": return .purple
        case "green": return .green
        case "orange": return .orange
        case "pink": return .pink
        case "gray": return .gray
        default: return .blue
        }
    }
    private func folderRow(_ folder: ClipFolder) -> some View {
        HStack {
            Button { folderID = folder.id; query = "" } label: {
                Label(query.isEmpty ? folder.name : state.folderPath(folder.id), systemImage: folder.icon)
                    .foregroundStyle(tint(folder.color))
            }.buttonStyle(.plain)
            Spacer()
            Menu {
                Button("Edit / move", systemImage: "pencil") { selectedFolder = ClipFolderDraft(folder: folder, isNew: false) }
                Button(role: .destructive) { deletingFolder = folder } label: { Label("Delete", systemImage: "trash") }
            } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("Folder actions")
        }
    }
    private func entryInfo(_ entry: ClipEntry) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(entry.title).font(.headline).lineLimit(2)
                if entry.pinned { Image(systemName: "pin.fill").foregroundStyle(.orange) }
                if entry.favorite { Image(systemName: "star.fill").foregroundStyle(.yellow) }
                if entry.saved { Image(systemName: "bookmark.fill").foregroundStyle(.blue) }
            }
            if !entry.nickname.isEmpty {
                Text(entry.text).font(.subheadline).foregroundStyle(.secondary).lineLimit(state.layout == "Cards" ? 7 : 2)
            }
            Text(state.folderPath(entry.folderID) + (entry.tags.isEmpty ? "" : " · " + entry.tags))
                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
    }
    private func entryRow(_ entry: ClipEntry) -> some View {
        HStack {
            Button { selectedEntry = ClipEntryDraft(entry: entry, isNew: false) } label: { entryInfo(entry).frame(maxWidth: .infinity, alignment: .leading) }
                .buttonStyle(.plain)
            Button { copy(entry) } label: { Image(systemName: "doc.on.doc") }
                .buttonStyle(.borderless).accessibilityLabel("Copy entry")
            entryMenu(entry)
        }.padding(.vertical, 5)
    }
    private func entryCard(_ entry: ClipEntry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { selectedEntry = ClipEntryDraft(entry: entry, isNew: false) } label: { entryInfo(entry).frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.plain)
            Spacer(minLength: 0)
            HStack {
                Button { copy(entry) } label: { Label("Copy", systemImage: "doc.on.doc") }.buttonStyle(.bordered)
                Spacer()
                entryMenu(entry)
            }
        }.padding(14).frame(maxWidth: .infinity, minHeight: 110, alignment: .leading)
         .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }
    private func entryMenu(_ entry: ClipEntry) -> some View {
        Menu {
            Button("Edit / move", systemImage: "pencil") { selectedEntry = ClipEntryDraft(entry: entry, isNew: false) }
            Button(entry.favorite ? "Unfavorite" : "Favorite", systemImage: "star") { change(entry.id) { $0.favorite.toggle() } }
            Button(entry.pinned ? "Unpin" : "Pin", systemImage: "pin") { change(entry.id) { $0.pinned.toggle() } }
            Button(entry.saved ? "Return to history" : "Mark as saved", systemImage: "bookmark") { change(entry.id) { $0.saved.toggle() } }
            Button("Duplicate", systemImage: "plus.square.on.square") {
                var clone = entry; clone.id = UUID(); clone.created = Date(); clone.lastUsed = Date(); clone.uses = 0
                selectedEntry = ClipEntryDraft(entry: clone, isNew: true)
            }
            if state.sort == "Manual" {
                Button("Move up", systemImage: "arrow.up") { move(entry.id, by: -1) }
                Button("Move down", systemImage: "arrow.down") { move(entry.id, by: 1) }
            }
            Button(role: .destructive) { deletingEntry = entry } label: { Label("Delete", systemImage: "trash") }
        } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("Entry actions")
    }
    private func change(_ id: UUID, _ edit: (inout ClipEntry) -> Void) {
        library.update { state in
            if let i = state.entries.firstIndex(where: { $0.id == id }) { edit(&state.entries[i]) }
        }
    }
    private func move(_ id: UUID, by amount: Int) {
        library.update { state in
            guard let i = state.entries.firstIndex(where: { $0.id == id }), state.entries.indices.contains(i + amount) else { return }
            state.entries.swapAt(i, i + amount)
        }
    }
    private func copy(_ entry: ClipEntry) {
        ClipboardMenuPrototype.copyForManualPaste(entry.text)
        library.used(entry.id)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
    }
    private var retentionView: some View {
        NavigationStack {
            Form {
                Section("Organization") {
                    Picker("Sort", selection: Binding(get: { state.sort }, set: { value in library.update { $0.sort = value } })) {
                        ForEach(ClipState.sorts, id: \.self) { Text($0).tag($0) }
                    }
                    Picker("Layout", selection: Binding(get: { state.layout }, set: { value in library.update { $0.layout = value } })) {
                        ForEach(ClipState.layouts, id: \.self) { Text($0).tag($0) }
                    }
                    Toggle("Deduplicate captures", isOn: Binding(get: { state.deduplicate }, set: { value in library.update { $0.deduplicate = value } }))
                }
                Section("Automatic history retention") {
                    Picker("History limit", selection: Binding(get: { state.historyLimit }, set: { value in library.update { $0.historyLimit = value } })) {
                        ForEach([0,100,500,1000,5000], id: \.self) { Text($0 == 0 ? "Unlimited" : String($0)).tag($0) }
                    }
                    Picker("Keep history", selection: Binding(get: { state.retentionDays }, set: { value in library.update { $0.retentionDays = value } })) {
                        ForEach([0,7,30,90,365], id: \.self) { Text($0 == 0 ? "Forever" : "\($0) days").tag($0) }
                    }
                    Button("Apply cleanup now", role: .destructive) { library.update { $0.prune() } }
                    Text("Limits apply on capture and when reopening the library; saved, pinned and favorite items are protected. Storage has a safety limit of 32 MB, 10,000 entries and 8 KB per entry.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Privacy") {
                    Text("Only explicit capture is enabled. No background clipboard reading or cloud sync. Private tabs are excluded. Backups are manual.")
                }
            }
            .navigationTitle("Library settings")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { settings = false } } }
        }.preferredColorScheme(.dark)
    }
}

@MainActor
private struct ClipEntryEditor: View {
    @ObservedObject var library: ClipboardMenuPrototype
    @State var draft: ClipEntryDraft
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Text") {
                    TextEditor(text: $draft.entry.text).frame(minHeight: 150)
                    Text("\(draft.entry.text.utf8.count) / 8192 bytes").font(.caption).foregroundStyle(.secondary)
                }
                Section("Details") {
                    TextField("Nickname", text: $draft.entry.nickname)
                    TextField("Description", text: $draft.entry.note, axis: .vertical)
                    TextField("Tags (comma separated)", text: $draft.entry.tags)
                    Picker("Folder", selection: $draft.entry.folderID) {
                        Text("Unfiled").tag(nil as UUID?)
                        ForEach(library.state.folders) { folder in Text(library.state.folderPath(folder.id)).tag(Optional(folder.id)) }
                    }
                    Toggle("Saved", isOn: $draft.entry.saved)
                    Toggle("Favorite", isOn: $draft.entry.favorite)
                    Toggle("Pinned", isOn: $draft.entry.pinned)
                    if !draft.isNew {
                        LabeledContent("Created", value: draft.entry.created.formatted(date: .abbreviated, time: .shortened))
                        LabeledContent("Last used", value: draft.entry.lastUsed.formatted(date: .abbreviated, time: .shortened))
                        LabeledContent("Uses", value: String(draft.entry.uses))
                    }
                }
            }
            .navigationTitle(draft.isNew ? "New entry" : "Edit entry")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let entry = draft.entry
                        if library.update({ state in
                            if draft.isNew { state.entries.insert(entry, at: 0) }
                            else if let i = state.entries.firstIndex(where: { $0.id == entry.id }) { state.entries[i] = entry }
                        }) { dismiss() }
                    }.disabled(!ClipState.validText(draft.entry.text))
                }
            }
            .alert("Could not save", isPresented: Binding(get: { library.errorMessage != nil }, set: { if !$0 { library.errorMessage = nil } })) {
                Button("OK") { library.errorMessage = nil }
            } message: { Text(library.errorMessage ?? "") }
        }.preferredColorScheme(.dark)
    }
}
@MainActor
private struct ClipFolderEditor: View {
    @ObservedObject var library: ClipboardMenuPrototype
    @State var draft: ClipFolderDraft
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $draft.folder.name)
                Picker("Parent folder", selection: $draft.folder.parentID) {
                    Text("Root").tag(nil as UUID?)
                    ForEach(library.state.folders.filter { $0.id != draft.folder.id }) { folder in
                        Text(library.state.folderPath(folder.id)).tag(Optional(folder.id))
                    }
                }
                Picker("Icon", selection: $draft.folder.icon) {
                    ForEach(ClipState.icons, id: \.self) { Label($0, systemImage: $0).tag($0) }
                }
                Picker("Color", selection: $draft.folder.color) {
                    ForEach(ClipState.colors, id: \.self) { Text($0.capitalized).tag($0) }
                }
                Text("Moving a folder inside its own descendant is not allowed.").font(.caption).foregroundStyle(.secondary)
            }
            .navigationTitle(draft.isNew ? "New folder" : "Edit folder")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let folder = draft.folder
                        if library.update({ state in
                            if draft.isNew { state.folders.append(folder) }
                            else if let i = state.folders.firstIndex(where: { $0.id == folder.id }) { state.folders[i] = folder }
                        }) { dismiss() }
                    }.disabled(draft.folder.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("Could not save folder", isPresented: Binding(get: { library.errorMessage != nil }, set: { if !$0 { library.errorMessage = nil } })) {
                Button("OK") { library.errorMessage = nil }
            } message: { Text(library.errorMessage ?? "") }
        }.preferredColorScheme(.dark)
    }
}

extension Browser {
    var clipboardContextAllowed: Bool {
        UIApplication.shared.applicationState == .active && !tabs.isEmpty && !currentIsPrivate
    }
    func saveClipboardSelection(_ text: String) {
        guard clipboardContextAllowed else { return }
        if clipboardPrototype.save(text) {
            UIAccessibility.post(notification: .announcement, argument: "Saved to Clipboard Library")
        } else {
            let message = clipboardPrototype.errorMessage ?? "Could not save clipboard entry."
            UIAccessibility.post(notification: .announcement, argument: message)
            if let alert = presentedViewController as? UIAlertController { alert.message = message }
            else if presentedViewController == nil {
                let alert = UIAlertController(title: "Clipboard Library", message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default)); present(alert, animated: true)
            }
        }
    }
    func showClipboardLibraryFromEditMenu() {
        guard clipboardContextAllowed else { return }
        if let alert = presentedViewController as? UIAlertController {
            alert.dismiss(animated: true) { [weak self] in guard let self else { return }; self.showClipboardLibrary(from: self) }
        } else {
            showClipboardLibrary(from: presentedViewController ?? self)
        }
    }
    func showClipboardLibrary(from presenter: UIViewController) {
        guard clipboardContextAllowed, presenter.presentedViewController == nil,
              presenter.viewIfLoaded?.window?.isKeyWindow == true else { return }
        clipboardPrototype.reset()
        clipboardPrototype.refresh()
        let screen = UIHostingController(rootView: ClipboardLibraryView(library: clipboardPrototype, close: { [weak presenter] in presenter?.dismiss(animated: true) }))
        screen.modalPresentationStyle = .fullScreen
        presenter.present(screen, animated: true)
    }
}
