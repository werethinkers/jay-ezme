// EzMeCards.swift
// The card studio: eight original ideas for every occasion, sized for a story, a post or a square.
// The drawing is a small web page inside the app (Resources/Cards). It uses no network: fonts and pictures are in the bundle.
// The same page makes the live preview, the picture that is copied or shared, and the card that \hbd-Name pastes.
import SwiftUI
import AppKit
import WebKit
import Vision
import UniformTypeIdentifiers

// MARK: - One card

struct KDCard: Equatable {
    var design = "calendar"
    var occasion = "birthday"
    var name = ""
    var message = ""
    var from = ""
    var size = "post"
    var tone = 0
    var hindi = false
    /// Who it is for, for the ready lines: friend, parent, partner, colleague, child. Empty is anyone.
    var who = ""
    /// "Another version" counts this up. The same card and number always give the same picture.
    var seed = 0
    /// The day on the calendar card. Nil is today.
    var day: Date?
    /// A picture as a data address, already scaled down.
    var photo = ""
    /// Where the face is on the photo, from 0 to 1, from the top left.
    var face: [Double] = []
    /// The same person without the background, for the sticker card.
    var cut = ""

    struct Choice: Identifiable, Hashable { let id: String; let title: String }

    /// Twelve ideas. Each one is drawn from the name, so no two people get the same card.
    static let designs: [Choice] = [
        Choice(id: "calendar", title: "Red day"), Choice(id: "marker", title: "Marker"), Choice(id: "big", title: "Too big"), Choice(id: "draft", title: "Fourth try"),
        Choice(id: "pretzel", title: "Not cake"), Choice(id: "found", title: "Found you"), Choice(id: "report", title: "Report"), Choice(id: "ring", title: "Good ring"),
        Choice(id: "bloom", title: "Flowers"), Choice(id: "booth", title: "Photo booth"), Choice(id: "cover", title: "Cover star"), Choice(id: "sticker", title: "Sticker"),
    ]
    /// Two colours of each version, for the dots.
    static let tones: [String: [(String, String)]] = [
        "calendar": [("E8E6DD", "C4161C"), ("DCE6EA", "C2182B"), ("F3D9D3", "B3122A")], "marker": [("1F45C9", "FFE600"), ("E8482C", "1B1512"), ("F3F1EC", "D61F69")],
        "big": [("F6C21C", "0B4F3A"), ("F4A6B8", "7A1330"), ("BFE3EE", "C7330F")], "draft": [("F1F4F6", "1F3FA8"), ("FBF6C9", "C8321E"), ("E4EFE6", "1B4D3E")],
        "pretzel": [("CFE0C3", "C9742A"), ("F7C9CF", "541B12"), ("BBD6E8", "3E2110")], "found": [("A9C9DD", "D93A17"), ("F2B79A", "1F5FA8"), ("C9D6A3", "C22A57")],
        "report": [("DCEBDD", "5A3FA0"), ("F6DFE0", "1E5C8C"), ("E3E6F2", "B02A30")], "ring": [("EFE9DC", "6B2A12"), ("DDE7DA", "20402F"), ("E3DDEB", "3B2450")],
        "bloom": [("FBEFE3", "E4572E"), ("DCE8F7", "2D4FA2"), ("F7D9E3", "B5174B")], "booth": [("F6D743", "E23D28"), ("F4B6C8", "7A1E48"), ("BFD8C2", "C7401F")],
        "cover": [("D9482B", "F7D34A"), ("F3B8CB", "D81E5B"), ("27476E", "F6B93B")], "sticker": [("F58FA8", "D61F4E"), ("8DB7F0", "2447B8"), ("F7CE46", "E4501E")],
        "certseal": [("FBF6EA", "C9992E"), ("FFFFFF", "1B2A57"), ("F9EFEA", "5A1A2B")], "certposter": [("F4B6C8", "D33A2C"), ("BFE0D2", "1C4B8F"), ("F7CF46", "1E6B52")],
        "certribbon": [("FFFFFF", "F0532D"), ("F5F1E6", "2F4FC2"), ("F3F6EF", "1F7A57")],
    ]
    static let people: [Choice] = [
        Choice(id: "", title: "Anyone"), Choice(id: "friend", title: "Friend"), Choice(id: "partner", title: "Partner"),
        Choice(id: "parent", title: "Parent"), Choice(id: "child", title: "Child"), Choice(id: "colleague", title: "Colleague"),
    ]
    static let occasions: [Choice] = [
        Choice(id: "birthday", title: "Birthday"), Choice(id: "thanks", title: "Thank you"), Choice(id: "congrats", title: "Congratulations"),
        Choice(id: "anniversary", title: "Anniversary"), Choice(id: "wedding", title: "Wedding"), Choice(id: "baby", title: "New baby"),
        Choice(id: "graduation", title: "Graduation"), Choice(id: "certificate", title: "Certificate"), Choice(id: "getwell", title: "Get well"), Choice(id: "newhome", title: "New home"),
        Choice(id: "work", title: "Work anniversary"), Choice(id: "welcome", title: "Welcome"), Choice(id: "farewell", title: "Farewell"), Choice(id: "love", title: "Just because"),
        Choice(id: "valentine", title: "Valentine\u{2019}s Day"), Choice(id: "mother", title: "Mother\u{2019}s Day"), Choice(id: "father", title: "Father\u{2019}s Day"),
        Choice(id: "newyear", title: "New Year"), Choice(id: "easter", title: "Easter"), Choice(id: "halloween", title: "Halloween"), Choice(id: "thanksgiving", title: "Thanksgiving"),
        Choice(id: "christmas", title: "Christmas"), Choice(id: "hanukkah", title: "Hanukkah"), Choice(id: "eid", title: "Eid"), Choice(id: "lunar", title: "Lunar New Year"),
        Choice(id: "diwali", title: "Diwali"), Choice(id: "holi", title: "Holi"), Choice(id: "rakhi", title: "Raksha Bandhan"),
        Choice(id: "ganesh", title: "Ganesh Chaturthi"), Choice(id: "navratri", title: "Navratri"), Choice(id: "durga", title: "Durga Puja"), Choice(id: "dussehra", title: "Dussehra"),
        Choice(id: "sankranti", title: "Makar Sankranti"), Choice(id: "pongal", title: "Pongal"), Choice(id: "onam", title: "Onam"), Choice(id: "baisakhi", title: "Baisakhi"), Choice(id: "janmashtami", title: "Janmashtami"),
    ]
    /// Hindi words are offered where people read Hindi, and stay out of the way everywhere else.
    static var offersHindi: Bool {
        Locale.current.region?.identifier == "IN" || Locale.preferredLanguages.contains { $0.hasPrefix("hi") }
    }
    static let sizes: [Choice] = [Choice(id: "post", title: "Post"), Choice(id: "status", title: "Status"), Choice(id: "square", title: "Square")]

    var height: CGFloat { isCertificate ? 764 : size == "status" ? 1920 : size == "square" ? 1080 : 1350 }
    var occasionTitle: String { KDCard.occasions.first { $0.id == occasion }?.title ?? "Card" }
    var fileName: String {
        let who = name.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted).joined()
        return (who.isEmpty ? occasionTitle : occasionTitle + " " + who) + ".png"
    }
    var values: [String: Any] {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: day ?? KDHoliday.date(occasion) ?? Date())
        let design = drawn
        var all: [String: Any] = ["design": design, "occasion": occasion, "name": name, "message": message, "from": from, "size": size, "tone": tone, "lang": hindi ? "hi" : "en",
                                  "photo": !KDCard.withPhoto.contains(design) ? "" : design == "sticker" && !cut.isEmpty ? cut : photo, "cut": design == "sticker" && !cut.isEmpty, "who": who, "seed": seed,
                                  "date": String(format: "%04d-%02d-%02d", parts.year ?? 2027, parts.month ?? 1, parts.day ?? 1), "moves": day == nil && KDHoliday.moves.contains(occasion)]
        // The week begins on Monday in most of Europe and on Sunday in the United States and India.
        all["week"] = Calendar.current.firstWeekday == 2 ? 1 : 0
        if face.count == 4 { all["face"] = face }
        return all
    }

    /// The largest face on a picture, found on this Mac. Empty when there is none.
    static func findFace(_ url: URL) async -> [Double] {
        await Task.detached(priority: .userInitiated) { () -> [Double] in
            let ask = VNDetectFaceRectanglesRequest()
            try? VNImageRequestHandler(url: url, options: [:]).perform([ask])
            guard let best = ask.results?.max(by: { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height })?.boundingBox, best.width > 0.05 else { return [] }
            return [best.minX, 1 - best.maxY, best.width, best.height].map { Double($0) }
        }.value
    }

    /// A photo small enough to draw quickly, as a data address.
    static func dataAddress(_ url: URL) -> String? {
        guard let image = NSImage(contentsOf: url), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(1, 1400 / max(image.size.width, image.size.height))
        let target = NSSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(target.width), pixelsHigh: Int(target.height), bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: target), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        guard let jpg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.86]) else { return nil }
        return "data:image/jpeg;base64," + jpg.base64EncodedString()
    }

    static var folder: URL? { Bundle.main.resourceURL?.appendingPathComponent("Cards", isDirectory: true) }
}

extension Notification.Name {
    /// Opens the card studio on a card. The card waits in KDCardInbox until the page is on screen.
    static let keydoOpenCard = Notification.Name("KeyDoOpenCard")
}

@MainActor enum KDCardInbox { static var next: KDCard? }

// MARK: - The page that draws

/// Loads the card page once and draws cards on it in order.
@MainActor final class KDCardPage: NSObject, WKNavigationDelegate {
    let web: WKWebView
    private var ready = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(size: NSSize) {
        let setup = WKWebViewConfiguration()
        web = WKWebView(frame: NSRect(origin: .zero, size: size), configuration: setup)
        super.init()
        web.navigationDelegate = self
        web.setValue(false, forKey: "drawsBackground")
        if let folder = KDCard.folder { web.loadFileURL(folder.appendingPathComponent("cards.html"), allowingReadAccessTo: folder) }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { open() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { open() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { open() }

    private func open() {
        ready = true
        let all = waiting
        waiting = []
        all.forEach { $0.resume() }
    }

    func loaded() async {
        if ready { return }
        await withCheckedContinuation { (next: CheckedContinuation<Void, Never>) in waiting.append(next) }
    }

    /// Draws the card. True when it is complete, false when a newer card took its place.
    func draw(_ card: KDDrawable) async -> Bool {
        await loaded()
        return await withCheckedContinuation { (next: CheckedContinuation<Bool, Never>) in
            web.callAsyncJavaScript("return await KeyDoCard.set(card)", arguments: ["card": card.values], in: nil, in: .page) { result in
                if case .success(let value) = result { next.resume(returning: (value as? Bool) ?? false) } else { next.resume(returning: false) }
            }
        }
    }
}

/// Turns a card into a picture, away from the screen.
@MainActor final class KDCardMaker {
    static let shared = KDCardMaker()
    private var page: KDCardPage?
    private var window: NSWindow?
    private var last: Task<Data?, Never>?

    /// Pictures are made one after another, so two quick requests never mix.
    func png(_ card: KDDrawable) async -> Data? {
        let before = last
        let task = Task { @MainActor () -> Data? in
            _ = await before?.value
            return await self.make(card)
        }
        last = task
        return await task.value
    }

    private func make(_ card: KDDrawable) async -> Data? {
        let size = NSSize(width: 1080, height: card.height)
        let page = self.page ?? KDCardPage(size: size)
        if self.page == nil {
            self.page = page
            let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = page.web
            self.window = window
        }
        window?.setFrame(NSRect(origin: NSPoint(x: -20000, y: -20000), size: size), display: false)
        page.web.setFrameSize(size)
        window?.orderFrontRegardless()
        defer { window?.orderOut(nil) }
        guard await page.draw(card) else { return nil }
        try? await Task.sleep(nanoseconds: 140_000_000)
        let setup = WKSnapshotConfiguration()
        setup.rect = NSRect(origin: .zero, size: size)
        setup.snapshotWidth = 1080
        setup.afterScreenUpdates = true
        let image: NSImage? = await withCheckedContinuation { (next: CheckedContinuation<NSImage?, Never>) in
            page.web.takeSnapshot(with: setup) { image, _ in next.resume(returning: image) }
        }
        guard let tiff = image?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    /// The card that \hbd-Name and \hwa-Name paste: the design last used in the card studio, or the numbered one (\hbd-Name-3).
    static func quick(occasion: String, name: String, from: String, photo: String?, design number: Int?) -> KDCard {
        var card = KDCard()
        card.occasion = occasion
        card.name = name
        card.from = from
        let used = UserDefaults.standard.string(forKey: "keydoCardDesign") ?? "calendar"
        card.design = KDCard.designs.contains { $0.id == used } ? used : "calendar"
        if let number, KDCard.designs.indices.contains(number - 1) { card.design = KDCard.designs[number - 1].id }
        if let photo, let address = KDCard.dataAddress(URL(fileURLWithPath: photo)) {
            card.photo = address
            if !KDCard.withPhoto.contains(card.design) { card.design = "bloom" }
        }
        card.tone = UserDefaults.standard.integer(forKey: "keydoCardTone")
        return card
    }
}

private struct KDCardPreview: NSViewRepresentable {
    var card: KDCard

    /// One page is kept for the whole time KeyDo is open, so the studio opens with the card already there.
    @MainActor final class Holder {
        static let shared = Holder()
        let page = KDCardPage(size: NSSize(width: 540, height: 675))
        var shown: KDCard?
    }
    func makeCoordinator() -> Holder { Holder.shared }
    func makeNSView(context: Context) -> WKWebView { context.coordinator.page.web }
    func updateNSView(_ view: WKWebView, context: Context) {
        let holder = context.coordinator
        guard holder.shown != card else { return }
        holder.shown = card
        let next = card
        Task { @MainActor in _ = await holder.page.draw(next) }
    }
}

// MARK: - The card studio

@MainActor struct KDCardsView: View {
    /// Keeps a finished card as a shortcut: its word, its name and the picture.
    var saveShortcut: (String, String, Data) -> Void
    var openWebGreetings: () -> Void
    @State private var card = KDCard()
    @State private var busy = false
    @State private var looking = false
    @State private var done = ""
    @State private var allOccasions = false
    @State private var showShortcuts = false
    @AppStorage("keydoCardDesign") private var lastDesign = "calendar"
    @AppStorage("keydoCardTone") private var lastTone = 0
    @AppStorage("keydoCardFrom") private var lastFrom = ""
    @AppStorage("keydoCardSize") private var lastSize = "post"
    @AppStorage("keydoCardHindi") private var lastHindi = false

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(spacing: 14) {
                KDCardPreview(card: card)
                    .background {
                        // The small picture of the design stands in while the page loads the first time.
                        if let path = KDCard.folder?.appendingPathComponent("thumbs/\(card.drawn).jpg").path, let image = EzMeImageCache.load(contentsOfFile: path) {
                            Image(nsImage: image).resizable().scaledToFill().blur(radius: 6)
                        }
                    }
                    .aspectRatio(1080 / card.height, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.16), radius: 18, y: 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("Preview of the card")
                HStack(spacing: 14) {
                    designs
                    Button { card.seed += 1 } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 17, weight: .semibold))
                            Text("Another").font(ZervaFonts.text(12, .semibold))
                        }
                        .foregroundStyle(Butter.cocoa).frame(width: 78, height: 90)
                        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.kdPress).padding(.bottom, 20).help("Draws it again, with another line").accessibilityLabel("Another version")
                }
            }
            panel.frame(width: 318)
        }
        .padding(.horizontal, 28).padding(.top, 4).padding(.bottom, 22)
        .frame(maxWidth: 1240, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
        .onAppear(perform: begin)
        .sheet(isPresented: $showShortcuts) { AppShortcutsView() }
        .onReceive(NotificationCenter.default.publisher(for: .keydoOpenCard)) { _ in takeInbox() }
        .onChange(of: card.name) { _, value in
            // "Birthday card for Arjay" said or typed into the name box: take the occasion and the name out of it.
            if value.contains(" "), let asked = KDAsk.card(value), !asked.name.isEmpty { card.occasion = asked.occasion; card.name = asked.name }
        }
        .onChange(of: card.design) { _, value in lastDesign = value }
        .onChange(of: card.tone) { _, value in lastTone = value }
        .onChange(of: card.from) { _, value in lastFrom = value }
        .onChange(of: card.size) { _, value in lastSize = value }
        .onChange(of: card.hindi) { _, value in lastHindi = value }
    }

    private func begin() {
        card.design = KDCard.designs.contains { $0.id == lastDesign } ? lastDesign : "calendar"
        card.tone = lastTone
        card.size = lastSize
        card.hindi = lastHindi && KDCard.offersHindi
        card.from = lastFrom.isEmpty ? CelebrationCard.senderFirstName() : lastFrom
        takeInbox()
    }

    private func takeInbox() {
        guard let next = KDCardInbox.next else { return }
        KDCardInbox.next = nil
        card.occasion = next.occasion
        card.name = next.name
        card.message = next.message
        if next.design != KDCard().design { card.design = next.design; card.tone = next.tone }
        card.who = ""
        card.seed = 0
        card.photo = next.photo
        card.face = next.face
        card.cut = next.cut
    }

    // The ideas, one press each.
    private var designs: some View {
        ScrollViewReader { strip in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(card.choices) { item in
                        KDDesignThumb(item: item, active: card.drawn == item.id) { card.design = item.id }.id(item.id)
                    }
                }
                .padding(3)
            }
            .frame(height: 122)
            .onChange(of: card.design, initial: true) { _, chosen in withAnimation(KDMotion.glide) { strip.scrollTo(chosen, anchor: .center) } }
        }
    }

    private var panel: some View {
        VStack(spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    group("What for") {
                        let list = allOccasions ? KDCard.occasions : shortOccasions
                        KDFlow(spacing: 6) {
                            ForEach(list) { item in KDChoice(title: item.title, active: card.occasion == item.id) { card.occasion = item.id } }
                            if !allOccasions { KDChoice(title: "More", active: false) { allOccasions = true } }
                        }
                    }
                    group("Name") {
                        KDField(prompt: "Who is it for?", text: $card.name)
                        if card.occasion == "birthday", !card.hindi, card.message.isEmpty {
                            KDFlow(spacing: 6) { ForEach(KDCard.people) { item in KDChoice(title: item.title, active: card.who == item.id) { card.who = item.id } } }
                        }
                    }
                    if card.design == "calendar" || card.isCertificate {
                        group("The day") {
                            DatePicker("The day", selection: Binding(get: { card.day ?? KDHoliday.date(card.occasion) ?? Date() }, set: { card.day = $0 }), displayedComponents: .date)
                                .labelsHidden().datePickerStyle(.field).font(ZervaFonts.text(15))
                        }
                    }
                    if KDCard.withPhoto.contains(card.drawn) {
                        group("Photo") {
                            HStack(spacing: 8) {
                                Button(card.photo.isEmpty ? "Choose" : "Change", action: choosePhoto).buttonStyle(.kdBordered)
                                if !card.name.isEmpty, card.photo.isEmpty { Button(looking ? "Looking" : "Find the best one", action: findPhoto).buttonStyle(.kdBordered).disabled(looking) }
                                if !card.photo.isEmpty { Button("Remove") { card.noPhoto() }.buttonStyle(.kdPress).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(Butter.inkMuted) }
                            }
                        }
                    }
                    group(card.isCertificate ? "What for" : "Message") { KDField(prompt: card.isCertificate ? "For finishing the course" : "Leave empty for a ready one", text: $card.message, lines: 2) }
                    group("From") { KDField(prompt: "Your name", text: $card.from) }
                    if !card.isCertificate { group("Size") {
                        HStack(spacing: 6) {
                            ForEach(KDCard.sizes) { item in KDChoice(title: item.title, active: card.size == item.id, wide: true) { card.size = item.id } }
                        }
                    } }
                    group("Colours") {
                        HStack(spacing: 6) {
                            ForEach(0..<3, id: \.self) { index in KDToneDot(colours: KDCard.tones[card.drawn]?[index] ?? ("FFFFFF", "000000"), active: card.tone % 3 == index, name: ["First", "Second", "Third"][index] + " colours") { card.tone = index } }
                        }
                    }
                    if KDCard.offersHindi { group("Words") {
                        HStack(spacing: 6) {
                            KDChoice(title: "English", active: !card.hindi, wide: true) { card.hindi = false }
                            KDChoice(title: "हिन्दी", active: card.hindi, wide: true) { card.hindi = true }
                        }
                    } }
                    Button("Greetings that open as a web page", action: openWebGreetings)
                        .buttonStyle(.kdPress).font(ZervaFonts.text(13, .medium)).foregroundStyle(Butter.inkMuted)
                    Button { showShortcuts = true } label: { Label("Shortcuts and voice for card and poster apps", systemImage: "keyboard") }
                        .buttonStyle(.kdBordered).help("Change the keyboard word and add voice phrases for each app")
                }
                .padding(18)
            }
            VStack(spacing: 8) {
                Button { act("Copied. Paste it anywhere.") { copy($0) } } label: { Text(busy ? "Making it" : "Copy card").frame(maxWidth: .infinity).frame(height: 20) }
                    .buttonStyle(.kdProminent).controlSize(.large).keyboardShortcut("c", modifiers: [.command, .shift])
                HStack(spacing: 8) {
                    Button { act("") { share($0) } } label: { Text("Share").frame(maxWidth: .infinity) }.buttonStyle(.kdBordered)
                    Button { act("") { save($0) } } label: { Text("Save").frame(maxWidth: .infinity) }.buttonStyle(.kdBordered)
                    Button { act("") { keep($0) } } label: { Text("Shortcut").frame(maxWidth: .infinity) }.buttonStyle(.kdBordered).help("Keep this card as a shortcut")
                }
                if !done.isEmpty { Text(done).font(ZervaFonts.text(13, .medium)).foregroundStyle(Butter.cocoa).multilineTextAlignment(.center) }
            }
            .disabled(busy)
            .padding(.horizontal, 18).padding(.bottom, 18)
        }
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var shortOccasions: [KDCard.Choice] {
        var list = Array(KDCard.occasions.prefix(6))
        if !list.contains(where: { $0.id == card.occasion }), let now = KDCard.occasions.first(where: { $0.id == card.occasion }) { list.append(now) }
        return list
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(Butter.cocoa)
            content()
        }
    }

    // MARK: Using the card

    private func act(_ message: String, _ use: @escaping (Data) -> Void) {
        guard !busy else { return }
        busy = true
        done = ""
        let wanted = card
        Task { @MainActor in
            let data = await KDCardMaker.shared.png(wanted)
            busy = false
            guard let data else { done = "The picture could not be made. Try again."; return }
            use(data)
            if !message.isEmpty { done = message }
        }
    }

    private func copy(_ data: Data) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(data, forType: .png)
        PillCenter.shared.done("Card copied")
    }

    private func temporary(_ data: Data) -> URL? {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("KeyDoCards", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(card.fileName)
        do { try data.write(to: file, options: .atomic); return file } catch { return nil }
    }

    private func share(_ data: Data) {
        guard let file = temporary(data), let view = NSApp.keyWindow?.contentView ?? NSApp.mainWindow?.contentView else { done = "Copy the card and paste it where you want it."; return }
        let spot = view.window.map { view.convert($0.mouseLocationOutsideOfEventStream, from: nil) } ?? NSPoint(x: view.bounds.midX, y: view.bounds.midY)
        NSSharingServicePicker(items: [file]).show(relativeTo: NSRect(origin: spot, size: NSSize(width: 1, height: 1)), of: view, preferredEdge: .minY)
    }

    private func save(_ data: Data) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = card.fileName
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try data.write(to: url, options: .atomic); done = "Saved." } catch { done = "It could not be saved there. Choose another folder." }
    }

    private func keep(_ data: Data) {
        let who = card.name.lowercased().filter { $0.isLetter || $0.isNumber }
        let word = card.occasion + (who.isEmpty ? "" : "-" + who)
        saveShortcut(word, card.name.isEmpty ? card.occasionTitle + " card" : card.occasionTitle + " card for " + card.name, data)
        done = "Kept. Type \\" + word + " in any app."
    }

    private func choosePhoto() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let address = KDCard.dataAddress(url) else { done = "That picture could not be opened."; return }
        Task { @MainActor in
            // The crown needs to know where the head is, so the face is found first.
            let face = await KDCard.findFace(url), cut = await KDBestPhoto.cutOut(address)
            card.use(KDBestPhoto.Found(address: address, face: face), cut: cut)
        }
    }
    /// The photo in Contacts, or the sharpest one of this person in My Files.
    private func findPhoto() {
        looking = true
        let name = card.name
        Task { @MainActor in
            let found = await KDBestPhoto.find(name)
            let cut = found == nil ? "" : await KDBestPhoto.cutOut(found?.address ?? "")
            looking = false
            guard name == card.name else { return }
            if let found { card.use(found, cut: cut) } else { done = "No photo of " + name + " in Contacts or in the people of My Files. Choose one." }
        }
    }
}

@MainActor private struct KDDesignThumb: View {
    var item: KDCard.Choice
    var active: Bool
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Group {
                    if let path = KDCard.folder?.appendingPathComponent("thumbs/\(item.id).jpg").path, let image = EzMeImageCache.load(contentsOfFile: path) {
                        Image(nsImage: image).resizable().scaledToFill()
                    } else { Butter.tile }
                }
                .frame(width: 72, height: 90)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(active ? Butter.coral : (hovering ? Butter.cocoa.opacity(0.5) : Color.clear), lineWidth: active ? 3 : 1.5))
                Text(item.title).font(ZervaFonts.text(11.5, active ? .bold : .medium)).foregroundStyle(active ? Butter.cocoa : Butter.inkMuted).lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Two colours of a card as one round button.
@MainActor struct KDToneDot: View {
    var colours: (String, String)
    var active: Bool
    var name: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Self.colour(colours.0))
                Circle().fill(Self.colour(colours.1)).frame(width: 15, height: 15)
            }
            .frame(width: 34, height: 34)
            .overlay(Circle().stroke(Butter.cocoa.opacity(0.22), lineWidth: 1))
            .padding(4)
            .overlay(Circle().stroke(active ? Butter.coral : Color.clear, lineWidth: 3))
            .contentShape(Circle())
        }
        .buttonStyle(.kdPress).help(name).accessibilityLabel(name).accessibilityAddTraits(active ? .isSelected : [])
    }

    static func colour(_ hex: String) -> Color {
        let value = UInt32(hex, radix: 16) ?? 0
        return Color(red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }
}

// MARK: - Small parts shared by the new pages

/// A choice among a few: filled when chosen.
@MainActor struct KDChoice: View {
    var title: String
    var active: Bool
    var wide = false
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title).font(ZervaFonts.text(13, .semibold)).lineLimit(1)
                .foregroundStyle(active ? Butter.chosenInk : Butter.cocoa)
                .padding(.horizontal, wide ? 4 : 12).frame(maxWidth: wide ? .infinity : nil).frame(height: 32)
                .background(active ? Butter.chosen : (hovering ? Butter.honey : Butter.tile), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

@MainActor struct KDField: View {
    var prompt: String
    @Binding var text: String
    var lines = 1
    @FocusState private var focused: Bool

    var body: some View {
        TextField(prompt, text: $text, axis: lines > 1 ? .vertical : .horizontal)
            .lineLimit(lines > 1 ? lines...6 : 1...1)
            .textFieldStyle(.plain).font(ZervaFonts.text(15)).foregroundStyle(Butter.cocoa).focused($focused)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(focused ? Butter.cocoa : Butter.cocoa.opacity(0.35), lineWidth: focused ? 1.5 : 1))
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
    }
}

/// Lays small buttons out in rows, like words on a line.
struct KDFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = place(in: proposal.width ?? 280, subviews: subviews)
        return CGSize(width: proposal.width ?? 280, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = place(in: bounds.width, subviews: subviews)
        for (index, point) in rows.points.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func place(in width: CGFloat, subviews: Subviews) -> (points: [CGPoint], height: CGFloat) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += row + spacing; row = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            row = max(row, size.height)
        }
        return (points, y + row)
    }
}

/// The way from the web greetings to the card studio.
@MainActor struct KDCardsBand: View {
    var open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Want a picture to send?").font(ZervaFonts.text(23, .bold)).tracking(-0.6).foregroundStyle(.white)
                    Text("Twelve ideas, drawn for one name, with their photo if you like.").font(ZervaFonts.text(15)).foregroundStyle(Color.white.opacity(0.84))
                    Text("Make a card").font(ZervaFonts.text(14, .bold)).foregroundStyle(Butter.onCoral)
                        .padding(.horizontal, 16).frame(height: 36).background(Butter.coral, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).padding(.top, 8)
                }
                Spacer(minLength: 0)
                HStack(spacing: -26) {
                    ForEach(Array(["found", "cover", "bloom", "sticker", "big"].enumerated()), id: \.offset) { item in
                        if let path = KDCard.folder?.appendingPathComponent("thumbs/\(item.element).jpg").path, let image = EzMeImageCache.load(contentsOfFile: path) {
                            Image(nsImage: image).resizable().scaledToFill().frame(width: 104, height: 130)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .shadow(color: .black.opacity(0.4), radius: 8, x: -3, y: 3)
                                .rotationEffect(.degrees(Double(item.offset - 2) * 4)).offset(y: abs(CGFloat(item.offset - 2)) * 6)
                        }
                    }
                }
                .padding(.trailing, 14)
            }
            .padding(.leading, 28).padding(.vertical, 22).frame(maxWidth: .infinity, minHeight: 186)
            .background(Butter.deep, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
    }
}
