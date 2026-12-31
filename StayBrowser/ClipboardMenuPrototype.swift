import UIKit
import WebKit

// Stage 1 only: bounded, foreground-memory entries. Never reads UIPasteboard.
@MainActor
final class ClipboardMenuPrototype {
    struct Entry {
        let title: String
        let text: String
    }
    private let samples = [
        Entry(title: "Test greeting", text: "Hello from Stay Browser!"),
        Entry(title: "Test URL", text: "https://example.com/"),
        Entry(title: "Unicode test", text: "Café 🌈 日本語"),
        Entry(title: "Multiline test", text: "First line\nSecond line")
    ]
    private var saved: [Entry] = []
    private(set) var generation = UUID()
    func reset() { saved.removeAll(); generation = UUID() }
    func save(_ text: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              text.utf8.count <= 8192 else { return }
        saved.removeAll { $0.text == text }
        saved.insert(Entry(title: "Temporary selection", text: text), at: 0)
        if saved.count > 10 { saved.removeLast(saved.count - 10) }
    }
    func menuElements(canSave: Bool, multiline: Bool = true, insert: @escaping (String) -> Void,
                      copy: @escaping (String) -> Void, save: @escaping () -> Void) -> [UIMenuElement] {
        let entries = samples + saved.enumerated().map {
            Entry(title: "Temporary selection \($0.offset + 1)", text: $0.element.text)
        }
        let inserts: [UIMenuElement] = entries.map { entry in
            UIAction(title: entry.title, attributes: !multiline && entry.text.contains(where: { $0.isNewline }) ? .disabled : []) { _ in insert(entry.text) }
        }
        let copies: [UIMenuElement] = entries.map { entry in UIAction(title: entry.title) { _ in copy(entry.text) } }
        var items: [UIMenuElement] = [
            UIMenu(title: "Clipboard Library", image: UIImage(systemName: "clipboard"), children:
                inserts + [UIMenu(title: "Copy for manual Paste", children: copies)]),
            UIAction(title: "Paste Favorite", image: UIImage(systemName: "star")) { [favorite = samples[0].text] _ in insert(favorite) }
        ]
        if canSave {
            items.append(UIAction(title: "Save to Clipboard Library", image: UIImage(systemName: "plus.rectangle")) { _ in save() })
        }
        return items
    }
    static func copyForManualPaste(_ text: String) {
        // Explicit user action only; do not overwrite the pasteboard during direct insertion.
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
        guard clipboardPrototypeAvailable, field.isFirstResponder,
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
            guard let self, let field, let tab, self.clipboardPrototypeAvailable,
                  self.current === tab, self.clipboardPrototype.generation == generation,
                  field.window?.isKeyWindow == true, field.isFirstResponder,
                  !field.isSecureTextEntry, field.textContentType != .password,
                  field.textContentType != .newPassword, field.textContentType != .oneTimeCode,
                  field.markedTextRange == nil, field.text == original,
                  let selection = field.selectedTextRange else { return false }
            return field.offset(from: field.beginningOfDocument, to: selection.start) == start &&
                   field.offset(from: field.beginningOfDocument, to: selection.end) == end
        }
        let elements = clipboardPrototype.menuElements(canSave: start < end, multiline: false, insert: { [weak field] text in
            guard valid(), let field else { return }
            // UITextField is single-line, so intentionally do not insert line breaks.
            guard !text.contains(where: { $0.isNewline }) else { return }
            field.insertText(text)
        }, copy: { text in
            guard valid() else { return }
            ClipboardMenuPrototype.copyForManualPaste(text)
        }, save: { [weak self, weak field] in
            guard valid(), let field, let selection = field.selectedTextRange,
                  let text = field.text(in: selection) else { return }
            self?.clipboardPrototype.save(text)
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
        let perform: (String, String) -> Void = { [weak self] operation, text in
            Task { @MainActor in
                guard let self, self.eligible, self.url == address,
                      let owner = self.browser, owner.clipboardPrototype.generation == generation else { return }
                let result = try? await self.callAsyncJavaScript(Self.script, arguments: [
                    "operation": operation, "token": token, "payload": text
                ], in: nil, contentWorld: Self.clipboardWorld) as? String
                guard self.eligible, self.url == address, owner.clipboardPrototype.generation == generation else { return }
                if operation == "save", let result, result.hasPrefix("saved:") {
                    owner.clipboardPrototype.save(String(result.dropFirst(6)))
                } else if operation == "copy", result == "ok" {
                    ClipboardMenuPrototype.copyForManualPaste(text)
                }
                // If focus/selection changed or the editor rejects the edit, do nothing.
                // Copy for manual Paste is a separate, explicit menu choice.
            }
        }
        return browser.clipboardPrototype.menuElements(canSave: reply.hasPrefix("selection"), multiline: reply.hasSuffix("-multiline"),
            insert: { perform("insert", $0) }, copy: { perform("copy", $0) },
            save: { perform("save", "") })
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
    if (operation === "copy") return "ok";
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
