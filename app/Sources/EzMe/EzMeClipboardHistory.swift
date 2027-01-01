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
    /// A name the person gave it. Empty means the copied text itself is shown.
    var title: String = ""
    /// Where and when it was copied: the front window's title and the apps that were open. Kept on this Mac only.
    var window: String = ""
    var openApps: String = ""
    /// Ids of the My words found in this item (see LifeWords). A renamed word keeps its history.
    var wordIDs: [String] = []
    /// Hidden items are listed nowhere until the person unlocks them with the same passcode as hidden shortcuts.
    var hidden = false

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
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        window = try c.decodeIfPresent(String.self, forKey: .window) ?? ""
        openApps = try c.decodeIfPresent(String.self, forKey: .openApps) ?? ""
        wordIDs = try c.decodeIfPresent([String].self, forKey: .wordIDs) ?? []
        hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden) ?? false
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
    /// True only after the person unlocked hidden items with their passcode. Never saved: it is off every time KeyDo starts and when the Clipboard page is left.
    @Published var showHidden = false

    /// What the Clipboard page lists: hidden items only while unlocked.
    var visibleEntries: [ClipboardEntry] { showHidden ? entries : entries.filter { !$0.hidden } }
    /// What every other place lists (the popup over other apps, counts, word suggestions): never hidden items.
    var openEntries: [ClipboardEntry] { entries.filter { !$0.hidden } }
    var hiddenCount: Int { entries.filter { $0.hidden }.count }

    /// Turning it on asks for the same passcode as hidden shortcuts. Turning it off never asks.
    func setShowHidden(_ on: Bool) {
        if !on { showHidden = false; return }
        if HiddenAccess.unlock("clipboard items") { showHidden = true }
    }

    /// Hides an item at once. Putting a hidden item back is only possible while hidden items are unlocked.
    func toggleHidden(_ entry: ClipboardEntry) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        if entries[index].hidden && !showHidden { return }
        entries[index].hidden.toggle(); save()
    }

    /// Set by the main window: adds a shortcut, and lists the shortcut keys already in use.
    var saveShortcut: ((Clip) -> Void)?
    var shortcutKeys: () -> [String] = { [] }
    static let shortcutGroup = "Clipboard History Shortcut"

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
            entry.hidden = entries[old].hidden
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

    /// While KeyDo reads a selection through the clipboard, nothing of that is kept in the list.
    private var hushed = false
    func hush(_ on: Bool) { KDAideRunner.shared.borrowed(on); hushed = on; if !on { ignoreChange = NSPasteboard.general.changeCount; lastChange = ignoreChange } }

    /// Starts watching. It only looks at the pasteboard's change count twice a second, so it costs nothing while you are not copying.
    func start() {
        guard timer == nil else { return }
        lastChange = NSPasteboard.general.changeCount
        timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        timer?.tolerance = 0.15
    }

    private func poll() {
        let board = NSPasteboard.general
        guard board.changeCount != lastChange else { return }
        lastChange = board.changeCount
        guard !paused, !hushed, board.changeCount != ignoreChange else { return }
        // Password managers mark what they copy as secret; never keep those.
        let kinds = (board.types ?? []).map { $0.rawValue }
        if kinds.contains("org.nspasteboard.ConcealedType") || kinds.contains("org.nspasteboard.TransientType") || kinds.contains("org.nspasteboard.AutoGeneratedType") { return }
        // A picture copied together with its text by KeyDo's text extractor: keep it as a picture that carries its text.
        if kinds.contains(TextExtractor.markerType.rawValue), var picture = readImage(board) {
            picture.text = board.string(forType: .string) ?? ""
            addPicture(picture)
            return
        }
        guard var text = board.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            if var picture = readImage(board) {
                let front = NSWorkspace.shared.frontmostApplication
                if picture.app.isEmpty { picture.app = front?.localizedName ?? "" }
                picture.window = ClipContext.windowTitle(of: front)
                picture.openApps = ClipContext.openApps()
                picture.wordIDs = LifeWords.shared.match(picture.window + " " + picture.app).map { $0.id }
                LifeWords.shared.noteHits(picture.wordIDs)
                entries.insert(picture, at: 0); trim(); save()
            }
            return
        }
        // A key for an AI service is offered for use and never kept in the list.
        if KDSecrets.copied(text) { return }
        if text.count > longest { text = String(text.prefix(longest)) }
        if ClipAdult.looksAdult(text) && !ClipAdult.allowed() { return }
        let front = NSWorkspace.shared.frontmostApplication
        var entry = ClipboardEntry(text: text, app: front?.localizedName ?? "")
        entry.window = ClipContext.windowTitle(of: front)
        entry.openApps = ClipContext.openApps()
        entry.wordIDs = LifeWords.shared.match(text + " " + entry.window).map { $0.id }
        LifeWords.shared.noteHits(entry.wordIDs)
        if let old = entries.firstIndex(where: { $0.text == text }) { entry.pinned = entries[old].pinned; entry.hidden = entries[old].hidden; entries.remove(at: old) }
        entries.insert(entry, at: 0)
        trim()
        save()
    }

    /// Takes one text out of the list, wherever it is.
    func forget(_ text: String) {
        let count = entries.count
        entries.removeAll { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) == text }
        if entries.count != count { save() }
    }

    private func addPicture(_ picture: ClipboardEntry) {
        var picture = picture
        let front = NSWorkspace.shared.frontmostApplication
        if picture.app.isEmpty { picture.app = front?.localizedName ?? "" }
        picture.window = ClipContext.windowTitle(of: front)
        picture.openApps = ClipContext.openApps()
        picture.wordIDs = LifeWords.shared.match(picture.text + " " + picture.window + " " + picture.app).map { $0.id }
        LifeWords.shared.noteHits(picture.wordIDs)
        entries.insert(picture, at: 0); trim(); save()
    }

    private func trim() {
        var kept = 0
        var dropped: [ClipboardEntry] = []
        entries = entries.filter { item in
            if item.pinned || item.hidden { return true }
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

    /// Call after putting something on the clipboard from KeyDo, so it is not saved as a new copy.
    func ignoreCurrentPasteboard() {
        ignoreChange = NSPasteboard.general.changeCount
        lastChange = NSPasteboard.general.changeCount
    }

    func togglePin(_ entry: ClipboardEntry) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        entries[index].pinned.toggle(); save()
    }

    /// Saves a name for an item at once.
    func rename(_ entry: ClipboardEntry, to name: String) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard entries[index].title != clean else { return }
        entries[index].title = clean; save()
    }

    /// The shortcut name suggested for an item, from its name or content, the app it came from and the shortcuts already used.
    func suggestedShortcut(for entry: ClipboardEntry) -> String {
        // A word of the person's own life makes the best name: emma, anand-electrician.
        let taken = Set(shortcutKeys().map { $0.lowercased() })
        if let word = entry.wordIDs.compactMap({ LifeWords.shared.word($0)?.word }).first {
            let stem = String(word.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined().split(separator: "-").joined(separator: "-").prefix(15))
            if !stem.isEmpty {
                var candidate = normalizedTrigger("/" + stem), n = 2
                while taken.contains(candidate.lowercased()) { candidate = normalizedTrigger("/" + stem + String(n)); n += 1 }
                return candidate
            }
        }
        return ClipboardShortcutNamer.suggest(entry, taken: Set(shortcutKeys().map { $0.lowercased() }), history: entries)
    }

    /// One click: makes a shortcut from the item in the "Clipboard History Shortcut" collection. Returns the shortcut key.
    @discardableResult func addShortcut(_ entry: ClipboardEntry) -> String? {
        guard let saveShortcut else { return nil }
        let key = suggestedShortcut(for: entry)
        var files: [String] = []
        if entry.isImage {
            // A copy of the picture, so the shortcut keeps working after the history forgets the original.
            let source = KeyDoClipboard.imageFolder.appendingPathComponent(entry.imageFile)
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
            let dir = base.appendingPathComponent("KeyDo/ClipboardShortcutImages", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let target = dir.appendingPathComponent(String(UUID().uuidString.prefix(8)) + "-" + entry.imageFile)
            if (try? FileManager.default.copyItem(at: source, to: target)) != nil { files = [target.path] } else { return nil }
        }
        let name = entry.title.isEmpty ? String(key.dropFirst()).replacingOccurrences(of: "-", with: " ") : entry.title
        saveShortcut(Clip(key: key, name: name, text: entry.isImage ? "" : entry.text, group: Self.shortcutGroup, files: files, directMediaPaste: entry.isImage))
        return key
    }

    func delete(_ entry: ClipboardEntry) { removeFiles(of: [entry]); entries.removeAll { $0.id == entry.id }; save() }

    /// Clears everything shown except pinned items. Hidden items stay unless they are unlocked and shown.
    func clearUnpinned() {
        let gone = entries.filter { !$0.pinned && (showHidden || !$0.hidden) }
        removeFiles(of: gone)
        let ids = Set(gone.map { $0.id })
        entries.removeAll { ids.contains($0.id) }
        save()
    }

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
    @State private var filter = "All"
    @AppStorage(KeyDoClipboardHotKey.key) private var hotKey = true

    private var shown: [ClipboardEntry] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let all = store.visibleEntries
        let list = q.isEmpty ? all : all.filter { (!$0.isImage && $0.text.lowercased().contains(q)) || ($0.isImage && "image picture screenshot".contains(q)) || $0.app.lowercased().contains(q) }
        let kept = list.filter { entry in
            switch filter {
            case "Text": return !entry.isImage && !entry.isLink
            case "Links": return entry.isLink
            case "Images": return entry.isImage
            case "Pinned": return entry.pinned
            default: return true
            }
        }
        return kept.filter { $0.pinned } + kept.filter { !$0.pinned }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Clipboard history").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
                    Text(store.paused ? "Paused. New copies are not being kept." : "Everything you copy is kept here, so you can search and copy it again. Passwords from password managers are never kept.")
                        .font(KeyDoType.small).foregroundStyle(Butter.inkMuted)
                }
                Spacer()
                KDExpandingSearch(text: $query, prompt: "Search what you copied")
                Button { store.paused.toggle() } label: { Label(store.paused ? "Resume" : "Pause", systemImage: store.paused ? "play.fill" : "pause.fill") }.buttonStyle(.kdBordered)
                KDHoldToConfirmButton(title: "Hold to clear", systemImage: "trash", seconds: 1.0, tint: Color.red) { store.clearUnpinned() }.disabled(store.visibleEntries.isEmpty)
            }
            HStack(spacing: 10) {
                KDSegmentedPicker(selection: $filter, options: ["All", "Text", "Links", "Images", "Pinned"].map { KDSegmentOption(value: $0, title: "\($0)", icon: nil) }).labelsHidden().frame(width: 300)
                Spacer()
                Toggle("Show hidden (\(store.hiddenCount))", isOn: Binding(get: { store.showHidden }, set: { store.setShowHidden($0) }))
                    .toggleStyle(.kdSwitch).controlSize(.small).foregroundStyle(Butter.cocoa)
                    .help("Hidden items stay out of sight until you turn this on and enter your passcode, the same one that unlocks hidden shortcuts.")
                Toggle("Open anywhere with \u{2303}\u{2318}C", isOn: $hotKey).toggleStyle(.kdSwitch).controlSize(.small)
                    .onChange(of: hotKey) { _ in KeyDoClipboardHotKey.apply() }
                    .help("Opens a small clipboard window over any app. Press Command 1 to 9 to paste one of the latest nine.")
            }
            ClipboardAnalyticsCard(entries: store.visibleEntries)
            ClipboardTasksCard()
            if shown.isEmpty {
                Spacer()
                Text(store.visibleEntries.isEmpty ? "Nothing yet. Copy some text anywhere and it appears here." : "No match.").font(KeyDoType.body).foregroundStyle(Butter.inkMuted).frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) { ForEach(Array(shown.enumerated()), id: \.element.id) { index, entry in row(entry, number: index < 9 ? index + 1 : nil).kdStagger(index).kdHoverLift(1.008) } }
                        .padding(.bottom, 20)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Butter.cream)
        .onDisappear { store.showHidden = false }
        .alert("Clear the clipboard history?", isPresented: $confirmClear) {
            Button("Clear", role: .destructive) { store.clearUnpinned() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Pinned items are kept, and so are hidden items that are not shown. This cannot be undone.") }
    }

    private func row(_ entry: ClipboardEntry, number: Int?) -> some View {
        HStack(spacing: 6) {
            Button { store.copy(entry); copiedID = entry.id } label: {
                ClipboardRowLabel(entry: entry, number: number, selected: copiedID == entry.id, dark: false)
            }.buttonStyle(.kdPress).help("Click to copy")
            if copiedID == entry.id { Label("Copied", systemImage: "checkmark").font(KeyDoType.caption).foregroundStyle(Butter.burnt) }
            if entry.isLink, let url = URL(string: entry.text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                Button { NSWorkspace.shared.open(url) } label: { Image(systemName: "arrow.up.right.square") }.buttonStyle(.kdPress).foregroundStyle(Butter.inkMuted).help("Open the link")
            }
            ClipboardRowTools(entry: entry)
            ClipboardNextButton(entry: entry)
            ClaudeSendButton(text: entry.isImage ? "" : entry.text, image: entry.isImage ? NSImage(contentsOf: KeyDoClipboard.imageFolder.appendingPathComponent(entry.imageFile)) : nil)
            Button { store.togglePin(entry) } label: { Image(systemName: entry.pinned ? "pin.fill" : "pin") }.buttonStyle(.kdPress).foregroundStyle(entry.pinned ? Butter.coral : Butter.inkMuted).help(entry.pinned ? "Unpin" : "Pin so it is kept")
            Button { store.toggleHidden(entry) } label: { Image(systemName: entry.hidden ? "eye" : "eye.slash") }.buttonStyle(.kdPress).foregroundStyle(entry.hidden ? Butter.coral : Butter.inkMuted).help(entry.hidden ? "Unhide" : "Hide. It disappears from the list until you turn on Show hidden and enter your passcode")
            Button { store.delete(entry) } label: { Image(systemName: "trash") }.buttonStyle(.kdPress).foregroundStyle(Butter.inkMuted).help("Remove").padding(.trailing, 8)
        }
        .background(Butter.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
            else { Image(systemName: "photo").foregroundStyle(Butter.burnt) }
        }
        .frame(width: 84, height: 56).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .background(Butter.tile, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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
