import SwiftUI
import AppKit
import Foundation
import UserNotifications
import UniformTypeIdentifiers

// Cloud Share: put a file in your KeyDo cloud on one device, and every other device you are signed in on reminds you to
// download it, save it on that computer and keep it as a shortcut.
//
// It rides on the existing cloud sync, so it needs no database change:
//  - the list of shared things is the text file `cloudshare.json` in the profile folder (synced like clips.json);
//  - each file lives in `<profile>/CloudShare/<id>/<file name>` (a sub-folder, so it is synced to the private ezme-media bucket);
//  - "saved on this Mac" is remembered per Mac in UserDefaults, never in the cloud, so each device gets its own reminder.
// Sharing with other people (not just your own devices) needs a new table and is not part of this version.

extension Notification.Name {
    static let ezmeCloudShareChanged = Notification.Name("EzMeCloudShareChanged")
}

struct CloudShareItem: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var title: String
    var fileName: String
    var tags: [String] = []
    var shortcut: String = ""
    var note: String = ""
    var addedAt: Date = Date()
    var fromDevice: String = ""
    var size: Int64 = 0

    var relativePath: String { "CloudShare/" + id + "/" + fileName }

    var kind: String {
        switch (fileName as NSString).pathExtension.lowercased() {
        case "mp3", "m4a", "wav", "aac", "ogg", "flac": return "audio"
        case "mp4", "mov", "m4v", "webm": return "video"
        case "png", "jpg", "jpeg", "gif", "heic", "webp": return "image"
        case "pdf", "doc", "docx", "txt", "md", "rtf": return "document"
        default: return "file"
        }
    }

    var symbol: String {
        switch kind {
        case "audio": return "waveform"
        case "video": return "play.rectangle.fill"
        case "image": return "photo.fill"
        case "document": return "doc.text.fill"
        default: return "doc.fill"
        }
    }
}

private struct CloudShareFile: Codable { var items: [CloudShareItem] = [] }

@MainActor
final class EzMeCloudShare: ObservableObject {
    static let shared = EzMeCloudShare()

    @Published private(set) var items: [CloudShareItem] = []
    @Published var message = ""
    private var folder: URL?
    private var observer: NSObjectProtocol?
    private var reminderTimer: Timer?
    private var announced = Set<String>()

    private static let fileName = "cloudshare.json"
    private static func savedKey(_ id: String) -> String { "ezmeCloudShareSaved." + id }
    private static func dismissedKey(_ id: String) -> String { "ezmeCloudShareDismissed." + id }

    /// Call once with the profile folder (`db.dir`). Safe to call again.
    func start(folder: URL) {
        self.folder = folder
        reload()
        if observer == nil {
            observer = NotificationCenter.default.addObserver(forName: .ezmeCloudDataChanged, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.reload() }
            }
        }
        if reminderTimer == nil {
            // A gentle repeat: every 30 minutes while something is still waiting (the number on the Dock icon stays until it is saved).
            reminderTimer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.remind(force: true) }
            }
        }
    }

    // MARK: - Reading

    func reload() {
        guard let folder else { return }
        let url = folder.appendingPathComponent(Self.fileName)
        if let data = try? Data(contentsOf: url) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let file = try? decoder.decode(CloudShareFile.self, from: data) {
                items = file.items.sorted { $0.addedAt > $1.addedAt }
            }
        } else {
            items = []
        }
        updateBadge()
        remind(force: false)
        NotificationCenter.default.post(name: .ezmeCloudShareChanged, object: nil)
    }

    private func write() {
        guard let folder else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(CloudShareFile(items: items)) {
            try? data.write(to: folder.appendingPathComponent(Self.fileName), options: .atomic)
        }
        updateBadge()
        NotificationCenter.default.post(name: .ezmeCloudShareChanged, object: nil)
        EzMeCloud.shared.syncNow()
    }

    func localURL(for item: CloudShareItem) -> URL? {
        folder?.appendingPathComponent(item.relativePath)
    }

    func isDownloaded(_ item: CloudShareItem) -> Bool {
        guard let url = localURL(for: item) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    func isSaved(_ item: CloudShareItem) -> Bool {
        UserDefaults.standard.bool(forKey: Self.savedKey(item.id))
    }

    /// Things that came from another device and are not saved on this Mac yet.
    var waiting: [CloudShareItem] {
        let me = Self.deviceName
        return items.filter { !isSaved($0) && $0.fromDevice != me && !UserDefaults.standard.bool(forKey: Self.dismissedKey($0.id)) }
    }

    static var deviceName: String { String((Host.current().localizedName ?? "Mac").prefix(120)) }

    // MARK: - Adding

    /// Copies a file into the cloud folder and lists it. Tags may be typed as "#motivation #woman" or "motivation, woman".
    @discardableResult
    func add(file source: URL, title: String, tagsText: String, shortcut: String, note: String, db: DB?) -> CloudShareItem? {
        guard let folder else { message = "Sign in to your KeyDo cloud account first."; return nil }
        guard EzMeCloud.shared.isSignedIn else { message = "Sign in to your KeyDo cloud account first, so the file can reach your other devices."; return nil }
        let fm = FileManager.default
        let size = ((try? fm.attributesOfItem(atPath: source.path))?[.size] as? NSNumber)?.int64Value ?? 0
        guard size <= 500 * 1024 * 1024 else { message = "That file is over 500 MB, the cloud limit."; return nil }
        var item = CloudShareItem(title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                                  fileName: Self.safeFileName(source.lastPathComponent),
                                  tags: Self.parseTags(tagsText),
                                  shortcut: shortcut.trimmingCharacters(in: .whitespacesAndNewlines),
                                  note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                                  fromDevice: Self.deviceName, size: size)
        if item.title.isEmpty { item.title = (item.fileName as NSString).deletingPathExtension }
        let target = folder.appendingPathComponent(item.relativePath)
        do {
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.removeItem(at: target)
            try fm.copyItem(at: source, to: target)
        } catch {
            message = "Could not copy the file: \(error.localizedDescription)"
            return nil
        }
        items.insert(item, at: 0)
        UserDefaults.standard.set(true, forKey: Self.savedKey(item.id))   // this Mac already has it
        write()
        if let db, !item.shortcut.isEmpty { keepAsShortcut(item, db: db) }
        message = "Added \"\(item.title)\". It uploads in a few seconds and your other devices will remind you to save it."
        return item
    }

    func remove(_ item: CloudShareItem) {
        guard let folder else { return }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("CloudShare/" + item.id))
        items.removeAll { $0.id == item.id }
        write()
    }

    func updateTags(_ item: CloudShareItem, tagsText: String) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].tags = Self.parseTags(tagsText)
        write()
    }

    func dismissReminder(_ item: CloudShareItem) {
        UserDefaults.standard.set(true, forKey: Self.dismissedKey(item.id))
        updateBadge()
        objectWillChange.send()
    }

    // MARK: - Saving on this Mac

    /// Copies the file to the Downloads folder (never overwrites: adds " 2", " 3"...), marks it saved and keeps the shortcut.
    @discardableResult
    func saveToDownloads(_ item: CloudShareItem, db: DB?) -> URL? {
        guard let source = localURL(for: item), FileManager.default.fileExists(atPath: source.path) else {
            message = "\"\(item.title)\" is still downloading from the cloud. Wait a moment and press Save again."
            return nil
        }
        guard let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first else { return nil }
        let target = Self.uniqueURL(downloads.appendingPathComponent(item.fileName))
        do { try FileManager.default.copyItem(at: source, to: target) } catch {
            message = "Could not save the file: \(error.localizedDescription)"
            return nil
        }
        finishSave(item, db: db)
        NSWorkspace.shared.activateFileViewerSelecting([target])
        message = "Saved to Downloads: \(target.lastPathComponent)"
        return target
    }

    /// Lets the person choose where to save.
    func saveAs(_ item: CloudShareItem, db: DB?) {
        guard let source = localURL(for: item), FileManager.default.fileExists(atPath: source.path) else {
            message = "\"\(item.title)\" is still downloading from the cloud. Wait a moment and press Save again."
            return
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = item.fileName
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let target = panel.url else { return }
        do {
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.copyItem(at: source, to: target)
        } catch {
            message = "Could not save the file: \(error.localizedDescription)"
            return
        }
        finishSave(item, db: db)
        message = "Saved to \(target.deletingLastPathComponent().lastPathComponent)."
    }

    private func finishSave(_ item: CloudShareItem, db: DB?) {
        UserDefaults.standard.set(true, forKey: Self.savedKey(item.id))
        if let db, !item.shortcut.isEmpty { keepAsShortcut(item, db: db) }
        updateBadge()
        objectWillChange.send()
    }

    /// Makes (or finds) the KeyDo shortcut for this item: typing `\Osho_Stri.audio` pastes the file anywhere.
    func keepAsShortcut(_ item: CloudShareItem, db: DB) {
        guard let source = localURL(for: item), FileManager.default.fileExists(atPath: source.path) else { return }
        let key = normalizedTrigger(item.shortcut)
        if db.clips.contains(where: { $0.key.caseInsensitiveCompare(key) == .orderedSame }) { return }
        let attachments = db.dir.appendingPathComponent("Attachments", isDirectory: true)
        let target = Self.uniqueURL(attachments.appendingPathComponent(item.fileName))
        do {
            try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: source, to: target)
        } catch { return }
        let group = "Cloud Share"
        var clip = Clip(key: key, name: item.title, text: "", group: group, files: [target.path], directMediaPaste: true)
        clip.tags = item.tags
        clip.keywords = item.tags.joined(separator: " ")
        db.clips.insert(clip, at: 0)
        if !db.collections.contains(group) { db.collections.append(group) }
    }

    // MARK: - Reminders

    private func updateBadge() {
        let count = waiting.count
        NSApp?.dockTile.badgeLabel = count > 0 ? String(count) : nil
    }

    /// Tells the person about files that are waiting. New ones are announced once; `force` repeats the reminder for the old ones.
    private func remind(force: Bool) {
        // New things are announced once. The half-hourly repeat is only for people who want it.
        if force, KDQuiet.on { return }
        let pending = waiting.filter { isDownloaded($0) || force || !announced.contains($0.id) }
        let fresh = force ? pending : pending.filter { !announced.contains($0.id) }
        guard !fresh.isEmpty else { return }
        for item in fresh { announced.insert(item.id) }
        let title = fresh.count == 1 ? "New in your KeyDo cloud: \(fresh[0].title)" : "\(fresh.count) new things in your KeyDo cloud"
        let tagLine = fresh.count == 1 && !fresh[0].tags.isEmpty ? fresh[0].tags.map { "#" + $0 }.joined(separator: " ") + ". " : ""
        let body = tagLine + "Open Cloud Share to save it on this Mac."
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            let request = UNNotificationRequest(identifier: "keydo.cloudshare." + UUID().uuidString, content: content, trigger: nil)
            center.add(request, withCompletionHandler: nil)
        }
    }

    // MARK: - Helpers

    static func parseTags(_ text: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        let separators = CharacterSet(charactersIn: "#, \n\t;")
        for part in text.components(separatedBy: separators) {
            let tag = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !tag.isEmpty, seen.insert(tag.lowercased()).inserted else { continue }
            result.append(tag)
        }
        return result
    }

    static func safeFileName(_ name: String) -> String {
        let cleaned = name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
        return cleaned.isEmpty ? "file" : String(cleaned.prefix(150))
    }

    static func uniqueURL(_ url: URL) -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return url }
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        var n = 2
        while true {
            let name = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
            let candidate = url.deletingLastPathComponent().appendingPathComponent(name)
            if !fm.fileExists(atPath: candidate.path) { return candidate }
            n += 1
        }
    }
}

// MARK: - Screen

struct CloudShareView: View {
    @ObservedObject var db: DB
    @ObservedObject private var share = EzMeCloudShare.shared
    @ObservedObject private var cloud = EzMeCloud.shared
    @State private var showAdd = false
    @State private var dropped: URL?
    @State private var filter = ""
    @State private var dropTargeted = false

    private var visible: [CloudShareItem] {
        let q = filter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: "#", with: "")
        guard !q.isEmpty else { return share.items }
        return share.items.filter {
            $0.title.lowercased().contains(q) || $0.shortcut.lowercased().contains(q) || $0.note.lowercased().contains(q)
                || $0.tags.contains { $0.lowercased().contains(q) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if !cloud.isSignedIn {
                Label("Sign in to your KeyDo cloud account (Setup) to share things between your devices.", systemImage: "icloud.slash")
                    .font(ZervaFonts.text(13)).foregroundStyle(Butter.cocoa)
            }
            if !share.waiting.isEmpty { waitingBanner }
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Butter.cocoa)
                TextField("Search by name, #tag or shortcut", text: $filter).textFieldStyle(.plain)
            }
            .padding(10).background(Butter.surface, in: RoundedRectangle(cornerRadius: 10))
            if visible.isEmpty { emptyState } else {
                VStack(spacing: 10) { ForEach(visible) { item in CloudShareRow(item: item, db: db) } }
            }
            if !share.message.isEmpty {
                Text(share.message).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.cocoa)
            }
        }
        .frame(maxWidth: 900, alignment: .leading)
        .onAppear { share.start(folder: db.dir) }
        .onDrop(of: [UTType.fileURL], isTargeted: $dropTargeted) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { DispatchQueue.main.async { dropped = url; showAdd = true } }
            }
            return true
        }
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Butter.coral, style: StrokeStyle(lineWidth: 2, dash: [8])).opacity(dropTargeted ? 1 : 0))
        .sheet(isPresented: $showAdd, onDismiss: { dropped = nil }) {
            CloudShareAddSheet(db: db, preset: dropped) { showAdd = false }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Put a file in your cloud once. Your other devices remind you to save it, with its #tags and shortcut.")
                    .font(ZervaFonts.text(13)).foregroundStyle(Butter.cocoa)
            }
            Spacer()
            Button { showAdd = true } label: { Label("Add a file", systemImage: "icloud.and.arrow.up") }
                .buttonStyle(.kdProminent).disabled(!cloud.isSignedIn)
        }
    }

    private var waitingBanner: some View {
        let count = share.waiting.count
        return HStack(spacing: 10) {
            Image(systemName: "bell.badge.fill").foregroundStyle(Butter.burnt)
            Text(count == 1 ? "1 file is waiting to be saved on this Mac." : "\(count) files are waiting to be saved on this Mac.")
                .font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa)
            Spacer()
            Button("Save all to Downloads") { for item in share.waiting { share.saveToDownloads(item, db: db) } }
                .buttonStyle(.kdProminent)
        }
        .padding(12).background(Butter.blush.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "icloud.and.arrow.up").font(.system(size: 34)).foregroundStyle(Butter.burnt)
            Text(share.items.isEmpty ? "Nothing shared yet. Drop a file here or press Add a file." : "No match.")
                .font(ZervaFonts.text(13)).foregroundStyle(Butter.cocoa)
        }
        .frame(maxWidth: .infinity).padding(40)
    }
}

private struct CloudShareRow: View {
    let item: CloudShareItem
    @ObservedObject var db: DB
    @ObservedObject private var share = EzMeCloudShare.shared
    @State private var editingTags = false
    @State private var tagText = ""

    var body: some View {
        let saved = share.isSaved(item)
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.symbol).font(.system(size: 22)).foregroundStyle(Butter.burnt).frame(width: 34)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.title).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa)
                if !item.tags.isEmpty {
                    Text(item.tags.map { "#" + $0 }.joined(separator: "  ")).font(ZervaFonts.text(12.5, .medium)).foregroundStyle(Butter.teal)
                }
                HStack(spacing: 10) {
                    if !item.shortcut.isEmpty {
                        Text(normalizedTrigger(item.shortcut)).font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(Butter.cocoa)
                    }
                    Text(ByteCountFormatter.string(fromByteCount: item.size, countStyle: .file) + (item.fromDevice.isEmpty ? "" : " · from " + item.fromDevice))
                        .font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
                }
                if !item.note.isEmpty { Text(item.note).font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa) }
                if editingTags {
                    HStack {
                        TextField("#tag #tag", text: $tagText).textFieldStyle(.kdField).frame(maxWidth: 280)
                        Button("Done") { share.updateTags(item, tagsText: tagText); editingTags = false }.buttonStyle(.kdBordered)
                    }
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                if saved {
                    Label("Saved on this Mac", systemImage: "checkmark.circle.fill").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.leaf)
                } else if !share.isDownloaded(item) {
                    Label("Downloading...", systemImage: "arrow.down.circle").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
                }
                HStack(spacing: 6) {
                    if saved {
                        Button("Save again") { share.saveToDownloads(item, db: db) }.buttonStyle(.kdBordered)
                    } else {
                        Button("Save to Downloads") { share.saveToDownloads(item, db: db) }.buttonStyle(.kdProminent)
                    }
                    Button("Save as...") { share.saveAs(item, db: db) }.buttonStyle(.kdBordered)
                }
                HStack(spacing: 6) {
                    Button("Tags") { tagText = item.tags.map { "#" + $0 }.joined(separator: " "); editingTags.toggle() }.buttonStyle(.kdBordered)
                    if !saved { Button("Remind me later") { share.dismissReminder(item) }.buttonStyle(.kdBordered) }
                    Button("Remove") { share.remove(item) }.buttonStyle(.kdBordered)
                }
            }
        }
        .padding(14)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(saved ? Color.clear : Butter.coral.opacity(0.7), lineWidth: 1.5))
    }
}

private struct CloudShareAddSheet: View {
    @ObservedObject var db: DB
    var preset: URL?
    var done: () -> Void
    @ObservedObject private var share = EzMeCloudShare.shared
    @State private var file: URL?
    @State private var title = ""
    @State private var tags = ""
    @State private var shortcut = ""
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add to Cloud Share").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
            HStack {
                Text(file?.lastPathComponent ?? "No file chosen").font(ZervaFonts.text(13)).foregroundStyle(Butter.cocoa).lineLimit(1)
                Spacer()
                Button("Choose file...") { choose() }.buttonStyle(.kdBordered)
            }
            field("Name", text: $title, prompt: "Shown in the list")
            field("Hashtags", text: $tags, prompt: "#motivation #woman #osho")
            field("Shortcut (optional)", text: $shortcut, prompt: "Osho_Stri.audio")
            field("Note (optional)", text: $note, prompt: "")
            Text("With a shortcut, every device that saves this file also gets the shortcut: type it anywhere to paste the file.")
                .font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa)
            if !share.message.isEmpty { Text(share.message).font(ZervaFonts.text(12)).foregroundStyle(Butter.burnt) }
            HStack {
                Spacer()
                Button("Cancel") { done() }.buttonStyle(.kdBordered)
                Button("Add to cloud") {
                    guard let file else { share.message = "Choose a file first."; return }
                    if share.add(file: file, title: title, tagsText: tags, shortcut: shortcut, note: note, db: db) != nil { done() }
                }
                .buttonStyle(.kdProminent).disabled(file == nil)
            }
        }
        .padding(22).frame(width: 520).background(Butter.butter)
        .onAppear { if let preset { file = preset; if title.isEmpty { title = (preset.lastPathComponent as NSString).deletingPathExtension } } }
    }

    private func field(_ label: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
            TextField(prompt, text: text).textFieldStyle(.kdField)
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            file = url
            if title.isEmpty { title = (url.lastPathComponent as NSString).deletingPathExtension }
        }
    }
}
