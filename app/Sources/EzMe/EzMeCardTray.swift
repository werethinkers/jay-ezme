// EzMeCardTray.swift
// A small card window over any app. Type \hbd-Emma, or say "birthday card for Emma", in WhatsApp, Mail or anywhere:
// the card shows here, the arrows change its design, and Paste puts it where the cursor was. KeyDo itself never has to open.
// KDKeys sends the few key presses KeyDo makes in other apps, slowly enough for chat apps.
import SwiftUI
import AppKit
import WebKit

// MARK: - Key presses for other apps

/// WhatsApp and other chat apps lose key presses that come all at once, so each one gets a moment.
/// Every press says exactly which modifiers it has: a fn or Shift key that is still held must not turn Delete into something else.
@MainActor enum KDKeys {
    private static func press(_ key: Int, _ flags: CGEventFlags = []) {
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: down)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    private static func delete(_ count: Int) async {
        for _ in 0..<max(0, min(count, 80)) {
            press(51)
            try? await Task.sleep(nanoseconds: 9_000_000)
        }
    }

    /// Brings the app forward and waits until it really is in front, half a second at most.
    private static func front(_ app: NSRunningApplication) async {
        if !app.isActive { app.activate(options: []) }
        for _ in 0..<25 {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier { break }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try? await Task.sleep(nanoseconds: 60_000_000)
    }

    /// Takes away the letters that were typed for KeyDo.
    static func remove(_ count: Int, from app: NSRunningApplication, then: @escaping () -> Void) {
        Task { @MainActor in
            await front(app)
            await delete(count)
            try? await Task.sleep(nanoseconds: 50_000_000)
            then()
        }
    }

    /// Takes the last change back.
    static func undo(in app: NSRunningApplication) { Task { @MainActor in await front(app); press(6, .maskCommand) } }

    /// Copies what is selected, for apps that do not say what is selected.
    static func copy(from app: NSRunningApplication) async { await front(app); press(8, .maskCommand) }

    /// A key with its modifiers, for the few things the Mac only does by key.
    static func key(_ code: Int, _ flags: CGEventFlags) { press(code, flags) }

    /// Writes words letter by letter, for boxes where paste does not work.
    static func type(_ words: String, into app: NSRunningApplication) async {
        await front(app)
        let source = CGEventSource(stateID: .hidSystemState)
        for letter in words.prefix(4000) {
            if letter == "\n" { press(36) } else {
                let units = Array(String(letter).utf16)
                for down in [true, false] {
                    let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down)
                    event?.flags = []
                    event?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                    event?.post(tap: .cghidEventTap)
                }
            }
            try? await Task.sleep(nanoseconds: 9_000_000)
        }
    }

    /// Undoes the last paste and pastes what is on the clipboard now.
    static func again(into app: NSRunningApplication) {
        Task { @MainActor in
            await front(app)
            press(6, .maskCommand)
            try? await Task.sleep(nanoseconds: 120_000_000)
            press(9, .maskCommand)
        }
    }

    /// Takes the typed letters away, then pastes what is on the clipboard.
    static func paste(into app: NSRunningApplication, removing count: Int = 0, escape: Bool = false, then: @escaping () -> Void = {}) {
        Task { @MainActor in
            await front(app)
            if escape { press(53); try? await Task.sleep(nanoseconds: 100_000_000) } else { await delete(count) }
            try? await Task.sleep(nanoseconds: count > 0 ? 70_000_000 : 20_000_000)
            press(9, .maskCommand)
            then()
        }
    }
}

// MARK: - The window

@MainActor final class KDCardTray: ObservableObject {
    static let shared = KDCardTray()
    static let size = CGSize(width: 390, height: 654)

    @Published var card = KDCard()
    @Published private(set) var busy = false
    @Published private(set) var on = false
    /// "Make one with AI": the person writes what the card should look like and the picture is made here, in this window.
    @Published var aiOn = false
    @Published var aiWords = ""
    @Published private(set) var aiData: Data?
    @Published private(set) var aiBusy = false
    @Published private(set) var aiNote = ""
    /// Credits the picture will cost, while the popup waits for a yes. Nil when nothing is being asked.
    @Published private(set) var askCredits: Int?
    /// A rough share of the way through, from the time taken (the picture makers do not report real progress).
    @Published private(set) var aiPercent = 0
    private var approved = false
    private var app: NSRunningApplication?
    /// Who it is for, when it was asked for in one sentence.
    @Published private(set) var to = ""
    private var mail = false
    private var more: ((KDCard) -> Void)?
    private var keys: Any?
    let page = KDCardPage(size: NSSize(width: 236, height: 295))

    private lazy var window: PillWindow = {
        let made = PillWindow(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        made.contentView = KDStillView(NSHostingView(rootView: KDCardTrayView(tray: self)))
        return made
    }()

    var view: NSView? { window.contentView }

    /// `app` is where the card goes. `more` opens the full card page.
    func show(_ wanted: KDCard, app: NSRunningApplication?, to: String = "", mail: Bool = false, more: @escaping (KDCard) -> Void) {
        self.to = to
        self.mail = mail
        var next = wanted
        let store = UserDefaults.standard
        if let used = store.string(forKey: "keydoCardDesign"), next.design == KDCard().design, KDCard.designs.contains(where: { $0.id == used }) { next.design = used }
        if next.tone == 0 { next.tone = store.integer(forKey: "keydoCardTone") }
        if next.from.isEmpty { next.from = store.string(forKey: "keydoCardFrom") ?? CelebrationCard.senderFirstName() }
        next.size = "post"
        aiOn = false; aiWords = ""; aiData = nil; aiBusy = false; aiNote = ""; askCredits = nil; aiPercent = 0; approved = false
        card = next
        self.app = app
        self.more = more
        busy = false
        // A photo of the person, when this Mac has one: the card changes to it by itself, unless another design was chosen meanwhile.
        if next.photo.isEmpty, !next.name.isEmpty, ["birthday", "anniversary", "congrats", "graduation", "love", "work", "farewell", "welcome"].contains(next.occasion) {
            let name = next.name, design = next.design
            Task { @MainActor [weak self] in
                guard let found = await KDBestPhoto.find(name) else { return }
                let cut = await KDBestPhoto.cutOut(found.address)
                guard let self, self.on, self.card.name == name, self.card.photo.isEmpty, self.card.design == design else { return }
                self.card.use(found, cut: cut)
            }
        }
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let room = screen.visibleFrame
        window.setFrameOrigin(NSPoint(x: room.midX - Self.size.width / 2, y: room.minY + 44))
        window.ignoresMouseEvents = false
        // The window takes keys only while it is the one in use, like any window. The key tap is not involved.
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
        let writing = window.firstResponder is NSTextView
        switch event.keyCode {
        case 53: close(); return true
        case 36, 76:
            if askCredits != nil { approveCredits() } else if aiOn && aiData == nil { makeWithAI() } else if to.isEmpty { paste() } else { send() }
            return true
        case 123 where !writing: step(-1); return true
        case 124 where !writing: step(1); return true
        default: return false
        }
    }

    func step(_ by: Int) {
        let all = card.choices.map { $0.id }, now = all.firstIndex(of: card.drawn) ?? 0
        card.design = all[(now + by + all.count) % all.count]
        if !card.isCertificate { UserDefaults.standard.set(card.design, forKey: "keydoCardDesign") }
    }
    func colour(_ tone: Int) { card.tone = tone; UserDefaults.standard.set(tone, forKey: "keydoCardTone") }

    /// The card exactly as it looks now, to the person it was made for. They are asked once more before it goes.
    func send() {
        guard !busy, !to.isEmpty else { return }
        busy = true
        let wanted = card, who = to, byMail = mail
        Task { @MainActor in
            let data: Data?
            if let drawn = aiData { data = drawn } else { data = await KDCardMaker.shared.png(wanted) }
            busy = false
            close(back: false)
            guard let data else { PillCenter.shared.say("The card could not be made. Try again."); return }
            KDAideRunner.shared.send(data, who, byMail)
        }
    }

    func close(back: Bool = true) {
        if on { KDAideRunner.shared.keep(card) }
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
        window.ignoresMouseEvents = true
        window.orderOut(nil)
        on = false
        if back { app?.activate(options: []) }
    }

    /// Turns the AI box on or off. Turning it off brings back the designs.
    func toggleAI() {
        aiOn.toggle()
        if !aiOn { aiData = nil; aiNote = "" }
    }

    /// Asks for another picture with the same words.
    func againAI() { aiData = nil; approved = false; makeWithAI() }

    func approveCredits() { approved = true; askCredits = nil; makeWithAI() }
    func declineCredits() { askCredits = nil; aiNote = "Cancelled. No credits were used." }

    /// Makes the picture from the words, with the first way to make pictures that works on this Mac.
    func makeWithAI() {
        let asked = aiWords.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !aiBusy else { return }
        guard !asked.isEmpty else { aiNote = "Write what the card should look like."; return }
        // Spending more than the approval limit is asked here, in the popup, so no window opens behind it and waits.
        let credits = CreditsCenter.shared
        let price = credits.cost(.aiImage)
        if price > credits.approvalLimit && !approved {
            if credits.balance < price { aiNote = "Not enough credits: this needs \(price) and you have \(credits.balance)."; return }
            askCredits = price; aiNote = ""; return
        }
        aiBusy = true; aiPercent = 0; aiNote = ""
        credits.approvedInPopup = approved
        let started = Date()
        let ticker = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard let self, self.aiBusy else { return }
                let seconds = Date().timeIntervalSince(started)
                self.aiPercent = min(95, Int(100 * (1 - exp(-seconds / 14))))
            }
        }
        let who = card.name.trimmingCharacters(in: .whitespacesAndNewlines), what = card.occasionTitle, from = card.from.trimmingCharacters(in: .whitespacesAndNewlines)
        var words = "A beautiful greeting card as one picture, with clear readable lettering. Occasion: \(what). "
        if !who.isEmpty { words += "Write the name \"\(who)\" on it. " }
        if !from.isEmpty { words += "Sign it \"\(from)\". " }
        words += "What it should look like: " + asked
        Task { @MainActor in
            var problem = ""
            for way in KDPictureWay.all() {
                do {
                    // Each way gets two minutes at most, so a slow one never leaves the popup waiting.
                    let made: Data? = try await withThrowingTaskGroup(of: Data?.self) { group in
                        group.addTask { @MainActor in try await way.make(words) }
                        group.addTask { try await Task.sleep(nanoseconds: 120_000_000_000); throw KDPictureTimeout() }
                        defer { group.cancelAll() }
                        return try await group.next() ?? nil
                    }
                    if let data = made, !data.isEmpty { ticker.cancel(); credits.approvedInPopup = false; approved = false; aiPercent = 100; aiData = data; aiNote = ""; aiBusy = false; return }
                } catch { if problem.isEmpty { problem = error.localizedDescription } }
            }
            ticker.cancel(); credits.approvedInPopup = false; approved = false
            aiBusy = false; aiPercent = 0
            aiNote = problem.isEmpty ? "No picture maker is set up. Add your ChatGPT (OpenAI) key under Create image." : "Could not make it: " + String(problem.prefix(110))
        }
    }

    var level: NSWindow.Level { window.level }
    /// A chosen photo: the face is found and the card changes to one that is made for it.
    func use(_ file: URL) {
        guard let address = KDCard.dataAddress(file) else { PillCenter.shared.say("That photo could not be opened"); return }
        Task { @MainActor in
            let face = await KDCard.findFace(file), cut = await KDBestPhoto.cutOut(address)
            aiOn = false; aiData = nil
            card.use(KDBestPhoto.Found(address: address, face: face), cut: cut)
            if on { window.makeKeyAndOrderFront(nil) }
        }
    }

    func openPage() {
        let now = card, more = more
        close(back: false)
        more?(now)
    }

    func paste() {
        guard !busy else { return }
        busy = true
        let wanted = card
        Task { @MainActor in
            let data: Data?
            if let drawn = aiData { data = drawn } else { data = await KDCardMaker.shared.png(wanted) }
            busy = false
            if !wanted.from.isEmpty { UserDefaults.standard.set(wanted.from, forKey: "keydoCardFrom") }
            guard let ready = data else { PillCenter.shared.say("The card could not be made. Try again."); return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setData(ready, forType: .png)
            KDAideRunner.shared.last = ready
            let place = app
            close(back: false)
            guard let target = place, AXIsProcessTrusted() else { place?.activate(options: []); PillCenter.shared.say("Card copied. Press \u{2318}V to paste it."); return }
            KDKeys.paste(into: target) { PillCenter.shared.done("Card pasted") }
        }
    }
}

private struct KDCardTrayPage: NSViewRepresentable {
    var card: KDCard
    let page: KDCardPage
    func makeNSView(context: Context) -> WKWebView { page.web }
    func updateNSView(_ view: WKWebView, context: Context) {
        let next = card
        Task { @MainActor in _ = await page.draw(next) }
    }
}

struct KDCardTrayView: View {
    @ObservedObject var tray: KDCardTray
    @ObservedObject private var ai = KDMakerAI.shared

    private var design: KDCard.Choice { tray.card.choices.first { $0.id == tray.card.drawn } ?? KDCard.designs[0] }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                TextField("Name", text: $tray.card.name).textFieldStyle(.plain).font(ZervaFonts.text(15, .semibold)).foregroundStyle(PillLook.cream)
                    .padding(.horizontal, 12).frame(height: 34).background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityLabel("Name on the card")
                round("slider.horizontal.3", "More choices in KeyDo") { tray.openPage() }
                round("xmark", "Close") { tray.close() }
            }
            HStack(spacing: 8) {
                Menu {
                    Picker("What for", selection: $tray.card.occasion) { ForEach(KDCard.occasions) { Text($0.title).tag($0.id) } }.pickerStyle(.inline).labelsHidden()
                } label: {
                    HStack(spacing: 6) {
                        Text(tray.card.occasionTitle).font(ZervaFonts.text(13.5, .semibold)).lineLimit(1)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .bold)).opacity(0.7)
                    }
                    .foregroundStyle(PillLook.cream).padding(.horizontal, 12).frame(height: 30).frame(maxWidth: .infinity)
                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous)).contentShape(Rectangle())
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("What the card is for")
                TextField("From", text: $tray.card.from).textFieldStyle(.plain).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(PillLook.cream)
                    .padding(.horizontal, 10).frame(width: 118, height: 30).background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous)).accessibilityLabel("From")
            }
            HStack(spacing: 8) {
                KDPhotoMenu(has: !tray.card.photo.isEmpty, name: tray.card.name, level: tray.level, use: { tray.use($0) }, remove: { tray.card.noPhoto() })
                Button { tray.toggleAI() } label: { KDTrayLabel(title: tray.aiOn ? "Back to designs" : "Make with AI", symbol: tray.aiOn ? "chevron.left" : "sparkles", strong: !tray.aiOn) }.buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                round("chevron.left", "Design before") { tray.step(-1) }
                    .opacity(tray.aiOn ? 0 : 1).disabled(tray.aiOn)
                Group {
                    if tray.aiOn { aiPreview } else { KDCardTrayPage(card: tray.card, page: tray.page) }
                }
                .frame(width: 236, height: tray.card.isCertificate && !tray.aiOn ? 167 : 295)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityLabel(tray.aiOn ? "Your AI card" : "The card, design \(design.title)")
                round("chevron.right", "Next design") { tray.step(1) }
                    .opacity(tray.aiOn ? 0 : 1).disabled(tray.aiOn)
            }
            if tray.aiOn {
                HStack(spacing: 9) {
                    Label(tray.aiBusy ? "Making it \(tray.aiPercent)%" : tray.aiData != nil ? "Done 100%" : "Made with AI", systemImage: "sparkles").font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(PillLook.cream).lineLimit(1)
                    Spacer(minLength: 4)
                    if !tray.aiNote.isEmpty { Text(tray.aiNote).font(ZervaFonts.text(11.5)).foregroundStyle(PillLook.cream.opacity(0.85)).lineLimit(3).multilineTextAlignment(.trailing) }
                    if tray.aiData != nil { round("arrow.triangle.2.circlepath", "Make another picture from the same words") { tray.againAI() } }
                }
                .frame(height: 34)
                TextField("What should it look like", text: $tray.aiWords, prompt: Text("Describe the card, e.g. gold balloons on deep blue").foregroundColor(PillLook.cream.opacity(0.62))).textFieldStyle(.plain).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(PillLook.cream)
                    .padding(.horizontal, 12).frame(height: 34).background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .onSubmit { if tray.aiData == nil { tray.makeWithAI() } }
            } else {
            HStack(spacing: 9) {
                Text(design.title).font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(PillLook.cream).lineLimit(1)
                Spacer(minLength: 4)
                ForEach(0..<3, id: \.self) { index in
                    let pair = KDCard.tones[design.id]?[index] ?? ("FFFFFF", "000000")
                    KDToneDot(colours: pair, active: tray.card.tone % 3 == index, name: ["First", "Second", "Third"][index] + " colours") { tray.colour(index) }
                }
                round("arrow.triangle.2.circlepath", "Another version") { tray.card.seed += 1 }
            }
            HStack(spacing: 8) {
            TextField("Your own words", text: $tray.card.message, prompt: Text(tray.card.isCertificate ? "What for, like: finishing the course" : "Your own words, or leave it empty").foregroundColor(PillLook.cream.opacity(0.62))).textFieldStyle(.plain).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(PillLook.cream)
                .padding(.horizontal, 12).frame(height: 34).background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            round(ai.busy.isEmpty ? "sparkles" : "ellipsis", "AI writes the words") { ai.words() }
            }
            }
            if tray.askCredits != nil {
                HStack(spacing: 8) {
                    Button { tray.declineCredits() } label: {
                        Text("Cancel").font(ZervaFonts.text(14, .semibold)).foregroundStyle(PillLook.cream).frame(width: 90, height: 42)
                            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Button { tray.approveCredits() } label: {
                        Text("Approve \(tray.askCredits ?? 0) credits").font(ZervaFonts.text(14.5, .bold)).foregroundStyle(Butter.onCoral).frame(maxWidth: .infinity).frame(height: 42)
                            .background(PillLook.coral, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            } else {
            Button {
                if tray.aiOn && tray.aiData == nil { tray.makeWithAI() } else if tray.to.isEmpty { tray.paste() } else { tray.send() }
            } label: {
                HStack(spacing: 8) {
                    Text(tray.busy ? "Making it" : tray.aiOn && tray.aiData == nil ? (tray.aiBusy ? "Making the picture" : "Create picture") : tray.to.isEmpty ? "Paste card" : "Send to " + tray.to).font(ZervaFonts.text(14.5, .bold))
                    if !tray.busy && !tray.aiBusy { Image(systemName: "return").font(.system(size: 11, weight: .bold)) }
                }
                .foregroundStyle(Butter.onCoral).frame(maxWidth: .infinity).frame(height: 42)
                .background(PillLook.coral, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(tray.busy || tray.aiBusy)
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

    @ViewBuilder private var aiPreview: some View {
        ZStack {
            Color.white.opacity(0.08)
            if let data = tray.aiData, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().scaledToFit()
            } else if tray.aiBusy {
                VStack(spacing: 10) {
                    Text("\(tray.aiPercent)%").font(ZervaFonts.text(34, .bold)).foregroundStyle(PillLook.cream)
                    ProgressView(value: Double(tray.aiPercent), total: 100).tint(PillLook.coral).frame(width: 150)
                    Text("Making your card").font(ZervaFonts.text(13, .medium)).foregroundStyle(PillLook.cream)
                    Text("Estimated progress").font(ZervaFonts.text(11)).foregroundStyle(PillLook.cream.opacity(0.6))
                }
            } else if let price = tray.askCredits {
                VStack(spacing: 8) {
                    Image(systemName: "bolt.fill").font(.system(size: 28)).foregroundStyle(PillLook.coral)
                    Text("Use \(price) credits?").font(ZervaFonts.text(17, .bold)).foregroundStyle(PillLook.cream)
                    Text("A picture made with AI costs \(price) credits. You have \(CreditsCenter.shared.balance).").font(ZervaFonts.text(13)).foregroundStyle(PillLook.cream.opacity(0.85)).multilineTextAlignment(.center).padding(.horizontal, 16)
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "sparkles").font(.system(size: 30, weight: .semibold)).foregroundStyle(PillLook.coral)
                    Text("Write below what the card should look like, then press Create.").font(ZervaFonts.text(13, .medium)).foregroundStyle(PillLook.cream.opacity(0.9)).multilineTextAlignment(.center).padding(.horizontal, 18)
                }
            }
        }
    }

    private func round(_ symbol: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold)).foregroundStyle(PillLook.cream).frame(width: 34, height: 34)
                .background(Color.white.opacity(0.10), in: Circle()).contentShape(Circle())
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }
}


struct KDPictureTimeout: LocalizedError { var errorDescription: String? { "The picture maker took too long." } }
