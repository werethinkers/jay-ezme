// KeyDo's Dynamic Island: one black pill at the notch that changes shape.
//
//   tap \ and type      the pill shows the best match, Return pastes it
//   hold \ and talk     the pill shows your voice, let go and the words land
//   done                a tick beside the notch, then it is gone
//
// It is always the same window and the same shape, so nothing jumps: only the size and the words inside change.
// Screens that need a form (cards, image studio, prompt composer, voice commands) still open the full popup.
import SwiftUI
import AppKit
import AVFoundation
import Speech
import Combine

enum PillLook {
    static let key = "keydoPill"
    static var on: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
    static let coral = Color(red: 1.0, green: 0.478, blue: 0.271)
    static let cream = Color(red: 1.0, green: 0.980, blue: 0.945)
    static let quiet = Color(red: 0.725, green: 0.745, blue: 0.745)
    static let ink = Color(red: 0.090, green: 0.040, blue: 0.020)
    static let green = Color(red: 0.420, green: 0.860, blue: 0.620)
    static let morph = Animation.spring(response: 0.36, dampingFraction: 0.76)
    static let leave = Animation.spring(response: 0.30, dampingFraction: 0.92)
}

/// The key that opened the pill, and whether it is still being held. The key tap reads both, so they stay plain globals.
var keydoTriggerKey: Int64 = 42
var keydoTriggerHeld = false

struct PillRow: Identifiable {
    let id: String
    let title: String
    let text: String
    let key: String
    let symbol: String
    var webURL: String? = nil
    var imagePath: String? = nil
    let run: () -> Void
}

@MainActor final class PillCenter: ObservableObject {
    static let shared = PillCenter()
    enum Stage: Equatable { case rest, typing, listening, thinking, done(String), note(String) }

    @Published private(set) var stage: Stage = .rest
    @Published private(set) var rows: [PillRow] = []
    @Published private(set) var typed = ""
    @Published var selected = 0
    @Published private(set) var listOpen = false
    @Published private(set) var words = ""
    @Published private(set) var level: CGFloat = 0
    /// The notch of the screen the pill is on. Without a notch the pill grows out of the top edge.
    @Published private(set) var notch = CGSize(width: 0, height: 0)
    /// True when the keys go to the pill and not to the app (plain-words search and the hotkey), so the pill has to show them.
    @Published private(set) var capturing = false
    private(set) var moved = false
    /// The search the rows on screen belong to, so a fast Return never runs a match for the letters before.
    private(set) var rowsQuery: String?

    let window: PillWindow
    private var search: PickerSearch?
    private weak var db: DB?
    private var select: ((Clip, Bool) -> Void)?
    private var bag = Set<AnyCancellable>()
    private var holdTimer: Timer?
    private var leaveWork: DispatchWorkItem?
    private let dictation = PillDictation()

    var isListening: Bool { stage == .listening || stage == .thinking }
    static func owns(_ panel: NSPanel?) -> Bool { panel != nil && panel === shared.window }

    private init() {
        window = PillWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 380), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.contentView = PillHostingView(rootView: PillView(pill: self))
        dictation.onText = { [weak self] text in self?.words = text }
        dictation.onLevel = { [weak self] value in self?.level = value }
        dictation.onFail = { [weak self] message in
            guard let self else { return }
            self.stopHold()
            NotificationCenter.default.post(name: .keydoPillSpoken, object: nil, userInfo: ["text": ""])
            self.say(message)
        }
        NotificationCenter.default.publisher(for: .miniJMoveSelection).receive(on: DispatchQueue.main).sink { [weak self] note in
            self?.move(note.userInfo?["delta"] as? Int ?? 0)
        }.store(in: &bag)
        NotificationCenter.default.publisher(for: .miniJRunSelected).receive(on: DispatchQueue.main).sink { [weak self] _ in self?.runSelected() }.store(in: &bag)
    }

    // MARK: Opening and closing

    func open(search: PickerSearch, db: DB, select: @escaping (Clip, Bool) -> Void) {
        leaveWork?.cancel()
        self.search = search
        self.db = db
        self.select = select
        search.collection = "All collections"
        search.category = "All categories"
        search.hasSpotlight = true
        rows = []; typed = ""; words = ""; selected = 0; listOpen = false; moved = false; rowsQuery = nil; capturing = false
        searchBag.removeAll()
        // @Published tells its listeners before the value is stored, so read it on the next turn of the run loop.
        search.$value.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.queryChanged() }.store(in: &searchBag)
        search.$results.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.refresh() }.store(in: &searchBag)
        search.$isLoading.receive(on: DispatchQueue.main).sink { [weak self] loading in if !loading { self?.refresh() } }.store(in: &searchBag)
        search.$phraseMode.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.refresh() }.store(in: &searchBag)
        place()
        window.ignoresMouseEvents = false
        window.orderFrontRegardless()
        withAnimation(PillLook.morph) { stage = .typing }
        watchHold()
    }
    private var searchBag = Set<AnyCancellable>()

    /// Called when the popup closes. If a paste follows straight away the pill goes to its tick without shrinking first.
    func settle() {
        stopHold()
        searchBag.removeAll()
        if stage == .listening { dictation.cancel() }
        // The rows stay on screen for the last moment, so the pill goes straight to its tick and never blinks in between.
        select = nil
        window.ignoresMouseEvents = true
        leave(after: 0.18)
    }

    func done(_ text: String = "Pasted") {
        guard PillLook.on else { return }
        if !window.isVisible { place(); window.orderFrontRegardless() }
        window.ignoresMouseEvents = true
        withAnimation(PillLook.morph) { stage = .done(text) }
        leave(after: 0.95)
    }

    func say(_ text: String) {
        guard PillLook.on else { return }
        window.ignoresMouseEvents = true
        if !window.isVisible { place(); window.orderFrontRegardless() }
        withAnimation(PillLook.morph) { stage = .note(text) }
        leave(after: 3.2)
    }

    private func leave(after delay: Double) {
        leaveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.window.ignoresMouseEvents = true
            withAnimation(PillLook.leave) { self.stage = .rest }
            let gone = DispatchWorkItem { [weak self] in
                guard let self, self.stage == .rest else { return }
                self.window.orderOut(nil)
            }
            self.leaveWork = gone
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.42, execute: gone)
        }
        leaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func place() {
        let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
        guard let screen else { return }
        var size = CGSize(width: 0, height: 0)
        if screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            size = CGSize(width: max(120, screen.frame.width - left.width - right.width), height: screen.safeAreaInsets.top)
        }
        if let test = ProcessInfo.processInfo.environment["EZME_PILL_NOTCH"], test == "1" { size = CGSize(width: 190, height: 33) }
        notch = size
        let frame = window.frame
        window.setFrameOrigin(NSPoint(x: screen.frame.midX - frame.width / 2, y: screen.frame.maxY - frame.height))
    }

    // MARK: Typing

    private func queryChanged() {
        guard let search, let db, stage == .typing || stage == .rest else { return }
        typed = search.value
        selected = 0; moved = false; rowsQuery = nil
        capturing = search.phraseMode || MiniJAppDelegate.current?.pickerActive == true
        search.restart(db: db, collection: search.collection)
        if typed.isEmpty && !search.phraseMode { withAnimation(PillLook.morph) { listOpen = false } }
    }

    private func refresh() {
        guard let search else { return }
        let query = search.value.trimmingCharacters(in: .whitespacesAndNewlines)
        var next = [PillRow]()
        if !query.isEmpty || search.phraseMode {
            for clip in search.results.prefix(6) { next.append(row(clip)) }
            if !query.isEmpty {
                for card in EzMeSearchSources.builderApps(matching: query).prefix(2) where next.count < 6 {
                    next.append(PillRow(id: "b-" + card.name, title: card.name, text: card.detail, key: "", symbol: "wand.and.stars", run: { [weak self] in self?.openBuilder(card.name) }))
                }
                for site in EzMeSearchSources.sites(matching: query).prefix(2) where next.count < 6 {
                    next.append(PillRow(id: "w-\(site.id)", title: site.title, text: site.url, key: "", symbol: "globe", webURL: site.url, run: { [weak self] in
                        var clip = Clip(key: "/site", name: site.title, text: "", group: "Websites"); clip.webURL = site.url
                        self?.pick(clip, false)
                    }))
                }
            }
            if search.phraseMode && !query.isEmpty {
                next.append(PillRow(id: "ask", title: "Ask KeyDo for “\(query)”", text: "Finds the app that does this", key: "", symbol: "sparkles", run: { [weak self] in
                    self?.select?(Clip(key: "/merlin-ask", name: "Merlin", text: query, group: "Merlin"), false)
                }))
            }
        }
        // While the next search is running keep the last match, so the pill never blinks between two letters.
        if next.isEmpty && search.isLoading { return }
        if !search.isLoading { rowsQuery = search.value }
        capturing = search.phraseMode || MiniJAppDelegate.current?.pickerActive == true
        // One line to one line: only the words change, at once. Everything else moves the shape, so that is animated.
        let sameShape = !listOpen && !search.phraseMode && rows.isEmpty == next.isEmpty
        let change = { [self] in
            rows = next
            selected = min(selected, max(0, next.count - 1))
            if search.phraseMode { listOpen = next.count > 1 }
        }
        if sameShape { change() } else { withAnimation(PillLook.morph) { change() } }
    }

    private func pick(_ clip: Clip, _ media: Bool) {
        guard let select else { return }
        select(clip, media)
        // Text gets its tick when it lands in the app. Websites and apps get theirs here.
        if clip.webURL != nil || clip.appBundleIdentifier != nil || clip.appPath != nil { done("Opened") }
    }

    private func row(_ clip: Clip) -> PillRow {
        let images = ["png", "jpg", "jpeg", "heic", "webp", "gif"]
        let picture = clip.files.first(where: { images.contains(URL(fileURLWithPath: $0).pathExtension.lowercased()) })
        let math = clip.isMathResult == true
        var text = clip.webURL.map { "Opens \($0)" } ?? (clip.appBundleIdentifier != nil ? "Opens this app" : (clip.text.isEmpty ? "\(clip.files.count) file\(clip.files.count == 1 ? "" : "s")" : clip.text))
        if text.contains("{{") || text.contains("{=") { text = LiveValues.expand(text, clipboard: "") }
        text = text.replacingOccurrences(of: "\n", with: " ")
        let symbol = math ? "equal" : clip.webURL != nil ? "globe" : clip.appBundleIdentifier != nil ? "app.dashed" : clip.files.isEmpty ? "text.alignleft" : "photo"
        let media = clip.text.isEmpty || (clip.directMediaPaste == true && !clip.files.isEmpty) || (!clip.files.isEmpty && clip.allGroups.contains(where: { ["sound & media", "media files"].contains($0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) }))
        return PillRow(id: "c-" + clip.id.uuidString, title: math ? clip.text : (clip.name.isEmpty ? displayTrigger(clip.key) : clip.name), text: math ? (search?.value ?? "") : text, key: math ? "" : displayTrigger(clip.key), symbol: symbol, webURL: clip.webURL, imagePath: picture, run: { [weak self] in self?.pick(clip, media) })
    }

    private func openBuilder(_ name: String) {
        UserDefaults.standard.set(name, forKey: "ezmeAIBuilderApp")
        NotificationCenter.default.post(name: .miniJClosePicker, object: nil)
        NotificationCenter.default.post(name: .ezmeOpenBuilderApp, object: nil, userInfo: ["app": name])
    }

    private func move(_ delta: Int) {
        guard stage == .typing, rows.count > 1 else { return }
        moved = true
        withAnimation(PillLook.morph) {
            if !listOpen { listOpen = true }
            selected = (selected + delta + rows.count) % rows.count
        }
    }

    func runSelected() {
        guard stage == .typing, rows.indices.contains(selected) else { return }
        rows[selected].run()
    }

    // MARK: Holding the key to talk

    private func watchHold() {
        stopHold()
        guard Self.isDown(keydoTriggerKey) else { return }
        keydoTriggerHeld = true
        let began = Date()
        holdTimer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let down = Self.isDown(keydoTriggerKey)
                if self.stage == .listening {
                    if Self.isDown(53) { self.stopHold(); self.dictation.cancel(); NotificationCenter.default.post(name: .miniJClosePicker, object: nil) }
                    else if !down { self.stopHold(); self.finishListening() }
                } else if !down {
                    self.stopHold()
                } else if Date().timeIntervalSince(began) > 0.30, self.typed.isEmpty {
                    self.startListening()
                }
            }
        }
    }
    private func stopHold() { holdTimer?.invalidate(); holdTimer = nil; keydoTriggerHeld = false }
    private static func isDown(_ key: Int64) -> Bool { CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(key)) }

    private func startListening() {
        MiniJAppDelegate.current?.triggerTracking = false
        words = ""; level = 0
        withAnimation(PillLook.morph) { stage = .listening }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        dictation.start()
    }

    private func finishListening() {
        withAnimation(PillLook.morph) { stage = .thinking }
        dictation.stop { [weak self] text in
            guard let self else { return }
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else {
                NotificationCenter.default.post(name: .keydoPillSpoken, object: nil, userInfo: ["text": ""])
                self.say("I didn’t hear anything. Hold \\ and talk.")
                return
            }
            NotificationCenter.default.post(name: .keydoPillSpoken, object: nil, userInfo: ["text": clean])
        }
    }

    // MARK: Screenshots on the build machine

    func preview(_ name: String) {
        place()
        window.orderFrontRegardless()
        leaveWork?.cancel()
        let sample = [
            PillRow(id: "1", title: "Address", text: "221 Harbour Street, Apt 4B, Brooklyn, NY 11201", key: "\\add", symbol: "mappin.and.ellipse", run: {}),
            PillRow(id: "2", title: "Address, office", text: "18 Mercer Lane, Floor 3, New York, NY 10013", key: "\\addoffice", symbol: "building.2", run: {}),
            PillRow(id: "3", title: "Add to calendar", text: "Opens Calendar", key: "\\addcal", symbol: "calendar", run: {}),
        ]
        withAnimation(PillLook.morph) {
            listOpen = false; selected = 0; rows = sample; typed = "ad"
            switch name {
            case "open": rows = []; typed = ""; stage = .typing
            case "type": stage = .typing
            case "list": listOpen = true; selected = 1; stage = .typing
            case "sum": rows = [PillRow(id: "s", title: "62", text: "186/3", key: "", symbol: "equal", run: {})]; typed = "186/3"; stage = .typing
            case "talk": words = "Merry Christmas everyone, I’m back on the fourth of January"; level = 0.7; stage = .listening
            case "done": stage = .done("Pasted")
            case "note": stage = .note("I didn’t hear anything. Hold \\ and talk.")
            default: stage = .rest
            }
        }
    }
}

extension Notification.Name { static let keydoPillSpoken = Notification.Name("KeyDoPillSpoken") }

// MARK: The window

final class PillWindow: NSPanel {
    override init(contentRect: NSRect, styleMask style: NSWindow.StyleMask, backing: NSWindow.BackingStoreType, defer flag: Bool) {
        super.init(contentRect: contentRect, styleMask: style, backing: backing, defer: flag)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isMovable = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        appearance = NSAppearance(named: .darkAqua)
    }
    override var canBecomeKey: Bool { true }
    /// macOS pushes windows below the menu bar. The pill belongs on top of it, around the notch.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Clicks on the empty area around the pill go to whatever is behind it.
private final class PillHostingView: NSHostingView<PillView> {
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        let size = PillView.size(of: PillCenter.shared)
        let fromTop = isFlipped ? local.y : bounds.height - local.y
        guard fromTop <= size.height, abs(local.x - bounds.midX) <= size.width / 2 else { return nil }
        return super.hitTest(point)
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// MARK: The shape

/// A notch: square at the top with small outward curves into the screen edge, round at the bottom.
struct PillShape: Shape {
    var radius: CGFloat
    var ear: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(radius, ear) }
        set { radius = newValue.first; ear = newValue.second }
    }
    func path(in rect: CGRect) -> Path {
        let e = min(ear, rect.height / 2), r = max(0, min(radius, rect.height - e, (rect.width - 2 * e) / 2))
        let l = rect.minX + e, m = rect.maxX - e, t = rect.minY, b = rect.maxY, k: CGFloat = 0.4477
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: t))
        p.addCurve(to: CGPoint(x: l, y: t + e), control1: CGPoint(x: l - e * k, y: t), control2: CGPoint(x: l, y: t + e * k))
        p.addLine(to: CGPoint(x: l, y: b - r))
        p.addCurve(to: CGPoint(x: l + r, y: b), control1: CGPoint(x: l, y: b - r * k), control2: CGPoint(x: l + r * k, y: b))
        p.addLine(to: CGPoint(x: m - r, y: b))
        p.addCurve(to: CGPoint(x: m, y: b - r), control1: CGPoint(x: m - r * k, y: b), control2: CGPoint(x: m, y: b - r * k))
        p.addLine(to: CGPoint(x: m, y: t + e))
        p.addCurve(to: CGPoint(x: rect.maxX, y: t), control1: CGPoint(x: m, y: t + e * k), control2: CGPoint(x: m + e * k, y: t))
        p.closeSubpath()
        return p
    }
}

// MARK: What is drawn

struct PillView: View {
    @ObservedObject var pill: PillCenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func size(of pill: PillCenter) -> CGSize {
        let n = pill.notch, top = n.height
        switch pill.stage {
        case .rest: return CGSize(width: n.width, height: n.height)
        case .typing:
            let own: CGFloat = pill.capturing ? 42 : 0
            if pill.rows.isEmpty { return CGSize(width: max(n.width + 150, pill.capturing ? 560 : 400), height: top + (pill.capturing ? 52 : 48)) }
            let more = pill.listOpen ? CGFloat(pill.rows.count - 1) * 46 + 6 : 0
            return CGSize(width: max(n.width + 330, 560), height: top + 66 + more + own)
        case .listening, .thinking: return CGSize(width: max(n.width + 260, 480), height: top + (pill.words.count > 46 ? 82 : 62))
        case .done: return n.height > 0 ? CGSize(width: n.width + 190, height: n.height) : CGSize(width: 190, height: 40)
        case .note: return CGSize(width: max(n.width + 200, 430), height: top + 48)
        }
    }

    var body: some View {
        let size = Self.size(of: pill), flat = pill.stage == .rest
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                Color.black
                content.padding(.top, isDone ? 0 : pill.notch.height)
                    .frame(width: size.width, height: size.height, alignment: .top)
            }
            .frame(width: size.width + 16, height: size.height)
            .clipShape(PillShape(radius: flat ? 10 : size.height > 44 ? 24 : 14, ear: flat ? 4 : 8))
            .shadow(color: .black.opacity(flat ? 0 : 0.34), radius: 22, y: 10)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(reduceMotion ? .easeOut(duration: 0.12) : nil, value: pill.stage)
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
    }
    private var isDone: Bool { if case .done = pill.stage { return true }; return false }

    @ViewBuilder private var content: some View {
        switch pill.stage {
        case .rest: Color.clear
        case .typing:
            if pill.rows.isEmpty { hint.transition(.opacity) } else { results.transition(.opacity) }
        case .listening, .thinking: talk.transition(.opacity)
        case .done(let text): tick(text).transition(.opacity)
        case .note(let text):
            Text(text).font(ZervaFonts.text(14, .medium)).foregroundStyle(PillLook.cream).lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 22).frame(height: 48).transition(.opacity)
        }
    }

    /// What is being typed, when the letters come to the pill.
    private var ownText: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkle.magnifyingglass").font(.system(size: 14, weight: .semibold)).foregroundStyle(PillLook.coral)
            (Text(pill.typed.isEmpty ? "Say what you need, in your own words" : pill.typed).foregroundColor(pill.typed.isEmpty ? PillLook.quiet : PillLook.cream) + Text(pill.typed.isEmpty ? "" : "|").foregroundColor(PillLook.coral))
                .font(ZervaFonts.text(15.5, .medium)).lineLimit(1).truncationMode(.head)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22).frame(height: 42)
    }

    @ViewBuilder private var hint: some View {
        if pill.capturing { ownText.padding(.top, 5) } else { hintText }
    }
    private var hintText: some View {
        HStack(spacing: 0) {
            Text(pill.typed.isEmpty ? "Type a name" : "No match for \(pill.typed)").foregroundStyle(PillLook.cream)
            Text(pill.typed.isEmpty ? "  or hold \\ and talk" : "").foregroundStyle(PillLook.quiet)
        }
        .font(ZervaFonts.text(14.5, .medium)).lineLimit(1).frame(height: 48)
    }

    private var results: some View {
        VStack(spacing: 0) {
            if pill.capturing { ownText }
            ForEach(Array((pill.listOpen ? pill.rows : Array(pill.rows.dropFirst(pill.selected).prefix(1))).enumerated()), id: \.offset) { index, row in
                line(row, big: !pill.listOpen || index == 0, chosen: !pill.listOpen || index == pill.selected)
            }
        }
        .padding(.top, 4)
    }

    /// Lines are counted, not named, so one name never shows through another while you type.
    private func line(_ row: PillRow, big: Bool, chosen: Bool) -> some View {
        Button(action: row.run) {
            HStack(spacing: 12) {
                tile(row)
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.title).font(ZervaFonts.text(15, .semibold)).foregroundStyle(chosen ? PillLook.cream : PillLook.cream.opacity(0.82)).lineLimit(1)
                    Text(row.text).font(ZervaFonts.text(12.5)).foregroundStyle(PillLook.quiet).lineLimit(1)
                }
                Spacer(minLength: 8)
                if !row.key.isEmpty { Text(row.key).font(ZervaFonts.text(13, .semibold)).foregroundStyle(chosen ? PillLook.coral : PillLook.quiet).lineLimit(1) }
                if chosen {
                    Text("return").font(ZervaFonts.text(12, .semibold)).foregroundStyle(PillLook.ink)
                        .padding(.horizontal, 10).frame(height: 26).background(PillLook.coral, in: RoundedRectangle(cornerRadius: 9))
                }
            }
            .padding(.horizontal, 12).frame(height: big ? 54 : 46)
            .background(pill.listOpen && chosen ? Color.white.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 15))
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(row.title). \(row.text)")
    }

    private func tile(_ row: PillRow) -> some View {
        Group {
            if let path = row.imagePath, let image = EzMeImageCache.load(contentsOfFile: path) { Image(nsImage: image).resizable().scaledToFill() }
            else if let web = row.webURL { WebsiteIcon(url: web, title: row.title, size: 20) }
            else { Image(systemName: row.symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(PillLook.coral) }
        }
        .frame(width: 34, height: 34).background(Color.white.opacity(0.10)).clipShape(RoundedRectangle(cornerRadius: 11))
    }

    private var talk: some View {
        HStack(spacing: 14) {
            PillWaves(level: pill.stage == .thinking ? 0.15 : pill.level).frame(width: 46, height: 28)
            Text(pill.words.isEmpty ? "Listening" : pill.words)
                .font(ZervaFonts.text(15, .medium)).foregroundStyle(pill.words.isEmpty ? PillLook.quiet : PillLook.cream)
                .lineLimit(2).truncationMode(.head).frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
        }
        .padding(.horizontal, 20).frame(maxHeight: .infinity)
    }

    /// Like the iPhone: the tick sits on one side of the notch and the word on the other.
    private func tick(_ text: String) -> some View {
        HStack {
            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(PillLook.green)
            Spacer(minLength: 0)
            Text(text).font(ZervaFonts.text(13, .semibold)).foregroundStyle(PillLook.cream)
        }
        .padding(.horizontal, 22).frame(maxHeight: .infinity)
    }
}

/// Bars that follow the voice.
struct PillWaves: View {
    var level: CGFloat
    var body: some View {
        TimelineView(.animation) { time in
            let t = time.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3.5) {
                ForEach(0..<7, id: \.self) { i in
                    let wave = 0.5 + 0.5 * sin(t * 9 + Double(i) * 1.15)
                    let shape = 1 - abs(Double(i) - 3) * 0.17
                    Capsule().fill(PillLook.coral).frame(width: 3.5, height: 4 + 24 * max(0.06, level) * CGFloat(shape * (0.35 + 0.65 * wave)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: Listening

/// Hold-to-talk. Uses the Mac's own speech recognition, on this Mac when it can.
@MainActor final class PillDictation {
    var onText: (String) -> Void = { _ in }
    var onLevel: (CGFloat) -> Void = { _ in }
    var onFail: (String) -> Void = { _ in }
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var text = ""
    private var token = 0
    private var finish: ((String) -> Void)?
    private var smooth: CGFloat = 0
    private var tapped = false

    func start() {
        token += 1
        let mine = token
        text = ""
        if KeyDoVoice.shared.phase != .off { KeyDoVoice.shared.stop(announce: false) }
        SpeechPermission.request { answer in
            Task { @MainActor in
                guard mine == self.token else { return }
                switch answer {
                case .ready: self.begin(mine)
                case .speechDenied: self.fail("Turn on Speech Recognition for KeyDo in System Settings.")
                case .micDenied: self.fail("Turn on the Microphone for KeyDo in System Settings.")
                }
            }
        }
    }

    private func begin(_ mine: Int) {
        let saved = UserDefaults.standard.string(forKey: VoiceKeys.locale) ?? ""
        let locale = Locale(identifier: saved.isEmpty ? Locale.current.identifier : saved)
        guard let recognizer = SFSpeechRecognizer(locale: locale) ?? SFSpeechRecognizer(), recognizer.isAvailable else { fail("Speech recognition isn’t available right now."); return }
        let audio = SFSpeechAudioBufferRecognitionRequest()
        audio.shouldReportPartialResults = true
        audio.taskHint = .dictation
        audio.addsPunctuation = true
        if recognizer.supportsOnDeviceRecognition { audio.requiresOnDeviceRecognition = true }
        request = audio
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        guard input.outputFormat(forBus: 0).sampleRate > 0 else { fail("No microphone was found."); return }
        Self.tap(input, audio) { [weak self] value in DispatchQueue.main.async { self?.push(value) } }
        tapped = true
        engine.prepare()
        do { try engine.start() } catch { fail("The microphone didn’t start. Try again."); return }
        task = recognizer.recognitionTask(with: audio) { [weak self] result, error in
            let words = result?.bestTranscription.formattedString, final = result?.isFinal ?? false, failed = error != nil
            Task { @MainActor in
                guard let self, mine == self.token else { return }
                if let words, !words.isEmpty { self.text = words; self.onText(words) }
                if final || failed { self.deliver() }
            }
        }
    }

    nonisolated private static func tap(_ input: AVAudioInputNode, _ request: SFSpeechAudioBufferRecognitionRequest, _ onLevel: @escaping @Sendable (Float) -> Void) {
        input.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
            request.append(buffer)
            guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            var sum: Float = 0
            for i in 0..<Int(buffer.frameLength) { sum += data[i] * data[i] }
            onLevel((sum / Float(buffer.frameLength)).squareRoot())
        }
    }

    private func push(_ rms: Float) {
        let now = CGFloat(max(0, min(1, (20 * log10(max(rms, 0.00001)) + 50) / 38)))
        smooth += (now - smooth) * (now > smooth ? 0.55 : 0.22)
        onLevel(smooth)
    }

    /// The key was let go: stop the microphone and give the recogniser a moment for its last words.
    func stop(_ done: @escaping (String) -> Void) {
        finish = done
        quiet()
        request?.endAudio()
        let mine = token
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_100_000_000)
            guard let self, mine == self.token else { return }
            self.deliver()
        }
    }
    func cancel() { token += 1; finish = nil; quiet(); task?.cancel(); task = nil; request = nil }

    private func deliver() {
        guard let finish else { return }
        self.finish = nil
        token += 1
        task?.cancel(); task = nil; request = nil
        finish(text)
    }
    private func quiet() { if engine.isRunning { engine.stop() }; if tapped { engine.inputNode.removeTap(onBus: 0); tapped = false }; smooth = 0; onLevel(0) }
    private func fail(_ message: String) { cancel(); onFail(message) }
}

// MARK: The two things the main screen does for the pill

/// Spoken words arrive here, and a message at the bottom of the window goes away by itself after four seconds.
struct PillGlue: ViewModifier {
    @Binding var notice: String
    let spoken: (String) -> Void
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .keydoPillSpoken)) { note in
                spoken(note.userInfo?["text"] as? String ?? "")
            }
            .task(id: notice) {
                guard !notice.isEmpty else { return }
                let shown = notice
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                if !Task.isCancelled, notice == shown { notice = "" }
            }
    }
}

// MARK: One look for every window

/// Sheets and extra windows used to follow the Mac's own light or dark setting, so text could vanish when KeyDo's look was the other one.
@MainActor enum KeyDoLookSync {
    private static var tokens: [NSObjectProtocol] = []
    static func start() {
        guard tokens.isEmpty else { return }
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.willBeginSheetNotification, UserDefaults.didChangeNotification] {
            tokens.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { apply() }
            })
        }
    }
    static func apply() {
        let wanted: NSAppearance.Name = Butter.isDark ? .darkAqua : .aqua
        for window in NSApp.windows where !(window is PillWindow) && !(window is NSPanel) {
            if window.appearance?.name != wanted { window.appearance = NSAppearance(named: wanted) }
            for sheet in window.sheets where sheet.appearance?.name != wanted { sheet.appearance = NSAppearance(named: wanted) }
        }
    }
}

/// EZME_PILL_PREVIEW=type,list,talk shows those states one after another, for the screenshots of the build machine.
@MainActor enum PillPreview {
    static func startIfAsked() {
        if keydoIslandDemo { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { MainActor.assumeIsolated { PillDemo.makeRoom() } } }
        guard let list = ProcessInfo.processInfo.environment["EZME_PILL_PREVIEW"], !list.isEmpty else { return }
        let names = list.split(separator: ",").map(String.init)
        for (index, name) in names.enumerated() {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(10 + index * 4) * 1_000_000_000)
                PillCenter.shared.preview(name)
            }
        }
    }
}

// MARK: The demo build

/// A separate app called "KeyDo Island" for trying the pill: its own data, sample shortcuts, no account and no updates.
/// The build script turns it on with KeyDoIslandDemo in Info.plist. The real KeyDo never has it.
let keydoIslandDemo = Bundle.main.object(forInfoDictionaryKey: "KeyDoIslandDemo") as? Bool ?? false

@MainActor enum PillDemo {
    static let shortcuts: [Clip] = [
        Clip(key: "/invoice", name: "Invoice follow-up", text: "Hi, a quick note on the invoice I sent last week. Could you let me know when to expect the payment? Happy to resend it if that helps. Thank you.", group: "Work"),
        Clip(key: "/christmas", name: "Out of office", text: "Merry Christmas! I’m away until 4 January and will reply to every message when I’m back.", group: "Work"),
        Clip(key: "/late", name: "Running late", text: "Sorry, I’m running ten minutes late. Please start without me, I’ll catch up.", group: "Work"),
        Clip(key: "/thanks", name: "Thank you", text: "Thank you so much for this. It made my day.", group: "Personal"),
        Clip(key: "/meet", name: "Meeting times", text: "I’m free on Tuesday at 11 or Wednesday at 3. Which suits you better?", group: "Work"),
        Clip(key: "/sign", name: "Email sign-off", text: "Best regards,\nYour Name", group: "Work"),
        Clip(key: "/address", name: "Address", text: "221 Harbour Street, Apt 4B, Brooklyn, NY 11201", group: "Personal"),
    ]

    /// Two KeyDos would both answer the backslash key, so the demo asks to close the real one while it is open.
    static func makeRoom() {
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: "com.ezme.mac")
        guard !others.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = "Close your normal KeyDo while you try this one?"
        alert.informativeText = "Both would answer the \\ key at the same time. Your shortcuts are safe. Open KeyDo again whenever you like."
        alert.addButton(withTitle: "Close KeyDo")
        alert.addButton(withTitle: "Not now")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { for app in others { app.terminate() } }
    }
}
