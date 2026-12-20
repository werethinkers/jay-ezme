// Clipboard history: a suggested shortcut name for every item, rename that saves at once, and a one-click add to the
// "Clipboard History Shortcut" collection.
import SwiftUI
import AppKit

enum ClipboardShortcutNamer {
    private static let skip: Set<String> = ["the", "a", "an", "of", "to", "and", "or", "is", "are", "for", "in", "on", "at", "with", "my", "your", "this", "that", "it", "from", "by", "http", "https", "www", "com", "hi", "hello", "dear", "please"]

    private static func slug(_ text: String, words: Int, limit: Int) -> String {
        let parts = text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        var picked = parts.filter { !skip.contains($0) && $0.count > 1 }.prefix(words)
        if picked.isEmpty { picked = parts.prefix(words) }
        var result = picked.joined(separator: "-")
        if result.count > limit { result = String(result.prefix(limit)).trimmingCharacters(in: CharacterSet(charactersIn: "-")) }
        return result
    }

    /// A short name for what was copied.
    static func base(for entry: ClipboardEntry) -> String {
        if !entry.title.isEmpty { let named = slug(entry.title, words: 4, limit: 28); if !named.isEmpty { return named } }
        if entry.isImage {
            let app = slug(entry.app, words: 1, limit: 12)
            return app.isEmpty ? "image" : "image-" + app
        }
        let text = entry.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if entry.isLink, let url = URL(string: text), let host = url.host {
            let site = host.replacingOccurrences(of: "www.", with: "").components(separatedBy: ".").first ?? host
            let tail = slug(url.pathComponents.dropFirst().first ?? "", words: 1, limit: 14)
            return slug(tail.isEmpty ? site : site + " " + tail, words: 2, limit: 28)
        }
        if text.contains("@"), !text.contains(" "), let local = text.components(separatedBy: "@").first, !local.isEmpty { return "email-" + slug(local, words: 1, limit: 14) }
        let digits = text.filter(\.isNumber)
        if digits.count >= 6, digits.count >= text.count - 4 { return "number-" + String(digits.suffix(4)) }
        let words = slug(text, words: 3, limit: 28)
        return words.isEmpty ? "clip" : words
    }

    /// The shortcut key (with its leading slash) that no shortcut uses yet. When the same name already exists it adds the app, then a number.
    static func suggest(_ entry: ClipboardEntry, taken: Set<String>, history: [ClipboardEntry]) -> String {
        let name = base(for: entry)
        func free(_ candidate: String) -> Bool { !taken.contains(normalizedTrigger("/" + candidate).lowercased()) }
        if free(name) { return normalizedTrigger("/" + name) }
        let app = slug(entry.app, words: 1, limit: 10)
        if !app.isEmpty, free(name + "-" + app) { return normalizedTrigger("/" + name + "-" + app) }
        var serial = 2
        while !free(name + "-\(serial)") { serial += 1 }
        return normalizedTrigger("/" + name + "-\(serial)")
    }
}

/// Rename (saved as soon as you press Return or click away) and one-click add as shortcut.
struct ClipboardRowTools: View {
    let entry: ClipboardEntry
    var dark = false
    @ObservedObject private var store = KeyDoClipboard.shared
    @State private var renaming = false
    @State private var draft = ""
    @State private var addedKey: String?
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            if renaming {
                TextField("Name", text: $draft)
                    .textFieldStyle(.roundedBorder).font(KeyDoType.small).frame(width: 140).focused($focused)
                    .onSubmit { finish() }
                    .onChange(of: focused) { _, now in if !now { finish() } }
                    .onAppear { focused = true }
            } else {
                Button { draft = entry.title; renaming = true } label: { Image(systemName: "pencil") }
                    .buttonStyle(.kdPress).foregroundStyle(dark ? Zerva.muted : Butter.inkMuted).help("Rename (saved right away)")
            }
            if let addedKey {
                Label("Added " + displayTrigger(addedKey), systemImage: "checkmark").font(KeyDoType.caption).foregroundStyle(dark ? Zerva.accent : Butter.coral)
            } else {
                Button { added() } label: { Image(systemName: "plus.circle.fill") }
                    .buttonStyle(.kdPress).foregroundStyle(dark ? Zerva.accent : Butter.coral)
                    .help("Add as shortcut " + displayTrigger(store.suggestedShortcut(for: entry)) + " in " + KeyDoClipboard.shortcutGroup)
            }
        }
    }

    private func finish() {
        guard renaming else { return }
        store.rename(entry, to: draft)
        renaming = false
    }

    private func added() {
        guard let key = store.addShortcut(entry) else { return }
        addedKey = key
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { addedKey = nil }
    }
}
