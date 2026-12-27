// Command V for pictures, videos and files. A text box only pastes text, so a picture or a file copied in Finder, a
// screenshot or an image copied from a web page did nothing there. This watches Command V inside KeyDo's own windows (a local
// event monitor: it never sees other apps and it is not the key tap). When the clipboard holds a picture or files and the page
// on screen has a media entry that asked for them, they go there; otherwise the key is left alone, so text, the browser's own
// pages and every other page paste exactly as before. It swallows the key only when a page took the media.
import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WebKit

enum KeyDoPaste {
    private static var handlers: [(id: UUID, take: ([URL]) -> Bool)] = []
    private static var monitor: Any?

    static func register(_ id: UUID, _ take: @escaping ([URL]) -> Bool) {
        handlers.removeAll { $0.id == id }
        handlers.append((id, take))
    }
    static func unregister(_ id: UUID) { handlers.removeAll { $0.id == id } }

    /// Files copied in Finder, or a picture copied anywhere (saved as a PNG first). Empty when the clipboard holds only text.
    static func mediaFromClipboard() -> [URL] {
        let board = NSPasteboard.general
        if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty { return urls }
        guard let image = NSImage(pasteboard: board), let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return [] }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("KeyDoAttachmentsDev", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("Pasted picture \(Int(Date().timeIntervalSince1970)).png")
        return (try? png.write(to: file)) != nil ? [file] : []
    }

    /// Copy a picture as a picture, and any other file (a video, a PDF) as a file, so it pastes in Finder, Mail and chat apps.
    @discardableResult
    static func copy(path: String) -> Bool {
        if let type = UTType(filenameExtension: (path as NSString).pathExtension), type.conforms(to: .image), EzClipboard.copyImage(atPath: path) { return true }
        let board = NSPasteboard.general
        board.clearContents()
        return board.writeObjects([URL(fileURLWithPath: path) as NSURL])
    }

    static func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
                  event.charactersIgnoringModifiers?.lowercased() == "v",
                  let take = handlers.last?.take else { return event }
            // The browser's own pages handle their own paste (rich editors, upload boxes).
            var responder: NSResponder? = event.window?.firstResponder
            while let current = responder { if current is WKWebView { return event }; responder = current.nextResponder }
            let board = NSPasteboard.general
            let hasFiles = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.isEmpty == false
            let hasImage = board.canReadObject(forClasses: [NSImage.self], options: nil)
            let hasText = !(board.string(forType: .string) ?? "").isEmpty
            // A picture that arrives together with text (copied from a page) pastes as text inside a text box.
            let typing = event.window?.firstResponder is NSTextView
            if !hasFiles && (!hasImage || (hasText && typing)) { return event }
            let urls = mediaFromClipboard()
            if !urls.isEmpty, take(urls) { return nil }
            return event
        }
    }
}

private struct KeyDoPasteMedia: ViewModifier {
    let take: ([URL]) -> Bool
    @State private var id = UUID()
    func body(content: Content) -> some View {
        content
            .onAppear { KeyDoPaste.register(id, take) }
            .onDisappear { KeyDoPaste.unregister(id) }
    }
}

extension View {
    /// This page has a media entry: Command V with a picture, a video or files on the clipboard sends them to `take`.
    /// Return true when they were used.
    func onKeyDoPasteMedia(_ take: @escaping ([URL]) -> Bool) -> some View { modifier(KeyDoPasteMedia(take: take)) }
}
