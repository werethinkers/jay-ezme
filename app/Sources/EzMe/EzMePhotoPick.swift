// EzMePhotoPick.swift
// A good photo for a card or a poster, from Apple Photos, Google Photos or a folder. A person chooses a few; KeyDo takes the best one of them.
// Apple's own picker runs outside KeyDo: only the chosen pictures are handed over, so no permission for the library is needed.
// Google Photos opens in the browser, signed in as always. KeyDo waits for a picture to be copied there and never reads the page.
import SwiftUI
import AppKit
import PhotosUI
import Vision
import UniformTypeIdentifiers

@MainActor final class KDPhotoPick: NSObject, PHPickerViewControllerDelegate, NSWindowDelegate {
    static let shared = KDPhotoPick()
    private var window: NSWindow?
    private var done: ((URL) -> Void)?
    private var waiting = 0
    var shown: Bool { window?.isVisible == true }
    func hide() { window?.close(); window = nil; done = nil }

    /// Apple Photos. Its search knows names, places and things.
    func photos(level: NSWindow.Level = .floating, _ done: @escaping (URL) -> Void) {
        self.done = done
        var setup = PHPickerConfiguration()
        setup.filter = .images
        setup.selectionLimit = 12
        setup.preferredAssetRepresentationMode = .compatible
        let picker = PHPickerViewController(configuration: setup)
        picker.delegate = self
        let made = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 820, height: 600), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        made.title = "Choose one, or a few and KeyDo takes the best"
        made.isReleasedWhenClosed = false
        made.contentViewController = picker
        made.setContentSize(NSSize(width: 820, height: 600))
        made.level = NSWindow.Level(rawValue: level.rawValue + 1)
        made.delegate = self
        window?.close()
        window = made
        NSApp.activate(ignoringOtherApps: true)
        made.center()
        made.makeKeyAndOrderFront(nil)
    }

    nonisolated func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        let providers = results.map(\.itemProvider)
        Task { @MainActor in
            self.window?.close(); self.window = nil
            guard !providers.isEmpty else { return }
            if providers.count > 1 { PillCenter.shared.say("Looking for the best one") }
            var files: [URL] = []
            for one in providers { if let file = await Self.copy(one) { files.append(file) } }
            await self.finish(files)
        }
    }

    nonisolated private static func copy(_ one: NSItemProvider) async -> URL? {
        await withCheckedContinuation { (next: CheckedContinuation<URL?, Never>) in
            one.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
                // The file is gone when this returns, so it is copied at once.
                guard let url else { next.resume(returning: nil); return }
                let place = FileManager.default.temporaryDirectory.appendingPathComponent("KeyDo-" + UUID().uuidString + "." + (url.pathExtension.isEmpty ? "jpg" : url.pathExtension))
                next.resume(returning: (try? FileManager.default.copyItem(at: url, to: place)) == nil ? nil : place)
            }
        }
    }

    /// From a folder on this Mac.
    func files(level: NSWindow.Level = .floating, _ done: @escaping (URL) -> Void) {
        self.done = done
        let ask = NSOpenPanel()
        ask.allowedContentTypes = [.image]; ask.allowsMultipleSelection = true
        ask.message = "Choose one, or a few and KeyDo takes the best"
        ask.level = NSWindow.Level(rawValue: level.rawValue + 1)
        NSApp.activate(ignoringOtherApps: true)
        guard ask.runModal() == .OK else { return }
        let files = ask.urls
        Task { await finish(files) }
    }

    /// Google Photos on the page of that person. The first picture copied within three minutes is used.
    func google(_ name: String, _ done: @escaping (URL) -> Void) {
        self.done = done
        let who = name.trimmingCharacters(in: .whitespacesAndNewlines)
        KDAccount.open("https://photos.google.com/" + (who.isEmpty ? "" : "search/" + (who.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")))
        PillCenter.shared.say("Open a photo, right click it and choose Copy Image. I do the rest")
        waiting += 1
        let turn = waiting, board = NSPasteboard.general, before = board.changeCount
        Task { @MainActor in
            for _ in 0..<225 {
                try? await Task.sleep(nanoseconds: 800_000_000)
                guard turn == self.waiting else { return }
                guard board.changeCount != before, let data = board.data(forType: .png) ?? board.data(forType: .tiff) else { continue }
                let place = FileManager.default.temporaryDirectory.appendingPathComponent("KeyDo-" + UUID().uuidString + ".png")
                guard let picture = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]), (try? picture.write(to: place)) != nil else { continue }
                self.waiting += 1
                await self.finish([place])
                return
            }
        }
    }

    private func finish(_ files: [URL]) async {
        guard let best = await Self.best(files) else { PillCenter.shared.say("That photo could not be opened"); return }
        done?(best)
        done = nil
    }
    /// One clear, well lit face wins. Without faces: the picture that Apple finds the most pleasing.
    nonisolated static func best(_ files: [URL]) async -> URL? {
        guard files.count > 1 else { return files.first }
        return await Task.detached(priority: .userInitiated) { () -> URL? in
            let faces = files.map { ($0, KDBestPhoto.score($0)) }
            if let top = faces.max(by: { $0.1 < $1.1 }), top.1 > 0.05 { return top.0 }
            return files.map { ($0, beauty($0)) }.max { $0.1 < $1.1 }?.0
        }.value
    }
    nonisolated private static func beauty(_ file: URL) -> Float {
        if #available(macOS 15.0, *) {
            let ask = VNCalculateImageAestheticsScoresRequest()
            try? VNImageRequestHandler(url: file, options: [:]).perform([ask])
            return ask.results?.first.map { $0.isUtility ? $0.overallScore - 1 : $0.overallScore } ?? -2
        }
        return 0
    }
}

/// The same button on cards and posters: where the photo comes from.
@MainActor struct KDPhotoMenu: View {
    var has: Bool
    var name: String
    var level: NSWindow.Level
    var use: (URL) -> Void
    var remove: () -> Void

    var body: some View {
        Menu {
            Button("Apple Photos") { KDPhotoPick.shared.photos(level: level, use) }
            Button("Google Photos") { KDPhotoPick.shared.google(name, use) }
            Button("A folder on this Mac") { KDPhotoPick.shared.files(level: level, use) }
            if has { Divider(); Button("Remove the photo", action: remove) }
        } label: { KDTrayLabel(title: has ? "Change photo" : "Add a photo", symbol: "photo") }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("Photo")
    }
}

struct KDTrayLabel: View {
    var title: String
    var symbol: String
    var strong = false
    var body: some View {
        HStack(spacing: 7) { Image(systemName: symbol).font(.system(size: 12.5, weight: .bold)); Text(title).font(ZervaFonts.text(13.5, .bold)).lineLimit(1).minimumScaleFactor(0.8) }
            .foregroundStyle(strong ? Butter.onCoral : PillLook.cream).frame(maxWidth: .infinity).frame(height: 34)
            .background(strong ? PillLook.coral : Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous)).contentShape(Rectangle())
    }
}
