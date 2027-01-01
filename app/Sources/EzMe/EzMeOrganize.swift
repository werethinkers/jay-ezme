// EzMeOrganize.swift
// Say "Organize": a small popup, like the card popup, shows one picture or media shortcut at a time that still needs a proper
// name, a shortcut word or some context. Save moves to the next. The file can be renamed with it (only files KeyDo keeps itself).
import SwiftUI
import AppKit
import AVKit

@MainActor final class KDOrganizeTray: ObservableObject {
    static let shared = KDOrganizeTray()
    static let size = CGSize(width: 390, height: 560)
    private static let doneKey = "keydoOrganizeDone"
    private static let media: Set<String> = ["png", "jpg", "jpeg", "heic", "webp", "gif", "mp4", "mov", "m4v", "mp3", "m4a", "wav", "pdf"]
    private static let pictures: Set<String> = ["png", "jpg", "jpeg", "heic", "webp", "gif"]

    @Published private(set) var on = false
    @Published private(set) var queue: [UUID] = []
    @Published private(set) var position = 0
    @Published var name = ""
    @Published var word = ""
    @Published var context = ""
    @Published var renameFile = true
    @Published private(set) var note = ""
    @Published private(set) var preview: NSImage?
    /// Set when the file is a film or a sound: the popup plays it.
    @Published private(set) var playable: URL?
    @Published private(set) var fileLabel = ""

    private var read: () -> [Clip] = { [] }
    private var write: (Clip) -> Void = { _ in }
    private var root: URL?
    private var keys: Any?
    private var current: Clip?

    private lazy var window: PillWindow = {
        let made = PillWindow(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        made.contentView = KDStillView(NSHostingView(rootView: KDOrganizeView(tray: self)))
        return made
    }()

    /// Wired once by the main window: where the shortcuts are read from and saved to, and the folder KeyDo keeps its files in.
    func connect(read: @escaping () -> [Clip], write: @escaping (Clip) -> Void, root: URL) {
        self.read = read; self.write = write; self.root = root
    }

    private var done: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Self.doneKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: Self.doneKey) }
    }

    private static func looksAutomatic(_ name: String) -> Bool {
        let lower = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.isEmpty { return true }
        if lower.range(of: "^(img|image|screenshot|screen shot|photo|video|vid|pxl|dsc|whatsapp|untitled|new|media|file|scan|card)[ _\\-.0-9]", options: .regularExpression) != nil { return true }
        return lower.range(of: "^[0-9 _\\-.]+$", options: .regularExpression) != nil
    }

    private func mediaFiles(_ clip: Clip) -> [String] {
        clip.files.filter { Self.media.contains(URL(fileURLWithPath: $0).pathExtension.lowercased()) && FileManager.default.fileExists(atPath: $0) }
    }

    /// Shortcuts with a picture or other media that still lack a real name or any context.
    private func pending() -> [Clip] {
        let finished = done
        return read().filter { clip in
            guard !finished.contains(clip.id.uuidString), !mediaFiles(clip).isEmpty else { return false }
            let context = (clip.keywords ?? "").trimmingCharacters(in: .whitespacesAndNewlines) + clip.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return Self.looksAutomatic(clip.name) || context.isEmpty
        }
    }

    func show() {
        queue = pending().map(\.id)
        position = 0
        guard !queue.isEmpty else {
            PillCenter.shared.say("Nothing to organize. Every picture and media shortcut has a name and context.")
            return
        }
        load()
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let room = screen.visibleFrame
        window.setFrameOrigin(NSPoint(x: room.midX - Self.size.width / 2, y: room.minY + 44))
        window.ignoresMouseEvents = false
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil)
        withAnimation(.easeOut(duration: 0.16)) { on = true }
        if keys == nil {
            keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let used = MainActor.assumeIsolated { self?.key(event) ?? false }
                return used ? nil : event
            }
        }
    }

    private func key(_ event: NSEvent) -> Bool {
        guard on, window.isKeyWindow else { return false }
        switch event.keyCode {
        case 53: close(); return true
        case 36, 76: save(); return true
        default: return false
        }
    }

    var total: Int { queue.count }

    private func load() {
        note = ""
        guard queue.indices.contains(position), let clip = read().first(where: { $0.id == queue[position] }) else { finish(); return }
        current = clip
        name = Self.looksAutomatic(clip.name) ? "" : clip.name
        word = clip.key.trimmingCharacters(in: CharacterSet(charactersIn: "/\\"))
        context = clip.keywords ?? ""
        let files = mediaFiles(clip)
        fileLabel = files.first.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
        preview = nil
        playable = nil
        if let path = files.first, ["mp4", "mov", "m4v", "mp3", "m4a", "wav"].contains(URL(fileURLWithPath: path).pathExtension.lowercased()) { playable = URL(fileURLWithPath: path) }
        if let path = files.first, Self.pictures.contains(URL(fileURLWithPath: path).pathExtension.lowercased()) { preview = EzMeImageCache.load(contentsOfFile: path) }
    }

    private func finish() {
        close(back: false)
        PillCenter.shared.done("All organized")
    }

    func skip() {
        if let id = current?.id { var all = done; all.insert(id.uuidString); done = all }
        advance()
    }

    private func advance() {
        position += 1
        if position >= queue.count { finish() } else { load() }
    }

    func save() {
        guard var clip = current else { return }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { note = "Give it a name first."; return }
        let wanted = normalizedTrigger("/" + word.trimmingCharacters(in: CharacterSet(charactersIn: "/\\ ")))
        if wanted.count > 1, wanted.lowercased() != clip.key.lowercased(), read().contains(where: { $0.id != clip.id && $0.key.lowercased() == wanted.lowercased() }) {
            note = "\\\(word) is already a shortcut. Use another word."
            return
        }
        clip.name = title
        if wanted.count > 1 { clip.key = wanted }
        let about = context.trimmingCharacters(in: .whitespacesAndNewlines)
        clip.keywords = about.isEmpty ? nil : about
        if renameFile, let renamed = renamedFiles(clip, to: title) { clip.files = renamed }
        write(clip)
        var all = done; all.insert(clip.id.uuidString); done = all
        advance()
    }

    /// Gives the first media file the new name. Only files inside KeyDo's own folder are renamed; anything else stays where it is.
    private func renamedFiles(_ clip: Clip, to title: String) -> [String]? {
        guard let root, let first = mediaFiles(clip).first, first.hasPrefix(root.path) else { return nil }
        let url = URL(fileURLWithPath: first)
        let safe = title.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|")).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard !safe.isEmpty else { return nil }
        var target = url.deletingLastPathComponent().appendingPathComponent(safe).appendingPathExtension(url.pathExtension)
        if target.path == url.path { return nil }
        var number = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = url.deletingLastPathComponent().appendingPathComponent("\(safe) \(number)").appendingPathExtension(url.pathExtension)
            number += 1
        }
        guard (try? FileManager.default.moveItem(at: url, to: target)) != nil else { return nil }
        return clip.files.map { $0 == first ? target.path : $0 }
    }

    func close(back: Bool = true) {
        playable = nil
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
        window.ignoresMouseEvents = true
        window.orderOut(nil)
        on = false
    }
}

struct KDOrganizeView: View {
    @ObservedObject var tray: KDOrganizeTray

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Organize").font(ZervaFonts.text(17, .bold)).foregroundStyle(PillLook.cream)
                    Text("\(min(tray.position + 1, max(tray.total, 1))) of \(tray.total) waiting").font(ZervaFonts.text(12)).foregroundStyle(PillLook.cream.opacity(0.7))
                }
                Spacer()
                Button { tray.close() } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(PillLook.cream).frame(width: 34, height: 34).background(Color.white.opacity(0.10), in: Circle())
                }.buttonStyle(.plain).help("Close").accessibilityLabel("Close")
            }
            ZStack {
                Color.white.opacity(0.08)
                if let url = tray.playable { KDPlayer(url: url).id(url) }
                else if let image = tray.preview { Image(nsImage: image).resizable().scaledToFit() }
                else { Image(systemName: "film").font(.system(size: 34)).foregroundStyle(PillLook.cream.opacity(0.7)) }
            }
            .frame(height: 190).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(tray.fileLabel).font(ZervaFonts.text(11.5)).foregroundStyle(PillLook.cream.opacity(0.65)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            field("Name", "What is this?", $tray.name)
            HStack(spacing: 8) {
                Text("\\").font(ZervaFonts.text(15, .bold)).foregroundStyle(PillLook.cream.opacity(0.7))
                field("Shortcut word", "Shortcut word", $tray.word)
            }
            field("Context", "Who, where or what for (helps you find it later)", $tray.context)
            Toggle(isOn: $tray.renameFile) { Text("Rename the file to match").font(ZervaFonts.text(13, .medium)).foregroundStyle(PillLook.cream) }
                .toggleStyle(.switch).tint(PillLook.coral)
            if !tray.note.isEmpty { Text(tray.note).font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(PillLook.coral).frame(maxWidth: .infinity, alignment: .leading) }
            HStack(spacing: 8) {
                Button { tray.skip() } label: {
                    Text("Skip").font(ZervaFonts.text(14, .semibold)).foregroundStyle(PillLook.cream).frame(width: 90, height: 42)
                        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Button { tray.save() } label: {
                    HStack(spacing: 8) {
                        Text("Save and next").font(ZervaFonts.text(14.5, .bold))
                        Image(systemName: "return").font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(Butter.onCoral).frame(maxWidth: .infinity).frame(height: 42)
                    .background(PillLook.coral, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(PillLook.panel, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .scaleEffect(tray.on ? 1 : 0.97, anchor: .bottom).opacity(tray.on ? 1 : 0)
        .preferredColorScheme(.dark)
    }

    private func field(_ label: String, _ prompt: String, _ text: Binding<String>) -> some View {
        TextField(label, text: text, prompt: Text(prompt).foregroundColor(PillLook.cream.opacity(0.62))).textFieldStyle(.plain)
            .font(ZervaFonts.text(14, .medium)).foregroundStyle(PillLook.cream)
            .padding(.horizontal, 12).frame(height: 36).background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityLabel(label)
    }
}


/// Plays a film or sound in the popup, with the usual play, pause and scrub controls.
struct KDPlayer: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.player = AVPlayer(url: url)
        view.player?.play()
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) {}
    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) { view.player?.pause(); view.player = nil }
}
