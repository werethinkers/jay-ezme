// EzMePreviewKit.swift
// One neat preview for Finder and Collections: a clean top bar (name, rename, counter, voice, Previous / Next, Close),
// a quiet voice status line and round Previous / Next buttons over the picture or video.
// Finder uses FinderPreviewSheet. Collections (LibraryMediaViewer) uses the same pieces so both look alike.

import SwiftUI
import AVKit
import AppKit
import QuickLookUI

// MARK: Shared pieces

/// Mic capsule: Voice off / Listening / Hearing you. Same look everywhere.
struct PreviewVoiceButton: View {
    @ObservedObject var voice = KeyDoVoice.shared
    let action: () -> Void
    var hint: String = "Turn voice on. Say: rename to …, save, next, previous, close"
    private var on: Bool { voice.phase != .off }
    private var hearing: Bool { on && !voice.partial.isEmpty }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                ZStack {
                    if on {
                        Circle().fill(Color.red.opacity(0.22)).frame(width: 10 + CGFloat(voice.level) * 14, height: 10 + CGFloat(voice.level) * 14)
                            .animation(.easeOut(duration: 0.1), value: voice.level)
                    }
                    Image(systemName: on ? "mic.fill" : "mic").font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(on ? Color.red : Butter.cocoa.opacity(0.7))
                }
                .frame(width: 22, height: 20)
                Text(!on ? "Voice" : (hearing ? "Hearing you…" : "Listening…")).font(ZervaFonts.text(12, .semibold))
                    .foregroundStyle(on ? Color.red : Butter.cocoa.opacity(0.8))
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 8).fill(on ? Color.red.opacity(0.08) : Butter.cocoa.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? Color.red.opacity(0.45) : Butter.cocoa.opacity(0.12), lineWidth: 0.5))
        }
        .buttonStyle(.kdPress)
        .help(on ? "Voice is on. Click to turn it off." : hint)
    }
}

/// Small bordered icon button for the top bar (Previous, Next, rename, info).
struct PreviewBarButton: View {
    let symbol: String
    let help: String
    var enabled: Bool = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Butter.cocoa.opacity(enabled ? 0.85 : 0.3))
                .frame(width: 28, height: 26)
                .background(RoundedRectangle(cornerRadius: 7).fill(Butter.cocoa.opacity(0.05)))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Butter.cocoa.opacity(0.12), lineWidth: 0.5))
        }
        .buttonStyle(.kdPress).disabled(!enabled).help(help)
    }
}

/// What the voice heard and what to say. One quiet line under the bar.
struct PreviewVoiceStrip: View {
    @ObservedObject var voice = KeyDoVoice.shared
    let heard: String
    var body: some View {
        let on = voice.phase != .off
        if on || !heard.isEmpty || !voice.errorMessage.isEmpty {
            HStack(spacing: 8) {
                if !voice.errorMessage.isEmpty {
                    Text(voice.errorMessage).foregroundStyle(Butter.burnt)
                } else if on && !voice.partial.isEmpty {
                    Text("Hearing: \u{201C}\(voice.partial)\u{201D}")
                } else if on {
                    Text("Say \u{201C}rename to …\u{201D}, then \u{201C}save\u{201D}. Also: next, previous, close.")
                }
                if !heard.isEmpty { Text(heard).fontWeight(.semibold).foregroundStyle(Butter.cocoa) }
                Spacer()
            }
            .font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(Butter.cocoa.opacity(0.03))
        }
    }
}

/// Round Previous / Next over the media.
struct PreviewSideButton: View {
    let symbol: String
    let enabled: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(KeyDoType.section).foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color.black.opacity(enabled ? 0.55 : 0.15)))
        }
        .buttonStyle(.kdPress).disabled(!enabled).help(symbol == "chevron.left" ? "Previous" : "Next")
        .opacity(enabled ? 1 : 0.5)
    }
}

/// Parses a spoken sentence for the commands both previews share.
enum PreviewVoiceCommand: Equatable {
    case rename(String, saveNow: Bool), save, cancel, next, previous, close, unknown

    static func parse(_ raw: String) -> PreviewVoiceCommand {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,!?")))
        let lower = text.lowercased()
        guard !lower.isEmpty else { return .unknown }
        let pattern = "^(?:please\\s+)?(?:re[\\s-]?name|name|call)(?:\\s+(?:this|it|the file))?(?:\\s+(?:to|too|2|as))?\\s+(.+)$"
        if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), match.numberOfRanges > 1,
           let range = Range(match.range(at: 1), in: text) {
            var name = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            var saveNow = false
            for tail in [" and save it", " and save", " then save", " and done", " and confirm", " save it", " save"] where name.lowercased().hasSuffix(tail) {
                name = String(name.dropLast(tail.count)).trimmingCharacters(in: .whitespaces); saveNow = true; break
            }
            name = name.trimmingCharacters(in: CharacterSet(charactersIn: ".,!? "))
            if !name.isEmpty { return .rename(name, saveNow: saveNow) }
        }
        if ["save", "save it", "save name", "save the name", "confirm", "done", "yes", "ok save", "okay save"].contains(lower) { return .save }
        if ["cancel", "cancel rename", "never mind", "nevermind"].contains(lower) { return .cancel }
        if ["next", "next one", "next file", "next video", "forward"].contains(lower) { return .next }
        if ["previous", "previous one", "previous file", "previous video", "back", "go back"].contains(lower) { return .previous }
        if ["close", "close preview", "exit", "stop"].contains(lower) { return .close }
        return .unknown
    }
}

// MARK: Finder preview

struct FinderPreviewRequest: Identifiable {
    let id = UUID()
    let urls: [URL]
    let start: Int
}

/// Quick Look style preview for Finder, with Previous / Next and voice rename. Opens on Space or the eye button.
struct FinderPreviewSheet: View {
    @State private var urls: [URL]
    @State private var index: Int
    let rename: (URL, String) -> URL?
    let onClose: () -> Void
    @ObservedObject private var voice = KeyDoVoice.shared
    @State private var heard = ""
    @State private var renaming = false
    @State private var newName = ""
    @State private var error = ""
    @FocusState private var nameFocused: Bool
    @State private var zoom: CGFloat = 1
    @State private var pinchBase: CGFloat = 1

    init(request: FinderPreviewRequest, rename: @escaping (URL, String) -> URL?, onClose: @escaping () -> Void) {
        _urls = State(initialValue: request.urls)
        _index = State(initialValue: min(max(0, request.start), max(0, request.urls.count - 1)))
        self.rename = rename
        self.onClose = onClose
    }

    private var current: URL? { urls.indices.contains(index) ? urls[index] : nil }
    private var hasPrevious: Bool { index > 0 }
    private var hasNext: Bool { index < urls.count - 1 }
    private func go(_ delta: Int) {
        let next = index + delta
        guard urls.indices.contains(next), !renaming else { return }
        index = next; heard = ""; error = ""; setZoom(1)
    }

    private func setZoom(_ value: CGFloat) {
        let clamped = min(max(value, 0.25), 5)
        zoom = clamped; pinchBase = clamped
    }

    private func startRename() {
        guard let url = current else { return }
        newName = url.deletingPathExtension().lastPathComponent
        error = ""; renaming = true; nameFocused = true
    }

    private func commit() {
        guard let url = current else { return }
        let base = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty, !base.contains("/"), !base.contains(":") else { error = "Use a name without / or :"; return }
        let ext = url.pathExtension
        let full = ext.isEmpty ? base : base + "." + ext
        if full == url.lastPathComponent { renaming = false; return }
        if let moved = rename(url, full) {
            urls[index] = moved; renaming = false; error = ""
            heard = "Renamed to \(moved.lastPathComponent)."
        } else {
            error = "Could not rename. That name may already exist."
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Rectangle().fill(Butter.cocoa.opacity(0.1)).frame(height: 0.5)
            PreviewVoiceStrip(heard: heard)
            ZStack {
                if let url = current {
                    GeometryReader { geo in
                        ScrollView([.horizontal, .vertical], showsIndicators: zoom > 1.01) {
                            FinderPreviewContent(url: url).id(index)
                                .frame(width: geo.size.width * zoom, height: geo.size.height * zoom)
                                .frame(minWidth: geo.size.width, minHeight: geo.size.height)
                        }
                    }
                    .simultaneousGesture(MagnificationGesture()
                        .onChanged { zoom = min(max(pinchBase * $0, 0.25), 5) }
                        .onEnded { _ in pinchBase = zoom })
                }
                else { Text("Nothing to show.").foregroundStyle(Butter.inkMuted) }
                HStack {
                    PreviewSideButton(symbol: "chevron.left", enabled: hasPrevious) { go(-1) }
                    Spacer()
                    PreviewSideButton(symbol: "chevron.right", enabled: hasNext) { go(1) }
                }
                .padding(.horizontal, 14)
                Button("") { go(-1) }.keyboardShortcut(.leftArrow, modifiers: []).opacity(0).frame(width: 0, height: 0)
                Button("") { go(1) }.keyboardShortcut(.rightArrow, modifiers: []).opacity(0).frame(width: 0, height: 0)
                Button("") { setZoom(zoom * 1.25) }.keyboardShortcut("=", modifiers: .command).opacity(0).frame(width: 0, height: 0)
                Button("") { setZoom(zoom / 1.25) }.keyboardShortcut("-", modifiers: .command).opacity(0).frame(width: 0, height: 0)
                Button("") { setZoom(1) }.keyboardShortcut("0", modifiers: .command).opacity(0).frame(width: 0, height: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.opacity(0.04))
        }
        .frame(minWidth: 480, maxWidth: .infinity, minHeight: 360, maxHeight: .infinity)
        .background(Butter.cream)
        .environment(\.colorScheme, .light)
        .onChange(of: voice.errorMessage) { _, message in if !message.isEmpty, voice.phase != .off { KeyDoVoice.shared.stop() } }
        .onAppear { registerVoice() }
        .onDisappear { KeyDoVoice.shared.screenVoice = nil; if voice.phase != .off { KeyDoVoice.shared.stop() } }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            PreviewBarButton(symbol: "chevron.left", help: "Previous", enabled: hasPrevious && !renaming) { go(-1) }
            PreviewBarButton(symbol: "chevron.right", help: "Next", enabled: hasNext && !renaming) { go(1) }
            Text(urls.isEmpty ? "" : "\(index + 1) of \(urls.count)").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).frame(minWidth: 52, alignment: .leading)
            if renaming, let url = current {
                TextField("File name", text: $newName).textFieldStyle(.roundedBorder).frame(maxWidth: 300).focused($nameFocused).onSubmit { commit() }
                if !url.pathExtension.isEmpty { Text("." + url.pathExtension).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted) }
                Button("Save") { commit() }.buttonStyle(.borderedProminent).controlSize(.small)
                Button("Cancel") { renaming = false; error = "" }.controlSize(.small)
            } else {
                Text(current?.lastPathComponent ?? "").font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1).truncationMode(.middle)
                PreviewBarButton(symbol: "pencil", help: "Rename this file", enabled: current != nil) { startRename() }
            }
            if !error.isEmpty { Text(error).font(ZervaFonts.text(12)).foregroundStyle(Color(red: 0.70, green: 0.12, blue: 0.10)).lineLimit(1) }
            Spacer(minLength: 8)
            PreviewBarButton(symbol: "minus.magnifyingglass", help: "Zoom out (\u{2318}\u{2212})", enabled: zoom > 0.26) { setZoom(zoom / 1.25) }
            Button("\(Int((zoom * 100).rounded()))%") { setZoom(1) }
                .buttonStyle(.kdPress).font(ZervaFonts.text(12, .medium)).foregroundStyle(Butter.cocoa)
                .frame(minWidth: 44).help("Back to 100% (\u{2318}0)")
            PreviewBarButton(symbol: "plus.magnifyingglass", help: "Zoom in (\u{2318}+)", enabled: zoom < 4.99) { setZoom(zoom * 1.25) }
            PreviewVoiceButton { toggleVoice() }
            Button("Close") { onClose() }.keyboardShortcut(.cancelAction).controlSize(.small)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
    }

    // MARK: Voice

    private func registerVoice() {
        KeyDoVoice.shared.screenVoice = KeyDoVoice.ScreenVoice(hint: "rename to \u{2026}, save, next, previous, close") { sentence in
            MainActor.assumeIsolated { handle(sentence) }
        }
    }

    private func toggleVoice() {
        if voice.phase != .off { KeyDoVoice.shared.stop() }
        else { registerVoice(); KeyDoVoice.shared.start(.app, yielding: false); heard = "" }
    }

    private func handle(_ sentence: String) -> Bool {
        switch PreviewVoiceCommand.parse(sentence) {
        case .rename(let name, let saveNow):
            newName = name; error = ""; renaming = true
            if saveNow { commit() } else { heard = "New name: \(name). Say \u{201C}save\u{201D} to rename the file." }
            return true
        case .save:
            if renaming { commit() } else { heard = "Nothing to save. Say \u{201C}rename to …\u{201D} first." }
            return true
        case .cancel: renaming = false; error = ""; heard = "Rename cancelled."; return true
        case .next: go(1); return true
        case .previous: go(-1); return true
        case .close: onClose(); return true
        case .unknown:
            heard = "Heard \u{201C}\(sentence)\u{201D}, but that is not a command here."
            return false
        }
    }
}

/// Opens the My Files preview in its own window: drag it by the title bar, resize from any edge or corner,
/// and it remembers its size and place next time.
@MainActor
final class FinderPreviewWindow: NSObject, NSWindowDelegate {
    static let shared = FinderPreviewWindow()
    private var window: NSWindow?
    private var onClosed: (() -> Void)?

    func show(_ request: FinderPreviewRequest, rename: @escaping (URL, String) -> URL?, onClosed: @escaping () -> Void) {
        self.onClosed = onClosed
        let root = FinderPreviewSheet(request: request, rename: rename, onClose: { [weak self] in self?.window?.close() })
        if let window {
            (window.contentViewController as? NSHostingController<FinderPreviewSheet>)?.rootView = root
            window.makeKeyAndOrderFront(nil)
            return
        }
        let controller = NSHostingController(rootView: root)
        controller.sizingOptions = []
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 700),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable],
                           backing: .buffered, defer: false)
        win.contentViewController = controller
        win.title = "Preview"
        win.appearance = NSAppearance(named: .aqua)
        win.minSize = NSSize(width: 480, height: 360)
        win.isReleasedWhenClosed = false
        win.isMovableByWindowBackground = true
        win.delegate = self
        win.setContentSize(NSSize(width: 980, height: 700))
        win.center()
        win.setFrameAutosaveName("KeyDoFilePreview")
        window = win
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        let done = onClosed
        onClosed = nil
        window?.contentViewController = nil
        window = nil
        done?()
    }
}

/// Video, picture or any other file, shown at full size.
private struct FinderPreviewContent: View {
    let url: URL
    @State private var player = AVPlayer()

    private var isVideo: Bool { ["mp4", "mov", "m4v", "avi", "mkv", "webm", "mpg", "mpeg", "3gp"].contains(url.pathExtension.lowercased()) }
    private var isAudio: Bool { ["mp3", "m4a", "wav", "aac", "aiff", "flac"].contains(url.pathExtension.lowercased()) }

    var body: some View {
        if isVideo || isAudio {
            VideoPlayer(player: player)
                .onAppear { player.replaceCurrentItem(with: AVPlayerItem(url: url)); player.play() }
                .onDisappear { player.pause() }
                // Renaming moves the file: point the player at the new name and carry on from the same moment, without restarting.
                .onChange(of: url.path) { _ in
                    // Take the moment and state from the old item first, then load the new file. A seek with zero tolerance on an item that
                    // has not loaded yet (or an invalid time from a file that never started) used to leave the player frozen after a rename.
                    let time = player.currentTime()
                    let wasPlaying = player.rate > 0
                    player.pause()
                    let item = AVPlayerItem(url: url)
                    player.replaceCurrentItem(with: item)
                    if time.isValid, time.isNumeric, time.seconds > 0.5 {
                        player.seek(to: time) { _ in if wasPlaying { player.play() } }
                    } else if wasPlaying || time.seconds.isNaN {
                        player.play()
                    }
                }
        } else {
            FinderQLView(url: url)
        }
    }
}

private struct FinderQLView: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> QLPreviewView {
        let view: QLPreviewView = QLPreviewView(frame: .zero, style: .normal)!
        view.previewItem = url as NSURL
        return view
    }
    func updateNSView(_ view: QLPreviewView, context: Context) {
        if (view.previewItem as? NSURL)?.path != url.path { view.previewItem = url as NSURL }
    }
}
