import AppKit
import Foundation

/// The set-up steps of the Fn+Space panel: a shortcut from the clipboard, and an app from an existing design.
@MainActor enum QuickSetup {
    /// One short line about what is on the clipboard now.
    static func clipboardSummary() -> String {
        let board = NSPasteboard.general
        if let urls = board.readObjects(forClasses: [NSURL.self], options: nil) as? [URL], let first = urls.first(where: { $0.isFileURL }) {
            return urls.count > 1 ? "\(urls.count) files copied" : "File: " + first.lastPathComponent
        }
        if board.data(forType: NSPasteboard.PasteboardType("public.png")) != nil || board.data(forType: .tiff) != nil { return "An image is copied" }
        let text = (board.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return "Nothing copied yet" }
        return "Text: " + String(text.replacingOccurrences(of: "\n", with: " ").prefix(48))
    }

    /// Saves what is on the clipboard (text, image or file) as a shortcut. The name is also its voice command.
    static func saveShortcut(name: String) -> String {
        guard let db = AppDesignContext.shared.db else { return "Open KeyDo once, then try again" }
        let board = NSPasteboard.general
        let manager = FileManager.default
        let dir = db.dir.appendingPathComponent("Attachments", isDirectory: true)
        try? manager.createDirectory(at: dir, withIntermediateDirectories: true)
        var files = [String]()
        if let urls = board.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] {
            for url in urls.prefix(10) where url.isFileURL && manager.fileExists(atPath: url.path) {
                let target = dir.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
                if (try? manager.copyItem(at: url, to: target)) != nil { files.append(target.path) }
            }
        }
        if files.isEmpty, let data = board.data(forType: NSPasteboard.PasteboardType("public.png")) ?? board.data(forType: .tiff),
           let image = NSImage(data: data), let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
           let png = bitmap.representation(using: .png, properties: [:]) {
            let target = dir.appendingPathComponent(UUID().uuidString + "-clipboard-image.png")
            if (try? png.write(to: target)) != nil { files.append(target.path) }
        }
        let content = board.string(forType: .string) ?? ""
        guard !files.isEmpty || !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "Copy a text, image or file first" }
        var label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if label.isEmpty {
            let first = String((content.components(separatedBy: .newlines).first ?? "").prefix(30)).trimmingCharacters(in: .whitespaces)
            label = first.isEmpty ? (files.first.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent } ?? "Clipboard item") : first
        }
        let stem = String(label.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.prefix(2).joined())
        let base = stem.isEmpty ? "clip" : stem
        var key = "/" + base
        var number = 2
        while db.clips.contains(where: { $0.key.caseInsensitiveCompare(key) == .orderedSame }) { key = "/\(base)\(number)"; number += 1 }
        db.clips.append(Clip(key: key, name: label, text: content, group: "", files: files, directMediaPaste: !files.isEmpty && content.isEmpty))
        return "Saved \u{201C}\(label)\u{201D}. Say its name, or type \\\(key.dropFirst())"
    }

    /// A new app that uses a design you already have. `word` becomes its command, as in \vcard-Arinjay.
    static func makeApp(design: String, word: String) -> String {
        let clean = word.lowercased().filter { $0.isLetter || $0.isNumber }
        guard !clean.isEmpty else { return "Type a command word first" }
        let store = CardTemplateStore.shared
        guard let id = store.duplicate(design), let index = store.templates.firstIndex(where: { $0.id == id }) else { return "Pick a design first" }
        store.templates[index].prefix = AppStudioNames.uniquePrefix(clean, excluding: id)
        store.templates[index].name = AppStudioNames.uniqueCardName(clean.prefix(1).uppercased() + clean.dropFirst())
        let made = store.templates[index]
        CardTemplateStore.ensureApps()
        CardTemplateStore.applyVoicePhrases()
        return "App ready. Type \\\(made.prefix)-Name"
    }
}
