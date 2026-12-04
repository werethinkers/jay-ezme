// Clipboard history: remembers what you copy, so it can be searched and copied again.
import SwiftUI
import AppKit

struct ClipboardEntry: Identifiable, Codable, Equatable {
    var id = UUID().uuidString
    var text: String
    var date = Date()
    var pinned = false
    var app: String = ""
    /// File name of a picture kept in Application Support/KeyDo/Clipboard/Images (empty for text).
    var imageFile: String = ""
    /// Fingerprint of the picture, so the same screenshot is not kept twice.
    var imageKey: String = ""

    init(text: String, app: String = "", imageFile: String = "", imageKey: String = "") {
        self.text = text; self.app = app; self.imageFile = imageFile; self.imageKey = imageKey
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        app = try c.decodeIfPresent(String.self, forKey: .app) ?? ""
        imageFile = try c.decodeIfPresent(String.self, forKey: .imageFile) ?? ""
        imageKey = try c.decodeIfPresent(String.self, forKey: .imageKey) ?? ""
    }

    var isImage: Bool { !imageFile.isEmpty }

    var isLink: Bool {
        if isImage { return false }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return (t.hasPrefix("http://") || t.hasPrefix("https://")) && !t.contains(" ") && !t.contains("\n")
    }
}

@MainActor final class KeyDoClipboard: ObservableObject {
    static let shared = KeyDoClipboard()

    @Published private(set) var entries: [ClipboardEntry] = []
    @Published var paused: Bool { didSet { UserDefaults.standard.set(paused, forKey: "keydoClipboardPaused") } }

    private var lastChange = NSPasteboard.general.changeCount
    private var ignoreChange = -1
    private var timer: Timer?
    private let limit = 300
    private let longest = 20_000

    private var file: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("KeyDo/Clipboard", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("history.json")
    }

    static var imageFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("KeyDo/Clipboard/Images", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func removeFiles(of list: [ClipboardEntry]) {
        let folder = Self.imageFolder
        let names = list.filter { $0.isImage }.map { $0.imageFile }
        if names.isEmpty { return }
        DispatchQueue.global(qos: .utility).async { for name in names { try? FileManager.default.removeItem(at: folder.appendingPathComponent(name)) } }
    }

    /// A picture on the pasteboard (a screenshot, "Copy image" in a browser, a design tool) saved as a PNG. Nil when there is none.
    private func readImage(_ board: NSPasteboard) -> ClipboardEntry? {
        let kinds = board.types ?? []
        // Files copied in Finder are kept as text names; only real pictures are saved here.
        if kinds.contains(.fileURL) { return nil }
        var png: Data?
        if let data = board.data(forType: .png) { png = data }
        else if let data = board.data(forType: .tiff), let rep = NSBitmapImageRep(data: data) { png = rep.representation(using: .png, properties: [:]) }
        guard let data = png, data.count > 0, data.count <= 25_000_000 else { return nil }
        let key = "\(data.count)-\(data.prefix(4096).hashValue)-\(data.suffix(4096).hashValue)"
        let name = UUID().uuidString + ".png"
        var entry = ClipboardEntry(text: "", app: NSWorkspace.shared.frontmostApplication?.localizedName ?? "", imageFile: name, imageKey: key)
        if let old = entries.firstIndex(where: { $0.imageKey == key }) {
            entry.pinned = entries[old].pinned
            removeFiles(of: [entries[old]])
            entries.remove(at: old)
        }
        do { try data.write(to: Self.imageFolder.appendingPathComponent(name), options: .atomic) } catch { return nil }
        return entry
    }

    private init() {
        paused = UserDefaults.standard.bool(forKey: "keydoClipboardPaused")
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([ClipboardEntry].self, from: data) { entries = saved }
    }

    /// Starts watching. It only looks at the pasteboard's change count twice a second, so it costs nothing while you are not copying.
    func start() {
        guard timer == nil else { return }
        lastChange = NSPasteboard.general.changeCount
        timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
    }

    private func poll() {
        let board = NSPasteboard.general
        guard board.changeCount != lastChange else { return }
        lastChange = board.changeCount
        guard !paused, board.changeCount != ignoreChange else { return }
        // Password managers mark what they copy as secret; never keep those.
        let kinds = (board.types ?? []).map { $0.rawValue }
        if kinds.contains("org.nspasteboard.ConcealedType") || kinds.contains("org.nspasteboard.TransientType") || kinds.contains("org.nspasteboard.AutoGeneratedType") { return }
        guard var text = board.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            if let picture = readImage(board) { entries.insert(picture, at: 0); trim(); save() }
            return
        }
        if text.count > longest { text = String(text.prefix(longest)) }
        var entry = ClipboardEntry(text: text, app: NSWorkspace.shared.frontmostApplication?.localizedName ?? "")
        if let old = entries.firstIndex(where: { $0.text == text }) { entry.pinned = entries[old].pinned; entries.remove(at: old) }
        entries.insert(entry, at: 0)
        trim()
        save()
    }

    private func trim() {
        var kept = 0
        var dropped: [ClipboardEntry] = []
        entries = entries.filter { item in
            if item.pinned { return true }
            kept += 1
            if kept <= limit { return true }
            dropped.append(item)
            return false
        }
        removeFiles(of: dropped)
    }

    func copy(_ entry: ClipboardEntry) {
        let board = NSPasteboard.general
        board.clearContents()
        if entry.isImage {
            if let image = NSImage(contentsOf: Self.imageFolder.appendingPathComponent(entry.imageFile)) { board.writeObjects([image]) }
        } else {
            board.setString(entry.text, forType: .string)
        }
        ignoreChange = board.changeCount
        lastChange = board.changeCount
    }

    func togglePin(_ entry: ClipboardEntry) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        entries[index].pinned.toggle(); save()
    }

    func delete(_ entry: ClipboardEntry) { removeFiles(of: [entry]); entries.removeAll { $0.id == entry.id }; save() }

    /// Clears everything except pinned items.
    func clearUnpinned() { removeFiles(of: entries.filter { !$0.pinned }); entries.removeAll { !$0.pinned }; save() }

    private func save() {
        let url = file, snapshot = entries
        DispatchQueue.global(qos: .utility).async {
            if let data = try? JSONEncoder().encode(snapshot) { try? data.write(to: url, options: .atomic) }
        }
    }
}

struct ClipboardHistoryView: View {
    @ObservedObject private var store = KeyDoClipboard.shared
    @State private var query = ""
    @State private var confirmClear = false
    @State private var copiedID = ""

    private var shown: [ClipboardEntry] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let list = q.isEmpty ? store.entries : store.entries.filter { (!$0.isImage && $0.text.lowercased().contains(q)) || ($0.isImage && "image picture screenshot".contains(q)) || $0.app.lowercased().contains(q) }
        return list.filter { $0.pinned } + list.filter { !$0.pinned }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Clipboard history").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
                    Text(store.paused ? "Paused. New copies are not being kept." : "Everything you copy is kept here, so you can search and copy it again. Passwords from password managers are never kept.")
                        .font(KeyDoType.small).foregroundStyle(.secondary)
                }
                Spacer()
                Button { store.paused.toggle() } label: { Label(store.paused ? "Resume" : "Pause", systemImage: store.paused ? "play.fill" : "pause.fill") }.buttonStyle(.bordered)
                Button(role: .destructive) { confirmClear = true } label: { Label("Clear", systemImage: "trash") }.buttonStyle(.bordered).disabled(store.entries.isEmpty)
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search what you copied", text: $query).textFieldStyle(.plain).font(KeyDoType.body)
                if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(Color.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.cocoa.opacity(0.12), lineWidth: 0.5))
            if shown.isEmpty {
                Spacer()
                Text(store.entries.isEmpty ? "Nothing yet. Copy some text anywhere and it appears here." : "No match.").font(KeyDoType.body).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) { ForEach(shown) { entry in row(entry) } }
                        .padding(.bottom, 20)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Butter.cream)
        .alert("Clear the clipboard history?", isPresented: $confirmClear) {
            Button("Clear", role: .destructive) { store.clearUnpinned() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Pinned items are kept. This cannot be undone.") }
    }

    private func row(_ entry: ClipboardEntry) -> some View {
        HStack(alignment: .top, spacing: 12) {
            if entry.isImage {
                ClipboardThumb(file: entry.imageFile)
            } else {
                Image(systemName: entry.isLink ? "link" : "text.alignleft").foregroundStyle(Butter.coral)
                    .frame(width: 28, height: 28).background(Butter.honey.opacity(0.5), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.isImage ? "Image" : entry.text.trimmingCharacters(in: .whitespacesAndNewlines)).font(KeyDoType.body).foregroundStyle(Butter.cocoa).lineLimit(3).frame(maxWidth: .infinity, alignment: .leading)
                Text((entry.app.isEmpty ? "" : entry.app + " \u{00B7} ") + entry.date.formatted(.relative(presentation: .named))).font(KeyDoType.caption).foregroundStyle(.secondary)
            }
            if entry.isLink, let url = URL(string: entry.text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                Button { NSWorkspace.shared.open(url) } label: { Image(systemName: "arrow.up.right.square") }.buttonStyle(.plain).help("Open the link")
            }
            Button { store.copy(entry); copiedID = entry.id } label: { Label(copiedID == entry.id ? "Copied" : "Copy", systemImage: copiedID == entry.id ? "checkmark" : "doc.on.doc") }.buttonStyle(.bordered).controlSize(.small)
            Button { store.togglePin(entry) } label: { Image(systemName: entry.pinned ? "pin.fill" : "pin") }.buttonStyle(.plain).foregroundStyle(entry.pinned ? Butter.coral : .secondary).help(entry.pinned ? "Unpin" : "Pin so it is never removed")
            Button { store.delete(entry) } label: { Image(systemName: "trash") }.buttonStyle(.plain).foregroundStyle(.secondary).help("Remove")
        }
        .padding(12)
        .background(Color.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(entry.pinned ? Butter.coral.opacity(0.5) : Butter.cocoa.opacity(0.1), lineWidth: entry.pinned ? 1 : 0.5))
    }
}

/// A small picture of a copied image, loaded once and scaled down so a long history stays light.
struct ClipboardThumb: View {
    let file: String
    @State private var image: NSImage?
    var body: some View {
        Group {
            if let image { Image(nsImage: image).resizable().scaledToFill() }
            else { Image(systemName: "photo").foregroundStyle(Butter.coral) }
        }
        .frame(width: 84, height: 56).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .background(Butter.honey.opacity(0.4), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .task(id: file) {
            let url = KeyDoClipboard.imageFolder.appendingPathComponent(file)
            image = await Task.detached(priority: .utility) { () -> NSImage? in
                guard let full = NSImage(contentsOf: url) else { return nil }
                let box = NSSize(width: 168, height: 112)
                let scale = min(box.width / max(full.size.width, 1), box.height / max(full.size.height, 1), 1)
                let size = NSSize(width: max(full.size.width * scale, 1), height: max(full.size.height * scale, 1))
                let small = NSImage(size: size)
                small.lockFocus(); full.draw(in: NSRect(origin: .zero, size: size)); small.unlockFocus()
                return small
            }.value
        }
    }
}
