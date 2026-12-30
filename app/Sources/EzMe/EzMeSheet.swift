// EzMeSheet.swift
// One small window for everything the assistant brings: words, a picture or a film, with the next steps under it.
// It opens only as the answer to something that was asked. Escape closes it. The key tap is not involved.
import SwiftUI
import AppKit
import AVKit

struct KDSheetButton: Identifiable {
    let id = UUID()
    var title: String
    var main = false
    /// The window stays open after the press.
    var stays = false
    var run: () -> Void
}

struct KDSheetLine: Identifiable {
    let id = UUID()
    var lead = ""
    var title: String
    var line = ""
    var action: (title: String, run: () -> Void)?
}

@MainActor final class KDSheet: ObservableObject {
    static let shared = KDSheet()
    @Published private(set) var title = ""
    @Published private(set) var text = ""
    @Published private(set) var lines: [KDSheetLine] = []
    @Published private(set) var image: NSImage?
    @Published private(set) var film: AVPlayer?
    @Published private(set) var buttons: [KDSheetButton] = []
    @Published private(set) var question = ""
    @Published var answer = ""
    @Published private(set) var on = false
    private var answered: ((String) -> Void)?
    private var keys: Any?

    private lazy var window: PillWindow = {
        let made = PillWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 480), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        made.contentView = KDStillView(NSHostingView(rootView: KDSheetView(sheet: self)))
        return made
    }()
    var view: NSView? { window.contentView }

    /// Lines that came later, for the window that is still open.
    func add(_ more: [KDSheetLine], to title: String) {
        guard on, self.title == title else { return }
        withAnimation(.easeOut(duration: 0.16)) { lines += more }
        guard let room = window.screen?.visibleFrame else { return }
        var frame = window.frame
        let tall = min(frame.height + CGFloat(more.count) * 62, min(700, room.height - 40))
        frame.origin.y = max(room.minY + 20, frame.origin.y - (tall - frame.height) / 2)
        frame.size.height = tall
        window.setFrame(frame, display: true, animate: false)
    }

    func show(_ title: String, text: String = "", lines: [KDSheetLine] = [], image: NSImage? = nil, film: URL? = nil, ask question: String = "", answered: ((String) -> Void)? = nil, buttons: [KDSheetButton] = []) {
        self.title = title
        self.text = text
        self.lines = lines
        self.image = image
        self.film?.pause()
        self.film = film.map { AVPlayer(url: $0) }
        self.question = question
        self.answered = answered
        self.answer = ""
        self.buttons = buttons
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let room = screen.visibleFrame
        // Everything fits without scrolling when the screen allows it: what is approved has to be seen whole.
        let rows = text.components(separatedBy: "\n").reduce(0) { $0 + max(1, Int((Double($1.count) / 56).rounded(.up))) }
        let around: CGFloat = 112 + (buttons.isEmpty ? 0 : 52) + (question.isEmpty ? 0 : 80)
        let wanted: CGFloat
        if film != nil { wanted = 600 } else if let image, image.size.width > 0 { wanted = min(660, around + 30 + 468 * image.size.height / image.size.width + (text.isEmpty ? 0 : min(96, CGFloat(rows) * 20 + 14))) } else { wanted = min(700, around + 24 + CGFloat(rows) * 22 + CGFloat(lines.count) * 62) }
        let size = CGSize(width: 540, height: min(max(230, wanted), room.height - 40))
        window.setFrame(NSRect(x: room.midX - size.width / 2, y: room.minY + (room.height - size.height) * 0.42, width: size.width, height: size.height), display: true)
        window.ignoresMouseEvents = false
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil)
        withAnimation(.easeOut(duration: 0.16)) { on = true }
        self.film?.play()
        if keys == nil {
            keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard event.keyCode == 53 else { return event }
                let mine = MainActor.assumeIsolated { () -> Bool in guard let self, self.on, self.window.isKeyWindow else { return false }; self.close(); return true }
                return mine ? nil : event
            }
        }
    }

    func close() {
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
        KDVoiceOut.shared.stop()
        KDAssistant.shared.closed()
        film?.pause()
        film = nil
        window.ignoresMouseEvents = true
        window.orderOut(nil)
        on = false
    }

    func press(_ button: KDSheetButton) { if !button.stays { close() }; button.run() }
    func send() {
        let words = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        answered?(words)
        question = ""
        answer = ""
    }

    /// Reads words aloud. A second press stops it.
    func say(_ words: String) {
        if KDVoiceOut.shared.speaking { KDVoiceOut.shared.stop(); return }
        Task { await KDVoiceOut.shared.say(words) }
    }
}

struct KDSheetView: View {
    @ObservedObject var sheet: KDSheet

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text(sheet.title).font(ZervaFonts.text(21, .bold)).tracking(-0.5).foregroundStyle(PillLook.cream).lineLimit(2)
                Spacer(minLength: 8)
                Button { sheet.close() } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(PillLook.cream).frame(width: 32, height: 32).background(Color.white.opacity(0.10), in: Circle()).contentShape(Circle()) }
                    .buttonStyle(.plain).help("Close").accessibilityLabel("Close")
            }
            if let image = sheet.image {
                Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).accessibilityLabel(sheet.title)
                if !sheet.text.isEmpty { Text(sheet.text).font(ZervaFonts.text(14)).foregroundStyle(PillLook.cream).lineLimit(5).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
            } else if let film = sheet.film {
                VideoPlayer(player: film).frame(maxWidth: .infinity, maxHeight: .infinity).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if !sheet.text.isEmpty { Text(sheet.text).font(ZervaFonts.text(15)).lineSpacing(3).foregroundStyle(PillLook.cream).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                        ForEach(sheet.lines) { line in row(line) }
                    }
                }
                .scrollIndicators(.never)
            }
            if !sheet.question.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    Text(sheet.question).font(ZervaFonts.text(14, .semibold)).foregroundStyle(PillLook.cream)
                    TextField("Your answer", text: $sheet.answer, prompt: Text("Type it and press Return").foregroundColor(PillLook.cream.opacity(0.62))).textFieldStyle(.plain).font(ZervaFonts.text(14.5, .medium)).foregroundStyle(PillLook.cream)
                        .padding(.horizontal, 12).frame(height: 36).background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous)).onSubmit { sheet.send() }
                }
            }
            if !sheet.buttons.isEmpty {
                HStack(spacing: 8) {
                    ForEach(sheet.buttons) { button in
                        Button { sheet.press(button) } label: {
                            Text(button.title).font(ZervaFonts.text(14, .bold)).lineLimit(1).foregroundStyle(button.main ? Butter.onCoral : PillLook.cream).padding(.horizontal, 15).frame(height: 38)
                                .background(button.main ? PillLook.coral : Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(20)
        .background(PillLook.panel, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scaleEffect(sheet.on ? 1 : 0.97).opacity(sheet.on ? 1 : 0)
        .preferredColorScheme(.dark)
    }

    private func row(_ line: KDSheetLine) -> some View {
        HStack(alignment: .center, spacing: 12) {
            if !line.lead.isEmpty { Text(line.lead).font(ZervaFonts.text(13.5, .bold)).foregroundStyle(PillLook.coral).monospacedDigit().frame(width: 62, alignment: .leading) }
            VStack(alignment: .leading, spacing: 2) {
                Text(line.title).font(ZervaFonts.text(15, .semibold)).foregroundStyle(PillLook.cream).lineLimit(2)
                if !line.line.isEmpty { Text(line.line).font(ZervaFonts.text(13)).foregroundStyle(PillLook.cream.opacity(0.76)).lineLimit(2) }
            }
            Spacer(minLength: 6)
            if let action = line.action {
                Button(action.title) { action.run() }.buttonStyle(.plain).font(ZervaFonts.text(13, .bold)).foregroundStyle(PillLook.cream).padding(.horizontal, 12).frame(height: 30).background(Color.white.opacity(0.12), in: Capsule())
            }
        }
        .padding(.vertical, 5)
    }
}
