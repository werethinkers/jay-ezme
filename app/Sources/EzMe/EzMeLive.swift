// KeyDo Live: friendly, forgiving spoken commands that act on KeyDo itself, in the spirit of real-time voice control.
// It runs before the normal "open ..." router, so anything it does not recognise goes on exactly as before.
//
//   My Files   "rename invoice to invoice final", "delete report.pdf" (two confirmations, then the Trash), "go to downloads",
//              "new folder called Taxes", "reveal photo in Finder", "find file passport"
//   Clipboard  "copy the previous clipboard item", "clear my clipboard" (two confirmations), "pin the latest clipboard item",
//              "find invoice in clipboard", "pause the clipboard"
//   Browser    "compare amazon and flipkart" or "iphone vs pixel side by side" (two pages, one screen), "analyse this page",
//              "swap sides", "close split screen"
//   Help       "what can I say"
// Files only ever go to the Trash (they can be put back), never deleted for good. Nothing here touches the key tap.
import SwiftUI
import AppKit
import WebKit

@MainActor
final class KeyDoLive: ObservableObject {
    static let shared = KeyDoLive()

    init() { KeyDoCompanion.shared.install(); KeyDoVoiceHotkey.install() }

    struct Ask: Equatable {
        var title: String
        var detail: String
        var step: Int
        var of: Int
        var yesLabel: String
    }

    struct Host {
        let browser: EzMeBrowserTabs
        let section: String
        let go: (String) -> Void
    }

    @Published var ask: Ask?
    @Published var reply = ""
    @Published var showHelp = false
    @Published var analysis: String?
    @Published var analysing = false

    private var steps: [() -> Void] = []
    private var finalWords: Set<String> = []
    private var replyClear: Task<Void, Never>?

    // MARK: Words

    private static let lead: Set<String> = ["please", "now", "hey", "keydo", "can", "could", "you", "just", "kindly", "ok", "okay", "i", "want", "would", "like", "lets", "let's", "let", "us", "to"]
    private static let yes: Set<String> = ["yes", "yeah", "yep", "yup", "sure", "confirm", "confirmed", "continue", "proceed", "correct", "right", "ok", "okay"]
    private static let no: Set<String> = ["no", "nope", "cancel", "stop", "nevermind", "abort", "don't", "dont", "back"]
    private static let filler: Set<String> = ["the", "a", "an", "my", "file", "folder", "called", "named", "name", "of", "this", "that"]

    static func words(_ raw: String) -> [String] {
        var s = raw.replacingOccurrences(of: " dot ", with: ".", options: .caseInsensitive)
        s = s.replacingOccurrences(of: "\u{2019}", with: "'")
        let trim = CharacterSet(charactersIn: ",;:!?\"\u{201C}\u{201D}")
        return s.split(whereSeparator: { $0.isWhitespace }).map { token -> String in
            var t = String(token).trimmingCharacters(in: trim)
            while t.hasSuffix(".") { t.removeLast() }
            return t
        }.filter { !$0.isEmpty }
    }

    private static func key(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }

    func say(_ text: String) {
        reply = text
        replyClear?.cancel()
        replyClear = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 7_000_000_000)
            if !Task.isCancelled { self?.reply = "" }
        }
    }

    // MARK: Hearing

    /// Words that help the recogniser hear KeyDo's own commands correctly.
    static let vocabulary: [String] = ["click", "scroll down", "press enter", "on screen", "switch to", "rename", "delete", "new folder", "downloads", "desktop", "documents", "clipboard", "previous clipboard item", "clear my clipboard", "compare", "side by side", "split screen", "analyse both pages", "swap sides", "what can I say", "WishStudio", "AppBuilder", "Shortcut Builder", "Ez Tools", "My Files", "yes delete", "cancel", "KeyDo"]

    /// True when the words begin one of KeyDo Live's commands, so the voice layer should hand them over once the sentence is done.
    static func looksLikeCommand(_ w: [String]) -> Bool {
        guard let first = w.first else { return false }
        if shared.ask != nil { return true }
        let text = w.joined(separator: " ")
        let starts: Set<String> = ["rename", "compare", "analyse", "analyze", "summarise", "summarize", "swap", "duplicate", "reveal", "pin", "unpin", "delete", "trash"]
        if starts.contains(first) { return true }
        if companionTriggers(w) { return true }
        if first == "help" || text.hasPrefix("what can i say") || text.hasPrefix("which is better") || text.hasPrefix("what is different") || text.hasPrefix("what's different") { return true }
        if w.contains("clipboard") && w.count >= 2 { return true }
        if ["new", "create", "make"].contains(first) && w.contains("folder") { return true }
        if ["find", "search", "look"].contains(first) && (w.contains("file") || w.contains("files")) { return true }
        if text.contains("side by side") || text.contains("split screen") || text.contains("split view") { return true }
        if ["copy", "paste", "use", "put"].contains(first) && (w.contains("previous") || w.contains("clipboard")) { return true }
        if text.hasPrefix("close split") || text == "single screen" || text.hasPrefix("exit split") || text.hasPrefix("stop comparing") { return true }
        return false
    }

    // MARK: Several commands in one sentence

    /// "Open Clipboard and then find invoice in clipboard" is two commands. Only "and then", "then", "after that",
    /// "afterwards" and "followed by" split a sentence; a plain "and" never does ("compare amazon and flipkart").
    static func split(_ spoken: String) -> [String] {
        let pattern = "\\s*(?:,\\s*)?\\b(?:and then|then|after that|afterwards|after this|followed by)\\b\\s*"
        let marked = spoken.replacingOccurrences(of: pattern, with: "|||", options: [.regularExpression, .caseInsensitive])
        return marked.components(separatedBy: "|||").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " ,.")) }.filter { !$0.isEmpty }
    }

    private var chainTask: Task<Void, Never>?

    /// Runs the commands one after another. If one asks a question (a delete), the rest wait for the answer; cancelling drops the rest.
    func runChain(_ parts: [String], run: @escaping (String) -> Void) {
        chainTask?.cancel()
        chainTask = Task { [weak self] in
            for (index, part) in parts.enumerated() {
                guard let self, !Task.isCancelled else { return }
                self.say("Step \(index + 1) of \(parts.count): \(part)")
                run(part)
                try? await Task.sleep(nanoseconds: 900_000_000)
                var waited = 0
                while self.ask != nil, waited < 900 {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    waited += 1
                    if Task.isCancelled { return }
                }
            }
        }
    }

    // MARK: Entry point

    /// True when the words were a KeyDo Live command and were handled.
    func handle(_ raw: String, host: Host) -> Bool {
        var original = Self.words(raw)
        while let first = original.first, Self.lead.contains(first.lowercased()) { original.removeFirst() }
        guard !original.isEmpty else { return false }
        let w = original.map { $0.lowercased() }

        if ask != nil {
            if answer(w) { return true }
            cancel("Cancelled.")
        }
        if matchHelp(w) { showHelp = true; return true }
        if analysis != nil, w == ["close"] || w == ["dismiss"] { analysis = nil; return true }
        if companionCommand(original, w) { return true }
        if browserCommand(original, w, host) { return true }
        if clipboardCommand(w) { return true }
        if filesCommand(original, w, host) { return true }
        return false
    }

    private func matchHelp(_ w: [String]) -> Bool {
        let text = w.joined(separator: " ")
        return ["help", "voice help", "what can i say", "what can you do", "show commands", "show me commands", "list commands", "commands"].contains(text)
    }

    // MARK: Confirmations

    func start(_ ask: Ask, steps: [() -> Void], finalWords: Set<String>) {
        self.ask = ask
        self.steps = steps
        self.finalWords = finalWords
    }

    private func answer(_ w: [String]) -> Bool {
        guard let current = ask else { return false }
        let set = Set(w)
        if !set.isDisjoint(with: Self.no) || w.joined(separator: " ").contains("never mind") { cancel("Cancelled. Nothing was changed."); return true }
        let said = !set.isDisjoint(with: Self.yes) || w.joined(separator: " ").contains("do it")
        let saidFinal = !set.isDisjoint(with: finalWords)
        if current.step < current.of {
            if said || saidFinal { advance(); return true }
            return false
        }
        if current.of == 1 { if said || saidFinal { advance(); return true }; return false }
        if saidFinal { advance(); return true }
        if said { say("To be sure, say \u{201C}yes, \(finalWords.sorted().first ?? "confirm")\u{201D} or tap the button."); return true }
        return false
    }

    func confirmTapped() { advance() }
    func cancelTapped() { cancel("Cancelled. Nothing was changed.") }

    /// Runs the next step. A step that is not the last one puts up the next question itself; the last one does the work.
    private func advance() {
        guard ask != nil, !steps.isEmpty else { return }
        let run = steps.removeFirst()
        run()
        if steps.isEmpty { ask = nil }
    }

    private func cancel(_ message: String) {
        chainTask?.cancel()
        ask = nil
        steps = []
        say(message)
    }

    // MARK: My Files

    private static func place(_ name: String) -> URL? {
        let fm = FileManager.default
        func dir(_ d: FileManager.SearchPathDirectory) -> URL? { fm.urls(for: d, in: .userDomainMask).first }
        switch name {
        case "downloads", "download": return dir(.downloadsDirectory)
        case "desktop": return dir(.desktopDirectory)
        case "documents", "document": return dir(.documentDirectory)
        case "pictures", "photos", "picture": return dir(.picturesDirectory)
        case "movies", "videos", "movie": return dir(.moviesDirectory)
        case "music": return dir(.musicDirectory)
        case "home": return fm.homeDirectoryForCurrentUser
        case "applications": return URL(fileURLWithPath: "/Applications")
        default: return nil
        }
    }

    private func visibleEntries() -> [FinderEntry] {
        let model = FinderModel.shared
        return FinderModel.read(model.current, showHidden: false).0.filter { !$0.name.hasPrefix(".") }
    }

    private enum Found { case one(FinderEntry), many([FinderEntry]), none }

    private func find(_ target: [String]) -> Found {
        let t = Self.key(target.joined(separator: " "))
        guard t.count >= 2 else { return .none }
        let entries = visibleEntries()
        func stem(_ e: FinderEntry) -> String { Self.key(e.url.deletingPathExtension().lastPathComponent) }
        let exact = entries.filter { Self.key($0.name) == t || stem($0) == t }
        if exact.count == 1 { return .one(exact[0]) }
        let loose = entries.filter { e in
            let k = Self.key(e.name)
            return k.contains(t) || (t.count >= 4 && t.contains(stem(e)) && stem(e).count >= 3)
        }
        if loose.count == 1 { return .one(loose[0]) }
        if loose.count > 1 { return .many(Array(loose.prefix(5))) }
        return .none
    }

    private func selectedOrFound(_ target: [String]) -> FinderEntry? {
        let model = FinderModel.shared
        let pronouns: Set<String> = ["it", "this", "that", "selected", "selection", "these", "them"]
        if target.isEmpty || target.allSatisfy({ pronouns.contains($0.lowercased()) }) {
            guard model.selection.count == 1, let url = model.selection.first else { say("Select a file first, or say its name."); return nil }
            return visibleEntries().first { $0.url == url }
        }
        switch find(target) {
        case .one(let e): return e
        case .many(let list): say("More than one match: " + list.map { $0.name }.joined(separator: ", ") + ". Say the full name."); return nil
        case .none: say("I could not find \u{201C}\(target.joined(separator: " "))\u{201D} in \(model.current.lastPathComponent)."); return nil
        }
    }

    private func filesCommand(_ original: [String], _ w: [String], _ host: Host) -> Bool {
        let model = FinderModel.shared
        let text = w.joined(separator: " ")

        // Open My Files
        if ["open my files", "show my files", "go to my files", "my files", "open files", "open finder"].contains(text) { host.go("My Files"); return true }

        // Go to a folder
        let nav = ["go", "open", "show", "take"]
        var rest = w
        if rest.first == "go" || rest.first == "take" { rest.removeFirst(); if rest.first == "me" { rest.removeFirst() }; if rest.first == "to" { rest.removeFirst() } }
        else if let f = rest.first, nav.contains(f) { rest.removeFirst() }
        rest = rest.filter { !["the", "my", "folder", "in", "files", "file"].contains($0) }
        if rest.count == 1, let url = Self.place(rest[0]), w.first == "go" || w.contains("folder") || w.contains("files") || w.first == "take" {
            host.go("My Files"); model.go(url); say("Showing \(url.lastPathComponent)."); return true
        }
        if text == "go up" || text == "go back" {
            if text == "go up" { model.goUp() } else { model.goBack() }
            return true
        }

        // New folder
        if (w.first == "new" || w.first == "create" || w.first == "make") && w.contains("folder") {
            guard let idx = w.firstIndex(where: { ["called", "named", "folder"].contains($0) }) else { return false }
            let name = original[(idx + 1)...].filter { !["called", "named"].contains($0.lowercased()) }.joined(separator: " ")
            host.go("My Files")
            if name.isEmpty { _ = model.newFolder(); say("Made a new folder."); return true }
            if let made = model.newFolder() { model.rename(made, to: name); say("Made the folder \u{201C}\(name)\u{201D}.") }
            return true
        }

        // Search files
        if let verb = w.first, ["find", "search", "look"].contains(verb), w.contains("file") || w.contains("files") {
            if let idx = w.firstIndex(where: { ["for", "file", "files"].contains($0) }) {
                let query = original[(idx + 1)...].filter { !["for", "file", "files", "called", "named"].contains($0.lowercased()) }.joined(separator: " ")
                if !query.isEmpty { host.go("My Files"); model.query = query; say("Looking for \u{201C}\(query)\u{201D} in \(model.current.lastPathComponent)."); return true }
            }
        }

        // Rename X to Y
        if w.first == "rename" || (text.hasPrefix("change the name of") ) {
            let start = w.first == "rename" ? 1 : 4
            guard w.count > start, let toIndex = w.indices.dropFirst(start).first(where: { w[$0] == "to" || w[$0] == "as" }), toIndex + 1 < w.count else {
                say("Say it like: rename invoice to invoice final."); return true
            }
            let target = Array(original[start..<toIndex]).filter { !Self.filler.contains($0.lowercased()) || ["it", "this", "that"].contains($0.lowercased()) }
            var newName = original[(toIndex + 1)...].joined(separator: " ")
            guard let entry = selectedOrFound(target) else { return true }
            let ext = entry.url.pathExtension
            if !entry.isFolder, !ext.isEmpty, !newName.contains(".") { newName += "." + ext }
            host.go("My Files")
            model.rename(entry.url, to: newName)
            say(model.message.isEmpty ? "Renamed." : model.message)
            return true
        }

        // Delete (Trash), asked twice
        if let verb = w.first, ["delete", "trash", "remove"].contains(verb), !w.contains("clipboard"), !w.contains("shortcut"), !w.contains("collection") {
            let target = Array(original.dropFirst()).filter { !Self.filler.contains($0.lowercased()) || ["it", "this", "that"].contains($0.lowercased()) }
            let mentionsFile = w.contains("file") || w.contains("files") || w.contains("folder") || host.section == "My Files" || !model.selection.isEmpty
            var named = false
            if case .one = find(target) { named = true }
            guard mentionsFile || named else { return false }
            var victims: [FinderEntry] = []
            let manyWords: Set<String> = ["selected", "selection", "these", "them"]
            if target.contains(where: { manyWords.contains($0.lowercased()) }) {
                victims = visibleEntries().filter { model.selection.contains($0.url) }
                if victims.isEmpty { say("Nothing is selected."); return true }
            } else if let one = selectedOrFound(target) { victims = [one] } else { return true }
            let label = victims.count == 1 ? "\u{201C}\(victims[0].name)\u{201D}" : "\(victims.count) items"
            let urls = victims.map { $0.url }
            start(
                Ask(title: "Move \(label) to the Trash?", detail: "Nothing is deleted for good. You can put it back from the Trash.", step: 1, of: 2, yesLabel: "Continue"),
                steps: [
                    { [weak self] in self?.ask = Ask(title: "Last check: move \(label) to the Trash now?", detail: "Say \u{201C}yes, delete\u{201D} or tap Delete.", step: 2, of: 2, yesLabel: "Delete") },
                    { [weak self] in FinderModel.shared.trash(urls); self?.say(FinderModel.shared.message) }
                ],
                finalWords: ["delete", "trash", "confirm"]
            )
            return true
        }

        // Open or reveal a file
        if let verb = w.first, ["open", "reveal", "show"].contains(verb), w.contains("file") || w.contains("folder") || w.contains("finder") {
            let target = Array(original.dropFirst()).filter { !Self.filler.contains($0.lowercased()) && !["in", "finder", "reveal", "show"].contains($0.lowercased()) }
            guard !target.isEmpty, let entry = selectedOrFound(target) else { return !target.isEmpty }
            if verb == "open" && !w.contains("finder") { model.open([entry.url]) } else { model.reveal([entry.url]) }
            say("\(verb == "open" && !w.contains("finder") ? "Opening" : "Showing") \u{201C}\(entry.name)\u{201D}.")
            return true
        }
        if let verb = w.first, verb == "duplicate", w.count > 1, let entry = selectedOrFound(Array(original.dropFirst())) {
            model.duplicate([entry.url]); say("Duplicated \u{201C}\(entry.name)\u{201D}."); return true
        }
        return false
    }

    // MARK: Clipboard

    private func clipboardIndex(_ w: [String]) -> Int {
        if let n = w.first(where: { Int($0) != nil }), let v = Int(n), v >= 1 { return v - 1 }
        for word in w {
            if ["previous", "second", "earlier"].contains(word) { return 1 }
            if word == "third" { return 2 }
            if word == "fourth" { return 3 }
            if word == "fifth" { return 4 }
        }
        return 0
    }

    private func clipboardCommand(_ w: [String]) -> Bool {
        let clip = KeyDoClipboard.shared
        let hasWord = w.contains("clipboard")
        let text = w.joined(separator: " ")
        let items = clip.openEntries
        func describe(_ e: ClipboardEntry) -> String {
            if e.isImage { return "the picture" }
            let t = (e.title.isEmpty ? e.text : e.title).replacingOccurrences(of: "\n", with: " ")
            return "\u{201C}" + (t.count > 40 ? String(t.prefix(40)) + "\u{2026}" : t) + "\u{201D}"
        }

        // Put an earlier copy back on the clipboard
        let backVerb = ["copy", "paste", "use", "put"].contains(w.first ?? "")
        let backWord = hasWord || w.contains("previous") || (w.contains("copy") && w.contains("last"))
        let copyNeedsClipboard = w.first != "copy" || hasWord
        if backVerb && backWord && copyNeedsClipboard {
            guard !items.isEmpty else { say("The clipboard history is empty."); return true }
            let index = clipboardIndex(w)
            guard index < items.count else { say("I only have \(items.count) item\(items.count == 1 ? "" : "s") in the clipboard history."); return true }
            clip.copy(items[index])
            say("Ready: \(describe(items[index])). Press Command V to paste it.")
            return true
        }

        guard hasWord else { return false }

        let oneItemWords: Set<String> = ["item", "last", "latest", "copy", "previous", "first", "second", "third"]
        let aboutOneItem = !oneItemWords.isDisjoint(with: Set(w))
        if ["clear", "empty", "delete", "wipe"].contains(w.first ?? ""), !aboutOneItem {
            let count = items.filter { !$0.pinned }.count
            guard count > 0 else { say("There is nothing to clear. Pinned items stay."); return true }
            start(
                Ask(title: "Clear \(count) clipboard item\(count == 1 ? "" : "s")?", detail: "Pinned items stay.", step: 1, of: 2, yesLabel: "Continue"),
                steps: [
                    { [weak self] in self?.ask = Ask(title: "Last check: clear the clipboard history?", detail: "Say \u{201C}yes, clear\u{201D} or tap Clear.", step: 2, of: 2, yesLabel: "Clear") },
                    { [weak self] in KeyDoClipboard.shared.clearUnpinned(); self?.say("Clipboard history cleared. Pinned items stay.") }
                ],
                finalWords: ["clear", "delete", "confirm"]
            )
            return true
        }
        if ["delete", "remove"].contains(w.first ?? "") {
            guard !items.isEmpty else { say("The clipboard history is empty."); return true }
            let index = clipboardIndex(w)
            guard index < items.count else { say("There is no item number \(index + 1)."); return true }
            let entry = items[index]
            start(
                Ask(title: "Delete \(describe(entry)) from the clipboard history?", detail: "This one item only.", step: 1, of: 1, yesLabel: "Delete"),
                steps: [{ [weak self] in KeyDoClipboard.shared.delete(entry); self?.say("Deleted from the clipboard history.") }],
                finalWords: ["delete", "confirm"]
            )
            return true
        }
        if w.first == "pin" || w.first == "unpin" {
            guard !items.isEmpty else { say("The clipboard history is empty."); return true }
            let entry = items[min(clipboardIndex(w), items.count - 1)]
            clip.togglePin(entry)
            say(entry.pinned ? "Unpinned." : "Pinned \(describe(entry)). It stays when you clear the history.")
            return true
        }
        if w.first == "pause" || w.first == "resume" || w.first == "stop" || w.first == "start" {
            clip.paused = (w.first == "pause" || w.first == "stop")
            say(clip.paused ? "Clipboard history is paused." : "Clipboard history is on.")
            return true
        }
        if text.contains("how many") {
            say("\(items.count) item\(items.count == 1 ? "" : "s") in the clipboard history.")
            return true
        }
        if let verb = w.first, ["find", "search", "look"].contains(verb), let inIndex = w.firstIndex(where: { $0 == "for" || $0 == "in" }) {
            var term: [String] = []
            if w[inIndex] == "for" { term = Array(w[(inIndex + 1)...]).filter { $0 != "in" && $0 != "clipboard" && $0 != "the" && $0 != "my" } }
            else { term = Array(w[1..<inIndex]).filter { $0 != "the" && $0 != "my" } }
            let query = term.joined(separator: " ")
            guard !query.isEmpty else { return false }
            let hits = items.filter { ($0.title + " " + $0.text).lowercased().contains(query) }
            guard let first = hits.first else { say("Nothing in the clipboard history matches \u{201C}\(query)\u{201D}."); return true }
            clip.copy(first)
            say("\(hits.count) match\(hits.count == 1 ? "" : "es"). Copied \(describe(first)). Press Command V to paste it.")
            return true
        }
        return false
    }

    // MARK: Browser

    private static func pageURL(_ part: String) -> String {
        let t = part.trimmingCharacters(in: .whitespaces)
        let tight = t.replacingOccurrences(of: " ", with: "")
        let looksLikeSite = !t.contains(" ") || tight.contains(".")
        if looksLikeSite, tight.contains("."), !tight.hasSuffix(".") {
            return tight.contains("://") ? tight : "https://" + tight
        }
        return "https://www.google.com/search?q=" + (t.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? t)
    }

    private static func indexOf(_ phrase: [String], in words: [String]) -> Int? {
        guard !phrase.isEmpty, words.count >= phrase.count else { return nil }
        for i in 0...(words.count - phrase.count) where Array(words[i..<i + phrase.count]) == phrase { return i }
        return nil
    }

    private func browserCommand(_ original: [String], _ w: [String], _ host: Host) -> Bool {
        let text = w.joined(separator: " ")
        let browser = host.browser

        if ["close split screen", "close split", "exit split screen", "close split view", "single screen", "one screen", "stop comparing"].contains(text) {
            browser.splitEnabled = false; say("Back to one page."); return true
        }
        if ["swap sides", "swap pages", "swap screens", "flip sides", "switch sides"].contains(text) {
            if browser.splitSecondary != nil { browser.swapSplit(); say("Swapped the two pages.") } else { say("There is no split screen open.") }
            return true
        }

        // analyse / summarise / which is better
        let analyseVerbs: Set<String> = ["analyse", "analyze", "summarise", "summarize"]
        if let verb = w.first, analyseVerbs.contains(verb) || text.hasPrefix("which is better") || text.hasPrefix("what is different") || text.hasPrefix("what's different") || text.hasPrefix("tell me the difference") {
            let onPages = w.contains("page") || w.contains("pages") || w.contains("this") || w.contains("both") || w.contains("them") || w.contains("these") || w.contains("it") || text.hasPrefix("which is better") || text.contains("different")
            guard onPages || host.section == "Browser" else { return false }
            let focus = text.contains("price") ? "Focus on prices." : (text.contains("feature") ? "Focus on features." : (text.contains("review") ? "Focus on reviews." : ""))
            analyse(host: host, focus: focus)
            return true
        }

        // compare A and B, or "A vs B side by side"
        let side = text.contains("side by side") || text.contains("split screen") || text.contains("split view") || text.contains("split the screen")
        let compareLead = w.first == "compare" || w.first == "versus"
        guard compareLead || side else { return false }
        var parts = original
        var lowered = parts.map { $0.lowercased() }
        let drop: [[String]] = [["on", "split", "screen"], ["in", "split", "screen"], ["in", "split", "view"], ["split", "the", "screen"], ["split", "screen"], ["split", "view"], ["side", "by", "side"]]
        for phrase in drop {
            while let i = Self.indexOf(phrase, in: lowered) {
                parts.removeSubrange(i..<i + phrase.count)
                lowered.removeSubrange(i..<i + phrase.count)
            }
        }
        let leading: Set<String> = ["compare", "open", "search", "show", "find", "look", "up", "for", "me", "the"]
        while let f = lowered.first, leading.contains(f) {
            parts.removeFirst()
            lowered.removeFirst()
        }
        let splitters: Set<String> = ["and", "vs", "versus", "with", "against", "v"]
        guard let cut = lowered.firstIndex(where: { splitters.contains($0) }), cut > 0, cut + 1 < lowered.count else { return false }
        let a = parts[0..<cut].joined(separator: " ")
        let b = parts[(cut + 1)...].joined(separator: " ")
        guard !a.isEmpty, !b.isEmpty else { return false }

        host.go("Browser")
        browser.splitLinked = false
        browser.startSplit()
        browser.address = Self.pageURL(a)
        browser.navigate()
        browser.openInSplit(Self.pageURL(b))
        say("Side by side: \(a) and \(b). Say \u{201C}analyse both pages\u{201D} for a quick comparison.")
        return true
    }

    private func analyse(host: Host, focus: String) {
        guard SmartFindEngine.hasKey else { say("Analysing needs an AI key. Add one in Settings, then say it again."); return }
        let views = Array(BrowserVoice.visibleWebViews().prefix(2))
        guard !views.isEmpty else { say("Open a page in the KeyDo browser first."); return }
        analysing = true
        analysis = nil
        say("Reading \(views.count == 2 ? "both pages" : "the page")\u{2026}")
        let script = "JSON.stringify({title:document.title,url:location.href,text:(document.body?document.body.innerText:'').slice(0,9000)})"
        Task { [weak self] in
            var pages: [(title: String, url: String, text: String)] = []
            for web in views {
                let result: Any? = await withCheckedContinuation { continuation in web.evaluateJavaScript(script) { value, _ in continuation.resume(returning: value) } }
                if let json = result as? String,
                   let data = json.data(using: .utf8),
                   let obj = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
                    pages.append((obj["title"] ?? "", obj["url"] ?? "", obj["text"] ?? ""))
                }
            }
            guard let self else { return }
            guard !pages.isEmpty else { self.analysing = false; self.say("I could not read that page."); return }
            var prompt: String
            if pages.count == 2 {
                prompt = "Compare these two web pages for a busy person. Give: a one-line verdict, a short table of the main differences (as plain lines, 'Topic: A vs B'), prices or numbers if shown, and which one fits whom. Be specific and short. \(focus)\n\nPAGE A: \(pages[0].title) (\(pages[0].url))\n\(pages[0].text)\n\nPAGE B: \(pages[1].title) (\(pages[1].url))\n\(pages[1].text)"
            } else {
                prompt = "Analyse this web page for a busy person: what it is, the key facts and numbers, and what to do next. Short bullet lines. \(focus)\n\nPAGE: \(pages[0].title) (\(pages[0].url))\n\(pages[0].text)"
            }
            do {
                let answer = try await SmartFindEngine.ask(prompt, tokens: 900)
                self.analysis = answer.trimmingCharacters(in: .whitespacesAndNewlines)
                self.reply = ""
            } catch {
                self.say("The analysis did not work: \(error.localizedDescription)")
            }
            self.analysing = false
        }
    }
}

// MARK: Cards

/// What KeyDo Live shows above the voice strip: the question it is asking, its short answers, the analysis and the help.
struct KeyDoLiveCards: View {
    @ObservedObject private var live = KeyDoLive.shared

    var body: some View {
        VStack(spacing: 10) {
            if live.showHelp { help }
            if let text = live.analysis { analysisCard(text) }
            if live.analysing { pill("Analysing\u{2026}") }
            if let ask = live.ask { askCard(ask) }
            if !live.reply.isEmpty, live.ask == nil { pill(live.reply) }
        }
        .frame(maxWidth: 520)
        .padding(.horizontal, 16)
        .animation(.easeOut(duration: 0.2), value: live.ask)
        .animation(.easeOut(duration: 0.2), value: live.reply)
        .animation(.easeOut(duration: 0.2), value: live.showHelp)
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .background(Butter.cream, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Butter.honey, lineWidth: 1))
            .shadow(color: .black.opacity(0.14), radius: 14, y: 4)
            .environment(\.colorScheme, .light)
    }

    private func pill(_ text: String) -> some View {
        Text(text).font(ZervaFonts.text(13, .medium)).foregroundStyle(Butter.cocoa).multilineTextAlignment(.leading)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(Butter.cream, in: Capsule())
            .overlay(Capsule().stroke(Butter.honey, lineWidth: 1))
            .shadow(color: .black.opacity(0.10), radius: 8, y: 2)
            .environment(\.colorScheme, .light)
    }

    private func askCard(_ ask: KeyDoLive.Ask) -> some View {
        card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Step \(ask.step) of \(ask.of)").font(ZervaFonts.text(11, .bold)).foregroundStyle(Butter.inkMuted)
                Text(ask.title).font(ZervaFonts.display(17)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
                Text(ask.detail).font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button("Cancel") { live.cancelTapped() }.buttonStyle(.kdBordered)
                    Spacer()
                    Button(ask.yesLabel) { live.confirmTapped() }.buttonStyle(.kdProminent).tint(Butter.coralInk)
                }
            }
        }
    }

    private func analysisCard(_ text: String) -> some View {
        card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Analysis").font(ZervaFonts.display(17)).foregroundStyle(Butter.cocoa)
                    Spacer()
                    Button("Copy") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) }.buttonStyle(.kdBordered).controlSize(.small)
                    Button { live.analysis = nil } label: { Image(systemName: "xmark") }.buttonStyle(.kdBordered).controlSize(.small)
                }
                ScrollView { Text(text).font(ZervaFonts.text(14)).foregroundStyle(Butter.cocoa).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }
                    .frame(maxHeight: 260)
            }
        }
    }

    private var help: some View {
        card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("What you can say").font(ZervaFonts.display(17)).foregroundStyle(Butter.cocoa)
                    Spacer()
                    Button { live.showHelp = false } label: { Image(systemName: "xmark") }.buttonStyle(.kdBordered).controlSize(.small)
                }
                group("My Files", ["rename invoice to invoice final", "delete report.pdf (asks twice, then the Trash)", "go to downloads", "new folder called Taxes", "find file passport"])
                group("Clipboard", ["copy the previous clipboard item", "pin the latest clipboard item", "find invoice in clipboard", "clear my clipboard (asks twice)", "pause the clipboard"])
                group("Browser", ["compare amazon and flipkart", "iphone vs pixel side by side", "analyse both pages", "swap sides, close split screen"])
                group("Other apps (companion cursor)", ["click Send", "type thanks for your time", "press enter", "scroll down", "where is Search", "switch to Mail"])
                group("Anywhere", ["open WishStudio, open Clipboard", "yes / cancel to answer a question"])
            }
        }
    }

    private func group(_ title: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(ZervaFonts.text(12, .bold)).foregroundStyle(Butter.coralInk)
            ForEach(lines, id: \.self) { Text("\u{201C}\($0)\u{201D}").font(ZervaFonts.text(13)).foregroundStyle(Butter.cocoa) }
        }
    }
}
