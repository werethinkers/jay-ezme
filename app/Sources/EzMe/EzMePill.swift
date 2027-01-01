// KeyDo's Dynamic Island: one black pill that changes shape. It floats just below the notch, at the bottom of the screen,
// or grows out of the notch itself (Settings, Island).
//
//   tap \ and type      the best matches open under the text cursor (EzMeMini.swift), or on the pill when an app hides its cursor
//   hold \ or fn, talk   the pill shows your voice; let go and it is typed or done (EzMeTalk.swift)
//   \\, fn twice, Speak  hands free: one press stops it
//   point at it         it opens with Speak, Clipboard, Cards and Tools, small helpers, your shelf and the last things you copied
//   drag files to it    they wait on the shelf until you drag them out again
//   a timer is running  the time left stays on it, and it rings there
//   done                a tick, then it is small again
//
// It is always the same window and the same shape, so nothing jumps: only the size and the words inside change.
// Screens that need a form (cards, image studio, prompt composer, voice commands) still open the full popup.
import SwiftUI
import AppKit
import AVFoundation
import Speech
import Combine
import UniformTypeIdentifiers

enum PillLook {
    static let key = "keydoPill"
    static let hoverKey = "keydoPillHover"
    static var hoverOn: Bool { on && (UserDefaults.standard.object(forKey: hoverKey) as? Bool ?? true) }
    static var on: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
    static let coral = Color(red: 0.988, green: 0.467, blue: 0.302)
    static let cream = Color.white
    static let quiet = Color(red: 0.710, green: 0.741, blue: 0.765)
    static let ink = Color(red: 0.114, green: 0.125, blue: 0.133)
    static let green = Color(red: 0.420, green: 0.860, blue: 0.620)
    static let panel = Color(red: 0.086, green: 0.094, blue: 0.106)
    static let morph = Animation.spring(response: 0.34, dampingFraction: 0.86)
    static let leave = Animation.spring(response: 0.28, dampingFraction: 0.98)
}

/// Where the pill lives. On the notch it hides behind the camera; in the other two places a small bar stays visible.
enum PillPlace: String, CaseIterable {
    case below, notch, bottom
    static let key = "keydoIslandPlace"
    static var now: PillPlace { PillPlace(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .bottom }
    var floats: Bool { self != .notch }
    /// Clear room around a floating pill, for its shadow.
    static let air: CGFloat = 16
    /// The resting bar. It is always visible: a little larger at the bottom, where nothing is in its way.
    static var bar: CGSize { now == .bottom ? CGSize(width: 78, height: 24) : CGSize(width: 66, height: 17) }
    /// From the menu bar, or from the bottom of the screen.
    static var gap: CGFloat { now == .bottom ? 8 : 2 }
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
    var run: () -> Void
}

@MainActor final class PillCenter: ObservableObject {
    static let shared = PillCenter()
    enum Stage: Equatable { case rest, live, home, shelf, typing, listening, thinking, voice, choose, done(String), note(String), offer(String), alarm(String) }
    /// Where the list is while someone types: under the cursor, or on the pill.
    enum List { case looking, cursor, pill }


    @Published private(set) var stage: Stage = .rest { didSet { if stage != .typing, oldValue == .typing { KDMini.shared.hide() } } }
    @Published private(set) var list: List = .pill
    /// Listening hands free, so the pill says how to stop.
    @Published private(set) var handsFree = false
    /// The button on an offer, such as "Type it instead".
    private(set) var offered: (title: String, run: () -> Void)?
    @Published private(set) var rows: [PillRow] = []
    @Published private(set) var typed = ""
    @Published var selected = 0
    @Published private(set) var listOpen = false
    @Published private(set) var words = ""
    /// How loud it is now. Its own object, so only the moving bars are drawn again and not the whole pill.
    let sound = PillSound()
    private var level: CGFloat { get { sound.level } set { sound.level = newValue } }
    /// The notch of the screen the pill is on. Without a notch the pill grows out of the top edge.
    @Published private(set) var notch = CGSize(width: 0, height: 0)
    @Published private(set) var spot: PillPlace = .now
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
    private var opening = 0

    var isListening: Bool { stage == .listening || stage == .thinking || stage == .voice }

    /// The row for a sentence KeyDo can act on.
    static func command(_ words: String, run: @escaping () -> Void) -> PillRow? {
        switch KDUnderstand.decide(words, clips: [], strict: true) {
        case .card(let card): return PillRow(id: "do", title: card.name.isEmpty ? card.occasionTitle + " card" : card.occasionTitle + " card for " + card.name, text: "Make it", key: "", symbol: "birthday.cake", run: run)
        case .made(let made):
            if case .poster(let poster) = made { return PillRow(id: "do", title: "Make a poster", text: poster.title, key: "", symbol: "photo", run: run) }
            if case .card(let card) = made { return PillRow(id: "do", title: "Make a card", text: card.name, key: "", symbol: "birthday.cake", run: run) }
            return PillRow(id: "do", title: "Make an invoice", text: "", key: "", symbol: "doc.text", run: run)
        case .make(let kind, let about): return PillRow(id: "do", title: KDMake.title(kind), text: about, key: "", symbol: KDMake.symbol(kind), run: run)
        case .handy: return KDHandyRunner.preview(words).map { PillRow(id: "do", title: $0.title, text: $0.line, key: "", symbol: $0.symbol, run: run) }
        case .tool(let tool): return PillRow(id: "do", title: tool.title, text: tool.line, key: "", symbol: tool.symbol, run: run)
        case .box(let id, let values):
            guard let tool = KDToolBox.tool(id) else { return nil }
            // A small sum shows its answer before Return is pressed.
            if tool.kind == "js", tool.live, !values.isEmpty, let answer = KDToolBox.run(id, values)["text"] as? String { return PillRow(id: "do", title: answer.components(separatedBy: "\n")[0], text: tool.name, key: "", symbol: tool.symbol, run: run) }
            return PillRow(id: "do", title: KDBoxStore.shared.name(tool), text: tool.line, key: "", symbol: tool.symbol, run: run)
        default: return nil
        }
    }
    static func owns(_ panel: NSPanel?) -> Bool { panel != nil && panel === shared.window }

    private init() {
        window = PillWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 520), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.contentView = KDStillView(PillHostingView(rootView: PillView(pill: self)))
        NotificationCenter.default.publisher(for: .miniJMoveSelection).receive(on: DispatchQueue.main).sink { [weak self] note in
            self?.move(note.userInfo?["delta"] as? Int ?? 0)
        }.store(in: &bag)
        NotificationCenter.default.publisher(for: .miniJRunSelected).receive(on: DispatchQueue.main).sink { [weak self] _ in self?.runSelected() }.store(in: &bag)
        followVoice()
        KDTimers.shared.$items.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.liveChanged() }.store(in: &bag)
    }

    // MARK: Something is running

    /// What the pill goes back to when it has nothing to say.
    private var idle: Stage { KDTimers.shared.items.isEmpty ? .rest : .live }

    private func liveChanged() {
        guard PillLook.on else { return }
        if stage == .rest, idle == .live {
            leaveWork?.cancel()
            window.ignoresMouseEvents = true
            if !isCovering { place(); window.orderFrontRegardless() }
            withAnimation(PillLook.morph) { stage = .live }
            recheckHome()
        } else if stage == .live, idle == .rest {
            leave(after: 0)
        }
    }

    /// A timer is over. It stays until it is pressed, or for twenty seconds.
    func ring(_ text: String) {
        guard PillLook.on else { return }
        leaveWork?.cancel()
        place()
        window.ignoresMouseEvents = false
        window.orderFrontRegardless()
        withAnimation(PillLook.morph) { stage = .alarm(text) }
        leave(after: 20)
    }
    func dismiss() { leave(after: 0) }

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
        list = .looking
        stage = .typing
        opening += 1
        let turn = opening, top = NSScreen.screens.first?.frame.maxY ?? 0
        // Ask where the cursor is without holding up the keys. Without an answer the pill shows the list.
        DispatchQueue.global(qos: .userInteractive).async {
            let caret = KDCaret.find(screenTop: top)
            DispatchQueue.main.async { MainActor.assumeIsolated { PillCenter.shared.showList(caret, turn) } }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) { [weak self] in MainActor.assumeIsolated { self?.showList(nil, turn) } }
        watchHold()
    }

    private func showList(_ caret: NSRect?, _ turn: Int) {
        guard turn == opening, stage == .typing, list == .looking else { return }
        if let caret, NSScreen.screens.contains(where: { $0.frame.contains(NSPoint(x: caret.midX, y: caret.midY)) }) {
            list = .cursor
            KDMini.shared.show(at: caret)
            return
        }
        place()
        window.ignoresMouseEvents = false
        window.orderFrontRegardless()
        withAnimation(.easeOut(duration: 0.1)) { list = .pill }
    }
    private var searchBag = Set<AnyCancellable>()

    /// Called when the popup closes. If a paste follows straight away the pill goes to its tick without shrinking first.
    func settle() {
        stopHold()
        searchBag.removeAll()
        // The rows stay on screen for the last moment, so the pill goes straight to its tick and never blinks in between.
        select = nil
        window.ignoresMouseEvents = true
        leave(after: 0.18)
    }

    func done(_ text: String = "Pasted") {
        guard PillLook.on else { return }
        if !window.isVisible || stage == .rest { place(); window.orderFrontRegardless() }
        window.ignoresMouseEvents = true
        withAnimation(PillLook.morph) { stage = .done(text) }
        leave(after: 0.95)
    }

    func say(_ text: String) {
        guard PillLook.on else { return }
        window.ignoresMouseEvents = true
        if !window.isVisible || stage == .rest { place(); window.orderFrontRegardless() }
        withAnimation(PillLook.morph) { stage = .note(text) }
        // Longer words need longer to read.
        leave(after: max(3.2, min(7, Double(text.count) / 14)))
    }

    /// Something was done with the words, and there is one other thing that could have been meant.
    func offer(_ text: String, _ button: String, stay: Double = 7, run: @escaping () -> Void) {
        guard PillLook.on else { return }
        offered = (button, { [weak self] in self?.leave(after: 0); run() })
        if !window.isVisible || stage == .rest { place(); window.orderFrontRegardless() }
        window.ignoresMouseEvents = false
        withAnimation(PillLook.morph) { stage = .offer(text) }
        leave(after: stay)
    }

    /// A few names came close. One press picks one.
    private(set) var chooseTitle = "Did you mean?"
    func choose(_ found: [PillRow], title: String = "Did you mean?", stay: Double = 9) {
        guard PillLook.on, !found.isEmpty else { return }
        chooseTitle = title
        rows = found.map { row in var own = row; own.run = { [weak self] in self?.leave(after: 0); row.run() }; return own }
        selected = -1
        if !window.isVisible || stage == .rest { place(); window.orderFrontRegardless() }
        window.ignoresMouseEvents = false
        withAnimation(PillLook.morph) { stage = .choose }
        leave(after: stay)
    }

    private func leave(after delay: Double) {
        leaveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.window.ignoresMouseEvents = true
            let next = self.idle
            withAnimation(PillLook.leave) { self.stage = next }
            guard next == .rest else { self.recheckHome(); return }
            let gone = DispatchWorkItem { [weak self] in
                guard let self, self.stage == .rest else { return }
                self.goHome()
            }
            self.leaveWork = gone
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.42, execute: gone)
        }
        leaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// The screen the pill waits on: the built-in one with the notch, or the main one.
    private static var homeScreen: NSScreen? { NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.screens.first }

    /// At rest: gone behind the notch, or a small bar where it floats.
    private func goHome() {
        guard PillLook.hoverOn, PillPlace.now.floats, !isCovering else { window.orderOut(nil); return }
        place(on: Self.homeScreen)
        // The waiting bar stays off full-screen films, games and slides. It still comes there when it is called.
        if KDQuiet.on { window.collectionBehavior.remove(.fullScreenAuxiliary) }
        window.ignoresMouseEvents = true
        window.orderFrontRegardless()
    }

    /// True when KeyDo's own window is behind the bar. The bar would sit on that window's buttons, and everything on it is one press away there.
    private var isCovering: Bool {
        guard PillPlace.now == .below, NSApp.isActive, let screen = Self.homeScreen else { return false }
        let bar = NSRect(x: screen.frame.midX - PillPlace.bar.width / 2, y: screen.visibleFrame.maxY - PillPlace.gap - PillPlace.bar.height, width: PillPlace.bar.width, height: PillPlace.bar.height)
        return NSApp.windows.contains { !($0 is NSPanel) && $0.isVisible && !$0.isMiniaturized && $0.styleMask.contains(.titled) && $0.frame.intersects(bar) }
    }
    private var homeCheck: DispatchWorkItem?

    /// KeyDo came to the front or went away, or one of its windows moved.
    private func recheckHome() {
        homeCheck?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.placeHotspot()
            if self.stage == .rest { self.goHome() }
            if self.stage == .live {
                if self.isCovering { self.window.orderOut(nil) } else if !self.window.isVisible { self.place(on: Self.homeScreen); self.window.ignoresMouseEvents = true; self.window.orderFrontRegardless() }
            }
        }
        homeCheck = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    /// A setting about the pill changed.
    func placeChanged() {
        homeTimer?.invalidate(); homeTimer = nil
        leaveWork?.cancel()
        stage = PillLook.on ? idle : .rest
        placeHotspot()
        if stage == .rest { goHome() } else { place(on: Self.homeScreen); window.ignoresMouseEvents = true; window.orderFrontRegardless() }
    }

    /// The part of the screen the pill covers. It grows down from the top, or up from the bottom.
    private func area(_ size: CGSize) -> NSRect {
        let frame = window.frame, x = frame.midX - size.width / 2
        switch spot {
        case .notch: return NSRect(x: x, y: frame.maxY - size.height, width: size.width, height: size.height)
        // The notch above it counts too, so the pointer can come from there.
        case .below: return NSRect(x: x, y: frame.maxY - PillPlace.air - size.height, width: size.width, height: size.height + PillPlace.gap + 40)
        case .bottom: return NSRect(x: x, y: frame.minY + PillPlace.air, width: size.width, height: size.height)
        }
    }

    private func place(on chosen: NSScreen? = nil) {
        if !window.collectionBehavior.contains(.fullScreenAuxiliary) { window.collectionBehavior.insert(.fullScreenAuxiliary) }
        let screen = chosen ?? NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
        guard let screen else { return }
        spot = .now
        if spot.floats {
            notch = .zero
            let frame = window.frame, room = screen.visibleFrame
            let y = spot == .below ? room.maxY - PillPlace.gap + PillPlace.air - frame.height : room.minY + PillPlace.gap - PillPlace.air
            window.setFrameOrigin(NSPoint(x: screen.frame.midX - frame.width / 2, y: y))
            return
        }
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
            // "\ birthday card for Emma" in plain words: the command itself is the first row.
            if query.contains(" ") || search.phraseMode, let row = PillCenter.command(query, run: { [weak self] in self?.select?(Clip(key: "/keydo-do", name: "KeyDo", text: query, group: "KeyDo"), false) }) { next.append(row) }
            // A tool whose short word was typed in full comes first, then the person's shortcuts, then more tools.
            let small = query.count > 1 && !search.phraseMode ? KDToolBox.find(query, most: 4) : []
            func boxed(_ tool: KDBoxTool) -> PillRow { PillRow(id: "x-" + tool.id, title: KDBoxStore.shared.name(tool), text: tool.line, key: "", symbol: tool.symbol, run: { [weak self] in self?.select?(Clip(key: "/keydo-tool", name: tool.name, text: tool.id, group: "KeyDo"), false) }) }
            let exact = small.first { KDBoxStore.shared.code($0).dropFirst().lowercased() == query.lowercased() }
            if let exact, !search.results.contains(where: { displayTrigger($0.key).dropFirst().lowercased() == query.lowercased() }) { next.append(boxed(exact)) }
            for clip in search.results.prefix(5) { next.append(row(clip)) }
            // "\\tip 84": the tool with what goes in. A shortcut of the person's own always goes first.
            if next.isEmpty, query.contains(" "), let meant = KDToolBox.typed(query), let tool = KDToolBox.tool(meant.id) {
                let answer = tool.kind == "js" && tool.live ? (KDToolBox.run(meant.id, meant.values)["text"] as? String)?.components(separatedBy: "\n").first : nil
                next.append(PillRow(id: "do", title: answer ?? KDBoxStore.shared.name(tool), text: answer == nil ? tool.line : tool.name, key: "", symbol: tool.symbol, run: { [weak self] in self?.select?(Clip(key: "/keydo-tool", name: tool.name, text: KDBoxDo.pack(meant.id, meant.values), group: "KeyDo"), false) }))
            }
            for tool in small where tool.id != exact?.id && next.count < 4 { next.append(boxed(tool)) }
            if !query.isEmpty {
                for tool in KDCatalog.find(query).prefix(2) where next.count < 5 && query.count > 1 {
                    next.append(PillRow(id: "t-" + tool.id, title: tool.title, text: tool.line, key: "", symbol: tool.symbol, run: { [weak self] in self?.select?(Clip(key: "/keydo-do", name: "KeyDo", text: "open " + tool.title, group: "KeyDo"), false) }))
                }
                for card in EzMeSearchSources.builderApps(matching: query).prefix(2) where next.count < 5 {
                    next.append(PillRow(id: "b-" + card.name, title: card.name, text: card.detail, key: "", symbol: "wand.and.stars", run: { [weak self] in self?.openBuilder(card.name) }))
                }
                for site in EzMeSearchSources.sites(matching: query).prefix(2) where next.count < 5 {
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
        // The same number of rows: only the words change, at once. Otherwise the shape moves, so that is animated.
        let sameShape = min(KDMiniList.most, rows.count) == min(KDMiniList.most, next.count)
        let change = { [self] in
            rows = next
            selected = min(selected, max(0, next.count - 1))
            listOpen = next.count > 1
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
        let count = min(KDMiniList.most, rows.count)
        withAnimation(.easeOut(duration: 0.08)) { selected = (selected + delta + count) % count }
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
                if KDTalk.shared.on {
                    if !down { self.stopHold(); KDTalk.shared.finish() }
                } else if !down || self.stage != .typing {
                    self.stopHold()
                } else if Date().timeIntervalSince(began) > 0.24, self.typed.isEmpty {
                    MiniJAppDelegate.current?.triggerTracking = false
                    KDTalk.shared.begin(.hold, remove: 1)
                }
            }
        }
    }
    private func stopHold() { holdTimer?.invalidate(); holdTimer = nil; keydoTriggerHeld = false }
    private static func isDown(_ key: Int64) -> Bool { CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(key)) }

    // MARK: Talking (EzMeTalk.swift does the listening)

    func listen(open: Bool) {
        guard PillLook.on else { return }
        homeTimer?.invalidate(); homeTimer = nil
        leaveWork?.cancel()
        words = ""; level = 0
        handsFree = open
        place()
        window.ignoresMouseEvents = false
        window.orderFrontRegardless()
        withAnimation(PillLook.morph) { stage = .listening }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
    func hear(_ text: String) { if stage == .listening || stage == .thinking { words = text } }
    func hear(level value: CGFloat) { if stage == .listening { level = value } }
    func think() { level = 0; if stage == .listening { withAnimation(PillLook.morph) { stage = .thinking } } }
    /// The words are handed over. If nothing else shows on the pill straight away, it goes back to its small bar.
    func settleTalk() { if stage == .listening || stage == .thinking { leave(after: 0.12) } }

    // MARK: Speaking a command

    /// KeyDo's command microphone (Speak, the mic button, \\) shows here, whatever app is in front.
    private func followVoice() {
        let voice = KeyDoVoice.shared
        voice.$phase.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.voiceChanged() }.store(in: &bag)
        voice.$partial.receive(on: DispatchQueue.main).sink { [weak self] text in
            guard let self, self.stage == .voice, !text.isEmpty else { return }
            self.words = text
        }.store(in: &bag)
        voice.$level.receive(on: DispatchQueue.main).sink { [weak self] value in
            guard let self, self.stage == .voice else { return }
            self.level = value
        }.store(in: &bag)
        voice.$errorMessage.receive(on: DispatchQueue.main).sink { [weak self] text in
            guard let self, PillLook.on, !text.isEmpty, voice.context == .app else { return }
            self.say(text)
        }.store(in: &bag)
    }

    private func voiceChanged() {
        guard PillLook.on else { return }
        let voice = KeyDoVoice.shared
        if voice.phase == .listening, voice.context == .app, !voice.wakeOnly, voice.sentenceSink == nil {
            guard stage != .voice else { return }
            leaveWork?.cancel()
            words = ""; level = 0
            place()
            window.ignoresMouseEvents = false
            window.orderFrontRegardless()
            withAnimation(PillLook.morph) { stage = .voice }
        } else if stage == .voice {
            leave(after: 0.12)
        }
    }

    // MARK: Pointing at it

    private var hotspot: NSPanel?
    private var homeTimer: Timer?
    private var outsideSince: Date?

    /// A clear strip over the notch or the small bar. Resting the pointer on it opens the pill; everything beside it stays free.
    func installHotspot() {
        guard hotspot == nil else { return }
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        let spot = PillHotspot(frame: .zero)
        spot.onRest = { [weak self] in self?.openHome() }
        spot.onDrag = { [weak self] in self?.openHome(shelf: true) }
        spot.onDrop = { [weak self] files in self?.keep(files) }
        panel.contentView = spot
        hotspot = panel
        placeHotspot()
        panel.orderFrontRegardless()
        if stage == .rest { goHome() }
        for name in [NSApplication.didChangeScreenParametersNotification, NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification,
                     NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification, NSWindow.willCloseNotification, NSWindow.didBecomeMainNotification, .keydoMainWindowHidden] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                // The pill's own window moves often and never matters here.
                if note.object is NSPanel { return }
                MainActor.assumeIsolated { self?.recheckHome() }
            }
        }
    }

    private func placeHotspot() {
        // The built-in display has the notch. Without one, a short strip at the middle of the top edge does the same job.
        guard let panel = hotspot, let screen = Self.homeScreen else { return }
        // The strip would catch the pointer over a film or a game, so there it stays away too.
        if KDQuiet.on { panel.collectionBehavior.remove(.fullScreenAuxiliary) } else { panel.collectionBehavior.insert(.fullScreenAuxiliary) }
        if PillPlace.now.floats {
            // As little as possible, so nothing under it is hard to press: the bar, and the notch above it where nothing else can be.
            let bar = PillPlace.bar, room = screen.visibleFrame, wide = bar.width + 8, x = screen.frame.midX - wide / 2
            let hidden = isCovering, notched = screen.safeAreaInsets.top > 0
            if PillPlace.now == .bottom {
                panel.setFrame(NSRect(x: x, y: room.minY, width: wide, height: PillPlace.gap + bar.height + 3), display: true)
            } else {
                let low = hidden ? screen.frame.maxY - screen.safeAreaInsets.top : room.maxY - PillPlace.gap - bar.height - 2
                let high = notched ? screen.frame.maxY : room.maxY
                panel.setFrame(NSRect(x: x, y: min(low, high), width: wide, height: max(1, high - low)), display: true)
            }
            if hidden && !notched { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
            return
        }
        panel.orderFrontRegardless()
        var size = CGSize(width: 150, height: 5)
        if screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            size = CGSize(width: max(120, screen.frame.width - left.width - right.width), height: screen.safeAreaInsets.top)
        }
        panel.setFrame(NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height, width: size.width, height: size.height), display: true)
    }

    func openHome(shelf: Bool = false) {
        guard shelf ? PillLook.on : PillLook.hoverOn, stage == .rest || stage == .live, !window.isVisible || window.ignoresMouseEvents else { return }
        leaveWork?.cancel()
        place()
        window.ignoresMouseEvents = false
        window.orderFrontRegardless()
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        withAnimation(PillLook.morph) { stage = shelf ? .shelf : .home }
        outsideSince = nil
        homeTimer?.invalidate()
        homeTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.watchPointer() }
        }
    }

    /// The pill folds away a moment after the pointer leaves it.
    private func watchPointer() {
        guard stage == .home || stage == .shelf else { homeTimer?.invalidate(); homeTimer = nil; return }
        if area(PillView.size(of: self)).insetBy(dx: -14, dy: -14).contains(NSEvent.mouseLocation) { outsideSince = nil; return }
        if outsideSince == nil { outsideSince = Date() }
        if Date().timeIntervalSince(outsideSince ?? Date()) > 0.32 { closeHome() }
    }

    func closeHome() {
        homeTimer?.invalidate(); homeTimer = nil
        guard stage == .home || stage == .shelf else { return }
        leave(after: 0)
    }

    /// Files were let go over the pill.
    func keep(_ files: [URL]) {
        homeTimer?.invalidate(); homeTimer = nil
        guard !files.isEmpty else { closeHome(); return }
        KDShelf.shared.add(files)
        done(files.count == 1 ? "On the shelf" : "\(files.count) on the shelf")
    }

    /// Opens a KeyDo page from the pill and brings the window forward.
    func goTo(_ section: String) {
        closeHome()
        KDMainWindow.show()
        NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": section])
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
            listOpen = true; selected = 0; rows = sample; typed = "ad"; list = .pill
            switch name {
            case "open": rows = []; typed = ""; stage = .typing
            case "type": stage = .typing
            case "list": listOpen = true; selected = 1; stage = .typing
            case "sum": rows = [PillRow(id: "s", title: "62", text: "186/3", key: "", symbol: "equal", run: {})]; typed = "186/3"; stage = .typing
            case "talk": words = "Thanks everyone, let’s meet on Monday at ten"; level = 0.7; handsFree = false; stage = .listening
            case "hands": words = "Make a birthday card for Emma"; level = 0.7; handsFree = true; stage = .listening
            case "offer": offered = ("Type it instead", {}); stage = .offer("Birthday card for Emma")
            case "choose": selected = -1; stage = .choose
            case "done": stage = .done("Pasted")
            case "home": stage = .home
            case "shelf": stage = .shelf
            case "alarm": stage = .alarm("Call home")
            case "live": stage = .live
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
        let fromTop = isFlipped ? local.y : bounds.height - local.y, place = PillCenter.shared.spot
        let depth = place == .notch ? fromTop : (place == .below ? fromTop : bounds.height - fromTop) - PillPlace.air
        guard depth >= 0, depth <= size.height, abs(local.x - bounds.midX) <= size.width / 2 else { return nil }
        return super.hitTest(point)
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// MARK: The shape

/// On the notch: square at the top with small outward curves into the screen edge, round at the bottom. Floating: round all over.
struct PillShape: Shape {
    var radius: CGFloat
    var ear: CGFloat
    var floats = false
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(radius, ear) }
        set { radius = newValue.first; ear = newValue.second }
    }
    func path(in rect: CGRect) -> Path {
        if floats { return RoundedRectangle(cornerRadius: max(0, min(radius, rect.height / 2, rect.width / 2)), style: .continuous).path(in: rect) }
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

    private static func resting(_ pill: PillCenter) -> CGSize { pill.spot.floats ? PillPlace.bar : CGSize(width: pill.notch.width, height: pill.notch.height) }

    static func size(of pill: PillCenter) -> CGSize {
        let n = pill.notch, top = n.height
        switch pill.stage {
        case .rest: return resting(pill)
        case .live: return n.height > 0 ? CGSize(width: n.width + 176, height: n.height) : CGSize(width: 180, height: 32)
        case .home:
            let copied = min(3, KeyDoClipboard.shared.openEntries.count), waiting = KDShelf.shared.files.isEmpty ? 0 : 1, timers = min(2, KDTimers.shared.items.count)
            return CGSize(width: max(n.width + 300, 500), height: top + 144 + CGFloat(timers) * 44 + CGFloat(waiting) * 74 + (copied > 0 ? CGFloat(copied) * 38 + 10 : 0))
        case .shelf: return CGSize(width: max(n.width + 220, 420), height: top + 118)
        case .alarm: return CGSize(width: max(n.width + 260, 460), height: top + 66)
        case .voice: return CGSize(width: max(n.width + 300, 520), height: top + (pill.words.count > 44 ? 84 : 66))
        case .typing:
            // While the list is under the cursor the pill stays small.
            guard pill.list == .pill else { return resting(pill) }
            return CGSize(width: max(n.width + 120, KDMini.width + 24), height: top + KDMiniList.height(pill) + 4)
        case .choose: return CGSize(width: max(n.width + 120, KDMini.width + 24), height: top + 30 + CGFloat(min(KDMiniList.most, pill.rows.count)) * KDMiniList.row + 12)
        case .listening, .thinking: return CGSize(width: max(n.width + 180, pill.words.isEmpty ? 250 : 380), height: top + (pill.words.count > 40 ? 60 : 44) + (pill.handsFree ? 16 : 0))
        case .offer: return CGSize(width: max(n.width + 220, 420), height: top + 46)
        case .done: return n.height > 0 ? CGSize(width: n.width + 190, height: n.height) : CGSize(width: 190, height: 40)
        case .note: return CGSize(width: max(n.width + 200, 430), height: top + 48)
        }
    }

    var body: some View {
        let size = Self.size(of: pill), flat = pill.stage == .rest || (pill.stage == .typing && pill.list != .pill), floats = pill.spot.floats
        let shape = PillShape(radius: floats ? (size.height > 60 ? 20 : 30) : flat ? 10 : size.height > 44 ? 24 : 14, ear: flat ? 4 : 8, floats: floats)
        VStack(spacing: 0) {
            if pill.spot == .bottom { Spacer(minLength: 0) }
            ZStack(alignment: .top) {
                Color.black
                content.padding(.top, isBeside ? 0 : pill.notch.height)
                    .frame(width: size.width, height: size.height, alignment: .top)
            }
            .frame(width: size.width + (floats ? 0 : 16), height: size.height)
            .clipShape(shape)
            // A thin light edge, so a floating pill can be seen on a black window too.
            .overlay { if floats { shape.stroke(Color.white.opacity(flat ? 0.34 : 0.16), lineWidth: 1) } }
            .shadow(color: .black.opacity(flat || pill.stage == .live ? 0 : 0.34), radius: floats ? 14 : 22, y: floats ? 5 : 10)
            .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in PillView.take(providers) }
            if pill.spot != .bottom { Spacer(minLength: 0) }
        }
        .padding(.vertical, floats ? PillPlace.air : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: pill.spot == .bottom ? .bottom : .top)
        .animation(reduceMotion ? .easeOut(duration: 0.12) : nil, value: pill.stage)
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
    }
    /// These sit on both sides of the notch and not under it.
    private var isBeside: Bool { if case .done = pill.stage { return true }; return pill.stage == .live }

    /// Files dropped on the open pill.
    private static func take(_ providers: [NSItemProvider]) -> Bool {
        let group = DispatchGroup()
        let found = PillDrop()
        for provider in providers {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { found.add(url) }
                group.leave()
            }
        }
        group.notify(queue: .main) { MainActor.assumeIsolated { PillCenter.shared.keep(found.all) } }
        return !providers.isEmpty
    }

    @ViewBuilder private var content: some View {
        switch pill.stage {
        case .rest: rest
        case .typing:
            if pill.list == .pill { KDMiniList(pill: pill).padding(.horizontal, 6).padding(.top, 2).transition(.opacity) } else { rest }
        case .choose:
            VStack(spacing: 0) {
                Text(pill.chooseTitle).font(ZervaFonts.text(12, .semibold)).foregroundStyle(PillLook.quiet).frame(height: 30)
                ForEach(Array(pill.rows.prefix(KDMiniList.most).enumerated()), id: \.offset) { _, row in KDMiniRow(row: row, chosen: false) }
            }
            .padding(.horizontal, 10).padding(.top, 2).transition(.opacity)
        case .offer(let text):
            HStack(spacing: 10) {
                Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(PillLook.green)
                Text(text).font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(PillLook.cream).lineLimit(1)
                Spacer(minLength: 6)
                if let offered = pill.offered {
                    Button(action: offered.run) {
                        Text(offered.title).font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(PillLook.cream).padding(.horizontal, 12).frame(height: 28)
                            .background(Color.white.opacity(0.16), in: Capsule()).contentShape(Capsule())
                    }.buttonStyle(.plain)
                }
            }
            .padding(.leading, 18).padding(.trailing, 9).frame(height: 46).transition(.opacity)
        case .live: PillLive().transition(.opacity)
        case .shelf:
            VStack(spacing: 8) {
                Image(systemName: "tray.and.arrow.down.fill").font(.system(size: 26, weight: .semibold)).foregroundStyle(PillLook.coral)
                Text("Drop it here. Drag it out when you need it.").font(ZervaFonts.text(14, .semibold)).foregroundStyle(PillLook.cream)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).transition(.opacity)
        case .alarm(let text):
            Button { pill.dismiss() } label: {
                HStack(spacing: 14) {
                    Image(systemName: "bell.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(PillLook.ink).frame(width: 40, height: 40).background(PillLook.coral, in: Circle())
                    Text(text).font(ZervaFonts.text(16, .bold)).foregroundStyle(PillLook.cream).lineLimit(1)
                    Spacer(minLength: 8)
                    Text("OK").font(ZervaFonts.text(14, .bold)).foregroundStyle(PillLook.cream).padding(.horizontal, 16).frame(height: 34).background(Color.white.opacity(0.16), in: Capsule())
                }
                .padding(.horizontal, 16).frame(height: 66).contentShape(Rectangle())
            }
            .buttonStyle(.plain).transition(.opacity)
        case .home: PillHome(pill: pill).transition(.opacity)
        case .listening, .thinking: talk.transition(.opacity)
        case .voice: command.transition(.opacity)
        case .done(let text): tick(text).transition(.opacity)
        case .note(let text):
            Text(text).font(ZervaFonts.text(14, .medium)).foregroundStyle(PillLook.cream).lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 22).frame(height: 48).transition(.opacity)
        }
    }

    /// KeyDo's key and three quiet marks. Enough to find it, not enough to notice while working.
    @ViewBuilder private var rest: some View {
        if pill.spot.floats {
            let tall = PillPlace.bar.height
            HStack(spacing: 4) {
                KDSlash().fill(PillLook.coral).frame(width: tall * 0.34, height: tall * 0.46)
                ForEach(0..<3, id: \.self) { i in Capsule().fill(Color.white.opacity(0.62)).frame(width: 2.5, height: tall * [0.22, 0.42, 0.28][i]) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).transition(.opacity)
        } else { Color.clear }
    }

    private var talk: some View {
        HStack(spacing: 11) {
            PillWaves(sound: pill.sound, still: pill.stage == .thinking).frame(width: 34, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(pill.words.isEmpty ? "Listening" : pill.words)
                    .font(ZervaFonts.text(13.5, .medium)).foregroundStyle(pill.words.isEmpty ? PillLook.quiet : PillLook.cream)
                    .lineLimit(2).truncationMode(.head)
                if pill.handsFree, pill.stage == .listening { Text("Press \\ or fn to stop").font(ZervaFonts.text(11.5)).foregroundStyle(PillLook.quiet).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if pill.handsFree, pill.stage == .listening {
                Button { KDTalk.shared.finish() } label: {
                    Image(systemName: "stop.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(PillLook.ink)
                        .frame(width: 28, height: 28).background(PillLook.coral, in: Circle()).contentShape(Circle())
                }
                .buttonStyle(.plain).help("Stop listening").accessibilityLabel("Stop listening")
            }
        }
        .padding(.leading, 16).padding(.trailing, 10).frame(maxHeight: .infinity)
    }

    /// The command microphone: the words as they are heard, and a way to stop.
    private var command: some View {
        HStack(spacing: 14) {
            PillWaves(sound: pill.sound).frame(width: 46, height: 28)
            Text(pill.words.isEmpty ? "Say what you need. Try \u{201C}birthday card for Emma\u{201D}" : pill.words)
                .font(ZervaFonts.text(15, .medium)).foregroundStyle(pill.words.isEmpty ? PillLook.quiet : PillLook.cream)
                .lineLimit(2).truncationMode(.head).frame(maxWidth: .infinity, alignment: .leading)
            Button { KeyDoVoice.shared.stop(announce: false) } label: {
                Image(systemName: "stop.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(PillLook.ink)
                    .frame(width: 30, height: 30).background(PillLook.coral, in: Circle()).contentShape(Circle())
            }
            .buttonStyle(.plain).help("Stop listening").accessibilityLabel("Stop listening")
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

@MainActor final class PillSound: ObservableObject { @Published var level: CGFloat = 0 }

/// The backslash of KeyDo's own key, a slanted bar with round ends.
struct KDSlash: Shape {
    func path(in rect: CGRect) -> Path {
        let thick = rect.width * 0.42
        var line = Path()
        line.move(to: CGPoint(x: rect.minX + thick / 2, y: rect.minY + thick / 2))
        line.addLine(to: CGPoint(x: rect.maxX - thick / 2, y: rect.maxY - thick / 2))
        return line.strokedPath(StrokeStyle(lineWidth: thick, lineCap: .round))
    }
}

/// Bars that follow the voice.
struct PillWaves: View {
    @ObservedObject var sound: PillSound
    var still = false
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { time in
            let t = time.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2.5) {
                ForEach(0..<7, id: \.self) { i in
                    let wave = 0.5 + 0.5 * sin(t * 9 + Double(i) * 1.15)
                    let shape = 1 - abs(Double(i) - 3) * 0.17
                    let loud = still ? 0.16 : max(0.06, sound.level)
                    Capsule().fill(PillLook.coral).frame(width: 3, height: 4 + 20 * loud * CGFloat(shape * (0.35 + 0.65 * wave)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: Listening

// MARK: The two things the main screen does for the pill

/// Spoken words arrive here, and a message at the bottom of the window goes away by itself after four seconds.
struct PillGlue: ViewModifier {
    @Binding var notice: String
    let spoken: (String) -> Void
    let began: () -> Void
    let open: (KDToolTarget) -> Void
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .keydoPillSpoken)) { note in
                spoken(note.userInfo?["text"] as? String ?? "")
            }
            .onReceive(NotificationCenter.default.publisher(for: .keydoTalkBegan)) { _ in began() }
            .onReceive(NotificationCenter.default.publisher(for: .keydoOpenTool)) { note in
                if let name = note.object as? String, let tool = KDCatalog.all.first(where: { $0.title == name }) { open(tool.target) }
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
        if NSApp.appearance?.name != wanted { NSApp.appearance = NSAppearance(named: wanted) }
        for window in NSApp.windows where !(window is PillWindow) && (!(window is NSPanel) || window is EzMeKeyablePickerWindow) {
            if window.appearance?.name != wanted { window.appearance = NSAppearance(named: wanted) }
            for sheet in window.sheets where sheet.appearance?.name != wanted { sheet.appearance = NSAppearance(named: wanted) }
        }
    }
}

/// EZME_PILL_PREVIEW=type,list,talk shows those states one after another, for the screenshots of the build machine.
@MainActor enum PillPreview {
    static func startIfAsked() {
        PillCenter.shared.installHotspot()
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

// MARK: What the pill shows when you point at it

/// Collects files that arrive from several threads.
private final class PillDrop: @unchecked Sendable {
    private let lock = NSLock()
    private var list: [URL] = []
    func add(_ url: URL) { lock.lock(); list.append(url); lock.unlock() }
    var all: [URL] { lock.lock(); defer { lock.unlock() }; return list }
}

/// The time left, on both sides of the notch.
struct PillLive: View {
    @ObservedObject private var timers = KDTimers.shared

    var body: some View {
        if let next = timers.next {
            let left = timers.left(next)
            HStack(spacing: 0) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.22), lineWidth: 2.5)
                    Circle().trim(from: 0, to: CGFloat(left) / CGFloat(max(1, next.total))).stroke(PillLook.coral, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))
                }
                .frame(width: 15, height: 15).animation(.linear(duration: 1), value: left)
                Spacer(minLength: 0)
                Text(KDHandy.clock(left)).font(ZervaFonts.text(13.5, .bold)).monospacedDigit().foregroundStyle(PillLook.coral)
            }
            .padding(.horizontal, 22).frame(maxHeight: .infinity)
            .accessibilityElement(children: .ignore).accessibilityLabel("\(next.title), \(KDHandy.clock(left)) left")
        }
    }
}

/// Four things people reach for, small helpers, what is running, the shelf, and the last three things they copied.
struct PillHome: View {
    @ObservedObject var pill: PillCenter
    @ObservedObject private var clipboard = KeyDoClipboard.shared
    @ObservedObject private var timers = KDTimers.shared
    @ObservedObject private var shelf = KDShelf.shared
    @State private var choosingTime = false

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                button("Speak", "mic.fill", main: true) { pill.closeHome(); KDTalk.shared.begin(.open) }
                button("Clipboard", "doc.on.clipboard") { pill.goTo("Clipboard") }
                button("Cards", "birthday.cake") { pill.goTo(KDPlaces.cards) }
                button("Tools", "square.grid.2x2") { pill.goTo(KDPlaces.tools) }
            }
            HStack(spacing: 6) {
                if choosingTime {
                    ForEach([5, 10, 25, 45, 60], id: \.self) { minutes in
                        chip(minutes == 60 ? "1 hour" : "\(minutes) min", nil) { timers.add(seconds: minutes * 60, label: ""); choosingTime = false }
                    }
                } else {
                    chip("Timer", "timer") { choosingTime = true }
                    chip("Circle", "lasso") { pill.closeHome(); KDCircle.shared.begin() }
                    chip("My screen", "eye") { pill.closeHome(); KDEyes.tell("", nil) }
                    chip(KDMacTools.isAwake ? "Awake" : "Stay awake", "cup.and.saucer\(KDMacTools.isAwake ? ".fill" : "")", on: KDMacTools.isAwake) { KDMacTools.keepAwake(!KDMacTools.isAwake) }
                }
            }
            ForEach(timers.items.sorted { $0.end < $1.end }.prefix(2)) { item in
                HStack(spacing: 12) {
                    Text(KDHandy.clock(timers.left(item))).font(ZervaFonts.text(17, .bold)).monospacedDigit().foregroundStyle(PillLook.coral)
                    Text(item.title).font(ZervaFonts.text(14, .medium)).foregroundStyle(PillLook.cream).lineLimit(1)
                    Spacer(minLength: 8)
                    Button { timers.remove(item) } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(PillLook.cream).frame(width: 26, height: 26).background(Color.white.opacity(0.14), in: Circle()).contentShape(Circle()) }
                        .buttonStyle(.plain).help("Stop this timer").accessibilityLabel("Stop \(item.title)")
                }
                .padding(.horizontal, 12).frame(height: 36)
            }
            if !shelf.files.isEmpty { waiting }
            let items = Array(clipboard.openEntries.prefix(3))
            if !items.isEmpty {
                VStack(spacing: 2) { ForEach(items) { item in PillCopied(item: item) { pill.done("Copied") } } }
            }
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 12)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// Files on the shelf. Each can be dragged out on its own.
    private var waiting: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(shelf.files, id: \.self) { file in PillFile(file: file) }
                    if shelf.files.count == 1, let only = shelf.files.first {
                        Text(only.lastPathComponent).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(PillLook.cream).lineLimit(1).truncationMode(.middle).frame(maxWidth: 230, alignment: .leading)
                    }
                }
            }
            small("AirDrop", "airplayaudio") { pill.closeHome(); shelf.airDrop() }
            small("Copy the files", "doc.on.doc") { shelf.copyAll(); pill.done("Copied") }
            small("Empty the shelf", "trash") { shelf.clear() }
        }
        .padding(.horizontal, 10).frame(height: 66)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    private func small(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(PillLook.cream).frame(width: 32, height: 32).background(Color.white.opacity(0.12), in: Circle()).contentShape(Circle()) }
            .buttonStyle(.kdPress).help(title).accessibilityLabel(title)
    }

    private func chip(_ title: String, _ symbol: String?, on: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(size: 12, weight: .semibold)) }
                Text(title).font(ZervaFonts.text(12.5, .semibold)).lineLimit(1).minimumScaleFactor(0.85)
            }
            .foregroundStyle(on ? PillLook.ink : PillLook.cream)
            .frame(maxWidth: .infinity).frame(height: 34)
            .background(on ? PillLook.coral : Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).accessibilityLabel(title)
    }

    private func button(_ title: String, _ symbol: String, main: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                Text(title).font(ZervaFonts.text(12.5, .semibold)).lineLimit(1)
            }
            .foregroundStyle(main ? PillLook.ink : PillLook.cream)
            .frame(maxWidth: .infinity).frame(height: 68)
            .background(main ? PillLook.coral : Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).accessibilityLabel(title)
    }
}

/// One file on the shelf: drag it anywhere, press to open it.
private struct PillFile: View {
    var file: URL
    @State private var hovering = false

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: file.path)).resizable().scaledToFit().frame(width: 40, height: 40)
            .padding(5).background(Color.white.opacity(hovering ? 0.18 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if hovering {
                    Button { KDShelf.shared.remove(file) } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 14)).foregroundStyle(PillLook.cream, PillLook.ink) }
                        .buttonStyle(.plain).accessibilityLabel("Take \(file.lastPathComponent) off the shelf")
                }
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .onTapGesture { NSWorkspace.shared.open(file) }
            .onDrag { NSItemProvider(contentsOf: file) ?? NSItemProvider(object: file as NSURL) }
            .help(file.lastPathComponent).accessibilityLabel(file.lastPathComponent)
    }
}

private struct PillCopied: View {
    var item: ClipboardEntry
    var copied: () -> Void
    @State private var hovering = false

    private var title: String {
        if !item.title.isEmpty { return item.title }
        return item.isImage ? "Picture" : item.text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }

    var body: some View {
        Button { KeyDoClipboard.shared.copy(item); copied() } label: {
            HStack(spacing: 10) {
                Image(systemName: item.isImage ? "photo" : "text.alignleft").font(.system(size: 12, weight: .semibold)).foregroundStyle(PillLook.quiet).frame(width: 18)
                Text(title).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(PillLook.cream).lineLimit(1)
                Spacer(minLength: 8)
                Text("Copy").font(ZervaFonts.text(12, .semibold)).foregroundStyle(hovering ? PillLook.coral : PillLook.quiet)
            }
            .padding(.horizontal, 12).frame(height: 36)
            .background(hovering ? Color.white.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
    }
}

/// Notices a pointer that rests on the pill for a moment. Passing by does nothing.
final class PillHotspot: NSView {
    var onRest: () -> Void = {}
    var onDrag: () -> Void = {}
    var onDrop: ([URL]) -> Void = { _ in }
    private var wait: DispatchWorkItem?

    override init(frame: NSRect) { super.init(frame: frame); registerForDraggedTypes([.fileURL]) }
    required init?(coder: NSCoder) { super.init(coder: coder); registerForDraggedTypes([.fileURL]) }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { onDrag(); return .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let files = (sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        onDrop(files)
        return !files.isEmpty
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) {
        wait?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.onRest() }
        wait = work
        DispatchQueue.main.asyncAfter(deadline: .now() + KDQuiet.rest, execute: work)
    }
    override func mouseExited(with event: NSEvent) { wait?.cancel(); wait = nil }
    override func mouseDown(with event: NSEvent) { wait?.cancel(); onRest() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// True when the person has their own shortcut with exactly this name. Their own words win over a tool with the same name.
enum KDExact {
    static func match(_ raw: String, in clips: [Clip]) -> Bool {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines).drop(while: { $0 == "\\" || $0 == "/" }).lowercased()
        return !name.isEmpty && clips.contains { $0.key.lowercased() == "/" + name && !$0.text.isEmpty && $0.appBundleIdentifier == nil && $0.appPath == nil && $0.webURL == nil }
    }
}
