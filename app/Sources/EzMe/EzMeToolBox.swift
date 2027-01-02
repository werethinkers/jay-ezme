// EzMeToolBox.swift
// The tool library: hundreds of small tools that all work the same way.
// What a tool is and what it works out lives in Resources/Tools/*.js (checked by app/tests/tools-test.js). This file loads it,
// keeps what the person changed about a tool, and finds a tool by name or by sentence.
//   EzMeToolBoxDo.swift     runs a tool and puts the result where it belongs
//   EzMeToolBoxMac.swift    windows, sound, screen and the other things the Mac does
//   EzMeToolBoxFiles.swift  pictures, PDFs, videos and files
//   EzMeToolBoxView.swift   the small window over any app, and the page
//   EzMeRoutines.swift      tools that run by themselves
import SwiftUI
import AppKit
import JavaScriptCore
import Carbon.HIToolbox

struct KDBoxField: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    /// text, line, number, choice, date, time, colour, app or files
    let kind: String
    let value: String
    var choices: [String]?
    var hint: String?
}

struct KDBoxTool: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let line: String
    let group: String
    let symbol: String
    let also: String
    let say: [String]
    let fields: [KDBoxField]
    /// paste, copy, show, file or none
    let out: String
    /// A question that has to be answered with yes every time.
    let ask: String
    /// js, web, ai, mac or file
    let kind: String
    /// The answer can be shown while a person types.
    let live: Bool
    /// Only for the voice and for routines, such as "louder": it has no tile.
    let hidden: Bool
    /// Found by name or sentence, but without a tile anywhere.
    var deep: Bool?
    let own: Bool
    /// On the page: among the big apps ("Apps") or what KeyDo does itself ("KeyDo"), in this order, and the website whose icon it shows.
    let place: String?
    let site: String?
    let rank: Int?

    /// The first box takes the words that are selected or copied.
    var takesText: Bool { fields.first?.id == "text" && fields.first?.kind == "text" }
    var takesFiles: Bool { fields.first?.kind == "files" }
}

struct KDBoxKeys: Codable, Equatable {
    var code: UInt32
    var flags: UInt32
    var label: String
}

/// Everything a person can change about a tool. The same for every tool.
struct KDBoxMine: Codable, Equatable {
    var name: String?
    var code: String?
    var say: String?
    var out: String?
    var keys: KDBoxKeys?
    var values: [String: String]?
    var liked: Bool?
    var isEmpty: Bool { self == KDBoxMine() }
}

struct KDBoxStep: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var tool: String
    var values: [String: String] = [:]
}

/// A tool the person made.
struct KDBoxOwn: Codable, Identifiable, Equatable {
    var id: String = "own-" + UUID().uuidString.prefix(8).lowercased()
    var name: String
    var line: String = ""
    var symbol: String = "star"
    /// ai, web, words, shortcut or chain
    var kind: String
    var body: String = ""
    var steps: [KDBoxStep]?
}

// MARK: - The library

enum KDToolBox {
    private static let lock = NSRecursiveLock()
    private static var context: JSContext?
    private static var kd: JSValue?
    private static var list: [KDBoxTool] = []
    private static var byId: [String: KDBoxTool] = [:]
    private(set) static var problem = ""

    static let mineKey = "keydoToolsMine", ownKey = "keydoToolsOwn"

    /// Loads the library away from the main thread, so the first tool is there at once.
    static func warm() { DispatchQueue.global(qos: .userInitiated).async { _ = all } }

    static var all: [KDBoxTool] { lock.lock(); defer { lock.unlock() }; load(); return list }
    static func tool(_ id: String) -> KDBoxTool? { lock.lock(); defer { lock.unlock() }; load(); return byId[id] }

    private static func load() {
        guard context == nil, let made = JSContext() else { return }
        context = made
        made.exceptionHandler = { _, error in problem = error?.toString() ?? "unknown" }
        guard let folder = Bundle.main.resourceURL?.appendingPathComponent("Tools"), let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { problem = "no Tools folder"; return }
        for file in files.filter({ $0.pathExtension == "js" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            guard let code = try? String(contentsOf: file, encoding: .utf8) else { continue }
            made.evaluateScript(code, withSourceURL: file)
        }
        // Passwords and draws need real chance, not a guessable one.
        let chance: @convention(block) () -> Double = { Double.random(in: 0..<1) }
        kd = made.objectForKeyedSubscript("KD")
        kd?.objectForKeyedSubscript("host")?.setObject(Locale.current.region?.identifier ?? "US", forKeyedSubscript: "region" as NSString)
        kd?.objectForKeyedSubscript("host")?.setObject(chance, forKeyedSubscript: "random" as NSString)
        let store = UserDefaults.standard
        apply(mine: store.string(forKey: mineKey) ?? "{}", own: store.string(forKey: ownKey) ?? "[]")
    }

    private static func call(_ name: String, _ arguments: [Any]) -> String {
        guard let value = kd?.invokeMethod(name, withArguments: arguments), !value.isUndefined, !value.isNull else { return "" }
        return value.toString() ?? ""
    }

    private static func apply(mine: String, own: String) {
        _ = call("changeJSON", [mine, own])
        list = (try? JSONDecoder().decode([KDBoxTool].self, from: Data(call("listJSON", []).utf8))) ?? []
        byId = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// New names, codes and own tools.
    static func change(mine: String, own: String) { lock.lock(); defer { lock.unlock() }; load(); apply(mine: mine, own: own) }

    static func find(_ words: String, most: Int = 40, every: Bool = false) -> [KDBoxTool] {
        lock.lock(); defer { lock.unlock() }
        load()
        struct Hit: Decodable { let id: String }
        return ((try? JSONDecoder().decode([Hit].self, from: Data(call("findJSON", [words, most, every]).utf8))) ?? []).compactMap { byId[$0.id] }
    }

    struct Heard: Decodable, Equatable { let id: String; let values: [String: String] }
    static func hear(_ sentence: String, strict: Bool) -> Heard? {
        lock.lock(); defer { lock.unlock() }
        load()
        let answer = call("hearJSON", [sentence, strict])
        return answer.isEmpty ? nil : try? JSONDecoder().decode(Heard.self, from: Data(answer.utf8))
    }

    /// The name of a tool with what goes in, as somebody types it: "tip 84", "smaller 800".
    static func typed(_ words: String) -> Heard? {
        lock.lock(); defer { lock.unlock() }
        load()
        let answer = call("typedJSON", [words])
        return answer.isEmpty ? nil : try? JSONDecoder().decode(Heard.self, from: Data(answer.utf8))
    }
    static func meant(_ words: String) -> Heard? { hear(words, strict: false) ?? typed(words) }

    /// For the page test: every tool with its own examples, and every web address with a sample in it.
    struct Check: Decodable { let tools: Int; let done: Int; let wrong: [String] }
    static func check() -> Check? { lock.lock(); defer { lock.unlock() }; load(); return try? JSONDecoder().decode(Check.self, from: Data(call("checkJSON", []).utf8)) }
    static func addresses() -> [[String]] { lock.lock(); defer { lock.unlock() }; load(); return (try? JSONDecoder().decode([[String]].self, from: Data(call("addressesJSON", []).utf8))) ?? [] }

    /// Works a tool out. Gives back its words, or what the Mac should do.
    static func run(_ id: String, _ values: [String: String]) -> [String: Any] {
        lock.lock(); defer { lock.unlock() }
        load()
        guard let data = try? JSONSerialization.data(withJSONObject: values), let given = String(data: data, encoding: .utf8) else { return ["error": "That did not work"] }
        let answer = call("runJSON", [id, given])
        return ((try? JSONSerialization.jsonObject(with: Data(answer.utf8))) as? [String: Any]) ?? ["error": "That did not work"]
    }
}

// MARK: - What the person changed

@MainActor final class KDBoxStore: ObservableObject {
    static let shared = KDBoxStore()
    @Published private(set) var tools: [KDBoxTool] = []
    @Published private(set) var mine: [String: KDBoxMine]
    @Published private(set) var own: [KDBoxOwn]
    /// The tools used last, newest first.
    @Published private(set) var lately: [String]
    private static let latelyKey = "keydoToolsUsed"

    private init() {
        let store = UserDefaults.standard
        mine = (store.string(forKey: KDToolBox.mineKey)?.data(using: .utf8)).flatMap { try? JSONDecoder().decode([String: KDBoxMine].self, from: $0) } ?? [:]
        own = (store.string(forKey: KDToolBox.ownKey)?.data(using: .utf8)).flatMap { try? JSONDecoder().decode([KDBoxOwn].self, from: $0) } ?? []
        lately = store.stringArray(forKey: Self.latelyKey) ?? []
        tools = KDToolBox.all.filter { !$0.hidden }
    }

    func of(_ tool: KDBoxTool) -> KDBoxMine { mine[tool.id] ?? KDBoxMine() }
    func name(_ tool: KDBoxTool) -> String { mine[tool.id]?.name ?? tool.name }
    func code(_ tool: KDBoxTool) -> String { "\\" + (mine[tool.id]?.code ?? tool.id) }
    func out(_ tool: KDBoxTool) -> String { mine[tool.id]?.out ?? tool.out }
    func liked(_ tool: KDBoxTool) -> Bool { mine[tool.id]?.liked == true }
    var favourites: [KDBoxTool] { tools.filter { liked($0) } }
    var usedLast: [KDBoxTool] { lately.compactMap { id in tools.first { $0.id == id } } }

    func change(_ tool: KDBoxTool, _ edit: (inout KDBoxMine) -> Void) {
        var next = of(tool)
        edit(&next)
        if next.values?.isEmpty == true { next.values = nil }
        mine[tool.id] = next.isEmpty ? nil : next
        save()
    }

    /// Nobody else's short word may be taken away: two tools or shortcuts with one word would be a riddle.
    func taken(_ code: String, by tool: KDBoxTool) -> String? {
        let wanted = code.lowercased()
        return tools.first { $0.id != tool.id && (mine[$0.id]?.code ?? $0.id).lowercased() == wanted }.map { name($0) }
    }

    func keep(_ made: KDBoxOwn) {
        if let index = own.firstIndex(where: { $0.id == made.id }) { own[index] = made } else { own.append(made) }
        save()
    }
    func remove(_ made: KDBoxOwn) { own.removeAll { $0.id == made.id }; mine[made.id] = nil; lately.removeAll { $0 == made.id }; save() }

    func used(_ tool: KDBoxTool) {
        lately = Array(([tool.id] + lately.filter { $0 != tool.id }).prefix(12))
        UserDefaults.standard.set(lately, forKey: Self.latelyKey)
    }

    private func save() {
        func text<T: Encodable>(_ value: T) -> String { (try? JSONEncoder().encode(value)).flatMap { String(data: $0, encoding: .utf8) } ?? "" }
        let one = text(mine), two = text(own)
        UserDefaults.standard.set(one, forKey: KDToolBox.mineKey)
        UserDefaults.standard.set(two, forKey: KDToolBox.ownKey)
        KDToolBox.change(mine: one, own: two)
        tools = KDToolBox.all.filter { !$0.hidden }
        KDBoxHotKeys.apply()
    }

    /// Passwords are never kept as a usual value.
    static func secret(_ field: KDBoxField) -> Bool { field.id.contains("password") }
}

// MARK: - Keys that work in every app

/// One key combination opens the small window, and each tool can have its own. These are hot keys of the Mac: they see nothing else that is typed.
@MainActor enum KDBoxHotKeys {
    static let openKey = "keydoToolsOpenKeys", offKey = "keydoToolsOpenKeysOff"
    static let first = KDBoxKeys(code: 40, flags: 0x1000 | 0x0100, label: "\u{2303}\u{2318}K")
    private static var refs: [EventHotKeyRef] = []
    private static var ids: [UInt32: String] = [:]
    private static var handler: EventHandlerRef?
    /// Combinations another app already has.
    private(set) static var refused: Set<String> = []

    static var open: KDBoxKeys? {
        if UserDefaults.standard.bool(forKey: offKey) { return nil }
        return UserDefaults.standard.data(forKey: openKey).flatMap { try? JSONDecoder().decode(KDBoxKeys.self, from: $0) } ?? first
    }
    static func setOpen(_ keys: KDBoxKeys?) {
        UserDefaults.standard.set(keys == nil, forKey: offKey)
        if let keys { UserDefaults.standard.set(try? JSONEncoder().encode(keys), forKey: openKey) }
        apply()
    }

    static func apply() {
        guard !KDShots.on else { return }
        for ref in refs { UnregisterEventHotKey(ref) }
        refs = []; ids = [:]; refused = []
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                guard id.signature == OSType(0x4B44_5442) else { return OSStatus(eventNotHandledErr) } // "KDTB"
                let number = id.id
                DispatchQueue.main.async { MainActor.assumeIsolated { KDBoxHotKeys.pressed(number) } }
                return noErr
            }, 1, &spec, nil, &handler)
        }
        var number: UInt32 = 1
        func add(_ keys: KDBoxKeys, _ tool: String) {
            var ref: EventHotKeyRef?
            let done = RegisterEventHotKey(keys.code, keys.flags, EventHotKeyID(signature: OSType(0x4B44_5442), id: number), GetApplicationEventTarget(), 0, &ref)
            if done == noErr, let ref { refs.append(ref); ids[number] = tool } else { refused.insert(keys.label) }
            number += 1
        }
        if let open { add(open, "") }
        for (tool, mine) in KDBoxStore.shared.mine { if let keys = mine.keys { add(keys, tool) } }
    }

    private static func pressed(_ number: UInt32) {
        guard let tool = ids[number] else { return }
        let app = NSWorkspace.shared.frontmostApplication
        Task { @MainActor in
            let input = await KDBoxInput.now(from: app)
            // An older copy must never be taken for what is selected.
            if input.blind, let one = KDToolBox.tool(tool), one.takesFiles || one.fields.contains(where: { $0.kind == "text" }) { KDHands.ask("KeyDo cannot see what you select yet"); return }
            if tool.isEmpty { KDBoxPanel.shared.toggle(input, app: app) } else { KDBoxDo.start(tool, values: [:], input: input, app: app) }
        }
    }

    /// The words for a combination, or nil when it has no Command, Control or Option in it.
    static func read(_ event: NSEvent) -> KDBoxKeys? {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard !flags.intersection([.command, .control, .option]).isEmpty, let letters = event.charactersIgnoringModifiers?.uppercased(), let letter = letters.first else { return nil }
        var carbon: UInt32 = 0, label = ""
        if flags.contains(.control) { carbon |= UInt32(controlKey); label += "\u{2303}" }
        if flags.contains(.option) { carbon |= UInt32(optionKey); label += "\u{2325}" }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey); label += "\u{21E7}" }
        if flags.contains(.command) { carbon |= UInt32(cmdKey); label += "\u{2318}" }
        let names: [UInt16: String] = [49: "Space", 36: "\u{21A9}", 48: "\u{21E5}", 123: "\u{2190}", 124: "\u{2192}", 125: "\u{2193}", 126: "\u{2191}", 51: "\u{232B}"]
        // Command with one letter alone belongs to the app in front: copy, paste, save.
        if flags == .command || flags == [.command, .shift] { return nil }
        return KDBoxKeys(code: UInt32(event.keyCode), flags: carbon, label: label + (names[event.keyCode] ?? String(letter)))
    }
}

/// Accessibility: the one permission for reading what is selected, typing, pasting and moving windows.
@MainActor enum KDHands {
    static let problem = "Turn on Accessibility for KeyDo first"
    static func turnOn() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        MiniJAppDelegate.current?.requestSlashPermission()
        if let page = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(page) }
    }
    static func ask(_ words: String) { PillCenter.shared.offer(words, "Turn on", stay: 12) { turnOn() } }
}

// MARK: - What the tool works on

/// The words or files that are selected in the app in front, or else what was copied.
struct KDBoxInput: Equatable {
    var text = ""
    var files: [URL] = []
    /// Selected right now, not only copied before.
    var selected = false
    /// The Mac does not let KeyDo see what is selected.
    var blind = false

    /// Code editors copy the whole line when nothing is selected.
    private static let lineCopiers = ["com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "com.sublimetext.4", "com.apple.dt.Xcode", "dev.zed.Zed", "com.googlecode.iterm2", "com.apple.Terminal", "com.mitchellh.ghostty"]

    @MainActor static func copied() -> KDBoxInput {
        let board = NSPasteboard.general
        let files = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        return KDBoxInput(text: files.isEmpty ? board.string(forType: .string) ?? "" : "", files: files)
    }

    /// `ask` also sends Command and C to apps that do not tell. Only for key combinations: with \ the selection is already gone.
    @MainActor static func now(from app: NSRunningApplication?, ask: Bool = true) async -> KDBoxInput {
        guard let app, app.bundleIdentifier != Bundle.main.bundleIdentifier else { return copied() }
        guard AXIsProcessTrusted() else { var old = copied(); old.blind = true; return old }
        let finder = app.bundleIdentifier == "com.apple.finder"
        if !finder, let words = await Task.detached(priority: .userInitiated, operation: { selection() }).value, !words.isEmpty { return KDBoxInput(text: words, selected: true) }
        guard ask, !lineCopiers.contains(app.bundleIdentifier ?? "") else { return copied() }
        // The clipboard gets its old content back afterwards.
        let board = NSPasteboard.general, before = board.changeCount
        let kept = (board.pasteboardItems ?? []).map { item in item.types.compactMap { type in item.data(forType: type).map { (type, $0) } } }
        KeyDoClipboard.shared.hush(true)
        defer { KeyDoClipboard.shared.hush(false) }
        await KDKeys.copy(from: app)
        for _ in 0..<14 where board.changeCount == before { try? await Task.sleep(nanoseconds: 25_000_000) }
        guard board.changeCount != before else { return copied() }
        var found = copied()
        found.selected = true
        board.clearContents()
        board.writeObjects(kept.map { pairs in let item = NSPasteboardItem(); for (type, data) in pairs { item.setData(data, forType: type) }; return item })
        return found
    }

    private static func selection() -> String? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &value) == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = value as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.25)
        var words: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &words) == .success else { return nil }
        return words as? String
    }
}

// MARK: - The right-click menu of other apps

/// "Use a KeyDo tool" in the Services menu: select words, right-click, and the small window opens with them.
@MainActor final class KDBoxService: NSObject {
    private static let shared = KDBoxService()
    static func start() { guard !KDShots.on else { return }; NSRegisterServicesProvider(shared, "KeyDoTools"); NSUpdateDynamicServices() }

    @objc func useKeyDoTool(_ board: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        let files = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        let input = KDBoxInput(text: files.isEmpty ? board.string(forType: .string) ?? "" : "", files: files, selected: true), app = NSWorkspace.shared.frontmostApplication
        DispatchQueue.main.async { MainActor.assumeIsolated { KDBoxPanel.shared.open(input, app: app) } }
    }
}
