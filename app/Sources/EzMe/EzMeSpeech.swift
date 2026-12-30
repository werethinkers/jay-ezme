// EzMeSpeech.swift
// Tidies words that were spoken before they are typed, all on this Mac.
//   "Meet at 5 PM, no, make it 4 PM"   ->  "Meet at 4 PM"
//   "Make points milk, eggs and bread" ->  three points
//   "new line", "new paragraph", and "um" are handled too.
// When a sentence is not clearly a correction it is left exactly as it was said.
import Foundation

enum KDSpeech {
    private static let numbers = "one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|twenty|thirty|forty|fifty|hundred"
    private static let months = "january|february|march|april|may|june|july|august|september|october|november|december"

    /// The things that can be put right, the most exact first.
    private static let kinds: [(name: String, pattern: String)] = [
        ("time", "\\b(?:\\d{1,2}(?:[:.]\\d{2})?\\s?(?:a\\.?\\s?m\\b\\.?|p\\.?\\s?m\\b\\.?|o['\u{2019}]?clock\\b)|\\d{1,2}:\\d{2}\\b|noon\\b|midnight\\b)"),
        ("date", "\\b(?:\\d{1,2}(?:st|nd|rd|th)?\\s(?:of\\s)?(?:" + months + ")|(?:" + months + ")\\s\\d{1,2}(?:st|nd|rd|th)?)\\b"),
        ("day", "\\b(?:(?:next|this)\\s)?(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)\\b|\\b(?:today|tomorrow|tonight)\\b"),
        ("money", "[$\u{20AC}\u{00A3}\u{20B9}]\\s?\\d[\\d,]*(?:\\.\\d+)?|\\b\\d[\\d,]*(?:\\.\\d+)?\\s(?:dollars|euros|pounds|rupees|percent)\\b|\\b\\d[\\d,]*(?:\\.\\d+)?%"),
        ("number", "\\b\\d[\\d,]*(?:\\.\\d+)?\\b|\\b(?:" + numbers + ")\\b"),
    ]
    private static let lead = "(?:(?:no|oh|sorry|wait|actually|just|and|then|um|uh)\\b[,.]?\\s*)*"
    private static let mark = "([,.;]?\\s+)(?:" + lead + "(?:(?:make|change)\\s(?:it|that|this)(?:\\sto)?|i\\smean(?:t)?|scratch\\sthat|let['\u{2019}]?s\\s(?:make|say)(?:\\sit)?)|(?:no|sorry|actually|wait)\\b(?:[,.]?\\s*(?:no|sorry|actually|wait)\\b)*)[,.]?\\s+"
    /// Words that show the sentence is a message to somebody else: "please change it to 4 PM".
    private static let asking = "\\b(?:please|can you|could you|would you|will you|kindly|to|want to|you should|must|don['\u{2019}]?t|not|we|you|they|i|may|might|should|let me|i['\u{2019}]?ll|we['\u{2019}]?ll),?\\s*$"
    private static let count = "(?:\\d{1,2}|" + numbers + ")"
    private static let notPoint = "(?!\\s(?:about|that|of|in|to|is|where|for|on)\\b)"
    private static let pointStart = "^\\s*(?:(?:make|write|add|give me)\\s(?:it\\s|this\\s)?(?:in\\s|into\\s|a\\s|as\\s)?(?:list of\\s|some\\s)?(?:bullet\\s)?(?:points|bullets|list)(?:\\sof|\\sfor|\\sthat says?)?|(?:make|add)\\sa\\s(?:bullet\\s)?point" + notPoint + "|(?:bullet|new|first)\\spoint|point\\s(?:number\\s)?(?:one|1))\\b[,:.\\s]*"
    private static let pointNext = "[,.;]?\\s*\\b(?:(?:next|new|another|bullet|last)\\s(?:bullet\\s)?point|(?:make|add)\\s(?:a|another)\\s(?:bullet\\s)?point" + notPoint + "|point\\s(?:number\\s)?" + count + ")\\b[,:.]?\\s*"

    // MARK: Small tools

    private static var kept: [String: NSRegularExpression] = [:]
    private static let lock = NSLock()
    private static func rule(_ pattern: String, exact: Bool = false) -> NSRegularExpression? {
        lock.lock(); defer { lock.unlock() }
        let key = (exact ? "=" : "") + pattern
        if let have = kept[key] { return have }
        let made = try? NSRegularExpression(pattern: pattern, options: exact ? [] : [.caseInsensitive])
        kept[key] = made
        return made
    }
    private static func all(_ pattern: String, _ text: String) -> [NSTextCheckingResult] {
        rule(pattern)?.matches(in: text, options: [], range: NSRange(location: 0, length: (text as NSString).length)) ?? []
    }
    private static func has(_ pattern: String, _ text: String) -> Bool { !all(pattern, text).isEmpty }
    /// The match at the very start of the words.
    private static func start(_ pattern: String, _ text: String, exact: Bool = false) -> NSRange? {
        let found = rule(pattern, exact: exact)?.firstMatch(in: text, options: [.anchored], range: NSRange(location: 0, length: (text as NSString).length))
        guard let hit = found, hit.range.length > 0 else { return nil }
        return hit.range
    }
    private static func swap(_ pattern: String, _ with: String, _ text: String) -> String {
        rule(pattern)?.stringByReplacingMatches(in: text, options: [], range: NSRange(location: 0, length: (text as NSString).length), withTemplate: with) ?? text
    }
    private static func pattern(_ name: String) -> String { kinds.first { $0.name == name }?.pattern ?? "" }

    // MARK: Corrections

    /// "5 PM, no, make it 4 PM" becomes "4 PM". The new value takes the place of the last one of the same kind.
    static func corrected(_ spoken: String) -> String {
        var out = spoken, from = 0
        for _ in 0..<6 {
            guard let hit = all(mark, out).first(where: { $0.range.location >= from }) else { break }
            let whole = out as NSString
            let before = whole.substring(to: hit.range.location) as NSString
            let after = whole.substring(from: hit.range.location + hit.range.length)
            let said = whole.substring(with: hit.range)
            from = hit.range.location + 1
            if has(asking, before as String) || has("[?!]\\s*$", before as String) { continue }
            let firm = has("make|change|mean|scratch", said), soft = has("sorry|wait|actually", said)
            if said.hasPrefix("."), !firm, !soft { continue }

            var rest = after
            if let lead = start("(?:at|on|by|to|for|around)\\s+", rest) { rest = (rest as NSString).substring(from: lead.length) }
            var found: (name: String, length: Int)?
            for kind in kinds { if let range = start(kind.pattern, rest) { found = (kind.name, range.length); break } }

            if let found {
                var value = (rest as NSString).substring(to: found.length)
                var tail = (rest as NSString).substring(from: found.length)
                if !firm, start("\\s+(?:is|are|was|were|works?|will|would|sounds?|suits?|seems?|can|people)\\b", tail) != nil { continue }
                if found.name == "number", !firm, has("actually", said) { continue }
                var old = all(pattern(found.name), before as String).last
                if old == nil, found.name == "money" { old = all(pattern("number"), before as String).last }
                if old == nil, found.name == "number", let time = all(pattern("time"), before as String).last {
                    old = time
                    // "Come at 5 PM, no, make it 4" keeps the PM.
                    let was = before.substring(with: time.range)
                    if let half = all("\\s?[ap]\\.?\\s?m\\.?$", was).last { value += (was as NSString).substring(with: half.range) }
                }
                guard let last = old, before.length - (last.range.location + last.range.length) <= 60 else { continue }
                if value.hasSuffix("."), !before.substring(with: last.range).hasSuffix(".") { value.removeLast(); tail = "." + tail }
                let between = before.substring(from: last.range.location + last.range.length)
                // "20 chairs, no wait, 25 chairs": the word is said twice and typed once.
                if let word = start("\\s+[A-Za-z]+", tail) {
                    let again = (tail as NSString).substring(with: word)
                    if between.lowercased().hasPrefix(again.lowercased()), !(between.dropFirst(again.count).first?.isLetter ?? false) { tail = (tail as NSString).substring(from: word.length) }
                }
                let head = before.substring(to: last.range.location) + value
                out = head + between + tail
                from = (head as NSString).length
                continue
            }
            // "I will call Emma, I mean Sofia".
            guard has("mean|sorry|no\\b", said), has("mean|make|change", said),
                  let name = start("[A-Z][\\w\u{2019}']*(?=[\\s,.!?]|$)", rest, exact: true),
                  let old = rule("[A-Z][\\w\u{2019}']*$", exact: true)?.firstMatch(in: before as String, options: [], range: NSRange(location: 0, length: before.length)), old.range.location > 0 else { continue }
            let head = before.substring(to: old.range.location) + (rest as NSString).substring(with: name)
            out = head + (rest as NSString).substring(from: name.length)
            from = (head as NSString).length
        }
        return out
    }

    private static func raised(_ text: String) -> String { String(text.prefix(1)).uppercased() + String(text.dropFirst()) }

    // MARK: Points

    private static func pieces(_ text: String, _ pattern: String) -> [String] {
        let whole = text as NSString
        var out: [String] = [], at = 0
        for hit in all(pattern, text) { out.append(whole.substring(with: NSRange(location: at, length: hit.range.location - at))); at = hit.range.location + hit.range.length }
        out.append(whole.substring(from: at))
        return out.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    static func points(_ text: String) -> String {
        let whole = text as NSString
        let trim = CharacterSet(charactersIn: " ,.;:\n")
        var before = "", body: String?
        let asked = start(pointStart, text)
        if let asked { body = whole.substring(from: asked.length) } else {
            let marks = all(pointNext, text)
            if let first = marks.first, marks.count > 1 || has("make|add|next|new|bullet", whole.substring(with: first.range)) {
                before = whole.substring(to: first.range.location).trimmingCharacters(in: trim)
                body = whole.substring(from: first.range.location + first.range.length)
            }
        }
        guard let list = body, !list.trimmingCharacters(in: trim).isEmpty else { return text }
        var parts = pieces(list, pointNext)
        if parts.count == 1, let only = parts.first, only.contains(",") || only.contains(". ") || (asked != nil && only.split(separator: " ").count <= 9) {
            parts = pieces(only, "\\s*,\\s*(?:and\\s)?|\\s*;\\s*|(?<=[a-z])\\.\\s+|\\s+and\\s+(?=[^,]*$)")
        }
        var rows: [String] = []
        for part in parts {
            let row: String = part.trimmingCharacters(in: trim)
            if !row.isEmpty { rows.append("\u{2022} \(raised(row))") }
        }
        let done: String = rows.joined(separator: "\n")
        return before.isEmpty ? done : "\(before):\n\(done)"
    }

    // MARK: Everything

    static func clean(_ spoken: String) -> String {
        var text = swap("(?:^|(?<=\\s))(?:um+|uh+|erm)\\b[,.]?\\s*", "", spoken).trimmingCharacters(in: .whitespacesAndNewlines)
        text = swap("\\b(the|a|to|is|and|in|of|my|we)\\s+\\1\\b", "$1", text)
        text = corrected(text)
        text = swap("[,.]?\\s*\\bnew paragraph\\b[,.]?\\s*", "\n\n", text)
        text = swap("[,.]?\\s*\\b(?:new line|next line)\\b[,.]?\\s*", "\n", text)
        text = points(text)
        return text.isEmpty ? spoken : raised(text)
    }

    /// Sentences with known answers, for the test run.
    static let cases: [(String, String)] = [
        ("Let's meet at 5 PM, no, make it 4 PM", "Let's meet at 4 PM"), ("Let's meet at 5 PM no just change it to 4 PM", "Let's meet at 4 PM"), ("The call is on Monday, sorry, Tuesday at 10 AM", "The call is on Tuesday at 10 AM"),
        ("Let us meet at 5 PM. Actually, 4 PM.", "Let us meet at 4 PM."), ("We need 20 chairs, no wait, 25 chairs", "We need 25 chairs"), ("It costs $50, I mean $60", "It costs $60"), ("I will call Emma, I mean Sofia, tomorrow", "I will call Sofia, tomorrow"),
        ("Come at 5 PM, no, make it 4", "Come at 4 PM"), ("The meeting is at 5 PM, please change it to 4 PM", "The meeting is at 5 PM, please change it to 4 PM"), ("There is no 4 PM slot after the 3 PM call", "There is no 4 PM slot after the 3 PM call"),
        ("I have two dogs and no cats", "I have two dogs and no cats"), ("Is 5 PM ok? No, 4 PM is better", "Is 5 PM ok? No, 4 PM is better"), ("Make points milk, eggs and bread", "\u{2022} Milk\n\u{2022} Eggs\n\u{2022} Bread"),
        ("Point one, call the bank. Point two, send the bill", "\u{2022} Call the bank\n\u{2022} Send the bill"), ("For tomorrow, new point book the hall, next point order the cake", "For tomorrow:\n\u{2022} Book the hall\n\u{2022} Order the cake"),
        ("I want to make a point about safety", "I want to make a point about safety"), ("Um I will be late", "I will be late"), ("Dear Sofia new line thank you for the flowers", "Dear Sofia\nthank you for the flowers"),
    ]
}
