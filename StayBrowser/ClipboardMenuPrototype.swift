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
        // Keep the Build 97 edit-menu shape: a shallow library submenu containing
        // actual leaf actions, plus at least one top-level leaf even on an empty
        // library. Some native edit-menu presentations omit nested-only groups.
        let manageAction = { (title: String) in
            UIAction(title: title, image: UIImage(systemName: "clipboard")) { _ in manage() }
        }
        guard available else { return [manageAction("Clipboard Library")] }
        let recent = state.ordered(state.entries, by: "Recent")
        func compatible(_ entry: ClipEntry) -> Bool {
            multiline || !entry.text.contains(where: { $0.isNewline })
        }
        func action(_ entry: ClipEntry, title: String? = nil, copying: Bool = false) -> UIAction {
            UIAction(title: title ?? entry.title,
                     attributes: !copying && !compatible(entry) ? .disabled : []) { [weak self] _ in
                guard let current = self?.state.entries.first(where: { $0.id == entry.id }), current == entry else { return }
                if copying { copy(current) } else { insert(current) }
            }
        }
        func actions(_ entries: [ClipEntry], copying: Bool = false) -> [UIMenuElement] {
            entries.prefix(20).map { action($0, copying: copying) }
        }
        let favorites = recent.filter(\.favorite)
        var items: [UIMenuElement] = []
        if recent.isEmpty {
            // An empty library must still be visible and accessible from the menu.
            items.append(manageAction("Clipboard Library"))
        } else {
            // Direct entries first, matching the accepted Stage 1 prototype.
            var children = actions(recent)
            children.append(UIMenu(title: "Copy for manual Paste", children: actions(recent, copying: true)))
            children.append(manageAction("Manage Library"))
            if !favorites.isEmpty { children.append(UIMenu(title: "Favorites", children: actions(favorites))) }
            let pinned = recent.filter(\.pinned)
            let saved = recent.filter(\.saved)
            if !pinned.isEmpty { children.append(UIMenu(title: "Pinned", children: actions(pinned))) }
            if !saved.isEmpty { children.append(UIMenu(title: "Saved", children: actions(saved))) }
            let folderMenus: [UIMenuElement] = state.folders.prefix(20).compactMap { folder in
                let contents = recent.filter { $0.folderID == folder.id }
                return contents.isEmpty ? nil : UIMenu(title: state.folderPath(folder.id), children: actions(contents))
            }
            if !folderMenus.isEmpty { children.append(UIMenu(title: "Folders", children: folderMenus)) }
            items.append(UIMenu(title: "Clipboard Library", image: UIImage(systemName: "clipboard"), children: children))

            // A top-level leaf (not a nested menu) is always available in the
            // populated case; prefer a compatible favorite, otherwise a recent entry.
            if let favorite = favorites.first(where: compatible) {
                items.append(action(favorite, title: "Paste Favorite"))
            } else if let entry = recent.first(where: compatible) {
                items.append(action(entry, title: "Paste Recent"))
            } else {
                items.append(manageAction("Manage Clipboard Library"))
            }
        }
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
        if builder.menu(for: .standardEdit) != nil {
            builder.insertSibling(section, afterMenu: .standardEdit)
        } else {
            // Some caret-only/system edit menus omit the standard edit group.
            builder.insertChild(section, atEndOfMenu: .root)
        }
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
    // Only main-document text controls and explicitly plaintext-only editors.
    // No frame/shadow traversal, no auto-capture, no password/credential fields.
    private static let script = """
    const e = document.activeElement;
    const abort = () => { globalThis.stayClipboardTarget = null; return "blocked"; };
    const plainEditor = element => element instanceof HTMLElement &&
        element.contentEditable === "plaintext-only" && element.isContentEditable;
    const safe = element => {
        if (!element || !document.hasFocus() || document.visibilityState !== "visible" ||
            element.getRootNode() !== document || !element.isConnected ||
            element.matches(":disabled") || element.readOnly ||
            element.getAttribute("aria-disabled") === "true" ||
            element.getAttribute("aria-readonly") === "true") return false;
        const control = element instanceof HTMLTextAreaElement ||
            (element instanceof HTMLInputElement && ["text", "search", "url"].includes(element.type));
        if (!control && !plainEditor(element)) return false;
        const hints = ["autocomplete", "name", "id", "placeholder", "aria-label", "aria-placeholder", "data-placeholder", "inputmode"]
            .map(key => element.getAttribute(key) || "").join(" ");
        if (/pass(word|code)?|credential|secret|token|one.?time|otp|pin|cvv|cvc|cc-|credit.?card|security.?code|auth|ssn/i.test(hints)) return false;
        const form = element.form || element.closest("form");
        if (form && form.querySelector('input[type="password"]')) return false;
        if (control) return Number.isInteger(element.selectionStart) && Number.isInteger(element.selectionEnd);
        // Reject nested editing hosts, embedded widgets and noneditable islands.
        return !element.parentElement?.isContentEditable &&
            !element.querySelector('input, textarea, select, iframe, [contenteditable], [role="textbox"]');
    };
    const snapshot = element => {
        if (!safe(element)) return null;
        if (!plainEditor(element)) {
            if (element.value.length > 65536) return null;
            return { kind:"control", value:element.value, start:element.selectionStart,
                end:element.selectionEnd, collapsed:element.selectionStart === element.selectionEnd,
                multiline:element instanceof HTMLTextAreaElement };
        }
        const sel = document.getSelection();
        if (!sel || sel.rangeCount !== 1) return null;
        const range = sel.getRangeAt(0);
        if (!element.contains(range.startContainer) || !element.contains(range.endContainer) ||
            !element.contains(sel.anchorNode) || !element.contains(sel.focusNode)) return null;
        const value = element.innerText;
        // Include DOM structure in the snapshot so changed line breaks or nodes invalidate it.
        const markup = element.innerHTML;
        if (typeof value !== "string" || value.length > 65536 || markup.length > 262144) return null;
        return { kind:"editor", value, markup, startNode:range.startContainer, endNode:range.endContainer,
            start:range.startOffset, end:range.endOffset, anchor:sel.anchorNode,
            focus:sel.focusNode, anchorOffset:sel.anchorOffset, focusOffset:sel.focusOffset,
            collapsed:range.collapsed, multiline:true };
    };
    const same = (a,b) => !!a && !!b && a.kind === b.kind && a.value === b.value &&
        a.markup === b.markup && a.startNode === b.startNode && a.endNode === b.endNode &&
        a.start === b.start && a.end === b.end && a.anchor === b.anchor &&
        a.focus === b.focus && a.anchorOffset === b.anchorOffset && a.focusOffset === b.focusOffset &&
        a.collapsed === b.collapsed && a.multiline === b.multiline;
    const now = snapshot(e);
    if (!now) return abort();
    if (operation === "probe") {
        globalThis.stayClipboardTarget = { element:e, token, snapshot:now, expires:Date.now()+30000 };
        setTimeout(() => { if (globalThis.stayClipboardTarget?.token === token) globalThis.stayClipboardTarget = null; }, 30000);
        return (now.collapsed ? "caret" : "selection") + (now.multiline ? "-multiline" : "");
    }
    const s = globalThis.stayClipboardTarget;
    globalThis.stayClipboardTarget = null;
    if (!s || s.token !== token || s.element !== e || Date.now() > s.expires || !same(s.snapshot, now)) return "blocked";
    if (operation === "copy" || operation === "manage") return "ok";
    if (operation === "save") {
        if (now.collapsed) return "blocked";
        const selected = now.kind === "editor" ? document.getSelection().toString() : now.value.slice(now.start, now.end);
        if (!selected || selected.length > 8192) return "blocked";
        return "saved:" + selected;
    }
    if (operation !== "insert" || typeof payload !== "string" || payload.length > 8192 ||
        (e instanceof HTMLInputElement && /[\\r\\n]/.test(payload))) return "blocked";
    if (now.kind === "editor") {
        // Use the browser's text-editing command (not HTML or synthetic keystrokes).
        // Legacy public DOM API; preserves native editing/undo where supported.
        // If rejected, never fall back to writing innerHTML or mutating editor nodes.
        return document.execCommand("insertText", false, payload) ? "ok" : "blocked";
    }
    if (e.maxLength >= 0 && e.value.length - (now.end - now.start) + payload.length > e.maxLength) return "blocked";
    const before = new InputEvent("beforeinput", {bubbles:true, cancelable:true, inputType:"insertText", data:payload});
    if (!e.dispatchEvent(before) || document.activeElement !== e || !same(now, snapshot(e))) return "blocked";
    e.setRangeText(payload, now.start, now.end, "end");
    e.dispatchEvent(new InputEvent("input", {bubbles:true, inputType:"insertText", data:payload}));
    return "ok";
    """
}
