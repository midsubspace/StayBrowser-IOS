import UIKit
import WebKit
import SwiftUI

// Persistent store; reset only invalidates stale menu targets, never stored entries.
@MainActor
final class ClipboardMenuPrototype: ObservableObject {
    private let store = ClipboardStore(url: ClipboardStore.defaultURL())
    @Published private(set) var state = ClipState()
    @Published private(set) var available = false
    @Published var errorMessage: String?
    private(set) var generation = UUID()

    init() { refresh() }
    func refresh() {
        if !store.available { store.reload() }
        state = store.state
        available = store.available
        if !available { errorMessage = ClipError.unavailable.localizedDescription }
        if available && (state.historyLimit > 0 || state.retentionDays > 0) {
            var pruned = state
            pruned.prune()
            if pruned != state { _ = update { $0 = pruned } }
        }
    }
    func reset() { generation = UUID() }
    @discardableResult func update(_ change: (inout ClipState) throws -> Void) -> Bool {
        do {
            try store.update(change)
            state = store.state
            reset()
            return true
        } catch {
            errorMessage = (error as? ClipError)?.localizedDescription ?? "Could not save clipboard data. Existing entries have been preserved."
            return false
        }
    }
    @discardableResult func save(_ text: String) -> Bool { update { try $0.capture(text) } }
    func used(_ id: UUID) { _ = update { $0.markUsed(id) } }

    func menuElements(canSave: Bool, multiline: Bool = true, insert: @escaping (ClipEntry) -> Void,
                      copy: @escaping (ClipEntry) -> Void, save: @escaping () -> Void,
                      manage: @escaping () -> Void) -> [UIMenuElement] {
        guard available else {
            return [UIAction(title: "Clipboard Library", image: UIImage(systemName: "clipboard")) { _ in manage() }]
        }
        let recent = state.ordered(state.entries, by: "Recent")
        func actions(_ entries: [ClipEntry], copying: Bool = false) -> [UIMenuElement] {
            entries.prefix(20).map { entry in
                UIAction(title: entry.title, attributes: !copying && !multiline && entry.text.contains(where: { $0.isNewline }) ? .disabled : []) { [weak self] _ in
                    guard let current = self?.state.entries.first(where: { $0.id == entry.id }), current == entry else { return }
                    if copying { copy(current) } else { insert(current) }
                }
            }
        }
        var children: [UIMenuElement] = [
            UIAction(title: "Manage Library", image: UIImage(systemName: "list.bullet")) { _ in manage() }
        ]
        if !recent.isEmpty {
            children.append(UIMenu(title: "Recent", children: actions(recent)))
            let favorites = recent.filter(\.favorite)
            let pinned = recent.filter(\.pinned)
            let saved = recent.filter(\.saved)
            if !favorites.isEmpty { children.append(UIMenu(title: "Favorites", children: actions(favorites))) }
            if !pinned.isEmpty { children.append(UIMenu(title: "Pinned", children: actions(pinned))) }
            if !saved.isEmpty { children.append(UIMenu(title: "Saved", children: actions(saved))) }
            let folderMenus: [UIMenuElement] = state.folders.prefix(20).compactMap { folder in
                let contents = recent.filter { $0.folderID == folder.id }
                return contents.isEmpty ? nil : UIMenu(title: state.folderPath(folder.id), children: actions(contents))
            }
            if !folderMenus.isEmpty { children.append(UIMenu(title: "Folders", children: folderMenus)) }
            children.append(UIMenu(title: "Copy for manual Paste", children: actions(recent, copying: true)))
        }
        var items: [UIMenuElement] = [UIMenu(title: "Clipboard Library", image: UIImage(systemName: "clipboard"), children: children)]
        let favorites = recent.filter(\.favorite)
        if !favorites.isEmpty { items.append(UIMenu(title: "Paste Favorite", image: UIImage(systemName: "star"), children: actions(favorites))) }
        if canSave { items.append(UIAction(title: "Save to Clipboard Library", image: UIImage(systemName: "plus.rectangle")) { _ in save() }) }
        return items
    }
    static func copyForManualPaste(_ text: String) {
        UIPasteboard.general.setItems([["public.utf8-plain-text": text]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
    }
}

extension Browser: UITextFieldDelegate {
    var clipboardPrototypeAvailable: Bool {
        UIApplication.shared.applicationState == .active &&
        viewIfLoaded?.window?.isKeyWindow == true &&
        !tabs.isEmpty && !currentIsPrivate
    }
    @objc func resetClipboardPrototype() { clipboardPrototype.reset() }

    private func clipboardMenu(for field: UITextField, suggested: [UIMenuElement]) -> UIMenu? {
        guard clipboardContextAllowed, field.isFirstResponder,
              field.window?.isKeyWindow == true, !field.isSecureTextEntry,
              field.textContentType != .password, field.textContentType != .newPassword,
              field.textContentType != .oneTimeCode, field.markedTextRange == nil,
              let range = field.selectedTextRange else { return nil }
        let start = field.offset(from: field.beginningOfDocument, to: range.start)
        let end = field.offset(from: field.beginningOfDocument, to: range.end)
        let original = field.text
        let generation = clipboardPrototype.generation
        let tab = current
        let valid: () -> Bool = { [weak self, weak field, weak tab] in
            guard let self, let field, let tab, self.clipboardContextAllowed,
                  self.current === tab, self.clipboardPrototype.generation == generation,
                  field.window?.isKeyWindow == true, field.isFirstResponder,
                  !field.isSecureTextEntry, field.textContentType != .password,
                  field.textContentType != .newPassword, field.textContentType != .oneTimeCode,
                  field.markedTextRange == nil, field.text == original,
                  let selection = field.selectedTextRange else { return false }
            return field.offset(from: field.beginningOfDocument, to: selection.start) == start &&
                   field.offset(from: field.beginningOfDocument, to: selection.end) == end
        }
        let elements = clipboardPrototype.menuElements(canSave: start < end, multiline: false, insert: { [weak self, weak field] entry in
            let text = entry.text
            guard valid(), let field else { return }
            // UITextField is single-line, so intentionally do not insert line breaks.
            guard !text.contains(where: { $0.isNewline }) else { return }
            field.insertText(text)
            self?.clipboardPrototype.used(entry.id)
        }, copy: { [weak self] entry in
            guard valid() else { return }
            ClipboardMenuPrototype.copyForManualPaste(entry.text)
            self?.clipboardPrototype.used(entry.id)
        }, save: { [weak self, weak field] in
            guard valid(), let field, let selection = field.selectedTextRange,
                  let text = field.text(in: selection) else { return }
            self?.saveClipboardSelection(text)
        }, manage: { [weak self] in
            guard valid(), let self else { return }
            self.showClipboardLibraryFromEditMenu()
        })
        return UIMenu(children: suggested + elements)
    }
    func textField(_ textField: UITextField, editMenuForCharactersIn range: NSRange,
                   suggestedActions: [UIMenuElement]) -> UIMenu? {
        clipboardMenu(for: textField, suggested: suggestedActions)
    }
    func textField(_ textField: UITextField, editMenuForCharactersInRanges ranges: [NSValue],
                   suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard ranges.count <= 1 else { return nil }
        return clipboardMenu(for: textField, suggested: suggestedActions)
    }
}

// WKUIDelegate's edit-menu callbacks are lifecycle notifications, not menu builders.
// Use the public UIResponder menu builder on WKWebView itself. Device verification is required.
final class ClipboardPrototypeWebView: WKWebView {
    weak var browser: Browser?
    private static let clipboardWorld = WKContentWorld.world(name: "StayBrowser.ClipboardPrototype")
    private var eligible: Bool {
        guard let browser, browser.clipboardPrototypeAvailable,
              browser.current === self, browser.presentedViewController == nil,
              !isHidden, window?.isKeyWindow == true, !isLoading else { return false }
        return true
    }
    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .context, eligible else { return }
        let deferred = UIDeferredMenuElement.uncached { [weak self] completion in
            Task { @MainActor in
                guard let self else { completion([]); return }
                completion(await self.clipboardElements())
            }
        }
        let section = UIMenu(title: "", options: .displayInline, children: [deferred])
        builder.insertSibling(section, afterMenu: .standardEdit)
    }
    private func clipboardElements() async -> [UIMenuElement] {
        guard eligible, let browser else { return [] }
        let token = UUID().uuidString
        let generation = browser.clipboardPrototype.generation
        let address = url
        guard let reply = try? await callAsyncJavaScript(Self.script, arguments: [
            "operation": "probe", "token": token, "payload": ""
        ], in: nil, contentWorld: Self.clipboardWorld) as? String,
              ["caret", "selection", "caret-multiline", "selection-multiline"].contains(reply),
              eligible, url == address, browser.clipboardPrototype.generation == generation else { return [] }
        let perform: (String, String, UUID?) -> Void = { [weak self] operation, text, id in
            Task { @MainActor in
                guard let self, self.eligible, self.url == address,
                      let owner = self.browser, owner.clipboardPrototype.generation == generation else { return }
                let result = try? await self.callAsyncJavaScript(Self.script, arguments: [
                    "operation": operation, "token": token, "payload": text
                ], in: nil, contentWorld: Self.clipboardWorld) as? String
                guard self.eligible, self.url == address, owner.clipboardPrototype.generation == generation else { return }
                if operation == "save", let result, result.hasPrefix("saved:") {
                    owner.saveClipboardSelection(String(result.dropFirst(6)))
                } else if operation == "copy", result == "ok" {
                    ClipboardMenuPrototype.copyForManualPaste(text)
                    if let id { owner.clipboardPrototype.used(id) }
                } else if operation == "insert", result == "ok", let id {
                    owner.clipboardPrototype.used(id)
                } else if operation == "manage", result == "ok" {
                    owner.showClipboardLibraryFromEditMenu()
                }
                // If focus/selection changed or the editor rejects the edit, do nothing.
                // Copy for manual Paste is a separate, explicit menu choice.
            }
        }
        return browser.clipboardPrototype.menuElements(canSave: reply.hasPrefix("selection"), multiline: reply.hasSuffix("-multiline"),
            insert: { perform("insert", $0.text, $0.id) }, copy: { perform("copy", $0.text, $0.id) },
            save: { perform("save", "", nil) }, manage: { perform("manage", "", nil) })
    }

    // Isolated content world; no user content is interpolated into executable JS.
    // Deliberately only main-document plain text inputs and textareas for Stage 1.
    // No frame/shadow traversal, no auto-capture, no password/credential fields.
    private static let script = """
    const e = document.activeElement;
    const abort = () => { globalThis.stayClipboardTarget = null; return "blocked"; };
    const safe = element => {
        if (!element || !document.hasFocus() || document.visibilityState !== "visible" ||
            element.getRootNode() !== document || !element.isConnected ||
            element.matches(":disabled") || element.readOnly) return false;
        if (!(element instanceof HTMLTextAreaElement ||
            (element instanceof HTMLInputElement && ["text", "search", "url"].includes(element.type)))) return false;
        const hints = ["autocomplete", "name", "id", "placeholder", "aria-label"]
            .map(key => element.getAttribute(key) || "").join(" ");
        if (/pass(word|code)?|credential|secret|token|one.?time|otp|pin|cvv|cvc|cc-|credit.?card|security.?code|auth|ssn/i.test(hints)) return false;
        if (element.form && element.form.querySelector('input[type="password"]')) return false;
        return Number.isInteger(element.selectionStart) && Number.isInteger(element.selectionEnd);
    };
    if (!safe(e)) return abort();
    if (operation === "probe") {
        if (e.value.length > 65536) return abort();
        globalThis.stayClipboardTarget = { element: e, token, start: e.selectionStart,
            end: e.selectionEnd, value: e.value, expires: Date.now() + 30000 };
        setTimeout(() => { if (globalThis.stayClipboardTarget?.token === token) globalThis.stayClipboardTarget = null; }, 30000);
        return (e.selectionStart === e.selectionEnd ? "caret" : "selection") + (e instanceof HTMLTextAreaElement ? "-multiline" : "");
    }
    const s = globalThis.stayClipboardTarget;
    globalThis.stayClipboardTarget = null;
    if (!s || s.token !== token || s.element !== e || Date.now() > s.expires ||
        s.start !== e.selectionStart || s.end !== e.selectionEnd || s.value !== e.value) return "blocked";
    if (operation === "copy" || operation === "manage") return "ok";
    if (operation === "save") {
        if (s.start === s.end || s.end - s.start > 8192) return "blocked";
        return "saved:" + e.value.slice(s.start, s.end);
    }
    if (operation !== "insert" || typeof payload !== "string" || payload.length > 8192 ||
        (e instanceof HTMLInputElement && /[\\r\\n]/.test(payload))) return "blocked";
    if (e.maxLength >= 0 && e.value.length - (s.end - s.start) + payload.length > e.maxLength) return "blocked";
    const before = new InputEvent("beforeinput", {bubbles:true, cancelable:true, inputType:"insertText", data:payload});
    if (!e.dispatchEvent(before) || !safe(e) || document.activeElement !== e ||
        e.value !== s.value || e.selectionStart !== s.start || e.selectionEnd !== s.end) return "blocked";
    e.setRangeText(payload, s.start, s.end, "end");
    e.dispatchEvent(new InputEvent("input", {bubbles:true, inputType:"insertText", data:payload}));
    return "ok";
    """
}
