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

/// A panel that never takes over the app you are in, but can take typing when you set something up.
final class QuickKeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor final class KeyDoQuickPanel {
    static let shared = KeyDoQuickPanel()
    private var panel: NSPanel?
    private var savedSink: ((String) -> Void)?
    private var savedPause: Double = 0.9

    var isShowing: Bool { panel?.isVisible == true }

    /// Lets the set-up fields take typing without switching to KeyDo.
    func takeKeys() { panel?.makeKey() }

    func show() {
        if panel == nil {
            let host = NSHostingView(rootView: QuickPanelView(close: { [weak self] in self?.hide() }))
            host.frame = NSRect(x: 0, y: 0, width: 360, height: 226)
            let made = QuickKeyPanel(contentRect: host.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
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
        if low.contains("marketplace") || low.hasSuffix("market") || low.hasPrefix("open market") {
            MarketsWindow.show(tab: low.contains("template") ? "Templates" : (low.contains("app") ? "Apps" : "Connectors"))
            hide()
            return
        }
        if low.hasPrefix("create shortcut") || low.hasPrefix("save shortcut") || low.hasPrefix("new shortcut") || low.hasPrefix("save this as") {
            var rest = low
            for lead in ["create shortcut", "save shortcut", "new shortcut", "save this as"] where rest.hasPrefix(lead) { rest = String(rest.dropFirst(lead.count)) }
            for filler in [" called ", " named ", " as "] where rest.hasPrefix(filler) { rest = String(rest.dropFirst(filler.count)) }
            model.hint = QuickSetup.saveShortcut(name: rest.trimmingCharacters(in: .whitespaces))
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
    @State private var name = ""
    @State private var word = ""
    @State private var design = ""

    private struct Item: Identifiable { let id = UUID(); let title: String; let symbol: String; let phrase: String; let say: String }

    private var listening: Bool { voice.phase == .listening && !voice.wakeOnly }

    private var items: [Item] {
        switch model.tab {
        case "Data":
            var list = MarketStore.shared.bouquets.map { Item(title: $0.group, symbol: "storefront.fill", phrase: "open " + $0.group, say: "") }
            list.append(Item(title: "My shortcuts", symbol: "text.badge.star", phrase: "open my shortcuts", say: ""))
            list.append(Item(title: "Marketplace", symbol: "link", phrase: "market:Connectors", say: ""))
            return list
        case "Apps":
            let cards = CardTemplateStore.load().map { Item(title: $0.name, symbol: "bolt.fill", phrase: "", say: "\\" + $0.prefix + "-Name") }
            let cardApps = Set(CardTemplateStore.load().map { CardTemplateStore.appName(for: $0) })
            let others = AppStudioVoice.entries().reduce(into: [String: AppStudioVoice.Entry]()) { if $0[$1.app] == nil { $0[$1.app] = $1 } }
                .values.filter { !cardApps.contains($0.app) }.sorted { $0.app < $1.app }
                .map { Item(title: $0.app, symbol: "bolt.fill", phrase: "open " + $0.app, say: "") }
            return cards + others + [Item(title: "Marketplace", symbol: "link", phrase: "market:Apps", say: "")]
        default:
            return CardTemplateStore.load().map { Item(title: $0.name, symbol: "paintpalette.fill", phrase: "market:Templates", say: "") } + [Item(title: "Marketplace", symbol: "link", phrase: "market:Templates", say: "")]
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            header
            if model.showSetup { setup } else { tabs; grid; clipboard }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(width: 360, height: 226)
        .background(Butter.butter, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Butter.honey, lineWidth: 1))
        .environment(\.colorScheme, .light)
        .onChange(of: voice.phase) { _, phase in
            if phase == .off { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if KeyDoVoice.shared.phase == .off { close() } } }
        }
        .onChange(of: model.showSetup) { _, on in if on { name = ""; word = ""; design = CardTemplateStore.load().first?.id ?? ""; DispatchQueue.main.async { KeyDoQuickPanel.shared.takeKeys() } } }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 24, height: 24)
            Circle().fill(listening ? Butter.coral : Butter.inkMuted.opacity(0.5)).frame(width: 9, height: 9)
            Text(voice.partial.isEmpty ? (model.hint.isEmpty ? (listening ? "Listening" : "Paused") : model.hint) : voice.partial)
                .font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
            Spacer(minLength: 4)
            Button { model.showSetup.toggle(); model.hint = model.showSetup ? "Set up \(model.tab.lowercased())" : "" } label: {
                Image(systemName: model.showSetup ? "chevron.left" : "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(Butter.cocoa).frame(width: 24, height: 24).background(Butter.cream, in: Circle())
            }
            .buttonStyle(.plain).help("Set it up")
            Button(action: close) { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Butter.cocoa).frame(width: 24, height: 24).background(Butter.cream, in: Circle()) }
                .buttonStyle(.plain)
        }
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(["Data", "Apps", "Templates"], id: \.self) { tab in
                Button { model.tab = tab; model.hint = "" } label: {
                    Text(tab).font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(model.tab == tab ? Color(white: 0.1) : Butter.cocoa)
                        .frame(maxWidth: .infinity, minHeight: 26).background(model.tab == tab ? Butter.coral : Color.clear, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3).background(Butter.cream, in: Capsule()).overlay(Capsule().stroke(Butter.honey, lineWidth: 1))
    }

    /// Two rows show at once; the rest scroll.
    private var grid: some View {
        ScrollView(.vertical, showsIndicators: true) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                newChip
                ForEach(items) { item in chip(item) }
            }
            .padding(.vertical, 1)
        }
        .frame(height: 82)
    }

    private var newChip: some View {
        Button { model.showSetup = true; model.hint = "Set up \(model.tab.lowercased())" } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(white: 0.1)).frame(width: 24, height: 24)
                    .background(Butter.coral, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(model.tab == "Data" ? "New connector" : (model.tab == "Apps" ? "New app" : "New template")).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(height: 36)
            .background(Butter.cream, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Butter.coral, style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])))
        }
        .buttonStyle(.plain)
    }

    private func field(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text).textFieldStyle(.plain).font(ZervaFonts.text(13)).foregroundStyle(Butter.cocoa)
            .padding(.horizontal, 10).frame(height: 32)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.honey, lineWidth: 1))
    }

    @ViewBuilder private var setup: some View {
        switch model.tab {
        case "Data":
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard").font(.system(size: 11, weight: .semibold)).foregroundStyle(Butter.coralInk)
                    Text("Copy a text, image or file, then save it").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                    Spacer(minLength: 0)
                }
                Text(QuickSetup.clipboardSummary()).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                field("Name (optional)", text: $name)
                setupButton("Save as shortcut and voice command", "text.badge.plus") {
                    model.hint = QuickSetup.saveShortcut(name: name); model.showSetup = false
                }
                Button("Or get a connector: contacts, Gmail, Zoho, Drive") { MarketsWindow.show(tab: "Connectors"); close() }
                    .buttonStyle(.plain).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.coralInk)
            }
        case "Apps":
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Picker("", selection: $design) {
                        ForEach(CardTemplateStore.load()) { Text($0.name).tag($0.id) }
                    }
                    .labelsHidden().frame(maxWidth: .infinity)
                    field("Command, e.g. vcard", text: $word)
                }
                Text("Uses a design you already have. Then type \\vcard-Arinjay").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).frame(maxWidth: .infinity, alignment: .leading)
                setupButton("Create app", "bolt.badge.plus") {
                    model.hint = QuickSetup.makeApp(design: design, word: word); model.showSetup = false
                }
                Button("Or open the app marketplace") { MarketsWindow.show(tab: "Apps"); close() }
                    .buttonStyle(.plain).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.coralInk)
            }
        default:
            VStack(spacing: 8) {
                Text("A template is a card design. Make one, then every app can use it.").font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa).frame(maxWidth: .infinity, alignment: .leading)
                setupButton("New design", "paintpalette") { AppStudioWindow.show(); close() }
                Button("Or open the template marketplace") { MarketsWindow.show(tab: "Templates"); close() }
                    .buttonStyle(.plain).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.coralInk)
            }
        }
    }

    private func setupButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, minHeight: 36).background(Butter.coralInk, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
            if item.phrase.hasPrefix("market:") { MarketsWindow.show(tab: String(item.phrase.dropFirst(7))); close() } else if item.phrase.isEmpty { model.hint = "Say or type: " + item.say } else { open(item.phrase) }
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
