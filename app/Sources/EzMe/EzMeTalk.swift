// EzMeTalk.swift
// Talking to KeyDo, in one place.
//
//   hold \ or fn, talk, let go      it is done, or typed where the cursor is
//   press \ \ (or fn twice), talk   hands free: one press of \ or fn stops it, and so does a pause
//   Escape                          forget it
//
// What was said is read once by KDUnderstand: a command is done ("make a birthday card for Rahul", "make an app"),
// the name of a saved shortcut is pasted, and everything else is typed. Nothing here changes how a key works:
// fn and Escape are only watched, and the \ key keeps its way through the key tap in EzMe.swift.
import SwiftUI
import AppKit
import AVFoundation
import Speech

/// True while KeyDo listens hands free. The key tap reads it, so it stays a plain global.
var keydoTalking = false

extension Notification.Name {
    /// The \ key was pressed while KeyDo listened hands free.
    static let keydoTalkStop = Notification.Name("KeyDoTalkStop")
    /// Talking started over another app. The main screen notes which app the words are for.
    static let keydoTalkBegan = Notification.Name("KeyDoTalkBegan")
}

// MARK: - Names that sound alike

/// How close something heard is to a name. A microphone hears "rahool" for Rahul and "up builder" for AppBuilder.
enum KDMatch {
    private static let numbers = ["zero": "0", "one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10", "thirty": "30"]

    static func split(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "\u{2019}", with: "").replacingOccurrences(of: "'", with: "")
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map { numbers[String($0)] ?? String($0) }
    }

    private static let swaps: [(String, String)] = [
        ("tion", "shn"), ("ght", "t"), ("ph", "f"), ("bh", "b"), ("dh", "d"), ("gh", "g"), ("kh", "k"), ("th", "t"), ("wh", "w"), ("ck", "k"),
        ("sch", "sk"), ("sh", "S"), ("ch", "C"), ("qu", "kv"), ("x", "ks"), ("z", "s"), ("w", "v"), ("j", "C"), ("ee", "i"), ("oo", "u"),
    ]

    /// A word written the way it sounds, without its vowels.
    static func sound(_ word: String) -> String {
        var text = word
        for (from, to) in swaps { text = text.replacingOccurrences(of: from, with: to) }
        let letters = Array(text)
        var out = ""
        for (index, letter) in letters.enumerated() {
            let next: Character = index + 1 < letters.count ? letters[index + 1] : " "
            var mark = letter
            if letter == "c" { mark = "eiy".contains(next) ? "s" : "k" } else if letter == "q" { mark = "k" } else if letter == "g", "eiy".contains(next) { mark = "C" }
            if "aeiouy".contains(mark) { if index == 0 { out.append("a") }; continue }
            if mark == "h", index > 0 { continue }
            if out.last == mark { continue }
            out.append(mark)
        }
        return out
    }

    private static func steps(_ a: [Character], _ b: [Character]) -> Int {
        if a == b { return 0 }
        if a.isEmpty || b.isEmpty { return max(a.count, b.count) }
        var last = Array(0...b.count)
        for i in 1...a.count {
            var row = [i]
            row.reserveCapacity(b.count + 1)
            for j in 1...b.count { row.append(min(last[j] + 1, row[j - 1] + 1, last[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))) }
            last = row
        }
        return last[b.count]
    }

    /// 1 when the letters are the same, 0 when none is.
    static func close(_ a: String, _ b: String) -> Double {
        let longest = max(a.count, b.count)
        return longest == 0 ? 0 : 1 - Double(steps(Array(a), Array(b))) / Double(longest)
    }

    private static func word(_ a: String, _ b: String) -> Double {
        if a == b { return 1 }
        var value = close(a, b)
        let left = sound(a), right = sound(b)
        if left.count > 1, left == right { value = max(value, a.count > 3 ? 0.9 : 0.8) }
        if min(a.count, b.count) >= 4, a.hasPrefix(b) || b.hasPrefix(a) { value = max(value, 0.88) }
        return value
    }

    /// 0 to 1. From about 0.8 it is safe to act; below 0.6 it is something else.
    static func score(_ heard: [String], _ name: [String]) -> Double {
        guard !heard.isEmpty, !name.isEmpty else { return 0 }
        let a = heard.joined(), b = name.joined()
        if a == b { return 1 }
        // Far too long or short to be this name.
        if a.count > b.count * 4 + 8 || b.count > a.count * 4 + 8 { return 0 }
        var whole = close(a, b)
        let left = sound(a), right = sound(b)
        if left.count > 2, left == right { whole = max(whole, 0.92) }
        var cover = 0.0
        for part in name { cover += heard.map { word($0, part) }.max() ?? 0 }
        cover /= Double(name.count)
        let extra = Double(max(0, heard.count - name.count)) / Double(heard.count)
        return max(whole, cover * (1 - (name.count > 1 || heard.count == 1 ? 0.45 : 0.6) * extra) * 0.98)
    }
}

// MARK: - What was meant

enum KDMake: String {
    case app, shortcut, picture, prompt, document, video, collage, set

    static func title(_ kind: KDMake) -> String {
        switch kind {
        case .app: return "Make an app"
        case .shortcut: return "New shortcut"
        case .picture: return "Draw a picture"
        case .prompt: return "Write a prompt"
        case .document: return "Make a document"
        case .video: return "Edit a video"
        case .collage: return "Make a collage"
        case .set: return "Make a set of shortcuts"
        }
    }
    static func symbol(_ kind: KDMake) -> String {
        switch kind {
        case .app: return "square.grid.2x2"
        case .shortcut: return "plus"
        case .picture: return "photo"
        case .prompt: return "sparkle"
        case .document: return "doc.richtext"
        case .video: return "film"
        case .collage: return "square.grid.3x3"
        case .set: return "square.stack.3d.up"
        }
    }
}

enum KDHeard {
    case card(KDCard)
    /// A poster or an invoice, made right there.
    case made(KDMade)
    /// "Make an app that counts water": the kind of thing, and the words that describe it.
    case make(KDMake, String)
    case tool(KDTool)
    /// A timer, a conversion, the screen text tool and the like.
    case handy(String)
    case sum(String)
    /// A saved shortcut was named.
    case clip(Clip)
    /// "Open WhatsApp", "go to settings".
    case open(String)
    /// Close to a few names, but not sure enough to act.
    case choose([Clip], [KDTool])
    /// Something for the assistant: mail, meetings, a message, a picture.
    case aide(KDAideJob)
    /// One of the tools of the library, with the values that were said.
    case box(String, [String: String])
    /// Not for KeyDo. Type it.
    case words

    /// A short name, for the tests.
    var name: String {
        switch self {
        case .card(let card): return "card " + card.occasion + (card.name.isEmpty ? "" : " " + card.name)
        case .made(.poster(let poster)): return "poster " + poster.title
        case .made(.card(let card)): return "card " + card.occasion + " " + card.name
        case .made(.invoice(let bill)): return "invoice " + bill.to + " " + bill.money(bill.total)
        case .make(let kind, let words): return "make " + kind.rawValue + (words.isEmpty ? "" : ": " + words)
        case .tool(let tool): return "tool " + tool.title
        case .handy: return "handy"
        case .sum(let value): return "sum " + value
        case .clip(let clip): return "clip " + clip.name
        case .open(let words): return words
        case .choose: return "choose"
        case .aide(let job): return job.name
        case .box(let id, _): return "box " + id
        case .words: return "words"
        }
    }
}

enum KDUnderstand {
    private static let makes: Set<String> = ["make", "create", "build", "design", "draw", "generate", "prepare", "add", "new", "mek", "banao"]
    private static let opens: Set<String> = ["open", "show", "start", "launch", "go", "run"]
    private static let asks: Set<String> = ["copy", "paste", "insert", "type", "use"]
    private static let small: Set<String> = ["a", "an", "the", "new", "me", "some", "one", "my", "our", "this", "please", "quick", "nice", "simple", "small"]
    private static let joins: Set<String> = ["of", "for", "that", "to", "which", "with", "about", "called", "named", "where", "and", "from"]

    private static let things: [(kind: KDMake, words: [[String]])] = [
        (.document, [["invoice"], ["bill"], ["quotation"], ["quote"], ["offer", "letter"], ["leave", "application"], ["job", "application"], ["appointment", "letter"], ["letter"], ["agreement"], ["certificate"], ["resume"], ["contract"], ["form"], ["catalogue"], ["catalog"], ["invitation"], ["document"]]),
        (.set, [["collection"], ["set", "of", "shortcuts"], ["shortcut", "set"]]),
        (.shortcut, [["shortcut"], ["short", "cut"], ["snippet"]]),
        (.prompt, [["prompt"]]),
        (.collage, [["collage"]]),
        (.video, [["video"], ["reel"]]),
        (.picture, [["picture"], ["image"], ["photo"], ["drawing"], ["painting"], ["poster"], ["logo"], ["wallpaper"], ["illustration"], ["pic"]]),
        (.app, [["app"], ["application"], ["tool"], ["calculator"], ["tracker"]]),
    ]

    /// Lower case, without "hey KeyDo", "please" and "can you", and with the usual mishearings put right.
    static func tidy(_ spoken: String) -> String {
        var text = " " + KDMatch.split(spoken).joined(separator: " ") + " "
        for (from, to) in [
            (" birth day ", " birthday "), (" bday ", " birthday "), (" key do ", " keydo "), (" kiddo ", " keydo "), (" keydough ", " keydo "), (" kido ", " keydo "),
            (" what s app ", " whatsapp "), (" whats app ", " whatsapp "),
            (" birthday cart ", " birthday card "), (" birthday guard ", " birthday card "), (" birthday car ", " birthday card "), (" birthday court ", " birthday card "), (" birthday cut ", " birthday card "), (" greeting cart ", " greeting card "),
            (" make an up ", " make an app "), (" make a up ", " make an app "), (" make and app ", " make an app "), (" make an ap ", " make an app "), (" make a nap ", " make an app "), (" make up ", " make an app "), (" make app ", " make an app "),
            (" create an up ", " create an app "), (" create a nap ", " create an app "), (" build an up ", " build an app "),
            (" bana do ", " banao "), (" bana de ", " banao "), (" bana dijiye ", " banao "), (" bana dena ", " banao "), (" khol do ", " kholo "), (" khol de ", " kholo "),
        ] { text = text.replacingOccurrences(of: from, with: to) }
        text = text.trimmingCharacters(in: .whitespaces)
        var changed = true
        while changed {
            changed = false
            for lead in ["hey keydo", "hi keydo", "ok keydo", "okay keydo", "keydo", "please", "can you please", "can you", "could you", "would you", "will you", "i want you to", "i want to", "i want", "i need to", "i need", "i would like to", "let us", "lets", "okay", "ok", "so", "um", "uh", "bro", "yaar", "zara", "ek", "just", "and"]
            where text.hasPrefix(lead + " ") { text = String(text.dropFirst(lead.count + 1)); changed = true }
            for tail in ["please", "for me", "right now", "now", "yaar", "bro", "thank you"] where text.hasSuffix(" " + tail) && !text.hasPrefix("birthday") {
                text = String(text.dropLast(tail.count + 1)); changed = true
            }
        }
        // "Rahul ke liye birthday card banao" and "app banao": the verb goes to the front, like in English.
        for (verb, word) in [("banao", "make"), ("kholo", "open")] where text.hasSuffix(" " + verb) {
            var rest = String(text.dropLast(verb.count + 1))
            if let mark = rest.range(of: " ke liye ") {
                let who = String(rest[..<mark.lowerBound])
                rest = String(rest[mark.upperBound...]).replacingOccurrences(of: "ek ", with: "") + " for " + who
            }
            text = word + " " + rest
        }
        return text
    }

    private static func made(_ words: [String]) -> KDHeard? {
        guard let verb = words.first, makes.contains(verb) else { return nil }
        var rest = Array(words.dropFirst())
        while let first = rest.first, small.contains(first) { rest.removeFirst() }
        guard !rest.isEmpty else { return nil }
        // The thing itself is the last word before "for", "of" or "that": "a water tracker app", "a photo collage", "an app that counts water".
        let stop = rest.dropFirst().firstIndex { ["for", "of", "that", "to", "which", "with", "about", "called", "named", "where", "from"].contains($0) } ?? rest.count
        var best: (at: Int, length: Int, kind: KDMake)?
        for thing in things {
            for name in thing.words {
                for at in 0..<min(stop, 7) where at + name.count <= rest.count {
                    let part = Array(rest[at..<(at + name.count)])
                    guard part == name || (name.count == 1 && part[0] == name[0] + "s") else { continue }
                    let end = at + name.count, bestEnd = best.map { $0.at + $0.length } ?? 0
                    if best == nil || end > bestEnd || (end == bestEnd && name.count > best!.length) { best = (at, name.count, thing.kind) }
                }
            }
        }
        guard let best else { return verb == "draw" ? .make(.picture, rest.joined(separator: " ")) : nil }
        let before = Array(rest[..<best.at])
        var after = Array(rest[(best.at + best.length)...])
        // "Make a poster and tell me what you think" is said to a person.
        if after.first == "and" { return nil }
        while let first = after.first, joins.contains(first) || small.contains(first) { after.removeFirst() }
        // A document keeps its own name, so the right one can be opened.
        let named = best.kind == .document ? Array(rest[best.at..<(best.at + best.length)]) : []
        return .make(best.kind, (before + named + after).joined(separator: " "))
    }

    /// "Farhan phone number" must never paste Karan's: the word that sets this shortcut apart from its neighbours has to match by itself.
    private static func sure(_ heard: [String], _ clip: Clip, among clips: [Clip]) -> Bool {
        let name = KDMatch.split(clip.name)
        guard name.count > 1, heard.count > 1, KDMatch.close(heard.joined(), name.joined()) < 0.9 else { return true }
        // "You pi id" is "UPI ID": the same sounds in a row, split in another place.
        if heard.count != name.count, KDMatch.sound(heard.joined()) == KDMatch.sound(name.joined()) { return true }
        var seen: [String: Int] = [:]
        for other in clips where other.id != clip.id { for word in Set(KDMatch.split(other.name)) { seen[word, default: 0] += 1 } }
        for word in name where (seen[word] ?? 0) == 0 {
            if (heard.map { KDMatch.score([$0], [word]) }.max() ?? 0) < 0.72 { return false }
        }
        return true
    }

    /// `strict` is for words spoken over another app. A long sentence there is meant for that app, so only short, clear commands count.
    static func decide(_ spoken: String, clips: [Clip], strict: Bool, hasApp: (String) -> Bool = { name in KDMacApps.match(name) != nil && !KDCatalog.all.contains { $0.title.caseInsensitiveCompare(name) == .orderedSame } }) -> KDHeard {
        var question: KDAideJob?
        // A skill ("every day at nine open Notion"), something to remember, or what KeyDo did.
        if !strict || spoken.lowercased().hasPrefix("hey keydo") || spoken.range(of: "^(?:make|create|new) (?:me )?(?:a )?(?:new )?(?:skill|routine)", options: [.regularExpression, .caseInsensitive]) != nil {
            if KDMemory.heard(spoken) != nil || KDDiary.heard(spoken) { return .aide(.pal(spoken)) }
            if MainActor.assumeIsolated({ KDSkillMaker.heard(spoken) != nil }) { return .aide(.pal(spoken)) }
        }
        if let card = KDCard.certificate(spoken) { return .card(card) }
        if let job = KDAide.read(spoken, strict: strict, hasApp: hasApp) { if case .ask = job { question = job } else { return .aide(job) } }
        let said = tidy(spoken)
        let words = said.split(separator: " ").map(String.init)
        guard let first = words.first else { return .words }
        let verb = makes.contains(first), asked = asks.contains(first), opening = opens.contains(first)
        // A tool of the library, said the way it is meant. Sums, timers and the person's own shortcuts come first.
        if KDAsk.sum(spoken) == nil, KDHandy.read(spoken) == nil, KDHandy.read(said) == nil, let box = KDToolBox.hear(spoken, strict: strict), !clips.contains(where: { KDTodayView.isOwn($0) && KDMatch.split($0.name).joined() == words.joined() }) { return .box(box.id, box.values) }
        // A poster or an invoice may be described in one long sentence.
        if verb || words.first == "write", let made = KDMade.heard(spoken, tidy: said) { return .made(made) }
        if strict, words.count > 10 { return .words }

        if let card = KDAsk.card(said), !strict || verb || words.contains("card") || words.contains("cards") { return .card(card) }
        if verb, words.contains("card") || words.contains("cards") { return .card(KDCard()) }
        if let thing = made(words) { return thing }
        if let sum = KDAsk.sum(spoken) { return .sum(sum) }
        if KDHandy.read(spoken) != nil { return .handy(spoken) }
        if KDHandy.read(said) != nil { return .handy(said) }

        // Saved shortcuts, by name.
        var wanted = words
        while wanted.count > 1, let lead = wanted.first, asks.contains(lead) || opens.contains(lead) || small.contains(lead) { wanted.removeFirst() }
        if wanted.count > 1, wanted.last == "shortcut" { wanted.removeLast() }
        var found: [(clip: Clip, score: Double)] = []
        if wanted.count <= 6 {
            for clip in clips where KDTodayView.isOwn(clip) {
                let score = max(KDMatch.score(wanted, KDMatch.split(clip.name)), KDMatch.score(wanted, KDMatch.split(clip.key)) * 0.97)
                if score >= 0.55 { found.append((clip, score)) }
            }
            found.sort { $0.score > $1.score }
        }
        let tools = KDCatalog.all.map { (tool: $0, score: KDMatch.score(wanted, KDMatch.split($0.title))) }.filter { $0.score >= 0.55 }.sorted { $0.score > $1.score }
        let clip = found.first, tool = tools.first
        if !opening, let clip, clip.score >= (asked ? 0.72 : strict ? 0.86 : 0.8), clip.score >= (tool?.score ?? 0) || asked {
            // Two names that sound nearly the same ("Ritu phone number", "Rohit phone number"): show them and let the person choose.
            let near = found.filter { clip.score - $0.score < 0.08 && $0.clip.id != clip.clip.id }
            let exact = KDMatch.split(clip.clip.name).joined() == wanted.joined()
            if !exact, !near.isEmpty {
                let said = wanted.joined()
                let close = ([clip] + near).map { ($0.clip, KDMatch.close(said, KDMatch.split($0.clip.name).joined())) }.sorted { $0.1 > $1.1 }
                return .choose(close.prefix(3).map { $0.0 }, [])
            }
            if exact || Self.sure(wanted, clip.clip, among: clips) { return .clip(clip.clip) }
            if asked { return .choose([clip.clip], []) }
        }
        if opening || !strict, let tool, tool.score >= 0.8 { return .tool(tool.tool) }
        // Over another app only a short, plain "open ..." counts. "Open the door please" is a message.
        if opening, !strict || (words.count <= 3 && (first == "open" || first == "launch" || said.hasPrefix("go to ")) && !["the", "a", "an", "it", "up"].contains(words.dropFirst().first ?? "")) { return .open(said) }
        if strict { return .words }

        if let question { return .aide(question) }
        // Inside KeyDo nothing is lost: say what came close.
        if let tool = KDAsk.tool(said), words.count <= 6 { return .tool(tool) }
        if !found.isEmpty || !tools.isEmpty { return .choose(found.prefix(3).map { $0.clip }, tools.prefix(2).map { $0.tool }) }
        return .open(said)
    }
}

// MARK: - Words for another page

/// Words that were spoken for a tool, waiting for that tool to open.
@MainActor final class KDHandoff: ObservableObject {
    static let shared = KDHandoff()
    @Published var app: String?
    @Published var picture: String?
    @Published var document: String?
}

// MARK: - The microphone

/// Keeps the sound of this sentence, so it can be read a second time when the Mac's own recogniser fails, and hands it to every listener.
final class KDSound: @unchecked Sendable {
    private let lock = NSLock()
    private var buffers: [AVAudioPCMBuffer] = []
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var ear: KDEar?

    func begin(_ next: SFSpeechAudioBufferRecognitionRequest) { lock.lock(); buffers = []; request = next; lock.unlock() }
    func add(_ buffer: AVAudioPCMBuffer) { lock.lock(); if buffers.count < 4000 { buffers.append(buffer) }; request?.append(buffer); ear?.add(buffer); lock.unlock() }
    func again(_ next: SFSpeechAudioBufferRecognitionRequest) { lock.lock(); for buffer in buffers { next.append(buffer) }; request = next; lock.unlock() }
    /// The newest model needs a moment to wake up. It gets everything that was said since the start. `over` means the talking has already stopped.
    func join(_ next: KDEar, over: Bool) { lock.lock(); for buffer in buffers { next.add(buffer) }; if !over { ear = next }; lock.unlock(); if over { next.end() } }
    func end() { lock.lock(); request?.endAudio(); request = nil; let last = ear; ear = nil; lock.unlock(); last?.end() }
    func clear() { lock.lock(); buffers = []; request = nil; let last = ear; ear = nil; lock.unlock(); last?.cancel() }
}

@MainActor final class KDMic {
    var onText: (String) -> Void = { _ in }
    var onLevel: (CGFloat) -> Void = { _ in }
    var onFail: (String) -> Void = { _ in }
    private var engine = AVAudioEngine()
    private let sound = KDSound()
    private var recogniser: SFSpeechRecognizer?
    private var task: SFSpeechRecognitionTask?
    private var text = ""
    /// Sentences already finished. The recogniser starts from nothing after a long pause, and after a minute it is started again.
    private var kept = ""
    private var piece = Date()
    private var token = 0
    private var attempt = 0
    private var finish: ((String) -> Void)?
    private var smooth: CGFloat = 0
    private var tapped = false
    private var local = true
    private var names: [String] = []
    /// What the newest model wrote so far, and if it is at work on this sentence.
    private var better = ""
    private enum Ear { case none, waking, on, over }
    private var ear: Ear = .none
    private var oldOver = false
    /// The Mac's own recogniser failed before, for example because its language is not downloaded. Then Apple's is asked first.
    private static var localFailed = false

    /// Sound from before the microphone was asked for: the words right after "Hey KeyDo".
    private var lead: (() -> [AVAudioPCMBuffer])?

    func start(names: [String], lead: (() -> [AVAudioPCMBuffer])? = nil) {
        self.lead = lead
        token += 1
        let mine = token
        text = ""
        kept = ""
        better = ""
        ear = .none
        oldOver = false
        finish = nil
        self.names = names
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

    private static func pick() -> SFSpeechRecognizer? {
        for id in KDEars.languages(chosen: KDEars.chosen) {
            if let found = SFSpeechRecognizer(locale: Locale(identifier: id)), found.isAvailable { return found }
        }
        return SFSpeechRecognizer()
    }

    private func begin(_ mine: Int) {
        let found = Self.pick()
        recogniser = found
        local = (found?.supportsOnDeviceRecognition ?? false) && !Self.localFailed
        // A fresh engine each time: after the microphone was changed (headphones, a phone nearby) an old one can stay silent.
        engine = AVAudioEngine()
        let input = engine.inputNode
        guard input.outputFormat(forBus: 0).sampleRate > 0, input.outputFormat(forBus: 0).channelCount > 0 else { fail("No microphone was found."); return }
        let first = request()
        sound.begin(first)
        Self.tap(input, sound) { [weak self] value in DispatchQueue.main.async { self?.push(value) } }
        tapped = true
        piece = Date()
        engine.prepare()
        do { try engine.start() } catch { _ = lead?(); lead = nil; fail("The microphone didn\u{2019}t start. Try again."); return }
        if let lead { for buffer in lead() { sound.add(buffer) }; self.lead = nil }
        wake(mine)
        if found?.isAvailable == true { listen(to: first, mine) } else { oldOver = true }
    }

    /// The newest model joins in as soon as it is awake.
    private func wake(_ mine: Int) {
        ear = .waking
        Task { @MainActor in
            let made = await KDEars.open(names: names, heard: { [weak self] words in Task { @MainActor in self?.newer(words, mine) } }, ended: { [weak self] in Task { @MainActor in self?.earOver(mine) } })
            guard mine == self.token else { made?.cancel(); return }
            guard let made else {
                ear = .none
                if oldOver, all.isEmpty, finish == nil { fail("Speech recognition isn\u{2019}t available right now."); return }
                settle()
                return
            }
            ear = .on
            sound.join(made, over: !tapped)
        }
    }
    private func newer(_ words: String, _ mine: Int) {
        guard mine == token else { return }
        better = words.trimmingCharacters(in: .whitespacesAndNewlines)
        if !better.isEmpty { onText(all) }
    }
    private func earOver(_ mine: Int) {
        guard mine == token else { return }
        ear = .over
        settle()
    }

    private func request() -> SFSpeechAudioBufferRecognitionRequest {
        let next = SFSpeechAudioBufferRecognitionRequest()
        next.shouldReportPartialResults = true
        next.taskHint = .dictation
        next.addsPunctuation = true
        next.contextualStrings = names
        next.requiresOnDeviceRecognition = local
        return next
    }

    private func listen(to request: SFSpeechAudioBufferRecognitionRequest, _ mine: Int) {
        attempt += 1
        let turn = attempt
        oldOver = false
        task = recogniser?.recognitionTask(with: request) { [weak self] result, error in
            let words = result?.bestTranscription.formattedString, final = result?.isFinal ?? false, failed = error != nil
            Task { @MainActor in
                guard let self, mine == self.token, turn == self.attempt else { return }
                if let words, !words.isEmpty {
                    if Self.fresh(words, after: self.text) { self.keep() }
                    self.text = words
                    self.onText(self.all)
                }
                if failed, self.older.isEmpty, self.tryAgain(mine) { return }
                // Apple ends a listener after about a minute, or after a pause. While the person still talks, the next one takes over.
                if final || failed, self.finish == nil, self.tapped, !self.older.isEmpty { self.next(mine); return }
                if final || failed { self.oldOver = true; self.settle() }
            }
        }
    }

    private var older: String { (kept + " " + text).trimmingCharacters(in: .whitespaces) }
    /// The newer sentence, with the names the older listener knew.
    private var all: String { KDEars.join(better, older, names: names) }
    private func keep() { kept = older; text = "" }

    /// New words that do not continue the old ones: the recogniser began again after a pause.
    nonisolated static func fresh(_ new: String, after old: String) -> Bool {
        let a = KDMatch.split(old), b = KDMatch.split(new)
        guard a.count >= 3, b.count < a.count, let first = b.first else { return false }
        return b.count * 2 <= a.count && !a.prefix(2).contains(first)
    }

    /// The next listener for a long talk. The words so far are kept.
    private func next(_ mine: Int) {
        keep()
        piece = Date()
        task?.cancel()
        let request = request()
        sound.begin(request)
        listen(to: request, mine)
    }

    /// Called ten times a second while listening. In a quiet moment after 45 seconds a new listener starts.
    func beat(quiet: Bool) {
        let age = Date().timeIntervalSince(piece)
        if finish == nil, tapped, !oldOver, (age > 45 && quiet) || age > 55 { next(token) }
    }

    /// The same sound once more, read by Apple's service this time.
    private func tryAgain(_ mine: Int) -> Bool {
        guard local else { return false }
        local = false
        Self.localFailed = true
        task?.cancel()
        let next = request()
        sound.again(next)
        listen(to: next, mine)
        if finish != nil { next.endAudio(); giveUp(after: 4, mine) }
        return true
    }

    nonisolated private static func tap(_ input: AVAudioInputNode, _ sound: KDSound, _ onLevel: @escaping @Sendable (Float) -> Void) {
        input.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
            sound.add(buffer)
            guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            var sum: Float = 0
            for i in 0..<Int(buffer.frameLength) { sum += data[i] * data[i] }
            onLevel((sum / Float(buffer.frameLength)).squareRoot())
        }
    }

    private func push(_ rms: Float) {
        guard tapped else { return }
        let now = CGFloat(max(0, min(1, (20 * log10(max(rms, 0.00001)) + 50) / 38)))
        smooth += (now - smooth) * (now > smooth ? 0.55 : 0.22)
        onLevel(smooth)
    }

    /// Stop listening. The last word still gets a moment to come in, then the words are handed over.
    func stop(_ done: @escaping (String) -> Void) {
        finish = done
        let mine = token
        Task { @MainActor [weak self] in
            // A quarter of a second more, so the end of the last word is not cut off.
            try? await Task.sleep(nanoseconds: 240_000_000)
            guard let self, mine == self.token else { return }
            self.quiet()
            self.sound.end()
            self.giveUp(after: self.all.isEmpty ? 2.6 : 1.5, mine)
            self.settle()
        }
    }

    /// Hands the words over as soon as nobody has anything to add.
    private func settle() {
        guard finish != nil, !tapped else { return }
        switch ear {
        case .waking, .on: return
        case .over where !better.isEmpty && !oldOver:
            // The better sentence is there. The other one gets a blink more, for the names.
            let mine = token
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 280_000_000)
                guard let self, mine == self.token else { return }
                self.deliver()
            }
        default: if oldOver { deliver() }
        }
    }

    private func giveUp(after seconds: Double, _ mine: Int) {
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard let self, mine == self.token, self.finish != nil else { return }
            if self.all.isEmpty, self.tryAgain(mine) { return }
            self.deliver()
        }
    }

    func cancel() { token += 1; finish = nil; quiet(); task?.cancel(); task = nil; sound.clear() }

    private func deliver() {
        guard let finish else { return }
        self.finish = nil
        let words = all
        token += 1
        task?.cancel(); task = nil; sound.clear()
        finish(words)
    }
    private func quiet() {
        if engine.isRunning { engine.stop() }
        if tapped { engine.inputNode.removeTap(onBus: 0); tapped = false }
        smooth = 0
        onLevel(0)
    }
    private func fail(_ message: String) { cancel(); onFail(message) }
}

// MARK: - One conversation

@MainActor final class KDTalk: ObservableObject {
    static let shared = KDTalk()
    enum Way { case hold, open }

    @Published private(set) var on = false
    private(set) var way: Way = .hold
    /// Letters KeyDo's own key left in the other app. They go before the words arrive.
    private(set) var remove = 0
    /// KeyDo itself was in front.
    private(set) var own = false
    /// Started with "Hey KeyDo": everything that is said is meant for KeyDo, and nothing is typed.
    private(set) var called = false
    /// "Hey KeyDo" alone was answered with "Yes?" already.
    private var asked = false
    /// A text box in KeyDo that had the cursor.
    private(set) weak var field: NSTextView?
    /// The words can be typed somewhere.
    var typing: Bool { !called && (!own || field != nil) }

    private let mic = KDMic()
    private var began = Date(), lastWord = Date(), lastLoud = Date()
    private var heard = false
    /// How many words were said so far.
    private var length = 0
    private var byFn = false
    /// Hands free started a moment ago. A third quick press belongs to the start, not the stop.
    var fresh: Bool { Date().timeIntervalSince(began) < 0.5 }
    private var watch: Timer?
    private var keys: [Any] = []
    /// Somebody waits for these words: they are an answer, not a command, and are typed nowhere.
    private var answer: ((String) -> Void)?

    /// Listens for one answer, hands free.
    func listen() async -> String {
        guard !on, answer == nil else { return "" }
        return await withCheckedContinuation { (next: CheckedContinuation<String, Never>) in
            answer = { next.resume(returning: $0) }
            begin(.open)
        }
    }
    private func give(_ words: String) -> Bool {
        guard let waiting = answer else { return false }
        answer = nil
        NotificationCenter.default.post(name: .keydoPillSpoken, object: nil, userInfo: ["text": ""])
        PillCenter.shared.settleTalk()
        waiting(words)
        return true
    }

    private init() {
        mic.onText = { [weak self] text in
            guard let self else { return }
            self.heard = true
            self.length = text.split(separator: " ").count
            self.lastWord = Date()
            PillCenter.shared.hear(text)
            KDBubbleModel.shared.words = text
        }
        mic.onLevel = { [weak self] value in
            if value > 0.5 { self?.lastLoud = Date() }
            PillCenter.shared.hear(level: value)
            KDBubbleModel.shared.level = value
        }
        mic.onFail = { [weak self] message in
            guard let self else { return }
            self.end()
            if !self.give("") { NotificationCenter.default.post(name: .keydoPillSpoken, object: nil, userInfo: ["text": ""]) }
            PillCenter.shared.say(message)
        }
        NotificationCenter.default.addObserver(forName: .keydoTalkStop, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.on else { return }
                // A quick third press belongs to the start. Its letter is still taken out again later.
                if self.way == .open, self.fresh { self.remove += 1; return }
                self.finish(typed: 1)
            }
        }
    }

    func begin(_ way: Way, remove: Int = 0, byFn: Bool = false, called: Bool = false, lead: (() -> [AVAudioPCMBuffer])? = nil) {
        guard !on else { return }
        self.byFn = byFn
        self.called = called
        if lead != nil || !called { asked = false }
        if KeyDoVoice.shared.phase != .off { KeyDoVoice.shared.stop(announce: false) }
        // Whoever starts to talk is listened to: KeyDo stops in the middle of its sentence, like a person would.
        if KDVoiceOut.shared.speaking { KDVoiceOut.shared.stop() }
        NotificationCenter.default.post(name: .keydoDictationYield, object: self)
        self.way = way
        self.remove = remove
        own = NSApp.isActive
        field = own ? (NSApp.keyWindow?.firstResponder as? NSTextView).flatMap { $0.isEditable ? $0 : nil } : nil
        if !own, remove == 0 { NotificationCenter.default.post(name: .keydoTalkBegan, object: nil) }
        heard = false
        length = 0
        began = Date(); lastWord = began; lastLoud = began
        on = true
        keydoTalking = way == .open
        PillCenter.shared.listen(open: way == .open)
        KDBubbleModel.shared.words = ""
        KDBubbleModel.shared.listening = true
        // The voice gets ready while the person still talks.
        if KDVoiceOut.kind == "here" { KDVoiceHere.shared.wake() }
        mic.start(names: KeyDoVoice.shared.names, lead: lead)
        watchKeys()
        watch?.invalidate()
        watch = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
    }

    /// One press, letting go, or a pause.
    func finish(typed: Int = 0) {
        guard on else { return }
        remove += typed
        end()
        PillCenter.shared.think()
        mic.stop { text in
            var clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty { KDAssistant.spokenAt = Date() }
            if self.called {
                clean = KDWakeWords.rest(clean)
                // Only the name was said. KeyDo answers, and listens once more.
                if KDMatch.split(clean).isEmpty || KDMatch.split(clean) == ["keydo"], !self.asked {
                    self.asked = true
                    PillCenter.shared.settleTalk()
                    Task { @MainActor in
                        await KDVoiceOut.shared.say("Yes" + (KDMe.name.isEmpty ? "" : ", " + KDMe.name) + "?")
                        if !self.on { self.begin(.open, called: true) }
                    }
                    return
                }
            }
            if self.give(clean) { return }
            NotificationCenter.default.post(name: .keydoPillSpoken, object: nil, userInfo: ["text": clean])
            if clean.isEmpty { if self.called { PillCenter.shared.settleTalk() } else { PillCenter.shared.say("I didn\u{2019}t hear anything. Hold \\ or fn and talk.") } } else { PillCenter.shared.settleTalk() }
        }
    }

    func cancel() {
        guard on else { return }
        end()
        mic.cancel()
        if give("") { return }
        NotificationCenter.default.post(name: .keydoPillSpoken, object: nil, userInfo: ["text": ""])
        PillCenter.shared.settleTalk()
    }

    /// The Speak buttons: press to talk, press again to stop.
    func toggle() { if on { finish() } else { begin(.open) } }

    private func end() {
        on = false
        KDBubbleModel.shared.listening = false
        KDBubbleModel.shared.level = 0
        keydoTalking = false
        watch?.invalidate(); watch = nil
        for key in keys { NSEvent.removeMonitor(key) }
        keys = []
    }

    /// How long a silence means "I am done". Nobody is done after "and", and nobody wants to wait after "open Slack".
    nonisolated static func pause(_ words: String, _ length: Int) -> Double {
        let last = words.lowercased().split { !$0.isLetter && $0 != "'" }.last.map(String.init) ?? ""
        if ["and", "or", "but", "to", "the", "a", "an", "of", "for", "with", "um", "uh", "so", "because", "my", "is", "that", "then", "at", "on", "in", "aur", "ki", "ke"].contains(last) { return 3 }
        return length > 24 ? 3.5 : length > 10 ? 2.2 : length < 5 ? 1.1 : 1.5
    }
    private func tick() {
        guard on else { return }
        let now = Date()
        mic.beat(quiet: now.timeIntervalSince(lastLoud) > 0.4)
        if now.timeIntervalSince(began) > 300 { finish(); return }
        guard way == .open else {
            // fn was let go but the message got lost: look at the key itself, so the microphone never stays on.
            if byFn, now.timeIntervalSince(began) > 0.4, !CGEventSource.flagsState(.combinedSessionState).contains(.maskSecondaryFn) { KDFnKey.shared.lost(); finish() }
            return
        }
        // Hands free ends by itself: two quiet seconds after a command, a longer pause for a longer message, or eight seconds without a word.
        if heard, now.timeIntervalSince(max(lastWord, lastLoud)) > Self.pause(KDBubbleModel.shared.words, length) { finish() }
        else if !heard, now.timeIntervalSince(max(began, lastLoud)) > 8 { finish() }
    }

    /// Escape forgets it. The other app still gets the key; KeyDo only watches.
    private func watchKeys() {
        if let far = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { event in
            guard event.keyCode == 53 else { return }
            Task { @MainActor in KDTalk.shared.cancel() }
        }) { keys.append(far) }
        if let near = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { event in
            guard event.keyCode == 53 else { return event }
            Task { @MainActor in KDTalk.shared.cancel() }
            return nil
        }) { keys.append(near) }
    }
}

// MARK: - The fn key

/// Hold fn to talk, or press it twice to talk hands free. The key is only watched, so fn with arrows, F keys or Space works as before.
@MainActor final class KDFnKey {
    static let shared = KDFnKey()
    static let key = "keydoFnTalk"
    static var isOn: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    private var installed = false
    private var downAt: Date?
    private var lastTap: Date?
    private var spoiled = false
    private var mine = false
    private var wait: DispatchWorkItem?

    func install() {
        guard !installed else { return }
        installed = true
        NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { event in
            let code = event.keyCode, flags = event.type == .flagsChanged, down = event.modifierFlags.contains(.function)
            Task { @MainActor in KDFnKey.shared.saw(code, flags: flags, down: down) }
        }
        NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { event in
            let code = event.keyCode, flags = event.type == .flagsChanged, down = event.modifierFlags.contains(.function)
            Task { @MainActor in KDFnKey.shared.saw(code, flags: flags, down: down) }
            return event
        }
    }

    private func saw(_ code: UInt16, flags: Bool, down: Bool) {
        guard Self.isOn else { return }
        if flags, code == 63 {
            if down { pressed() } else { released() }
        } else if downAt != nil, code != 179 {
            // fn with another key is not a wish to talk. (179 is what a globe keyboard sends by itself after a short press of fn.)
            spoiled = true
            wait?.cancel()
            if mine { mine = false; KDTalk.shared.cancel() }
        }
    }

    private func pressed() {
        let talk = KDTalk.shared
        downAt = Date()
        spoiled = false
        if talk.on {
            // One press stops it.
            if talk.way == .open { spoiled = true; if !talk.fresh { talk.finish() } }
            return
        }
        if let last = lastTap, Date().timeIntervalSince(last) < 0.45 {
            lastTap = nil
            spoiled = true
            talk.begin(.open)
            return
        }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.downAt != nil, !self.spoiled, !KDTalk.shared.on else { return }
                self.mine = true
                KDTalk.shared.begin(.hold, byFn: true)
            }
        }
        wait?.cancel()
        wait = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: work)
    }

    fileprivate func lost() { downAt = nil; mine = false; wait?.cancel() }

    private func released() {
        wait?.cancel()
        let quick = downAt.map { Date().timeIntervalSince($0) < 0.3 } ?? false
        downAt = nil
        if mine { mine = false; KDTalk.shared.finish(); return }
        lastTap = quick && !spoiled ? Date() : nil
    }

    // MARK: What macOS does with the key

    /// macOS can open the emoji window, change the language or start its own dictation with the same key. 0 is "Do Nothing".
    static var isShared: Bool {
        guard let use = UserDefaults(suiteName: "com.apple.HIToolbox")?.object(forKey: "AppleFnUsageType") as? Int else { return true }
        return use != 0
    }
    static func openKeyboardSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") { NSWorkspace.shared.open(url) }
    }
}
