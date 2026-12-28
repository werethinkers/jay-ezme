// Quick card picker: change a card's design right where you typed it.
//
// Type a card command in any app (hbd-Emma in WhatsApp, thanks-Lucas in Mail) and KeyDo makes the card as before. Instead of
// pasting it straight away, a small panel opens at the top of the screen, like the Mac's notch: the card itself, its four
// looks, the font, the picture and the message, all changeable on the spot. Return pastes the card, Esc closes the panel.
// Before this, changing a card meant opening KeyDo, going to WishStudio, Card designs, and typing the command again.
//
// "Paste right away next time" turns the panel off; Card designs in WishStudio turns it back on.
//
// Keyboard safety: the panel is a non-activating panel that takes typing only while it is showing, like any window. It does not
// use the key tap or any mode that swallows keys, and it closes itself after 90 quiet seconds.
import SwiftUI
import AppKit

struct CardPickRequest {
    let kind: CelebrationCard.Kind
    let name: String
    let photo: String?
    let design: Int
    let format: String
    /// The card already made with the saved design. The chosen design is written over it, so the shortcut KeyDo saved stays right.
    let file: URL
}

enum CardQuickPickSettings {
    static let skipKey = "keydoCardQuickPickSkip"
    static var enabled: Bool {
        get { !UserDefaults.standard.bool(forKey: skipKey) }
        set { UserDefaults.standard.set(!newValue, forKey: skipKey) }
    }
}

@MainActor final class CardPickModel: ObservableObject {
    let request: CardPickRequest
    let sender: String
    let saved: CardTemplate
    @Published var design: Int { didSet { refresh() } }
    @Published var template: CardTemplate { didSet { if oldValue != template { refresh() } } }
    @Published var preview: NSImage?
    @Published var looks: [Int: NSImage] = [:]
    @Published var keepForEveryCard = false
    @Published var pasteRightAway = false
    @Published var working = false
    private var renderTask: Task<Void, Never>?

    init(_ request: CardPickRequest) {
        self.request = request
        sender = CelebrationCard.senderFirstName()
        let current = CardTemplateStore.current(request.kind.id)
        saved = current
        template = current
        design = (1...CelebrationCard.designs.count).contains(request.design) ? request.design : 1
        preview = NSImage(contentsOf: request.file)
        renderLooks()
    }

    var lookCount: Int { CelebrationCard.designs.count }

    func step(_ delta: Int) {
        let next = design + delta
        design = next < 1 ? lookCount : (next > lookCount ? 1 : next)
    }

    private func refresh() {
        renderTask?.cancel()
        let kind = request.kind, name = request.name, photo = request.photo, from = sender, look = design, card = template
        renderTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 60_000_000)
            if Task.isCancelled { return }
            let data = await Task.detached(priority: .userInitiated) {
                CelebrationCard.pngData(kind: kind, name: name, sender: from, photo: photo, design: look, override: card)
            }.value
            if Task.isCancelled { return }
            if let data, let image = NSImage(data: data) { self?.preview = image }
        }
    }

    /// Small pictures of the four looks, drawn once with the person's name.
    private func renderLooks() {
        let kind = request.kind, name = request.name, photo = request.photo, from = sender, card = template, count = lookCount
        Task { [weak self] in
            for look in 1...count {
                let data = await Task.detached(priority: .utility) {
                    CelebrationCard.pngData(kind: kind, name: name, sender: from, photo: photo, design: look, override: card)
                }.value
                if let data, let image = NSImage(data: data) { self?.looks[look] = image }
            }
        }
    }

    /// Draws the chosen card and writes it over the file KeyDo made. False if it could not be written.
    func writeChosen() -> Bool {
        guard let png = CelebrationCard.pngData(kind: request.kind, name: request.name, sender: sender, photo: request.photo, design: design, override: template) else { return false }
        let encoded = CelebrationCard.encode(png, format: request.format)
        do { try encoded.data.write(to: request.file, options: .atomic) } catch { return false }
        if keepForEveryCard { keepDesign() }
        if pasteRightAway { CardQuickPickSettings.enabled = false }
        return true
    }

    /// Saves the font, picture, words and look as the card's own design, so the next card starts from it.
    private func keepDesign() {
        var kept = template
        let look = CelebrationCard.designs[max(0, min(lookCount - 1, design - 1))]
        if let accent = look.accent { kept.accentHex = accent }
        if let paper = look.paper { kept.paperHex = paper }
        let store = CardTemplateStore.shared
        var list = store.templates
        if let index = list.firstIndex(where: { $0.id == kept.id }) { list[index] = kept } else { list.append(kept) }
        store.templates = list
    }
}

/// A panel that takes typing while it shows, without bringing KeyDo to the front, so the app you were in stays where it was.
final class CardPickPanel: NSPanel {
    var onKey: ((NSEvent) -> Bool)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let onKey, onKey(event) { return }
        super.sendEvent(event)
    }
}

@MainActor final class CardQuickPick {
    static let shared = CardQuickPick()
    private var panel: CardPickPanel?
    private var model: CardPickModel?
    private var onPaste: (() -> Void)?
    private var onCancel: (() -> Void)?
    private var idleTask: Task<Void, Never>?

    var isShowing: Bool { panel?.isVisible == true }

    func show(_ request: CardPickRequest, paste: @escaping () -> Void, cancel: @escaping () -> Void) {
        if isShowing { finish(paste: false) }
        let model = CardPickModel(request)
        self.model = model
        onPaste = paste
        onCancel = cancel
        let size = NSSize(width: 640, height: 452)
        let panel = CardPickPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.appearance = NSAppearance(named: .aqua)
        let host = NSHostingView(rootView: CardPickView(model: model, paste: { [weak self] in self?.finish(paste: true) }, close: { [weak self] in self?.finish(paste: false) }))
        host.frame = NSRect(origin: .zero, size: size)
        panel.contentView = host
        panel.onKey = { [weak self] event in self?.handle(event) ?? false }
        // Top centre of the screen the pointer is on, just under the menu bar, like the notch.
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.maxY - size.height - 10))
        }
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            panel.animator().alphaValue = 1
        }
        self.panel = panel
        touch()
    }

    /// Keys the panel answers itself. Arrows and numbers change the look unless you are typing the message.
    private func handle(_ event: NSEvent) -> Bool {
        touch()
        guard let model else { return false }
        let typing = panel?.firstResponder is NSText
        switch Int(event.keyCode) {
        case 53: finish(paste: false); return true                       // Escape
        case 36, 76:                                                      // Return, Enter
            if event.modifierFlags.contains(.shift) && typing { return false }
            finish(paste: true); return true
        case 123 where !typing: model.step(-1); return true               // Left
        case 124 where !typing: model.step(1); return true                // Right
        default: break
        }
        if !typing, let digit = Int(event.charactersIgnoringModifiers ?? ""), (1...model.lookCount).contains(digit), event.modifierFlags.intersection([.command, .control, .option]).isEmpty {
            model.design = digit
            return true
        }
        return false
    }

    /// Closes by itself after 90 quiet seconds, so it never sits on the screen forgotten.
    private func touch() {
        idleTask?.cancel()
        idleTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 90_000_000_000)
            if Task.isCancelled { return }
            self?.finish(paste: false)
        }
    }

    private func finish(paste: Bool) {
        idleTask?.cancel()
        idleTask = nil
        let wrote = paste ? (model?.writeChosen() ?? false) : false
        let pasteAction = onPaste, cancelAction = onCancel
        onPaste = nil
        onCancel = nil
        if let panel {
            panel.onKey = nil
            panel.orderOut(nil)
        }
        panel = nil
        model = nil
        // If the new design could not be written, the card made with the saved design is pasted instead.
        _ = wrote
        if paste { pasteAction?() } else { cancelAction?() }
    }
}

// MARK: - The panel's look

struct CardPickView: View {
    @ObservedObject var model: CardPickModel
    var paste: () -> Void
    var close: () -> Void
    @FocusState private var editingMessage: Bool

    private var ink: Color { Color(red: 0.106, green: 0.227, blue: 0.208) }
    private var muted: Color { Color(red: 0.290, green: 0.369, blue: 0.345) }
    private var cream: Color { Color(red: 1.0, green: 0.980, blue: 0.945) }
    private var honey: Color { Color(red: 0.906, green: 0.867, blue: 0.788) }
    private var accent: Color { Color(nsColor: NSColor(cardHex: CelebrationCard.designs[max(0, model.design - 1)].accent ?? model.template.accentHex)) }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            cardPreview
            VStack(alignment: .leading, spacing: 14) {
                header
                looksRow
                fontAndPicture
                messageBox
                toggles
                Spacer(minLength: 0)
                actions
            }
        }
        .padding(20)
        .frame(width: 640, height: 452)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous).fill(cream)
                .shadow(color: .black.opacity(0.22), radius: 24, y: 10)
        )
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(honey, lineWidth: 1))
        .padding(1)
        .environment(\.colorScheme, .light)
        .preferredColorScheme(.light)
    }

    private var cardPreview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(accent.opacity(0.10))
            if let image = model.preview {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(1080.0 / 1350.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 10, y: 6)
                    .padding(12)
                    .transition(.opacity)
                    .id(model.design)
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .frame(width: 262, height: 412)
        .animation(.easeOut(duration: 0.18), value: model.design)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("CARD FOR \(model.request.name.uppercased())")
                .font(ZervaFonts.text(11, .bold)).kerning(1.6).foregroundStyle(accent)
                .lineLimit(1)
            Text("Make it yours, then paste")
                .font(ZervaFonts.text(22, .bold)).foregroundStyle(ink)
            Text("Change anything here. Return pastes it where you typed.")
                .font(ZervaFonts.text(12.5)).foregroundStyle(muted)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(ZervaFonts.text(11, .semibold)).kerning(0.8).foregroundStyle(muted)
    }

    private var looksRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            label("LOOK")
            HStack(spacing: 10) {
                ForEach(1...model.lookCount, id: \.self) { look in
                    Button { model.design = look } label: {
                        VStack(spacing: 4) {
                            ZStack {
                                if let image = model.looks[look] {
                                    Image(nsImage: image).resizable().aspectRatio(1080.0 / 1350.0, contentMode: .fit)
                                } else {
                                    RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: NSColor(cardHex: CelebrationCard.designs[look - 1].paper ?? model.template.paperHex)))
                                }
                            }
                            .frame(width: 52, height: 65)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(model.design == look ? accent : honey, lineWidth: model.design == look ? 2.5 : 1))
                            Text("\(look) \(CelebrationCard.designs[look - 1].name)")
                                .font(ZervaFonts.text(10.5, model.design == look ? .bold : .medium))
                                .foregroundStyle(model.design == look ? ink : muted)
                        }
                    }
                    .buttonStyle(.kdPress)
                    .help("Look \(look): \(CelebrationCard.designs[look - 1].name). Press \(look), or the arrow keys.")
                }
            }
        }
    }

    private var fontAndPicture: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                label("FONT")
                HStack(spacing: 6) {
                    ForEach(CelebrationCard.fonts.indices, id: \.self) { index in
                        let font = CelebrationCard.fonts[index]
                        chip(font.name, on: (model.template.font ?? "serif") == font.id) { model.template.font = font.id }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                label("PICTURE")
                Menu {
                    ForEach(CardTemplateStore.arts.indices, id: \.self) { index in
                        let art = CardTemplateStore.arts[index]
                        Button(art.1) { model.template.art = art.0 }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(CardTemplateStore.arts.first { $0.0 == model.template.art }?.1 ?? "Cake")
                            .font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(ink)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(muted)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Capsule().fill(Color.white))
                    .overlay(Capsule().stroke(honey, lineWidth: 1))
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .disabled(model.request.photo != nil)
                .help(model.request.photo != nil ? "This card uses the person's photo." : "The picture at the top of the card")
            }
        }
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(ZervaFonts.text(12.5, on ? .bold : .medium))
                .foregroundStyle(on ? Color.white : ink)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(on ? ink : Color.white))
                .overlay(Capsule().stroke(on ? ink : honey, lineWidth: 1))
        }
        .buttonStyle(.kdPress)
    }

    private var messageBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            label("MESSAGE")
            TextField("Your message", text: $model.template.message, axis: .vertical)
                .textFieldStyle(.plain)
                .font(ZervaFonts.text(13))
                .foregroundStyle(ink)
                .lineLimit(2...3)
                .focused($editingMessage)
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(editingMessage ? accent : honey, lineWidth: editingMessage ? 1.5 : 1))
        }
    }

    private var toggles: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $model.keepForEveryCard) {
                Text("Keep this design for every \(model.saved.name.lowercased())").font(ZervaFonts.text(12)).foregroundStyle(ink)
            }
            Toggle(isOn: $model.pasteRightAway) {
                Text("Paste right away next time (turn this back on in Card designs)").font(ZervaFonts.text(12)).foregroundStyle(ink)
            }
        }
        .toggleStyle(.checkbox)
        .tint(accent)
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Text("\u{2190} \u{2192} look  \u{00B7}  \u{23CE} paste  \u{00B7}  esc close")
                .font(ZervaFonts.text(11, .medium)).foregroundStyle(muted)
            Spacer()
            Button("Not now", action: close)
                .buttonStyle(.kdBordered)
                .help("Close. The card is still saved in KeyDo.")
            Button(action: paste) {
                Label("Paste card", systemImage: "arrow.down.doc.fill")
                    .font(ZervaFonts.text(13.5, .bold))
            }
            .buttonStyle(.kdProminent).tint(Color(red: 0.165, green: 0.369, blue: 0.310))
        }
    }
}
