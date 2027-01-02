import AVFoundation
import Foundation
import SwiftUI
import UserNotifications
#if canImport(FoundationModels)
import FoundationModels
#endif

/// What a sentence means. Plain rules, so it works on every iPhone and without internet.
enum Heard: Equatable {
    case card(occasion: String, name: String, message: String, from: String)
    case reply(tone: String)
    case poster(String)
    case remind(words: String, at: Date)
    case sum(String)
    case day
    case keep(String)
    case shortcut(Shortcut)
    case ask(String)

    private static let occasions: [(String, String)] = [
        ("work anniversary", "work"), ("birthday", "birthday"), ("bday", "birthday"), ("thank you", "thanks"), ("congratulations", "congrats"), ("congrats", "congrats"), ("anniversary", "anniversary"),
        ("wedding", "wedding"), ("new baby", "baby"), ("graduation", "graduation"), ("get well", "getwell"), ("new home", "newhome"), ("housewarming", "newhome"), ("welcome", "welcome"), ("farewell", "farewell"), ("goodbye", "farewell"), ("new year", "newyear"),
    ]
    static func hits(_ pattern: String, _ text: String) -> [String]? {
        guard let rule = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive), let found = rule.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<found.numberOfRanges).map { Range(found.range(at: $0), in: text).map { String(text[$0]).trimmingCharacters(in: .whitespacesAndNewlines) } ?? "" }
    }
    private static func named(_ text: String) -> String { text.split(separator: " ").prefix(4).map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ") }

    static func read(_ raw: String, shortcuts: [Shortcut] = [], now: Date = Date()) -> Heard {
        let text = raw.trimmingCharacters(in: CharacterSet(charactersIn: " .!?\n")).replacingOccurrences(of: "\u{2019}", with: "'"), low = text.lowercased()
        if let hit = hits("^(?:please )?(?:(?:make|create|design|write)(?: me)? )?(?:an? |the )?certificate(?: of [a-z]+)?(?: (?:for|to) (.+?))?(?: (for|because|as) (.+?))?(?:,? (?:from|by) ([^,]{2,40}))?$", text) {
            return .card(occasion: "certificate", name: named(hit[1]), message: hit[3].isEmpty ? "" : hit[2].lowercased() + " " + hit[3], from: named(hit[4]))
        }
        if low.contains("card") || low.hasPrefix("happy ") || low.hasPrefix("congrat"), let word = occasions.first(where: { low.contains($0.0) }) {
            var name = hits("\\b(?:for|to) (.+)$", text)?[1] ?? ""
            if name.isEmpty, low.hasPrefix("happy "), let end = low.range(of: word.0) { name = String(low[end.upperBound...]) }
            name = name.replacingOccurrences(of: "\\b(?:card|please|my)\\b", with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
            return .card(occasion: word.1, name: named(name), message: "", from: "")
        }
        if let hit = hits("^(?:write |make |give me )?(?:an? )?(?:(friendly|professional|short|funny|warm|firm|polite|casual) )?(?:reply|answer)\\b(?: to (?:this|that|it))?(?: (friendly|professional|short|funny|warm|firm|polite|casual))?$", text) { return .reply(tone: hit[1].isEmpty ? hit[2].lowercased() : hit[1].lowercased()) }
        if let hit = hits("^(?:please )?(?:(?:make|create|design)(?: me)? )?(?:an? |the )?poster(?: (?:for|about|of) (.+))?$", text) { return .poster(hit[1]) }
        if let hit = hits("^(?:please )?remind me(?: to)? (.+)$", text) {
            if let found = date(in: hit[1], now: now) { return .remind(words: found.rest, at: found.date) }
            return .ask(text)
        }
        if let hit = hits("^remember (?:that )?(.{6,200})$", text), !hit[1].lowercased().hasPrefix("to ") { return .keep(hit[1]) }
        if ["my day", "brief me", "what's today", "what is today", "what's my day", "good morning"].contains(low) { return .day }
        if let value = sum(low) { return .sum(value) }
        let bare = low.replacingOccurrences(of: "^(?:copy|paste|give me|get|open|my)\\s+(?:my )?", with: "", options: .regularExpression)
        if let one = shortcuts.first(where: { $0.key.lowercased() == bare || $0.name.lowercased() == bare }) { return .shortcut(one) }
        return .ask(text)
    }

    /// "call Leo tomorrow at 5 pm", "stretch in 20 minutes". The words without the time, and the time.
    static func date(in text: String, now: Date) -> (date: Date, rest: String)? {
        if let hit = hits("^(.*?)\\s*\\bin (\\d{1,3}|an?|half an) (minutes?|mins?|hours?|days?)\\b\\s*(.*)$", text) {
            let many = Double(hit[2]) ?? (hit[2].lowercased().hasPrefix("half") ? 0.5 : 1), unit: Double = hit[3].lowercased().hasPrefix("m") ? 60 : hit[3].lowercased().hasPrefix("h") ? 3600 : 86400
            let rest = (hit[1] + " " + hit[4]).trimmingCharacters(in: .whitespaces)
            return rest.isEmpty ? nil : (now.addingTimeInterval(many * unit), rest)
        }
        guard let finder = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue), let found = finder.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), var date = found.date, let range = Range(found.range, in: text) else { return nil }
        if date <= now { date = Calendar.current.date(byAdding: .day, value: 1, to: date) ?? date }
        var rest = text
        rest.removeSubrange(range)
        rest = rest.replacingOccurrences(of: "\\s+(?:at|on|by)\\s*$", with: "", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,."))
        return date > now && !rest.isEmpty ? (date, rest) : nil
    }

    static func sum(_ spoken: String) -> String? {
        var text = " " + spoken.replacingOccurrences(of: ",", with: "") + " "
        for lead in [" what is ", " what's ", " how much is ", " calculate "] { text = text.replacingOccurrences(of: lead, with: " ") }
        if let hit = hits("^\\s*([\\d.]+) ?(?:%|percent) of ([\\d.]+)\\s*$", text), let part = Double(hit[1]), let whole = Double(hit[2]) { return show(part * whole / 100) }
        for (word, sign) in [("multiplied by", "*"), ("divided by", "/"), ("times", "*"), ("plus", "+"), ("minus", "-"), ("\u{00D7}", "*"), ("\u{00F7}", "/")] { text = text.replacingOccurrences(of: word, with: sign) }
        let marks = Array(text.replacingOccurrences(of: " ", with: ""))
        guard marks.contains(where: { "+-*/".contains($0) }), marks.allSatisfy({ $0.isNumber || "+-*/().".contains($0) }), marks.first?.isNumber == true || marks.first == "(" else { return nil }
        var at = 0
        func number() -> Double? {
            guard at < marks.count else { return nil }
            if marks[at] == "(" { at += 1; let value = level(0); guard at < marks.count, marks[at] == ")" else { return nil }; at += 1; return value }
            if marks[at] == "-" { at += 1; return number().map { -$0 } }
            var digits = ""
            while at < marks.count, marks[at].isNumber || marks[at] == "." { digits.append(marks[at]); at += 1 }
            return Double(digits)
        }
        func level(_ depth: Int) -> Double? {
            guard var value = depth == 0 ? level(1) : number() else { return nil }
            while at < marks.count, (depth == 0 ? "+-" : "*/").contains(marks[at]) {
                let sign = marks[at]
                at += 1
                guard let next = depth == 0 ? level(1) : number() else { return nil }
                if sign == "/", next == 0 { return nil }
                value = sign == "+" ? value + next : sign == "-" ? value - next : sign == "*" ? value * next : value / next
            }
            return value
        }
        guard let value = level(0), at == marks.count, value.isFinite else { return nil }
        return show(value)
    }
    private static func show(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...4))) }
}

/// Writes on the phone itself: Apple's model where the iPhone has it, nothing is sent anywhere.
@MainActor enum Writer {
    static var able: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), case .available = SystemLanguageModel.default.availability { return true }
        #endif
        return false
    }
    static func write(_ prompt: String, role: String, most: Int = 300) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), case .available = SystemLanguageModel.default.availability {
            let session = LanguageModelSession(model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: role)
            let text = try? await session.respond(to: String(prompt.suffix(7000)), options: GenerationOptions(maximumResponseTokens: most)).content
            return text?.trimmingCharacters(in: CharacterSet(charactersIn: " \n\"\u{201C}\u{201D}"))
        }
        #endif
        return nil
    }
    static let friend = "You are KeyDo, a warm, quick-witted friend on the person's phone. Talk like a good friend texts: short, plain, a little funny when it fits. Two or three sentences at most. Never say you are an assistant. If you are not sure of a fact, say so. Answer in the language they use."

    /// Ready answers, for an iPhone without Apple Intelligence. Chosen by what the message is about.
    static func ready(_ message: String, tone: String) -> [String] {
        let low = message.lowercased(), formal = ["professional", "polite", "firm"].contains(tone)
        if low.contains("thank") { return formal ? ["You are welcome. Happy to help.", "My pleasure. Let me know if you need anything else."] : ["Anytime! 😊", "Of course, happy to!"] }
        if low.contains("sorry") { return formal ? ["No problem at all. Thank you for telling me.", "Thank you, all is well."] : ["No worries at all!", "All good, don\u{2019}t even think about it."] }
        if low.contains("when") || low.contains("time") || low.contains("free") { return formal ? ["Let me check my calendar and come back to you shortly.", "Could you suggest two times that suit you?"] : ["Let me check and tell you in a bit!", "What works for you? I\u{2019}m pretty flexible."] }
        if low.contains("?") { return formal ? ["Thank you for asking. I will look into it and get back to you today.", "Good question. Let me confirm and write to you shortly."] : ["Good question, let me find out!", "Give me a minute, I\u{2019}ll check."] }
        return formal ? ["Thank you for your message. I will come back to you shortly.", "Noted, thank you."] : ["Got it, thanks!", "Love it. Talk soon!"]
    }
}

/// KeyDo's voice on the phone: the best one that is installed for the language.
@MainActor final class Speaker {
    static let shared = Speaker()
    private let voice = AVSpeechSynthesizer()
    static var on: Bool { UserDefaults.standard.object(forKey: "keydo.aloud") as? Bool ?? true }
    func say(_ words: String) {
        guard Self.on, !words.isEmpty else { return }
        stop()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        let line = AVSpeechUtterance(string: words), code = AVSpeechSynthesisVoice.currentLanguageCode()
        line.voice = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == code }.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: code)
        line.rate = 0.52
        voice.speak(line)
    }
    func stop() { if voice.isSpeaking { voice.stopSpeaking(at: .immediate) } }
}

/// Reminders that iOS shows at their time, with KeyDo closed.
enum Reminders {
    static func allowed() async -> Bool { (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false }
    static func add(_ words: String, at date: Date, id: String = UUID().uuidString) async -> Bool {
        guard await allowed() else { return false }
        let note = UNMutableNotificationContent()
        note.title = words.prefix(1).uppercased() + words.dropFirst()
        note.sound = .default
        let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return (try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: note, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))) != nil
    }
    /// "What\u{2019}s the main plan today?", every morning at nine. Off until it is switched on.
    static func morning(_ on: Bool) async -> Bool {
        let centre = UNUserNotificationCenter.current()
        centre.removePendingNotificationRequests(withIdentifiers: ["keydo.morning"])
        guard on else { return true }
        guard await allowed() else { return false }
        let note = UNMutableNotificationContent()
        note.title = "Morning! What\u{2019}s the main plan today?"
        note.body = "Tell me in one sentence and I\u{2019}ll keep it in sight."
        note.sound = .default
        return (try? await centre.add(UNNotificationRequest(identifier: "keydo.morning", content: note, trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 9, minute: 0), repeats: true)))) != nil
    }
}
