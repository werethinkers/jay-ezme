// EzMeBoard.swift
// The ideas board: pictures a person likes, in one place on this Mac. Drop them from any page or folder, paste them, or say "save this to my board".
// Apple's Vision names what is on each picture here on the Mac, so "red shoes" finds them later. Nothing is uploaded, and a removed picture goes to the Trash.
import SwiftUI
import AppKit
import Vision
import ImageIO
import UniformTypeIdentifiers

struct KDIdea: Codable, Identifiable, Equatable {
    var id = UUID()
    var file: String
    var words: [String] = []
    var ratio: Double = 1
    var day = Date()
}

@MainActor final class KDBoard: ObservableObject {
    static let shared = KDBoard()
    static let page = "Ideas board"
    @Published private(set) var all: [KDIdea] = []
    private static let small = NSCache<NSString, NSImage>()

    nonisolated static let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        let folder = base.appendingPathComponent("KeyDo/Board", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }()
    nonisolated private static var list: URL { folder.appendingPathComponent("Board.json") }

    private init() { if let data = try? Data(contentsOf: Self.list), let kept = try? JSONDecoder().decode([KDIdea].self, from: data) { all = kept.filter { FileManager.default.fileExists(atPath: Self.folder.appendingPathComponent($0.file).path) } } }
    private func save() { if let data = try? JSONEncoder().encode(all) { try? data.write(to: Self.list, options: .atomic) } }

    nonisolated static func address(_ idea: KDIdea) -> URL { folder.appendingPathComponent(idea.file) }

    /// True for "save this to my board" and "open my ideas board".
    nonisolated static func asked(_ words: String) -> Bool { keeps(words) || words.range(of: "^(?:open|show)(?: me)? (?:my |the )?(?:ideas? board|mood ?board|board)$", options: [.regularExpression, .caseInsensitive]) != nil }
    nonisolated static func keeps(_ words: String) -> Bool { words.range(of: "^(?:save|keep|put|add|pin) (?:this|that|it)(?: picture| image| photo)? (?:to|on|in) (?:my |the )?(?:ideas? board|mood ?board|board|ideas)$", options: [.regularExpression, .caseInsensitive]) != nil }
    static func run(_ words: String) { keeps(words) ? shared.paste() : open() }
    static func open() { KDMainWindow.show(); NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": page]) }

    func paste() {
        let board = NSPasteboard.general
        if let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !files.isEmpty { Task { await add(files: files) }; return }
        if let data = board.data(forType: .png) ?? board.data(forType: .tiff) { Task { PillCenter.shared.say(await add(data) ? "On your ideas board" : "That picture could not be read") }; return }
        PillCenter.shared.say("Copy a picture first")
    }

    func add(files: [URL]) async {
        var count = 0
        for file in files { if let data = try? Data(contentsOf: file), await add(data) { count += 1 } }
        PillCenter.shared.say(count == 0 ? "No picture was found there" : count == 1 ? "On your ideas board" : "\(count) pictures on your ideas board")
    }

    /// Keeps the picture as it came. One that is already here is not kept twice.
    @discardableResult func add(_ data: Data) async -> Bool {
        guard data.count < 60_000_000, let source = CGImageSourceCreateWithData(data as CFData, nil), let kind = CGImageSourceGetType(source),
              let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let wide = facts[kCGImagePropertyPixelWidth] as? Double, let high = facts[kCGImagePropertyPixelHeight] as? Double, wide > 40, high > 40 else { return false }
        for idea in all where (try? FileManager.default.attributesOfItem(atPath: Self.address(idea).path)[.size] as? Int) == data.count { if (try? Data(contentsOf: Self.address(idea))) == data { return true } }
        let turned = (facts[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
        var idea = KDIdea(file: UUID().uuidString + "." + (UTType(kind as String)?.preferredFilenameExtension ?? "png"), ratio: turned ? high / wide : wide / high)
        let place = Self.address(idea)
        do { try data.write(to: place, options: .atomic) } catch { return false }
        idea.words = await Self.words(place)
        all.insert(idea, at: 0)
        save()
        return true
    }

    func add(from page: URL) async {
        guard let scheme = page.scheme?.lowercased(), ["http", "https"].contains(scheme) else { return }
        if let (data, _) = try? await URLSession.shared.data(from: page), await add(data) { PillCenter.shared.say("On your ideas board") } else { PillCenter.shared.say("That page did not give a picture. Copy the picture, then press Paste") }
    }

    func remove(_ idea: KDIdea) {
        try? FileManager.default.trashItem(at: Self.address(idea), resultingItemURL: nil)
        all.removeAll { $0.id == idea.id }
        save()
    }

    func find(_ words: String) -> [KDIdea] {
        let parts = words.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return parts.isEmpty ? all : all.filter { idea in parts.allSatisfy { part in idea.words.contains { $0.hasPrefix(part) || part.hasPrefix($0) && $0.count > 3 } } }
    }

    /// What is on the picture, and its main colour, in plain words.
    nonisolated static func words(_ file: URL) async -> [String] {
        await Task.detached(priority: .utility) {
            let ask = VNClassifyImageRequest()
            try? VNImageRequestHandler(url: file, options: [:]).perform([ask])
            var found = (ask.results ?? []).filter { $0.confidence > 0.25 }.prefix(14).flatMap { $0.identifier.lowercased().split { !$0.isLetter }.map(String.init) }
            if let colour = colour(file) { found.append(colour) }
            var seen = Set<String>()
            return found.filter { seen.insert($0).inserted }
        }.value
    }

    nonisolated static func colour(_ file: URL) -> String? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 24] as CFDictionary) else { return nil }
        var bytes = [UInt8](repeating: 0, count: 24 * 24 * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let page = CGContext(data: &bytes, width: 24, height: 24, bitsPerComponent: 8, bytesPerRow: 96, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        page.draw(image, in: CGRect(x: 0, y: 0, width: 24, height: 24))
        var votes: [String: Int] = [:]
        for at in stride(from: 0, to: bytes.count, by: 4) { votes[name(Double(bytes[at]) / 255, Double(bytes[at + 1]) / 255, Double(bytes[at + 2]) / 255), default: 0] += 1 }
        return votes.max { $0.value < $1.value }?.key
    }
    nonisolated static func name(_ r: Double, _ g: Double, _ b: Double) -> String {
        let high = max(r, g, b), low = min(r, g, b), wide = high - low
        if high < 0.2 { return "black" }
        if wide < 0.1 { return high > 0.88 ? "white" : "grey" }
        var turn = high == r ? (g - b) / wide : high == g ? 2 + (b - r) / wide : 4 + (r - g) / wide
        if turn < 0 { turn += 6 }
        switch turn * 60 { case ..<16: return "red"; case ..<42: return high < 0.6 ? "brown" : "orange"; case ..<70: return "yellow"; case ..<165: return "green"; case ..<255: return "blue"; case ..<290: return "purple"; case ..<340: return "pink"; default: return "red" }
    }

    /// A small one for the page, so a board of big photos stays quick.
    static func small(_ idea: KDIdea) -> NSImage? {
        if let have = small.object(forKey: idea.file as NSString) { return have }
        guard let source = CGImageSourceCreateWithURL(address(idea) as CFURL, nil), let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 640] as CFDictionary) else { return nil }
        let made = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        small.setObject(made, forKey: idea.file as NSString)
        return made
    }

    /// The pictures in columns of about the same height.
    nonisolated static func columns(_ ideas: [KDIdea], _ count: Int) -> [[KDIdea]] {
        var columns = Array(repeating: [KDIdea](), count: count), heights = Array(repeating: 0.0, count: count)
        for idea in ideas { let at = heights.indices.min { heights[$0] < heights[$1] } ?? 0; columns[at].append(idea); heights[at] += 1 / max(0.3, idea.ratio) + 0.04 }
        return columns
    }
}

@MainActor struct KDBoardView: View {
    @ObservedObject private var board = KDBoard.shared
    @State private var words = ""
    @State private var over = false

    var body: some View {
        let shown = board.find(words)
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                TextField("Find a picture, such as red shoes", text: $words).textFieldStyle(.kdField).frame(maxWidth: 420)
                Spacer(minLength: 8)
                Button("Paste") { board.paste() }.buttonStyle(.kdBordered)
                Button("Add pictures", action: choose).buttonStyle(.kdProminent)
            }
            if board.all.isEmpty { empty } else if shown.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Nothing like that on your board yet.").font(ZervaFonts.text(16)).foregroundStyle(Butter.cocoa)
                    Button("Look for free photos") { KDAccount.open("https://unsplash.com/s/photos/" + (words.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")) }.buttonStyle(.kdBordered)
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Array(KDBoard.columns(shown, 4).enumerated()), id: \.offset) { column in
                        LazyVStack(spacing: 12) { ForEach(column.element) { idea in KDIdeaTile(idea: idea) } }.frame(maxWidth: .infinity, alignment: .top)
                    }
                }
            }
        }
        .frame(maxWidth: 1120, alignment: .topLeading).frame(maxWidth: .infinity, minHeight: 420, alignment: .top)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(over ? Butter.coral : Color.clear, lineWidth: 3).padding(-10))
        .contentShape(Rectangle())
        .onDrop(of: [.fileURL, .image, .url], isTargeted: $over, perform: drop)
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: "photo.on.rectangle.angled").font(.system(size: 34, weight: .medium)).foregroundStyle(Butter.cocoa)
            Text("Drop a picture you like").font(ZervaFonts.display(28)).tracking(-1).foregroundStyle(Butter.cocoa)
            Text("From any page or folder. Or copy one and say \u{201C}save this to my board\u{201D}.").font(ZervaFonts.text(15)).foregroundStyle(Butter.inkMuted)
        }
        .frame(maxWidth: .infinity).frame(height: 340)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]; panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { let files = panel.urls; Task { await board.add(files: files) } }
    }

    private func drop(_ given: [NSItemProvider]) -> Bool {
        for one in given {
            if one.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                _ = one.loadObject(ofClass: URL.self) { url, _ in if let url { Task { @MainActor in await KDBoard.shared.add(files: [url]) } } }
            } else if one.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                one.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in if let data { Task { @MainActor in _ = await KDBoard.shared.add(data) } } }
            } else if one.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                _ = one.loadObject(ofClass: URL.self) { url, _ in if let url { Task { @MainActor in await KDBoard.shared.add(from: url) } } }
            }
        }
        return !given.isEmpty
    }
}

@MainActor private struct KDIdeaTile: View {
    var idea: KDIdea
    @State private var hovering = false

    var body: some View {
        Button(action: large) {
            ZStack {
                Butter.honey
                if let image = KDBoard.small(idea) { Image(nsImage: image).resizable().scaledToFill() }
            }
            .aspectRatio(max(0.4, min(2.6, idea.ratio)), contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(hovering ? Butter.cocoa : Color.clear, lineWidth: 2)).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }
        .onDrag { NSItemProvider(contentsOf: KDBoard.address(idea)) ?? NSItemProvider() }
        .contextMenu { Button("Copy", action: copy); Button("Show the file") { NSWorkspace.shared.activateFileViewerSelecting([KDBoard.address(idea)]) }; Button("Move to the Trash") { KDBoard.shared.remove(idea) } }
        .accessibilityLabel(idea.words.isEmpty ? "Picture" : "Picture: " + idea.words.prefix(4).joined(separator: ", "))
    }

    private func copy() {
        guard let image = NSImage(contentsOf: KDBoard.address(idea)) else { return }
        NSPasteboard.general.clearContents(); NSPasteboard.general.writeObjects([image]); PillCenter.shared.done("Copied")
    }
    private func large() {
        KDSheet.shared.show("Idea", text: idea.words.prefix(6).joined(separator: ", "), image: NSImage(contentsOf: KDBoard.address(idea)), buttons: [
            KDSheetButton(title: "Copy", main: true) { copy() },
            KDSheetButton(title: "Show the file") { NSWorkspace.shared.activateFileViewerSelecting([KDBoard.address(idea)]) },
            KDSheetButton(title: "Move to the Trash") { KDSheet.shared.close(); KDBoard.shared.remove(idea) },
        ])
    }
}
