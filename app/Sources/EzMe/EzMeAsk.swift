// EzMeAsk.swift
// Turns a sentence into something KeyDo does: "birthday card for Emma", "18 percent of 2400", "copy my address".
// Used by the microphone and by the box on Today. It only reads the words; the caller does the work.
import Foundation

enum KDAsk {
    // MARK: Cards

    private static let occasions: [(id: String, words: [String])] = [
        ("work", ["work anniversary"]), ("valentine", ["valentine", "valentines day", "valentine's day"]), ("mother", ["mothers day", "mother's day"]), ("father", ["fathers day", "father's day"]),
        ("graduation", ["graduation", "graduating"]), ("newhome", ["new home", "housewarming", "new house"]), ("easter", ["easter"]), ("halloween", ["halloween"]), ("thanksgiving", ["thanksgiving"]),
        ("hanukkah", ["hanukkah"]), ("lunar", ["lunar new year", "chinese new year"]), ("anniversary", ["anniversary", "saalgirah"]), ("birthday", ["birthday", "bday", "janamdin", "janmdin"]),
        ("thanks", ["thank you", "thanks", "dhanyavad"]), ("congrats", ["congratulations", "congratulation", "congrats", "badhai"]),
        ("wedding", ["wedding", "just married", "shaadi"]), ("baby", ["new baby", "baby"]), ("getwell", ["get well"]), ("welcome", ["welcome"]),
        ("farewell", ["farewell", "good luck", "goodbye"]), ("newyear", ["new year"]), ("diwali", ["diwali", "deepavali"]), ("holi", ["holi"]),
        ("ganesh", ["ganesh chaturthi"]), ("navratri", ["navratri"]), ("durga", ["durga puja"]), ("dussehra", ["dussehra"]), ("sankranti", ["makar sankranti", "sankranti"]), ("pongal", ["pongal"]), ("onam", ["onam"]), ("baisakhi", ["baisakhi", "vaisakhi"]), ("janmashtami", ["janmashtami"]),
        ("rakhi", ["raksha bandhan", "rakhi"]), ("eid", ["eid"]), ("christmas", ["christmas"]), ("love", ["thinking of you", "love"]),
    ]

    /// "Make a birthday card for Emma", "happy birthday Olivia", "diwali wish for the team".
    static func card(_ spoken: String) -> KDCard? {
        if let made = KDCard.certificate(spoken) { return made }
        let text = " " + spoken.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " .!?")) + " "
        guard let hit = occasions.first(where: { item in item.words.contains { text.contains(" " + $0 + " ") || text.contains(" " + $0 + "s ") } }),
              let word = hit.words.first(where: { text.contains(" " + $0) }) else { return nil }
        let asks = [" card ", " cards ", " wish ", " wishes ", " greeting ", " poster "].contains { text.contains($0) }
        let greets = text.hasPrefix(" happy ") || text.hasPrefix(" merry ") || text.hasPrefix(" congrat") || text.hasPrefix(" wish ")
        guard asks || greets else { return nil }
        var name = ""
        for mark in [" for ", " to "] {
            if let at = text.range(of: mark, options: .backwards) { name = String(text[at.upperBound...]); break }
        }
        if name.isEmpty, greets, let at = text.range(of: word) { name = String(text[at.upperBound...]) }
        if name.isEmpty, let at = text.range(of: "'s " + word) { name = text[..<at.lowerBound].split(separator: " ").last.map(String.init) ?? "" }
        let skip: Set<String> = ["card", "cards", "wish", "wishes", "greeting", "poster", "please", "a", "an", "the", "my", "is", "on", "day", "today", "tomorrow", "mubarak", "ka", "ke", "ki", word]
        let kept = name.split(separator: " ").map(String.init).filter { !skip.contains($0) }.prefix(5)
        var card = KDCard()
        card.occasion = hit.id
        card.name = kept.map { $0 == "and" ? "&" : $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
        return card
    }

    // MARK: Sums

    /// "What is 12 times 4", "18 percent of 2400", "1500 divided by 6". Nil when it is not a sum.
    static func sum(_ spoken: String) -> String? {
        var text = " " + spoken.lowercased().replacingOccurrences(of: ",", with: "").trimmingCharacters(in: CharacterSet(charactersIn: " .?!=")) + " "
        for lead in [" what is ", " what's ", " whats ", " how much is ", " calculate ", " work out ", " equals "] { text = text.replacingOccurrences(of: lead, with: " ") }
        for (word, sign) in [(" multiplied by ", "*"), (" divided by ", "/"), (" percent of ", "%of"), ("% of ", "%of"), (" times ", "*"), (" into ", "*"), (" plus ", "+"), (" minus ", "-"), (" over ", "/"), (" x ", "*"), ("\u{00D7}", "*"), ("\u{00F7}", "/")] {
            text = text.replacingOccurrences(of: word, with: sign)
        }
        text = text.replacingOccurrences(of: " ", with: "")
        if let at = text.range(of: "%of"), let part = Double(text[..<at.lowerBound]), let whole = Double(text[at.upperBound...]) { return show(part * whole / 100) }
        guard text.contains(where: { "+-*/".contains($0) }), text.allSatisfy({ $0.isNumber || "+-*/().".contains($0) }), text.first?.isNumber == true || text.first == "(" else { return nil }
        return evaluate(text).map(show)
    }

    private static func show(_ value: Double) -> String {
        let format = NumberFormatter()
        format.numberStyle = .decimal
        format.maximumFractionDigits = 4
        return format.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// Plus, minus, times, divide and brackets. Nil when the sum is not complete.
    static func evaluate(_ text: String) -> Double? {
        let marks = Array(text)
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
            let signs: [Character] = depth == 0 ? ["+", "-"] : ["*", "/"]
            guard var value = depth == 0 ? level(1) : number() else { return nil }
            while at < marks.count, signs.contains(marks[at]) {
                let sign = marks[at]
                at += 1
                guard let next = depth == 0 ? level(1) : number() else { return nil }
                switch sign {
                case "+": value += next
                case "-": value -= next
                case "*": value *= next
                default: if next == 0 { return nil }; value /= next
                }
            }
            return value
        }
        let value = level(0)
        return at == marks.count ? value : nil
    }

    // MARK: Shortcuts and tools

    private static let lead: Set<String> = ["copy", "paste", "insert", "type", "use", "give", "me", "my", "the", "shortcut", "please", "open", "show", "get"]

    /// A shortcut whose name or word is exactly what was said.
    static func shortcut(_ spoken: String, in clips: [Clip]) -> Clip? {
        let wanted = KDCatalog.split(spoken).filter { !lead.contains($0) }.joined()
        guard wanted.count > 1 else { return nil }
        return clips.first { clip in
            guard KDTodayView.isOwn(clip) else { return false }
            return KDCatalog.split(clip.name).joined() == wanted || KDCatalog.split(clip.key).joined() == wanted
        }
    }

    /// The tool that was named, ignoring small words around it.
    static func tool(_ spoken: String) -> KDTool? {
        let small: Set<String> = ["open", "go", "to", "the", "my", "a", "an", "show", "me", "please", "launch", "start", "i", "want", "need", "make", "create", "new", "some", "of", "with", "in", "can", "you", "for"]
        let words = KDCatalog.split(spoken).filter { !small.contains($0) }
        guard !words.isEmpty else { return nil }
        let joined = words.joined()
        if let exact = KDCatalog.all.first(where: { KDCatalog.split($0.title).joined() == joined }) { return exact }
        return KDCatalog.find(words.joined(separator: " ")).first ?? (words.count > 1 ? words.compactMap { KDCatalog.find($0).first }.first : nil)
    }
}
