// EzMeQuickPanel.swift
// Fn + Space in any app: one small panel, listening and shortcuts together.
//   - KeyDo's icon, what it hears, a "+" to set things up, and a close button.
//   - Tabs Data, Apps and Templates. A tap runs the same thing as saying or typing it.
//   - Every sentence is a fresh command: two seconds of quiet ends it, and the next words start a new one.
//   - "Reply" answers the text copied in the last twenty seconds, in a tone you say ("reply friendly").
// It never takes the keyboard from the app you are typing in.
import SwiftUI
import AppKit

extension Notification.Name {
    /// A phrase to run as if it had been spoken. The main window listens.
    static let keydoQuickRun = Notification.Name("KeyDoQuickRun")
    /// The Fn + Space panel opened: the slash popup closes so only one popup is on screen.
    static let keydoQuickPanelOpened = Notification.Name("KeyDoQuickPanelOpened")
}

/// When the clipboard last changed, so a reply never uses something copied long ago.
@MainActor enum ClipboardAge {
    private static var lastCount = NSPasteboard.general.changeCount
    private static var changedAt = Date.distantPast
    private static var timer: Timer?
    static let limit: TimeInterval = 20

    static func start() {
        guard timer == nil else { return }
        lastCount = NSPasteboard.general.changeCount
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { _ in
            Task { @MainActor in
                let count = NSPasteboard.general.changeCount
                if count != lastCount { lastCount = count; changedAt = Date() }
            }
        }
    }

    static var seconds: TimeInterval {
        // A copy made a moment ago counts at once, without waiting for the timer.
        let count = NSPasteboard.general.changeCount
        if count != lastCount { lastCount = count; changedAt = Date() }
        return Date().timeIntervalSince(changedAt)
    }

    static var label: String {
        let age = seconds
        if age > 3600 { return "" }
        return age < 60 ? "\(Int(age))s ago" : "\(Int(age / 60)) min ago"
    }
}

@MainActor final class QuickModel: ObservableObject {
    static let shared = QuickModel()
    @Published var tab = "Data"
    @Published var hint = ""
    @Published var showSetup = false
    @Published var working = false
    @Published var tone: String { didSet { UserDefaults.standard.set(tone, forKey: "keydoReplyTone") } }
    @Published var tick = 0
    private var ticker: Timer?

    init() { tone = UserDefaults.standard.string(forKey: "keydoReplyTone") ?? "friendly" }

    func startTicking() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in Task { @MainActor in QuickModel.shared.tick += 1 } }
    }

    func stopTicking() { ticker?.invalidate(); ticker = nil }
}

enum QuickReply {
    static let tones: [(key: String, name: String)] = [
        ("friendly", "Friendly"), ("personal", "Personal"), ("pro", "Professional"), ("strict", "Strict professional"),
        ("warm", "Warm"), ("short", "Short"), ("firm", "Firm"), ("polite", "Polite"), ("casual", "Casual"), ("formal", "Formal")
    ]

    /// The tone named in a spoken sentence, or the one used last.
    static func tone(in spoken: String, fallback: String) -> String {
        let low = spoken.lowercased()
        if low.contains("strict") { return "strict" }
        if low.contains("professional") { return "pro" }
        for tone in tones.map(\.key) where tone != "pro" && low.contains(tone) { return tone }
        for word in ["thanks", "sorry", "decline", "followup", "sales", "support"] where low.contains(word) { return word }
        return fallback
    }

    @MainActor static func run(tone key: String) {
        let model = QuickModel.shared
        guard let style = BusinessReply.style(for: "reply-" + key) else { model.hint = "I do not know that tone"; return }
        let source = (NSPasteboard.general.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty else { model.hint = "Copy the message first"; return }
        guard ClipboardAge.seconds <= ClipboardAge.limit else {
            model.hint = "Copied \(Int(ClipboardAge.seconds))s ago. Copy it again, then say reply"
            return
        }
        // Replies always use OpenAI's economical model (GPT-4.1 mini), whatever model is chosen elsewhere.
        let profile = CollectionAIModelProfile.starter
        guard let apiKey = KeyStore.load(account: profile.keyAccount), !apiKey.isEmpty else {
            model.hint = "Add your OpenAI key to write replies"
            return
        }
        model.working = true
        model.hint = "Writing a \(style.label.lowercased()) reply\u{2026}"
        CursorBubble.show("Writing a \(style.label.lowercased()) reply\u{2026}", working: true)
        Task { @MainActor in
            defer { model.working = false }
            do {
                let result = try await SharedAIClient.generate(profile: profile, key: apiKey, prompt: BusinessReply.prompt(context: String(source.prefix(12000)), style: style), maxTokens: 1200)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !result.isEmpty else { model.hint = "The reply came back empty"; CursorBubble.show("The reply came back empty", working: false, hideAfter: 3); return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(result, forType: .string)
                if await paste() {
                    model.hint = "Reply pasted \u{00B7} \(style.label)"
                    CursorBubble.show("Pasted \u{2713}", working: false, hideAfter: 1.6)
                } else {
                    model.hint = "Reply copied. Press \u{2318}V"
                    CursorBubble.show("Reply copied. Press \u{2318}V to paste", working: false, hideAfter: 5)
                }
            } catch {
                model.hint = "Reply failed"
                CursorBubble.show("Reply failed. Try again", working: false, hideAfter: 3)
            }
        }
    }

    /// Cmd+V into the app you are typing in. False when it could not be done (no permission, or KeyDo itself is in front).
    @MainActor private static func paste() async -> Bool {
        guard AXIsProcessTrusted() else { return false }
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Bundle.main.bundleIdentifier { return false }
        try? await Task.sleep(nanoseconds: 150_000_000)
        let source = CGEventSource(stateID: .combinedSessionState)
        let steps: [(CGKeyCode, Bool)] = [(55, true), (9, true), (9, false), (55, false)]
        for step in steps {
            let event = CGEvent(keyboardEventSource: source, virtualKey: step.0, keyDown: step.1)
            event?.flags = step.1 || step.0 == 9 ? .maskCommand : []
            event?.setIntegerValueField(.eventSourceUserData, value: KeyDoCompanion.marker)
            event?.post(tap: .cghidEventTap)
        }
        return true
    }
}

@MainActor final class KeyDoQuickPanel {
    static let shared = KeyDoQuickPanel()
    private var panel: NSPanel?
    private var savedSink: ((String) -> Void)?
    private var savedPause: Double = 0.9

    var isShowing: Bool { panel?.isVisible == true }

    func show() {
        if panel == nil {
            let host = NSHostingView(rootView: QuickPanelView(close: { [weak self] in self?.hide() }))
            host.frame = NSRect(x: 0, y: 0, width: 360, height: 270)
            let made = NSPanel(contentRect: host.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            made.contentView = host
            made.isOpaque = false
            made.backgroundColor = .clear
            made.hasShadow = true
            made.level = .floating
            made.hidesOnDeactivate = false
            made.isReleasedWhenClosed = false
            made.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            panel = made
        }
        guard let panel else { return }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let frame = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.maxY - panel.frame.height - 40))
        }
        let model = QuickModel.shared
        model.hint = ""
        model.showSetup = false
        model.startTicking()
        let voice = KeyDoVoice.shared
        if !isShowing { savedSink = voice.sentenceSink; savedPause = voice.sentencePause }
        voice.sentencePause = 2.0
        voice.sentenceSink = { text in Task { @MainActor in KeyDoQuickPanel.shared.heard(text) } }
        NotificationCenter.default.post(name: .keydoQuickPanelOpened, object: nil)
        panel.orderFrontRegardless()
    }

    func hide() {
        guard isShowing else { return }
        panel?.orderOut(nil)
        QuickModel.shared.stopTicking()
        let voice = KeyDoVoice.shared
        voice.sentenceSink = savedSink
        voice.sentencePause = savedPause
    }

    /// One finished sentence. Two quiet seconds end it, so each sentence is a new command.
    func heard(_ text: String) {
        let model = QuickModel.shared
        let low = text.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .,!?"))
        guard !low.isEmpty else { return }
        if low.contains("set it up") || low.hasPrefix("set up") || low == "setup" || low.hasPrefix("add new") {
            model.showSetup = true
            model.hint = "What would you like to add?"
            return
        }
        if low.hasPrefix("reply") || low.hasPrefix("write a reply") || low.hasPrefix("answer this") {
            let tone = QuickReply.tone(in: low, fallback: model.tone)
            model.tone = tone
            QuickReply.run(tone: tone)
            return
        }
        model.hint = text
        if low.hasPrefix("open") || low.hasPrefix("show") || low.hasPrefix("go to") { NSApp.activate(ignoringOtherApps: true) }
        NotificationCenter.default.post(name: .keydoQuickRun, object: nil, userInfo: ["phrase": text])
    }
}

struct QuickPanelView: View {
    var close: () -> Void
    @ObservedObject private var voice = KeyDoVoice.shared
    @ObservedObject private var model = QuickModel.shared

    private struct Item: Identifiable { let id = UUID(); let title: String; let symbol: String; let phrase: String; let say: String }

    private var listening: Bool { voice.phase == .listening && !voice.wakeOnly }

    private var items: [Item] {
        switch model.tab {
        case "Data":
            var list = [Item(title: "Connectors", symbol: "link", phrase: "open connectors", say: ""),
                        Item(title: "My Files", symbol: "folder.fill", phrase: "open my files", say: ""),
                        Item(title: "Clipboard", symbol: "doc.on.clipboard", phrase: "open clipboard", say: "")]
            for name in (UserDefaults.standard.stringArray(forKey: "ezmeShortcutCollections") ?? []).prefix(3) {
                list.append(Item(title: name, symbol: "tray.full.fill", phrase: "open " + name, say: ""))
            }
            return list
        case "Apps":
            let apps = AppStudioVoice.entries().reduce(into: [String: AppStudioVoice.Entry]()) { if $0[$1.app] == nil { $0[$1.app] = $1 } }
            let cardApps = Set(CardTemplateStore.load().map { CardTemplateStore.appName(for: $0) })
            return apps.values.filter { !cardApps.contains($0.app) }.sorted { $0.app < $1.app }.prefix(6)
                .map { Item(title: $0.app, symbol: "bolt.fill", phrase: "open " + $0.app, say: "") }
        default:
            return CardTemplateStore.load().prefix(6).map { card in
                let phrase = BuilderPhrases.phrases(for: CardTemplateStore.appName(for: card)).first ?? card.prefix
                return Item(title: card.name, symbol: "paintpalette.fill", phrase: "", say: phrase + " \u{2026}")
            }
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            if model.showSetup { setup } else { tabs; grid; clipboard }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(width: 360, height: 270)
        .background(Butter.butter, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Butter.honey, lineWidth: 1))
        .environment(\.colorScheme, .light)
        .onChange(of: voice.phase) { _, phase in
            if phase == .off { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if KeyDoVoice.shared.phase == .off { close() } } }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 26, height: 26)
            Circle().fill(listening ? Butter.coral : Butter.inkMuted.opacity(0.5)).frame(width: 9, height: 9)
            Text(voice.partial.isEmpty ? (model.hint.isEmpty ? (listening ? "Listening" : "Paused") : model.hint) : voice.partial)
                .font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
            Spacer(minLength: 4)
            Menu {
                Button("New shortcut") { open("open my shortcuts") }
                Button("New app") { open("open app builder") }
                Button("New design") { AppStudioWindow.show(); close() }
            } label: {
                Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(Butter.cocoa).frame(width: 26, height: 26).background(Butter.cream, in: Circle())
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 26).help("Set it up")
            Button(action: close) { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Butter.cocoa).frame(width: 26, height: 26).background(Butter.cream, in: Circle()) }
                .buttonStyle(.plain)
        }
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(["Data", "Apps", "Templates"], id: \.self) { name in
                Button { model.tab = name; model.hint = "" } label: {
                    Text(name).font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(model.tab == name ? Color(white: 0.1) : Butter.cocoa)
                        .frame(maxWidth: .infinity, minHeight: 28).background(model.tab == name ? Butter.coral : Color.clear, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3).background(Butter.cream, in: Capsule()).overlay(Capsule().stroke(Butter.honey, lineWidth: 1))
    }

    @ViewBuilder private var grid: some View {
        let list = items
        if list.isEmpty {
            Text("Nothing here yet. Say \u{201C}set it up\u{201D}").font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).frame(maxWidth: .infinity, minHeight: 90)
        } else {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(list) { item in chip(item) }
            }
        }
    }

    private var setup: some View {
        VStack(spacing: 8) {
            setupButton("New shortcut", "text.badge.plus") { open("open my shortcuts") }
            setupButton("New app", "bolt.badge.plus") { open("open app builder") }
            setupButton("New design", "paintpalette") { AppStudioWindow.show(); close() }
            Button("Back") { model.showSetup = false; model.hint = "" }.buttonStyle(.plain).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.inkMuted)
        }
    }

    private func setupButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, minHeight: 40).background(Butter.coralInk, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var clipboard: some View {
        let _ = model.tick
        let has = !((NSPasteboard.general.string(forType: .string) ?? "").isEmpty)
        let fresh = ClipboardAge.seconds <= ClipboardAge.limit
        return HStack(spacing: 8) {
            Image(systemName: "doc.on.clipboard").font(.system(size: 11, weight: .semibold)).foregroundStyle(fresh ? Butter.coralInk : Butter.inkMuted)
            Text(has ? "Copied \(ClipboardAge.label)" : "Clipboard empty").font(ZervaFonts.text(12, .semibold)).foregroundStyle(fresh ? Butter.cocoa : Butter.inkMuted)
            Spacer(minLength: 0)
            Menu {
                ForEach(QuickReply.tones, id: \.key) { tone in Button(tone.name) { model.tone = tone.key; QuickReply.run(tone: tone.key) } }
            } label: {
                Text("Reply \u{00B7} \(QuickReply.tones.first { $0.key == model.tone }?.name ?? "Friendly")").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Color(white: 0.1))
                    .padding(.horizontal, 10).frame(height: 26).background(fresh && has ? Butter.coral : Butter.coral.opacity(0.35), in: Capsule())
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }
        .padding(.horizontal, 4)
    }

    private func open(_ phrase: String) {
        NSApp.activate(ignoringOtherApps: true)
        NotificationCenter.default.post(name: .keydoQuickRun, object: nil, userInfo: ["phrase": phrase])
        close()
    }

    private func chip(_ item: Item) -> some View {
        Button {
            if item.phrase.isEmpty { model.hint = "Say: " + item.say } else { open(item.phrase) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: item.symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(Butter.coralInk).frame(width: 24, height: 24)
                    .background(Butter.coral.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(item.title).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(height: 36)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Butter.honey, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// App Studio in its own window, so it opens from any app.
@MainActor enum AppStudioWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let made = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            made.title = "App Studio"
            made.isReleasedWhenClosed = false
            made.contentView = NSHostingView(rootView: AppStudioView(onClose: { window?.close() }))
            made.center()
            window = made
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

/// Sits invisibly in the main window and runs phrases sent from the quick panel.
struct QuickRunListener: View {
    var hidePopup: () -> Void = {}
    var run: (String) -> Void
    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .onReceive(NotificationCenter.default.publisher(for: .keydoQuickPanelOpened)) { _ in hidePopup() }
            .onReceive(NotificationCenter.default.publisher(for: .keydoQuickRun)) { note in
                if let phrase = note.userInfo?["phrase"] as? String { run(phrase) }
            }
    }
}

/// A small note that appears right at the text cursor, so you see KeyDo working and where the text will go.
@MainActor enum CursorBubble {
    private static var panel: NSPanel?
    private static let model = BubbleModel()
    private static var hideTask: DispatchWorkItem?

    final class BubbleModel: ObservableObject {
        @Published var text = ""
        @Published var working = true
    }

    static func show(_ text: String, working: Bool, hideAfter: Double? = nil) {
        model.text = text
        model.working = working
        if panel == nil {
            let host = NSHostingView(rootView: BubbleView(model: model))
            let made = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 40), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            made.contentView = host
            made.isOpaque = false
            made.backgroundColor = .clear
            made.hasShadow = true
            made.level = .statusBar
            made.ignoresMouseEvents = true
            made.hidesOnDeactivate = false
            made.isReleasedWhenClosed = false
            made.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            panel = made
        }
        guard let panel else { return }
        let fitted = NSHostingView(rootView: BubbleView(model: model)).fittingSize
        panel.setContentSize(NSSize(width: max(140, fitted.width), height: 40))
        if !panel.isVisible || hideAfter == nil { position(panel) }
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        hideTask?.cancel()
        if let hideAfter {
            let task = DispatchWorkItem {
                NSAnimationContext.runAnimationGroup({ context in context.duration = 0.25; panel.animator().alphaValue = 0 }, completionHandler: { panel.orderOut(nil) })
            }
            hideTask = task
            DispatchQueue.main.asyncAfter(deadline: .now() + hideAfter, execute: task)
        }
    }

    private static func position(_ panel: NSPanel) {
        let point = caretPoint() ?? NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
        var origin = NSPoint(x: point.x - 8, y: point.y - panel.frame.height - 8)
        if let visible = screen?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - panel.frame.width - 8)
            origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - panel.frame.height - 8)
        }
        panel.setFrameOrigin(origin)
    }

    /// Where the text cursor is, in screen coordinates (bottom left origin), or nil when the app does not say.
    private static func caretPoint() -> NSPoint? {
        guard AXIsProcessTrusted() else { return nil }
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success, let focused else { return nil }
        let element = focused as! AXUIElement
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        var range: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &range) == .success, let range {
            var bounds: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, range, &bounds) == .success, let bounds {
                var rect = CGRect.zero
                if AXValueGetValue(bounds as! AXValue, .cgRect, &rect), rect.height > 0, rect.origin.x.isFinite {
                    return NSPoint(x: rect.minX, y: primaryHeight - rect.maxY)
                }
            }
        }
        var position: CFTypeRef?
        var size: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position) == .success,
           AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success, let position, let size {
            var origin = CGPoint.zero
            var box = CGSize.zero
            if AXValueGetValue(position as! AXValue, .cgPoint, &origin), AXValueGetValue(size as! AXValue, .cgSize, &box) {
                return NSPoint(x: origin.x + 12, y: primaryHeight - (origin.y + min(box.height, 60)))
            }
        }
        return nil
    }

    struct BubbleView: View {
        @ObservedObject var model: BubbleModel
        var body: some View {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 20, height: 20)
                if model.working { ProgressView().controlSize(.small) }
                Text(model.text).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
            }
            .padding(.horizontal, 12).frame(height: 34)
            .background(Butter.cream, in: Capsule())
            .overlay(Capsule().stroke(Butter.coral, lineWidth: 1.5))
            .environment(\.colorScheme, .light)
            .fixedSize()
        }
    }
}
