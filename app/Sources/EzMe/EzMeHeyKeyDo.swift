// EzMeHeyKeyDo.swift
// "Hey KeyDo" and the voice bubble.
//
// Hey KeyDo   off until it is switched on once. Then the microphone stays open and a small check on this Mac waits for a voice. Only when somebody
//             speaks is the sentence read, by Apple's model on this Mac. Nothing is kept and nothing leaves the Mac. Without a model on the Mac it
//             does not listen at all: it never falls back to a server.
// The bubble  one press talks. It can be dragged anywhere and remembers its place. While you talk it moves with your voice.
//
// Nothing here touches the keyboard.
import SwiftUI
import AppKit
import AVFoundation
import CoreAudio
import Speech

// MARK: - Hey KeyDo

enum KDWakeWords {
    private static let leads: Set<String> = ["hey", "hi", "hay", "hello", "ok", "okay", "yo", "hej", "hé"]
    /// How "KeyDo" is written down by the recognisers. The name is not a word, so they look for one.
    private static let sure: Set<String> = ["keydo", "kiddo", "keydough", "kido", "kiddoo", "keedo", "kedo", "kidoo", "kidow", "keydoe"]
    /// These are real words. They count only directly after "hey".
    private static let maybe: Set<String> = ["keto", "quito", "kito", "keyto", "kiko", "cuido", "kudo", "guido"]
    private static let pairs: Set<String> = ["key do", "key dough", "key doe", "key due", "key to", "key though", "kid o", "kid do", "qui do", "ki do", "the do"]

    /// Where the words after "Hey KeyDo" begin, or nil when it was not said.
    static func end(_ words: [String]) -> Int? {
        for (at, word) in words.enumerated().prefix(9) where leads.contains(word) {
            guard at + 1 < words.count else { return nil }
            let next = words[at + 1]
            if sure.contains(next) { return at + 2 }
            let strict = word == "ok" || word == "okay" || word == "hello" || word == "yo"
            if !strict, maybe.contains(next) { return at + 2 }
            if at + 2 < words.count, pairs.contains(next + " " + words[at + 2]), !strict || (next == "key" && words[at + 2] == "do") { return at + 3 }
        }
        return nil
    }
    static func called(_ heard: String) -> Bool { end(KDMatch.split(heard)) != nil }
    /// The sentence without "Hey KeyDo" in front.
    static func rest(_ heard: String) -> String {
        guard let count = end(KDMatch.split(heard)) else { return heard }
        var left = heard.split(separator: " ").map(String.init), gone = 0
        while gone < count, !left.isEmpty { gone += max(1, KDMatch.split(left[0]).count); left.removeFirst() }
        return left.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?"))
    }
}

/// The part that hears. It runs on the sound thread, so it keeps its own lock and does very little.
final class KDWakeEar: @unchecked Sendable {
    private let lock = NSLock()
    private var engine: AVAudioEngine?
    private var before: [AVAudioPCMBuffer] = []
    private var said: [AVAudioPCMBuffer] = []
    private var reader: KDEar?
    private enum Step { case quiet, opening, reading, tired }
    private var step: Step = .quiet
    private var floor: Float = 0.004
    private var loud = 0.0, still = 0.0, length = 0.0
    private var turn = 0
    private var deafUntil = Date.distantPast
    private var fired = false

    /// Opens something that writes down words. The text comes back through `check`.
    var open: @Sendable (Int) -> Void = { _ in }
    var onCall: @Sendable () -> Void = {}

    func start() -> Bool {
        stop()
        let next = AVAudioEngine(), input = next.inputNode, format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return false }
        lock.lock(); engine = next; step = .quiet; before = []; said = []; fired = false; lock.unlock()
        Self.tap(input, self)
        next.prepare()
        do { try next.start(); return true } catch { stop(); return false }
    }
    private static func tap(_ input: AVAudioInputNode, _ ear: KDWakeEar) {
        input.installTap(onBus: 0, bufferSize: 4096, format: nil) { [weak ear] buffer, _ in ear?.hear(buffer) }
    }
    var running: Bool { lock.lock(); defer { lock.unlock() }; return engine?.isRunning == true }

    func stop() {
        lock.lock()
        let old = engine, last = reader
        engine = nil; reader = nil; step = .quiet; before = []; said = []; turn += 1
        lock.unlock()
        last?.cancel()
        if let old { old.inputNode.removeTap(onBus: 0); old.stop() }
    }
    /// KeyDo is speaking: its own voice must not call it.
    func deaf(for seconds: Double) { lock.lock(); deafUntil = Date().addingTimeInterval(seconds); lock.unlock() }
    /// What was said since the sentence began, so the words right after "Hey KeyDo" are not lost.
    func take() -> [AVAudioPCMBuffer] { lock.lock(); defer { lock.unlock() }; return said }

    private func hear(_ buffer: AVAudioPCMBuffer) {
        guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
        var sum: Float = 0
        for i in 0..<Int(buffer.frameLength) { sum += data[i] * data[i] }
        let level = (sum / Float(buffer.frameLength)).squareRoot(), time = Double(buffer.frameLength) / max(buffer.format.sampleRate, 1)
        var opens: Int?, ends: KDEar?
        lock.lock()
        guard engine != nil else { lock.unlock(); return }
        // The quiet of the room. It falls quickly and rises slowly, so a fan is soon ignored and a voice is not.
        floor = level < floor ? floor * 0.7 + level * 0.3 : min(0.03, floor * Float(1 + time * 0.12))
        let typing = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < 0.35
        let voice = level > max(floor * 2.6, 0.0045) && !typing
        if Date() < deafUntil {
            ends = reader; reader = nil; step = .quiet; before = []; said = []; turn += 1
        } else {
            switch step {
            case .quiet:
                before.append(buffer)
                var kept = before.reduce(0.0) { $0 + Double($1.frameLength) / max($1.format.sampleRate, 1) }
                while kept > 0.9, before.count > 1 { kept -= Double(before[0].frameLength) / max(before[0].format.sampleRate, 1); before.removeFirst() }
                loud = voice ? loud + time : 0
                if loud >= 0.16 { step = .opening; said = before; before = []; loud = 0; still = 0; length = 0; fired = false; turn += 1; opens = turn }
            case .opening, .reading:
                said.append(buffer)
                reader?.add(buffer)
                length += time
                still = voice ? 0 : still + time
                // "Hey KeyDo" comes first in a sentence. After that there is nothing to wait for.
                if !fired, still > 1.1 || length > 5 { ends = reader; reader = nil; step = length > 5 && still < 0.5 ? .tired : .quiet; said = []; still = 0; turn += 1 }
            case .tired:
                // A long talk, music or a film. The next pause makes it listen again.
                still = voice ? 0 : still + time
                if still > 0.6 { step = .quiet; still = 0 }
            }
        }
        lock.unlock()
        ends?.cancel()
        if let opens { open(opens) }
    }

    /// The reader is awake. It gets everything since the sentence began.
    func join(_ next: KDEar?, _ mine: Int) {
        lock.lock()
        guard let next, mine == turn, step == .opening else { if mine == turn, step == .opening { step = .tired }; lock.unlock(); next?.cancel(); return }
        for buffer in said { next.add(buffer) }
        reader = next
        step = .reading
        lock.unlock()
    }
    func check(_ text: String, _ mine: Int) {
        guard KDWakeWords.called(text) else { return }
        lock.lock()
        let first = mine == turn && !fired && step != .quiet
        if first { fired = true }
        lock.unlock()
        if first { onCall() }
    }
}

/// The older recogniser, for Macs without the newest model. Only where it can work without the internet.
final class KDOldEar: KDEar, @unchecked Sendable {
    private let request = SFSpeechAudioBufferRecognitionRequest()
    private var task: SFSpeechRecognitionTask?

    static func make(_ ids: [String], heard: @escaping @Sendable (String) -> Void) -> KDOldEar? {
        for id in ids {
            guard let found = SFSpeechRecognizer(locale: Locale(identifier: id)), found.supportsOnDeviceRecognition, found.isAvailable else { continue }
            let ear = KDOldEar()
            ear.request.requiresOnDeviceRecognition = true
            ear.request.shouldReportPartialResults = true
            ear.request.contextualStrings = ["Hey KeyDo", "KeyDo"]
            ear.task = found.recognitionTask(with: ear.request) { result, _ in if let words = result?.bestTranscription.formattedString { heard(words) } }
            return ear
        }
        return nil
    }
    func add(_ buffer: AVAudioPCMBuffer) { request.append(buffer) }
    func end() { request.endAudio() }
    func cancel() { request.endAudio(); task?.cancel() }
}

/// Bluetooth headphones play music in telephone quality as long as their microphone is open. Hey KeyDo must never do that to anybody.
enum KDHeadphones {
    private static func number(_ id: AudioObjectID, _ what: AudioObjectPropertySelector) -> UInt32? {
        var address = AudioObjectPropertyAddress(mSelector: what, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain), value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }
    /// The chosen microphone is the one of Bluetooth headphones.
    static var listen: Bool {
        guard let now = number(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultInputDevice), now != 0, let kind = number(now, kAudioDevicePropertyTransportType) else { return false }
        return kind == kAudioDeviceTransportTypeBluetooth || kind == kAudioDeviceTransportTypeBluetoothLE
    }
}

@MainActor final class KDWake: ObservableObject {
    static let shared = KDWake()
    static let key = "keydoHeyKeyDo"
    static let askedKey = "keydoHeyKeyDoAsked"
    static var on: Bool { UserDefaults.standard.bool(forKey: key) }

    enum State: Equatable { case off, waiting, paused, headphones, blocked(String) }
    @Published private(set) var state: State = .off
    private let ear = KDWakeEar()
    private var clock: Timer?
    private var locked = false
    private var lastTry = Date.distantPast
    private var lastLook = Date.distantPast
    private var headphones = false
    private var told = false
    private var tokens: [NSObjectProtocol] = []

    private init() {
        ear.open = { [weak self] mine in
            Task { @MainActor in
                guard let self else { return }
                let ear = self.ear
                if let newest = await KDEars.open(names: ["Hey KeyDo", "KeyDo"], heard: { words in ear.check(words, mine) }, ended: {}) { ear.join(newest, mine); return }
                let old = KDOldEar.make(KDEars.languages(chosen: KDEars.chosen)) { words in ear.check(words, mine) }
                ear.join(old, mine)
                if old == nil { self.cannot() }
            }
        }
        ear.onCall = { [weak self] in Task { @MainActor in self?.called() } }
    }

    /// The person switched it on or off.
    func set(_ on: Bool) {
        UserDefaults.standard.set(true, forKey: Self.askedKey)
        guard on else { UserDefaults.standard.set(false, forKey: Self.key); rest(); state = .off; return }
        SpeechPermission.request { answer in
            Task { @MainActor in
                switch answer {
                case .ready:
                    UserDefaults.standard.set(true, forKey: Self.key)
                    KDEars.prepare()
                    self.begin()
                    PillCenter.shared.say("Say \u{201C}Hey KeyDo\u{201D} any time")
                case .speechDenied: self.state = .blocked("Turn on Speech Recognition for KeyDo in System Settings."); Self.openSettings("Privacy_SpeechRecognition")
                case .micDenied: self.state = .blocked("Turn on the Microphone for KeyDo in System Settings."); Self.openSettings("Privacy_Microphone")
                }
            }
        }
    }
    static func openSettings(_ place: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + place) { NSWorkspace.shared.open(url) }
    }

    /// At the start of KeyDo. It never asks for anything here: without the two permissions it waits to be switched on again.
    func begin() {
        guard Self.on else { state = .off; return }
        guard SFSpeechRecognizer.authorizationStatus() == .authorized, AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            state = .blocked("It needs the Microphone and Speech Recognition. Switch it off and on again.")
            return
        }
        if tokens.isEmpty {
            let outside = DistributedNotificationCenter.default()
            tokens.append(outside.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.locked = true; self?.look() } })
            tokens.append(outside.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.locked = false; self?.look() } })
            tokens.append(NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] _ in
                // Other headphones, another microphone: start again with what is there now.
                MainActor.assumeIsolated { guard let self, self.state == .waiting, !self.ear.running else { return }; self.ear.stop(); self.lastTry = .distantPast }
            })
        }
        clock?.invalidate()
        clock = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        look()
    }
    private func rest() { clock?.invalidate(); clock = nil; ear.stop() }
    private func cannot() {
        ear.stop()
        state = .blocked("This Mac has no speech model yet. Turn on Dictation in System Settings, Keyboard, then try again.")
        clock?.invalidate(); clock = nil
    }

    /// The microphone is given away whenever something else in KeyDo listens, and taken back after it.
    private func look() {
        guard Self.on else { rest(); state = .off; return }
        let voice = KeyDoVoice.shared
        if KDVoiceOut.shared.speaking { ear.deaf(for: 0.9) }
        if Date().timeIntervalSince(lastLook) > 2 { lastLook = Date(); headphones = KDHeadphones.listen }
        if headphones {
            if ear.running { ear.stop() }
            if state != .headphones { state = .headphones }
            if !told { told = true; PillCenter.shared.say("\u{201C}Hey KeyDo\u{201D} rests with Bluetooth headphones") }
            return
        }
        let free = !KDTalk.shared.on && voice.phase == .off && !voice.suspended && !FormVoice.shared.active && !locked
        if free {
            if !ear.running, Date().timeIntervalSince(lastTry) > 1.2 {
                lastTry = Date()
                _ = ear.start()
            }
            let next: State = ear.running ? .waiting : .paused
            if state != next { state = next }
        } else {
            if ear.running { ear.stop() }
            lastTry = Date()
            if state != .paused { state = .paused }
        }
    }

    private func called() {
        guard Self.on, !KDTalk.shared.on else { return }
        // KeyDo stops talking when it is called.
        KDVoiceOut.shared.stop()
        KDTalk.shared.begin(.open, called: true) { [ear] in let words = ear.take(); ear.stop(); return words }
    }
}

/// One line on Today until it is answered: a microphone that stays open is for the person to switch on, never for KeyDo.
struct KDWakeCard: View {
    @AppStorage(KDWake.askedKey) private var asked = false
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "mic").font(.system(size: 16, weight: .semibold)).foregroundStyle(Butter.cocoa)
            Text("Say \u{201C}Hey KeyDo\u{201D} instead of a key").font(ZervaFonts.text(15, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
            Spacer(minLength: 8)
            Button("Turn on") { KDWake.shared.set(true) }.buttonStyle(.kdBordered)
            Button { asked = true } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Butter.cocoa).frame(width: 26, height: 30).contentShape(Rectangle()) }.buttonStyle(.kdPress).help("No, thanks").accessibilityLabel("No, thanks")
        }
        .padding(.leading, 18).padding(.trailing, 6).frame(minHeight: 54).background(Butter.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .help("The microphone then stays open, and this Mac alone listens for the name. Nothing is kept or sent.")
    }
}

// MARK: - The bubble

@MainActor final class KDBubbleModel: ObservableObject {
    static let shared = KDBubbleModel()
    @Published var listening = false { didSet { if oldValue != listening { KDBubble.shared.show() } } }
    @Published var speaking = false { didSet { if oldValue != speaking { KDBubble.shared.show() } } }
    @Published var words = ""
    @Published var level: CGFloat = 0
    @Published var left = true
}

@MainActor final class KDBubble {
    static let shared = KDBubble()
    static let key = "keydoBubble"
    nonisolated static let size: CGFloat = 92
    /// always, talking or off
    static var mode: String { UserDefaults.standard.string(forKey: key) ?? "always" }
    private var panel: NSPanel?
    private var words: NSPanel?
    private var watch: NSObjectProtocol?

    func apply() {
        if Self.mode == "off" { panel?.orderOut(nil); words?.orderOut(nil); return }
        if panel == nil { make() }
        show()
    }

    func show() {
        guard let panel else { return }
        let model = KDBubbleModel.shared, busy = model.listening || model.speaking
        switch Self.mode {
        case "off": panel.orderOut(nil)
        case "talking": if busy { panel.orderFrontRegardless() } else { DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { MainActor.assumeIsolated { if !model.listening, !model.speaking, Self.mode == "talking" { self.panel?.orderOut(nil) } } } }
        default: panel.orderFrontRegardless()
        }
        // The island shows the words already. Without the island they stand next to the bubble.
        guard !PillLook.on, model.listening, Self.mode != "off" else { words?.orderOut(nil); return }
        placeWords()
        words?.orderFrontRegardless()
    }

    private static func floating(_ size: NSSize) -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        // Not over full-screen films, games and slides.
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        return panel
    }

    private func make() {
        let side = Self.size, next = Self.floating(NSSize(width: side, height: side)), base = NSView(frame: NSRect(x: 0, y: 0, width: side, height: side))
        let look = NSHostingView(rootView: KDBubbleView())
        look.frame = base.bounds
        let hand = KDBubbleHand(frame: base.bounds.insetBy(dx: 15, dy: 15))
        hand.toolTip = "Talk to KeyDo. Drag to move it, right-click for more."
        hand.setAccessibilityElement(true); hand.setAccessibilityRole(.button); hand.setAccessibilityLabel("Talk to KeyDo")
        base.addSubview(look); base.addSubview(hand)
        next.contentView = base
        panel = next
        let box = Self.floating(NSSize(width: 320, height: 92))
        box.ignoresMouseEvents = true
        box.contentView = NSHostingView(rootView: KDBubbleWords())
        words = box
        place()
        watch = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.place() } }
    }

    private static let spotKey = "keydoBubbleSpot"
    /// Where it was left, or the lower right corner. Always fully on a screen.
    private func place() {
        guard let panel else { return }
        let kept = UserDefaults.standard.string(forKey: Self.spotKey).map(NSPointFromString)
        let screen = kept.flatMap { spot in NSScreen.screens.first { $0.frame.contains(NSPoint(x: spot.x + Self.size / 2, y: spot.y + Self.size / 2)) } } ?? NSScreen.main ?? NSScreen.screens.first
        guard let room = screen?.visibleFrame else { return }
        let want = kept ?? NSPoint(x: room.maxX - Self.size - 6, y: room.minY + 6)
        panel.setFrameOrigin(Self.inside(want, room))
        side()
    }
    nonisolated static func inside(_ want: NSPoint, _ room: NSRect) -> NSPoint {
        NSPoint(x: min(max(want.x, room.minX - 12), room.maxX - size + 12), y: min(max(want.y, room.minY - 12), room.maxY - size + 12))
    }
    fileprivate func moved() {
        guard let panel, let room = (panel.screen ?? NSScreen.main)?.visibleFrame else { return }
        let spot = Self.inside(panel.frame.origin, room)
        NSAnimationContext.runAnimationGroup { step in step.duration = 0.16; panel.animator().setFrameOrigin(spot) }
        UserDefaults.standard.set(NSStringFromPoint(spot), forKey: Self.spotKey)
        side()
    }
    private func side() { if let panel, let room = (panel.screen ?? NSScreen.main)?.visibleFrame { KDBubbleModel.shared.left = panel.frame.midX > room.midX } }
    private func placeWords() {
        guard let panel, let words else { return }
        let left = KDBubbleModel.shared.left
        words.setFrameOrigin(NSPoint(x: left ? panel.frame.minX - words.frame.width + 8 : panel.frame.maxX - 8, y: panel.frame.midY - words.frame.height / 2))
    }

    fileprivate func pressed() {
        if KDVoiceOut.shared.speaking, !KDTalk.shared.on { KDAssistant.shared.stop(); return }
        if KDTalk.shared.on { KDTalk.shared.finish() } else { KDTalk.shared.begin(.open) }
    }
    fileprivate func menu() -> NSMenu {
        let menu = NSMenu(), wake = KDWake.on
        func add(_ title: String, on: Bool = false, _ run: @escaping @MainActor () -> Void) { let item = KDBubbleItem(title, run); item.state = on ? .on : .off; menu.addItem(item) }
        add(KDTalk.shared.on ? "Stop" : "Talk") { KDBubble.shared.pressed() }
        add("Let\u{2019}s have a talk") { KDAssistant.shared.talk() }
        menu.addItem(.separator())
        add("Listen for \u{201C}Hey KeyDo\u{201D}", on: wake) { KDWake.shared.set(!wake) }
        if KDVoiceHere.here {
            let speakers = NSMenu(), now = UserDefaults.standard.integer(forKey: KDVoiceHere.voiceKey)
            for voice in KDVoiceHere.voices {
                let item = KDBubbleItem(voice.name) { UserDefaults.standard.set(voice.id, forKey: KDVoiceHere.voiceKey); UserDefaults.standard.set("here", forKey: KDVoiceOut.key); Task { await KDVoiceOut.shared.say("Hello. This is how I sound.") } }
                item.state = voice.id == now ? .on : .off
                speakers.addItem(item)
            }
            let item = NSMenuItem(title: "Who speaks", action: nil, keyEquivalent: "")
            menu.addItem(item)
            menu.setSubmenu(speakers, for: item)
        }
        menu.addItem(.separator())
        add("Only while talking", on: Self.mode == "talking") { UserDefaults.standard.set(Self.mode == "talking" ? "always" : "talking", forKey: Self.key); KDBubble.shared.apply(); KDBubble.shared.show() }
        add("Hide the bubble") { UserDefaults.standard.set("off", forKey: Self.key); KDBubble.shared.apply(); PillCenter.shared.say("Back again: Settings, Voice") }
        add("Voice settings") { UserDefaults.standard.set("Voice", forKey: "keydoSettingsPage"); PillCenter.shared.goTo("Settings") }
        return menu
    }
}

private final class KDBubbleItem: NSMenuItem {
    private let run: @MainActor () -> Void
    init(_ title: String, _ run: @escaping @MainActor () -> Void) { self.run = run; super.init(title: title, action: #selector(go), keyEquivalent: ""); target = self }
    required init(coder: NSCoder) { fatalError("not from a file") }
    @objc private func go() { let run = run; MainActor.assumeIsolated { run() } }
}

/// Takes the pointer: a press talks, a drag moves, a right-click opens the menu.
private final class KDBubbleHand: NSView {
    private var from: NSPoint?
    private var start = NSPoint.zero
    private var dragged = false
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { from = NSEvent.mouseLocation; start = window?.frame.origin ?? .zero; dragged = false }
    override func mouseDragged(with event: NSEvent) {
        guard let from else { return }
        let now = NSEvent.mouseLocation, by = NSPoint(x: now.x - from.x, y: now.y - from.y)
        if !dragged, hypot(by.x, by.y) < 4 { return }
        dragged = true
        window?.setFrameOrigin(NSPoint(x: start.x + by.x, y: start.y + by.y))
    }
    override func mouseUp(with event: NSEvent) { from = nil; if dragged { KDBubble.shared.moved() } else { KDBubble.shared.pressed() } }
    override func rightMouseDown(with event: NSEvent) { NSMenu.popUpContextMenu(KDBubble.shared.menu(), with: event, for: self) }
    override func accessibilityPerformPress() -> Bool { KDBubble.shared.pressed(); return true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

struct KDBubbleView: View {
    @ObservedObject private var model = KDBubbleModel.shared
    @ObservedObject private var wake = KDWake.shared
    @State private var wave = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack {
            if model.listening || model.speaking {
                ForEach(0..<2, id: \.self) { ring in
                    RoundedRectangle(cornerRadius: 20 + CGFloat(ring) * 5, style: .continuous).stroke(PillLook.coral.opacity(ring == 0 ? 0.55 : 0.28), lineWidth: 3)
                        .frame(width: 58 + CGFloat(ring) * 11, height: 58 + CGFloat(ring) * 11)
                        .scaleEffect(model.listening ? 1 + model.level * (0.10 + CGFloat(ring) * 0.07) : (wave && !still ? 1.07 : 0.99))
                }
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
            KeyDoVoiceIcon(kind: .one, size: 54, active: false)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous).inset(by: 0.75))
                .scaleEffect(model.listening ? 1 + model.level * 0.07 : 1)
                .shadow(color: .black.opacity(0.30), radius: 9, y: 4)
            if wake.state == .waiting, !model.listening {
                // It is listening for its name.
                Circle().fill(PillLook.coral).frame(width: 11, height: 11).overlay(Circle().stroke(Color.white, lineWidth: 2)).offset(x: 24, y: -24)
            }
        }
        .frame(width: KDBubble.size, height: KDBubble.size)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: model.listening)
        .animation(.easeOut(duration: 0.12), value: model.level)
        .onChange(of: model.speaking) { _, now in if now { withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) { wave = true } } else { withAnimation(.easeOut(duration: 0.2)) { wave = false } } }
    }
}

/// What it hears, next to the bubble, when the island is off.
private struct KDBubbleWords: View {
    @ObservedObject private var model = KDBubbleModel.shared
    var body: some View {
        HStack {
            if model.left { Spacer(minLength: 0) }
            Text(model.words.isEmpty ? "Listening" : String(model.words.suffix(110))).font(ZervaFonts.text(14, .medium)).foregroundStyle(Color.white).lineLimit(3)
                .padding(.horizontal, 14).padding(.vertical, 10).background(PillLook.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            if !model.left { Spacer(minLength: 0) }
        }
        .frame(width: 320, height: 92)
    }
}
