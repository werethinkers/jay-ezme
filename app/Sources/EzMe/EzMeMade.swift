// EzMeMade.swift
// Posters and invoices, made on this Mac in under a second and changed in a small window over the app that is being used.
// Say "make a poster for summer" or type \poster-summer. Say "invoice for Harbor and Pine for 3 logos at 200 dollars each" or type \invoice-Harbor-and-Pine.
// The drawing is the same page the cards use (Resources/Cards): no network and no AI.
import SwiftUI
import AppKit
import WebKit
import UniformTypeIdentifiers

/// Anything the card page can draw.
protocol KDDrawable {
    var values: [String: Any] { get }
    var height: CGFloat { get }
}
extension KDCard: KDDrawable {}

// MARK: - Finding words in a sentence

private enum KDPick {
    static func first(_ pattern: String, _ text: String) -> [String?]? { all(pattern, text).first?.parts }
    static func all(_ pattern: String, _ text: String) -> [(range: NSRange, parts: [String?])] {
        guard let rule = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let whole = text as NSString
        return rule.matches(in: text, options: [], range: NSRange(location: 0, length: whole.length)).map { hit in
            let parts: [String?] = (0..<hit.numberOfRanges).map { index in
                let range = hit.range(at: index)
                return range.location == NSNotFound ? nil : whole.substring(with: range)
            }
            return (hit.range, parts)
        }
    }
    static func titled(_ words: String) -> String {
        let small: Set<String> = ["a", "an", "and", "the", "of", "for", "at", "in", "on", "to", "with"]
        return words.split(separator: " ").enumerated().map { index, word in
            let text = String(word)
            return index > 0 && small.contains(text.lowercased()) ? text.lowercased() : text.prefix(1).uppercased() + text.dropFirst()
        }.joined(separator: " ")
    }
}

// MARK: - A poster

struct KDPoster: Equatable, KDDrawable {
    var design = "huge"
    var title = ""
    var line = ""
    var foot = ""
    var theme = "any"
    var tone = 0
    var seed = 0
    /// A custom poster: a person's own colours, and a picture in place of the drawn one. Empty means the design's own.
    var ground = ""
    var main = ""
    var photo = ""
    /// The brand it is for, and its logo as a data address.
    var brand = ""
    var logo = ""

    /// One press makes one of these. The words can be changed after.
    static let ready: [(title: String, line: String, theme: String)] = [
        ("Summer Sale", "This week only", "sale"), ("Winter Sale", "Up to 50% off", "wintersale"), ("Summer", "Hello, sunshine", "summer"), ("New Year Party", "See you at midnight", "party"),
        ("Coffee Morning", "Come and say hello", "coffee"), ("Live Music", "Turn it up", "music"), ("Yoga Class", "Your first class is free", "fitness"), ("Pizza Night", "Come hungry", "food"), ("Book Club", "Everyone is welcome", "learn"),
    ]
    static let grounds = ["FFFFFF", "F2C14E", "FC774D", "E4351F", "F3B8C4", "D7E8D0", "BFE0EC", "1C54D1", "0F5B43", "2D2A4A", "16181B"]

    static let designs: [KDCard.Choice] = [
        KDCard.Choice(id: "huge", title: "Huge"), KDCard.Choice(id: "pull", title: "All letters"), KDCard.Choice(id: "water", title: "Horizon"),
        KDCard.Choice(id: "paper", title: "Pattern"), KDCard.Choice(id: "round", title: "Round"), KDCard.Choice(id: "paint", title: "Painted"),
    ]
    static let tones: [String: [(String, String)]] = [
        "huge": [("F9C80E", "E4351F"), ("F3B8C4", "0E6B4F"), ("BFE0EC", "E8482C")], "pull": [("E8361D", "FFE9D6"), ("1C3FD1", "F6F1E4"), ("0F5B43", "F8D7DE")],
        "water": [("F6A21E", "D7263D"), ("F4B6C2", "19535F"), ("0E2A47", "C8402B")], "paper": [("F6EFDF", "E4351F"), ("D9EAD3", "0F5B43"), ("FBD5DB", "A3172B")],
        "round": [("0F5B43", "F6C21C"), ("F3D9C9", "C2182B"), ("1B1B2F", "F2545B")], "paint": [("17342B", "FFD34E"), ("FFF9EC", "1C3FD1"), ("C9241B", "FFD34E")],
    ]
    /// The subject, the words that mean it, and a short line to start with.
    static let themes: [(id: String, title: String, words: [String], line: String)] = [
        ("wintersale", "Winter sale", [], "Up to 50% off"),
        ("sale", "Sale", ["sale", "discount", "offer", "deal", "clearance", "shop"], "This week only"),
        ("summer", "Summer", ["summer", "ice", "beach", "pool", "sun", "sunny"], "Hello, sunshine"),
        ("winter", "Winter", ["winter", "snow", "christmas", "ski", "cold"], "Wrap up warm"),
        ("spring", "Spring", ["spring", "flower", "flowers", "garden", "easter", "mother", "mothers", "holi"], "Fresh starts here"),
        ("autumn", "Autumn", ["autumn", "fall", "leaf", "thanksgiving", "harvest"], "Leaves down, spirits up"),
        ("coffee", "Coffee", ["coffee", "cafe", "tea", "chai", "bakery"], "Come and say hello"),
        ("music", "Music", ["music", "concert", "gig", "dj", "festival", "band", "karaoke", "dance"], "Turn it up"),
        ("fitness", "Fitness", ["gym", "fitness", "yoga", "workout", "run", "marathon", "training"], "Your first class is free"),
        ("food", "Food", ["food", "pizza", "dinner", "lunch", "breakfast", "restaurant", "menu", "burger", "bbq", "barbecue"], "Come hungry"),
        ("party", "Party", ["party", "birthday", "celebration", "newyear", "year", "anniversary", "diwali", "eid", "wedding"], "Bring a friend"),
        ("learn", "Learning", ["class", "course", "workshop", "school", "book", "books", "study", "exam", "seminar", "reading", "library"], "Everyone is welcome"),
        ("sport", "Sport", ["football", "basketball", "cricket", "soccer", "match", "tournament", "sports", "sport", "game"], "Pick your side"),
        ("travel", "Travel", ["travel", "trip", "tour", "holiday", "holidays", "flight", "vacation"], "Pack light"),
        ("any", "Any subject", [], ""),
    ]

    static func theme(for words: String) -> String {
        let parts = Set(KDMatch.split(words))
        if parts.contains("winter") || parts.contains("christmas"), !parts.isDisjoint(with: ["sale", "discount", "offer", "offers", "clearance"]) { return "wintersale" }
        return themes.first { !parts.isDisjoint(with: $0.words) }?.id ?? "any"
    }

    var height: CGFloat { 1350 }
    var values: [String: Any] { ["kind": "poster", "design": design, "title": title, "line": line, "foot": foot, "theme": theme, "size": "post", "tone": tone, "seed": seed, "photo": photo, "brand": brand, "logo": logo, "ground": ground.isEmpty ? "" : "#" + ground, "main": main.isEmpty ? "" : "#" + main] }
    var fileName: String { "Poster " + (title.isEmpty ? "KeyDo" : title.components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted).joined()) + ".png" }

    /// "Make a poster for summer sale 20 percent off on Saturday at 5 PM": the title, the offer and the day each find their place.
    static func read(_ spoken: String) -> KDPoster {
        // "for The Dutch Disc": the brand's colours and logo, and only the rest as words.
        if let hit = KDBrands.named(in: spoken) { return KDBrands.dress(plain(KDBrands.strip(spoken, hit.said)), hit.brand) }
        return plain(spoken)
    }

    /// The place: "at Scheme No 140", "in Riverside Park", or a word that says it is online.
    static func place(_ words: String) -> (range: NSRange, text: String)? {
        if let hit = KDPick.all("[,]?\\s*\\b(?:and\\s+)?(?:it(?:'s| is)\\s+)?(?:an?\\s+)?(?:offline(?:\\s+event)?\\s*,?\\s*)?(?:at|in|venue(?: is)?|location(?: is)?|address(?: is)?)\\s+((?:the\\s+)?(?:scheme|sector|block|shop|hall|room|street|plot|gate|unit|suite|floor|central|main|city|town)\\b[^,.]*|(?-i:[A-Z][\\w']*(?:\\s+(?:[A-Z0-9][\\w']*|no\\.?|of|and))*))", words).last, let text = hit.parts.count > 1 ? hit.parts[1] : nil { return (hit.range, KDPick.titled(text)) }
        if let hit = KDPick.all("[,]?\\s*\\b(?:and\\s+)?(?:it(?:'s| is)\\s+)?(?:an?\\s+)?(?:offline(?:\\s+event)?\\s*,?\\s*)((?:scheme|sector|block|shop|hall)\\b[^,.]*)", words).last, let text = hit.parts.count > 1 ? hit.parts[1] : nil { return (hit.range, KDPick.titled(text)) }
        return KDPick.all("[,]?\\s*\\b(?:it(?:'s| is)\\s+)?(?:an?\\s+)?online(?:\\s+(?:event|only))?\\b", words).last.map { ($0.range, "Online") }
    }

    private static func plain(_ spoken: String) -> KDPoster {
        var words = spoken.trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        var venue = ""
        if let hit = place(words) { venue = hit.text; words = (words as NSString).replacingCharacters(in: hit.range, with: "") }
        words = words.replacingOccurrences(of: "[,]?\\s*\\b(?:it(?:'s| is)\\s+|which\\s+is\\s+|that\\s+is\\s+)?(?:happening|starting|starts|taking place)\\b", with: "", options: [.regularExpression, .caseInsensitive])
        // "Summer sale sale": said twice, meant once.
        words = words.replacingOccurrences(of: "\\b(\\w+) \\1\\b", with: "$1", options: [.regularExpression, .caseInsensitive])
        var subject = ""
        if let at = words.range(of: "\\bposters?\\b", options: [.regularExpression, .caseInsensitive]) {
            let before = String(words[..<at.lowerBound]).replacingOccurrences(of: "^.*?\\b(?:make|create|design|draw|generate|prepare|build|new)\\b\\s*(?:(?:me|us|a|an|the|new|nice|quick|simple|one)\\b\\s*)*", with: "", options: [.regularExpression, .caseInsensitive])
            subject = before.trimmingCharacters(in: .whitespaces)
            words = String(words[at.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: " ,:"))
        }
        words = words.replacingOccurrences(of: "^(?:for|about|of|to|on|with|that says?|saying|called)\\b\\s*(?:(?:the|a|an|my|our)\\b\\s*)?", with: "", options: [.regularExpression, .caseInsensitive])
        var poster = KDPoster()
        if let off = KDPick.all("[,]?\\s*\\b(?:with\\s+|up to\\s+)?(\\d+)\\s?(?:%|percent)\\s+(?:off|discount)(?:\\s+(?:on\\s+)?everything)?", words).first {
            poster.line = (off.parts.count > 1 ? off.parts[1] ?? "" : "") + "% off"
            words = (words as NSString).replacingCharacters(in: off.range, with: "")
        }
        let days = "monday|tuesday|wednesday|thursday|friday|saturday|sunday|today|tonight|tomorrow"
        if let when = KDPick.all("[,]?\\s*\\b(?:on\\s+|this\\s+|from\\s+|at\\s+)?(?:(?:next\\s+|this\\s+)?(?:" + days + ")|\\d{1,2}(?:st|nd|rd|th)?\\s+(?:of\\s+)?(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*|\\d{1,2}(?::\\d{2})?\\s?(?:am|pm|a\\.m\\.?|p\\.m\\.?))\\b.*$", words).first, when.range.location > 0 {
            let text = (when.parts[0] ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " ,")).replacingOccurrences(of: "^(?:on|at|from)\\s+", with: "", options: [.regularExpression, .caseInsensitive])
            poster.foot = text.prefix(1).uppercased() + text.dropFirst()
            words = (words as NSString).replacingCharacters(in: when.range, with: "")
        }
        if !venue.isEmpty { poster.foot = [poster.foot, venue].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ") }
        let rest = words.trimmingCharacters(in: CharacterSet(charactersIn: " ,."))
        if subject.lowercased() == "birthday" { poster.title = "Happy Birthday" + (rest.isEmpty ? "" : " " + KDPick.titled(rest)); poster.theme = "party" } else {
            poster.title = KDPick.titled([subject, rest].filter { !$0.isEmpty }.joined(separator: " "))
            poster.theme = theme(for: poster.title)
        }
        if poster.title.isEmpty { poster.title = "Hello" }
        if poster.line.isEmpty { poster.line = themes.first { $0.id == poster.theme }?.line ?? "" }
        return poster
    }
}

// MARK: - An invoice

struct KDInvoice: Equatable, KDDrawable {
    struct Line: Identifiable, Equatable {
        var id = UUID()
        var name = ""
        var count = "1"
        var price = ""
    }
    static let most = 10
    static let designs: [KDCard.Choice] = [
        KDCard.Choice(id: "amount", title: "Amount first"), KDCard.Choice(id: "side", title: "Side"), KDCard.Choice(id: "ledger", title: "Ledger"), KDCard.Choice(id: "bold", title: "Bold"),
    ]
    static let tones: [String: [(String, String)]] = [
        "amount": [("FFFFFF", "E4502B"), ("FFFFFF", "1C54D1"), ("FFFFFF", "0F7A55")], "side": [("12355B", "FFFFFF"), ("0F5B43", "FFFFFF"), ("2B2B2B", "FFFFFF")],
        "ledger": [("F7F3E6", "C4362B"), ("EEF4EA", "1F3A2C"), ("FFFFFF", "1B1B1B")], "bold": [("FC774D", "16181B"), ("F6C21C", "16181B"), ("C9D8F2", "14213D")],
    ]
    static let currencies = ["USD", "EUR", "GBP", "INR", "AED", "AUD", "CAD", "SGD"]

    var design = "amount"
    var tone = 0
    var to = ""
    var toMore = ""
    var from = ""
    var fromMore = ""
    var pay = ""
    var lines: [Line] = [Line()]
    var tax = ""
    var currency = "USD"
    var number = 1
    var days = 14

    // MARK: Sums

    /// "1,200.50" as a number, with the comma or point this Mac uses.
    static func amount(_ typed: String) -> Decimal {
        var text = typed.filter { $0.isNumber || $0 == "." || $0 == "," || $0 == "-" }
        if Locale.current.decimalSeparator == ",", text.contains(",") { text = text.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") } else { text = text.replacingOccurrences(of: ",", with: "") }
        return Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }
    private static func cents(_ value: Decimal) -> Decimal {
        var from = value, to = Decimal()
        NSDecimalRound(&to, &from, 2, .plain)
        return to
    }
    static func total(of line: Line) -> Decimal { cents(amount(line.count) * amount(line.price)) }
    var before: Decimal { lines.reduce(Decimal(0)) { $0 + Self.total(of: $1) } }
    var taxed: Decimal { Self.cents(before * Self.amount(tax) / 100) }
    var total: Decimal { before + taxed }

    func money(_ value: Decimal) -> String {
        let format = NumberFormatter()
        format.numberStyle = .currency
        format.locale = Locale.current
        format.currencyCode = currency
        format.maximumFractionDigits = 2
        format.minimumFractionDigits = 2
        // "$" is clear by itself. Without this a Mac in another country writes "US$".
        if currency == "USD" { format.currencySymbol = "$" }
        return format.string(from: value as NSDecimalNumber) ?? "\(value)"
    }

    // MARK: Drawing

    var numbered: String { String(format: "INV-%04d", number) }
    var height: CGFloat { 1527 }
    var values: [String: Any] {
        let day = DateFormatter()
        day.dateFormat = "d MMM yyyy"
        let due = Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date()
        let filled = lines.filter { !$0.name.isEmpty || !$0.price.isEmpty }
        let items: [[String: String]] = filled.prefix(Self.most).map { ["name": $0.name.isEmpty ? "Item" : $0.name, "qty": $0.count, "price": money(Self.amount($0.price)), "total": money(Self.total(of: $0))] }
        let sums: [[String]] = Self.amount(tax) > 0 ? [["Subtotal", money(before)], ["Tax " + tax + "%", money(taxed)]] : []
        return ["kind": "invoice", "design": design, "tone": tone, "number": numbered, "date": day.string(from: Date()), "due": day.string(from: due), "from": from, "fromMore": fromMore, "to": to, "toMore": toMore,
                "items": items, "sums": sums, "total": money(total), "pay": pay]
    }
    var fileName: String {
        let who = to.components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted).joined().trimmingCharacters(in: .whitespaces)
        return "Invoice " + numbered + (who.isEmpty ? "" : " " + who) + ".pdf"
    }

    // MARK: What stays the same from one invoice to the next

    /// Your own details and the last look, kept on this Mac only.
    static func fresh() -> KDInvoice {
        let store = UserDefaults.standard
        var made = KDInvoice()
        made.from = store.string(forKey: "keydoInvoiceFrom") ?? ""
        made.fromMore = store.string(forKey: "keydoInvoiceFromMore") ?? ""
        made.pay = store.string(forKey: "keydoInvoicePay") ?? ""
        made.tax = store.string(forKey: "keydoInvoiceTax") ?? ""
        made.currency = store.string(forKey: "keydoInvoiceCurrency") ?? Locale.current.currency?.identifier ?? "USD"
        made.number = max(1, store.integer(forKey: "keydoInvoiceNumber") + 1)
        let used = store.string(forKey: "keydoInvoiceDesign") ?? "amount"
        made.design = designs.contains { $0.id == used } ? used : "amount"
        made.tone = store.integer(forKey: "keydoInvoiceTone")
        return made
    }
    func keep(sent: Bool) {
        let store = UserDefaults.standard
        store.set(from, forKey: "keydoInvoiceFrom"); store.set(fromMore, forKey: "keydoInvoiceFromMore"); store.set(pay, forKey: "keydoInvoicePay")
        store.set(currency, forKey: "keydoInvoiceCurrency"); store.set(design, forKey: "keydoInvoiceDesign"); store.set(tone, forKey: "keydoInvoiceTone")
        // The number moves on, and the tax is remembered, only when an invoice was really made. One that was closed must not change the next amount.
        if sent { store.set(number, forKey: "keydoInvoiceNumber"); store.set(tax, forKey: "keydoInvoiceTax") }
    }

    // MARK: Spoken

    private static let small: [String: Int] = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12]
    private static let coin = "(dollars?|euros?|pounds?|rupees?|rs)?"

    /// "Invoice for Harbor and Pine for 3 logos at 200 dollars each and hosting 50 with 10 percent tax".
    static func read(_ spoken: String) -> KDInvoice {
        var made = fresh()
        guard let at = spoken.range(of: "\\b(?:invoice|bill)\\b", options: [.regularExpression, .caseInsensitive]) else { return made }
        var rest = String(spoken[at.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        let low = rest.lowercased()
        for (code, marks) in [("USD", ["$", "dollar"]), ("EUR", ["\u{20AC}", "euro"]), ("GBP", ["\u{00A3}", "pound"]), ("INR", ["\u{20B9}", "rupee"])] where marks.contains(where: { low.contains($0) }) { made.currency = code; break }
        if let tax = KDPick.all(",?\\s*(?:\\b(?:with|plus|and|add)\\s+)?\\b(\\d+(?:\\.\\d+)?)\\s?(?:%|percent)\\s*(?:tax|gst|vat|sales tax)?", rest).first {
            made.tax = tax.parts[1] ?? ""
            rest = (rest as NSString).replacingCharacters(in: tax.range, with: "").trimmingCharacters(in: .whitespaces)
        }
        if let who = KDPick.all("^\\s*(?:for|to)\\s+(.+?)(?=\\s+(?:for|of|at|worth|with|about)\\b|\\s*[,:]|\\s+(?:[$\u{20AC}\u{00A3}\u{20B9}]\\s?)?\\d|\\s*$)", rest).first {
            made.to = KDPick.titled(who.parts[1] ?? "")
            rest = (rest as NSString).substring(from: who.range.location + who.range.length)
        }
        rest = rest.replacingOccurrences(of: "^\\s*[,:]?\\s*(?:(?:for|of|with|worth|about)\\b\\s*)?", with: "", options: [.regularExpression, .caseInsensitive])
        // "Invoice for Acme for 500 dollars".
        if let only = KDPick.first("^\\s*[$\u{20AC}\u{00A3}\u{20B9}]?\\s?(\\d[\\d,]*(?:\\.\\d+)?)\\s*" + coin + "(?:\\s+for\\s+(.+))?$", rest) {
            made.lines = [Line(name: KDPick.titled(only[3] ?? "Services"), count: "1", price: only[1] ?? "")]
            return made
        }
        let found = KDPick.all("(?:\\b(\\d{1,4}|" + small.keys.sorted { $0.count > $1.count }.joined(separator: "|") + ")\\s+)?\\b([a-z][a-z &'\u{2019}-]*?)\\s+(at|for|of|worth|costs?|costing)?\\s*[$\u{20AC}\u{00A3}\u{20B9}]?\\s?(\\d[\\d,]*(?:\\.\\d+)?)\\s*" + coin + "\\b(\\s+each)?", rest)
        var lines: [Line] = []
        for hit in found.prefix(most) {
            var count = hit.parts[1].flatMap { small[$0.lowercased()] ?? Int($0) } ?? 1
            var name = (hit.parts[2] ?? "").replacingOccurrences(of: "^(?:and|plus|also|with|for)\\s+", with: "", options: [.regularExpression, .caseInsensitive])
            if count == 1, let first = name.split(separator: " ").first, let more = small[first.lowercased()], name.count > first.count + 1 { count = more; name = String(name.dropFirst(first.count + 1)) }
            var price = hit.parts[4] ?? ""
            let joined = hit.parts[3]?.lowercased()
            // "Two photos for 300" is 300 in all. "At 300" and "300 each" are for one.
            if let joined, joined != "at", hit.parts[6] == nil, count > 1 {
                let all = amount(price), one = cents(all / Decimal(count))
                if one * Decimal(count) == all { price = plain(one) } else { name = "\(count) " + name; count = 1 }
            }
            lines.append(Line(name: name.prefix(1).uppercased() + name.dropFirst(), count: String(count), price: price))
        }
        if !lines.isEmpty { made.lines = lines }
        return made
    }
    /// A number in the way this Mac writes it, so it is read back the same.
    private static func plain(_ value: Decimal) -> String {
        let text = NSDecimalNumber(decimal: value).stringValue
        return Locale.current.decimalSeparator == "," ? text.replacingOccurrences(of: ".", with: ",") : text
    }
}

// MARK: - Was one of them asked for?

enum KDMade: Equatable {
    case poster(KDPoster)
    case invoice(KDInvoice)
    case card(KDCard)

    /// Spoken. `tidy` is the same sentence in lower case with the usual mishearings put right.
    static func heard(_ spoken: String, tidy: String) -> KDMade? {
        guard let hit = KDPick.first("^(?:make|create|generate|prepare|design|draw|build|write|new)(?: (?!app\\b|tool\\b|reminder\\b)\\w+){0,5}? (posters?|invoice|bill)(?: (?:for|to|of|about|with|saying|that says|called|on) .*)?$", tidy), let thing = hit[1] else { return nil }
        // "Rahul ke liye poster banao": the words were turned round, so the tidy ones are read.
        let words = spoken.range(of: "\\b(?:make|create|generate|prepare|design|draw|build|write|new)\\b", options: [.regularExpression, .caseInsensitive]) == nil ? tidy : spoken
        return thing.hasPrefix("poster") ? .poster(KDPoster.read(words)) : .invoice(KDInvoice.read(words))
    }

    /// Typed: \poster-summer-sale, \invoice-Harbor-and-Pine.
    static func typed(_ command: String) -> KDMade? {
        let text = command.trimmingCharacters(in: CharacterSet(charactersIn: "\\/ "))
        let parts = text.split(separator: "-", maxSplits: 1).map(String.init)
        guard let first = parts.first?.lowercased() else { return nil }
        let rest = parts.count > 1 ? parts[1].replacingOccurrences(of: "-", with: " ") : ""
        switch first {
        case "poster": return .poster(KDPoster.read("make poster for " + (rest.isEmpty ? "Hello" : rest)))
        case "invoice":
            var made = KDInvoice.fresh()
            made.to = KDPick.titled(rest)
            return .invoice(made)
        case "card":
            var card = KDCard()
            card.name = named(rest)
            return .card(card)
        default:
            // \xmas-Emma, \thanks-Leo, \newyear-Sofia-and-Noah. The dash is needed, so a shortcut called \thanks still works.
            guard parts.count > 1, let occasion = greetings[first] else { return nil }
            var card = KDCard()
            card.occasion = occasion
            card.name = named(rest)
            return .card(card)
        }
    }

    private static func named(_ words: String) -> String {
        words.split(separator: " ").map { $0.lowercased() == "and" ? "&" : $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }

    /// The short words for each kind of card.
    static let greetings: [String: String] = [
        "birthday": "birthday", "thanks": "thanks", "thankyou": "thanks", "congrats": "congrats", "wed": "anniversary", "anniversary": "anniversary", "wedding": "wedding", "married": "wedding",
        "baby": "baby", "graduation": "graduation", "grad": "graduation", "getwell": "getwell", "newhome": "newhome", "welcome": "welcome", "farewell": "farewell", "bye": "farewell", "love": "love",
        "valentine": "valentine", "mothersday": "mother", "mom": "mother", "mum": "mother", "fathersday": "father", "dad": "father", "newyear": "newyear", "hny": "newyear", "easter": "easter", "halloween": "halloween",
        "thanksgiving": "thanksgiving", "xmas": "christmas", "christmas": "christmas", "hanukkah": "hanukkah", "eid": "eid", "lunar": "lunar", "diwali": "diwali", "holi": "holi", "rakhi": "rakhi",
        "ganesh": "ganesh", "navratri": "navratri", "durga": "durga", "dussehra": "dussehra", "sankranti": "sankranti", "pongal": "pongal", "onam": "onam", "baisakhi": "baisakhi", "janmashtami": "janmashtami",
    ]
}

extension KDCard {
    /// \xmas-emma, where emma is a saved picture: the picture and its name go on the card.
    @MainActor func filled(from typed: String, clips: [Clip]) -> KDCard {
        guard let dash = typed.firstIndex(of: "-"), let found = celebrationMedia(String(typed[typed.index(after: dash)...]), clips: clips) else { return self }
        return KDCardMaker.quick(occasion: occasion, name: found.name, from: from, photo: found.paths.first, design: nil)
    }
}

// MARK: - Files

extension KDCardMaker {
    /// The invoice as an A4 PDF with real, sharp text.
    func pdf(_ invoice: KDInvoice) async -> Data? {
        let size = NSSize(width: 1080, height: invoice.height)
        let page = KDCardPage(size: size)
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = page.web
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        guard await page.draw(invoice) else { return nil }
        let setup = WKPDFConfiguration()
        setup.rect = CGRect(origin: .zero, size: size)
        let raw: Data? = await withCheckedContinuation { (next: CheckedContinuation<Data?, Never>) in
            page.web.createPDF(configuration: setup) { result in
                if case .success(let data) = result { next.resume(returning: data) } else { next.resume(returning: nil) }
            }
        }
        guard let drawn = raw, let from = CGDataProvider(data: drawn as CFData), let sheet = CGPDFDocument(from)?.page(at: 1) else { return nil }
        let out = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
        guard let into = CGDataConsumer(data: out as CFMutableData), let paper = CGContext(consumer: into, mediaBox: &box, nil) else { return nil }
        let was = sheet.getBoxRect(.mediaBox)
        guard was.width > 0, was.height > 0 else { return nil }
        paper.beginPDFPage(nil)
        paper.scaleBy(x: box.width / was.width, y: box.height / was.height)
        paper.translateBy(x: -was.minX, y: -was.minY)
        paper.drawPDFPage(sheet)
        paper.endPDFPage()
        paper.closePDF()
        return out as Data
    }
}

// MARK: - The window

@MainActor final class KDMadeTray: ObservableObject {
    static let shared = KDMadeTray()

    @Published var poster = KDPoster()
    @Published var invoice = KDInvoice()
    @Published private(set) var bill = false
    /// What AI should make a poster of.
    @Published var wish = ""
    var level: NSWindow.Level { window.level }
    /// The poster window shows the choices for a poster of your own.
    @Published var custom = false
    @Published private(set) var busy = false
    @Published private(set) var on = false
    private var app: NSRunningApplication?
    /// Who it is for, when it was asked for in one sentence: "make a poster and send it to Emma".
    @Published private(set) var to = ""
    private var mail = false
    private var keys: Any?
    lazy var posterPage = KDCardPage(size: NSSize(width: 264, height: 330))
    lazy var invoicePage = KDCardPage(size: NSSize(width: 340, height: 481))

    private lazy var window: PillWindow = {
        let made = PillWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 660), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        made.contentView = KDStillView(NSHostingView(rootView: KDMadeTrayView(tray: self)))
        return made
    }()
    var view: NSView? { window.contentView }

    /// `app` is where it will be pasted. Without one it is copied.
    func show(_ wanted: KDMade, app: NSRunningApplication?, to: String = "", mail: Bool = false) {
        self.to = to
        self.mail = mail
        let store = UserDefaults.standard
        switch wanted {
        case .poster(var next):
            if let used = store.string(forKey: "keydoPosterDesign"), KDPoster.designs.contains(where: { $0.id == used }) { next.design = used }
            next.tone = store.integer(forKey: "keydoPosterTone")
            poster = next
            custom = false
            bill = false
            wish = ""; KDMakerAI.shared.clear()
        case .invoice(let next):
            invoice = next
            bill = true
        case .card(let card):
            KDCardTray.shared.show(card, app: app) { _ in
                KDMainWindow.show()
                NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": KDPlaces.cards])
            }
            return
        }
        self.app = app
        busy = false
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let room = screen.visibleFrame
        let size = bill ? CGSize(width: 780, height: min(650, room.height - 24)) : CGSize(width: 440, height: min(custom ? 764 : 758, room.height - 24))
        window.setFrame(NSRect(x: room.midX - size.width / 2, y: room.minY + max(12, (room.height - size.height) / 5), width: size.width, height: size.height), display: true)
        window.ignoresMouseEvents = false
        // The window takes keys only while it is the one in use, like any window. The key tap is not involved.
        if KDShots.on { window.orderFrontRegardless() } else { window.makeKeyAndOrderFront(nil) }
        window.makeFirstResponder(nil)
        withAnimation(.easeOut(duration: 0.16)) { on = true }
        if keys == nil {
            keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let used = MainActor.assumeIsolated { self?.key(event) ?? false }
                return used ? nil : event
            }
        }
    }

    private func key(_ event: NSEvent) -> Bool {
        guard on, window.isKeyWindow else { return false }
        let writing = window.firstResponder is NSTextView
        switch event.keyCode {
        case 53: close(); return true
        // In an invoice there is a lot to write, so Return pastes only with Command or when no box is in use.
        case 36, 76: if !bill, writing, !wish.isEmpty, wish != asked { designIt(); return true }; if bill, writing, !event.modifierFlags.contains(.command) { return false }; if to.isEmpty || bill { paste() } else { send() }; return true
        case 123 where !writing: step(-1); return true
        case 124 where !writing: step(1); return true
        default: return false
        }
    }

    var designs: [KDCard.Choice] { bill ? KDInvoice.designs : KDPoster.designs }
    var design: String { bill ? invoice.design : poster.design }
    var tone: Int { bill ? invoice.tone : poster.tone }
    var tones: [(String, String)] { (bill ? KDInvoice.tones[invoice.design] : KDPoster.tones[poster.design]) ?? [] }

    func step(_ by: Int) {
        let all = designs.map { $0.id }, now = all.firstIndex(of: design) ?? 0, next = all[(now + by + all.count) % all.count]
        if bill { invoice.design = next } else { poster.design = next; UserDefaults.standard.set(next, forKey: "keydoPosterDesign") }
    }
    /// One of the ready posters, with the design and colours in use now.
    func start(_ title: String, _ line: String, _ theme: String) {
        custom = false
        poster.title = title; poster.line = line; poster.theme = theme
        poster.ground = ""; poster.main = ""; poster.photo = ""
        fit()
    }
    private var asked = ""
    func designIt() { asked = wish; custom = false; fit(); KDMakerAI.shared.poster(wish) }
    func own() {
        custom = true
        if poster.ground.isEmpty { poster.ground = "F2C14E"; poster.main = "2D2A4A" }
        fit()
    }
    func paint(ground: String? = nil, main: String? = nil) {
        if let ground { poster.ground = ground; if poster.main == ground { poster.main = ground == "16181B" ? "F2C14E" : "16181B" } }
        if let main, main != poster.ground { poster.main = main }
    }
    func picture(_ file: URL) {
        if let address = KDCard.dataAddress(file) { poster.photo = address } else { PillCenter.shared.say("That photo could not be opened") }
        if on { window.makeKeyAndOrderFront(nil) }
    }
    /// The window grows and shrinks with what it holds. Its lower edge stays where it is.
    private func fit() {
        guard on, let room = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
        var frame = window.frame
        frame.size.height = min(custom ? 764 : 758, room.height - 24)
        frame.origin.y = min(frame.origin.y, room.maxY - frame.height - 8)
        window.setFrame(frame, display: true)
    }
    func colour(_ tone: Int) { if bill { invoice.tone = tone } else { poster.ground = ""; poster.main = ""; poster.tone = tone; UserDefaults.standard.set(tone, forKey: "keydoPosterTone") } }

    func close(back: Bool = true, keep: Bool = true) {
        if bill, on, keep { invoice.keep(sent: false) }
        if !bill, on { KDAideRunner.shared.keep(poster) }
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
        window.ignoresMouseEvents = true
        window.orderOut(nil)
        on = false
        if back { app?.activate(options: []) }
    }

    /// The same poster, exactly as it looks now, to the person it was made for. They are asked once more before it goes.
    func send() {
        guard !busy, !to.isEmpty else { return }
        busy = true
        let who = to, byMail = mail
        Task { @MainActor in
            let data = await made()
            busy = false
            close(back: false)
            guard let data else { PillCenter.shared.say("The poster could not be made. Try again."); return }
            KDAideRunner.shared.send(data, who, byMail)
        }
    }

    func made() async -> Data? { bill ? await KDCardMaker.shared.pdf(invoice) : await KDCardMaker.shared.png(poster) }

    func paste() {
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            let data = await made()
            busy = false
            let thing = bill ? "Invoice" : "Poster"
            guard let ready = data else { PillCenter.shared.say("The \(thing.lowercased()) could not be made. Try again."); return }
            let board = NSPasteboard.general
            if bill {
                guard let file = keepFile(ready) else { PillCenter.shared.say("The invoice could not be saved. Try again."); return }
                board.clearContents()
                board.writeObjects([file as NSURL])
                invoice.keep(sent: true)
            } else {
                board.clearContents()
                board.setData(ready, forType: .png)
                KDAideRunner.shared.last = ready
            }
            let place = app
            close(back: false)
            guard let target = place, AXIsProcessTrusted() else { place?.activate(options: []); PillCenter.shared.say("\(thing) copied. Press \u{2318}V to paste it."); return }
            KDKeys.paste(into: target) { PillCenter.shared.done("\(thing) pasted") }
        }
    }

    /// A pasted PDF has to stay where it is until the other app has read it, so invoices are kept in KeyDo's own folder.
    private func keepFile(_ data: Data) -> URL? {
        let files = FileManager.default
        guard let folder = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("KeyDo/Invoices", isDirectory: true) else { return nil }
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(invoice.fileName)
        return (try? data.write(to: file, options: .atomic)) == nil ? nil : file
    }

    func save() {
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            let data = await made()
            busy = false
            guard let ready = data else { return }
            let ask = NSSavePanel()
            ask.nameFieldStringValue = bill ? invoice.fileName : poster.fileName
            ask.level = NSWindow.Level(rawValue: window.level.rawValue + 1)
            NSApp.activate(ignoringOtherApps: true)
            guard ask.runModal() == .OK, let place = ask.url else { return }
            guard (try? ready.write(to: place, options: .atomic)) != nil else { PillCenter.shared.say("It could not be saved there."); return }
            if bill { invoice.keep(sent: true) }
            close(back: false)
            PillCenter.shared.done("Saved")
        }
    }
}

private struct KDMadePreview: NSViewRepresentable {
    var values: KDDrawable
    let page: KDCardPage
    func makeNSView(context: Context) -> WKWebView { page.web }
    func updateNSView(_ view: WKWebView, context: Context) {
        let next = values
        Task { @MainActor in _ = await page.draw(next) }
    }
}

struct KDMadeTrayView: View {
    @ObservedObject var tray: KDMadeTray
    @ObservedObject private var ai = KDMakerAI.shared

    var body: some View {
        Group { if tray.bill { invoice } else { poster } }
            .padding(16)
            .background(PillLook.panel, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scaleEffect(tray.on ? 1 : 0.97).opacity(tray.on ? 1 : 0)
            .preferredColorScheme(.dark)
    }

    // MARK: Poster

    private var poster: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                box("Title", $tray.poster.title, strong: true)
                round("square.and.arrow.down", "Save as a picture") { tray.save() }
                round("xmark", "Close") { tray.close() }
            }
            if !tray.custom {
            HStack(spacing: 8) {
                box("What is it for? AI makes the poster", $tray.wish)
                Button { tray.designIt() } label: { KDTrayLabel(title: ai.busy == "Designing it" ? "Designing" : "Make with AI", symbol: "sparkles", strong: true) }.buttonStyle(.plain).frame(width: 138).disabled(!ai.busy.isEmpty)
            }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    chip("Your own", tray.custom) { tray.own() }
                    ForEach(KDPoster.ready, id: \.title) { item in chip(item.title, !tray.custom && tray.poster.title == item.title) { tray.start(item.title, item.line, item.theme) } }
                }
            }
            .scrollIndicators(.never).frame(height: 30)
            HStack(spacing: 8) {
                round("chevron.left", "Design before") { tray.step(-1) }
                KDMadePreview(values: tray.poster, page: tray.posterPage).frame(width: 264, height: 330).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel("The poster")
                round("chevron.right", "Next design") { tray.step(1) }
            }
            look
            HStack(spacing: 8) {
                box("A short line", $tray.poster.line)
                box("Day and place", $tray.poster.foot)
            }
            if tray.custom {
                swatches("Paper", tray.poster.ground) { tray.paint(ground: $0) }
                swatches("Colour", tray.poster.main) { tray.paint(main: $0) }
            }
            HStack(spacing: 8) {
                KDPhotoMenu(has: !tray.poster.photo.isEmpty, name: tray.poster.title, level: tray.level, use: { tray.picture($0) }, remove: { tray.poster.photo = "" })
                Button { ai.draw() } label: { KDTrayLabel(title: ai.busy == "Drawing it" ? "Drawing it" : ai.price.map { "Use \($0) credits" } ?? "AI picture", symbol: "sparkles") }.buttonStyle(.plain).disabled(!ai.busy.isEmpty)
                Button { let words = ai.picture.isEmpty ? tray.poster.title : ai.picture; tray.close(back: false); KDAideRunner.shared.flow(words) } label: { KDTrayLabel(title: "Google Flow", symbol: "arrow.up.right") }.buttonStyle(.plain)
            }
            if !ai.note.isEmpty { Text(ai.note).font(ZervaFonts.text(13)).foregroundStyle(PillLook.cream).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading) }
            if tray.to.isEmpty { go("Paste poster") } else {
                HStack(spacing: 8) {
                    go("Send to " + tray.to) { tray.send() }
                    go("Paste", quiet: true)
                }
            }
        }
    }

    // MARK: Invoice

    private var invoice: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        label("For")
                        box("Customer", $tray.invoice.to, strong: true)
                        box("Their address or email", $tray.invoice.toMore)
                        label("Work").padding(.top, 6)
                        ForEach($tray.invoice.lines) { $line in
                            HStack(spacing: 6) {
                                box("What it is", $line.name)
                                box("Qty", $line.count).frame(width: 46)
                                box("Price", $line.price).frame(width: 78)
                                Button { remove(line.id) } label: { Image(systemName: "minus").font(.system(size: 11, weight: .bold)).foregroundStyle(PillLook.cream).frame(width: 24, height: 34).contentShape(Rectangle()) }
                                    .buttonStyle(.plain).disabled(tray.invoice.lines.count < 2).opacity(tray.invoice.lines.count < 2 ? 0.35 : 1).accessibilityLabel("Remove this line")
                            }
                        }
                        HStack(spacing: 8) {
                            if tray.invoice.lines.count < KDInvoice.most {
                                Button { tray.invoice.lines.append(KDInvoice.Line()) } label: { Text("Add a line").font(ZervaFonts.text(13, .semibold)).foregroundStyle(PillLook.cream).padding(.horizontal, 12).frame(height: 32).background(Color.white.opacity(0.10), in: Capsule()).contentShape(Capsule()) }.buttonStyle(.plain)
                            }
                            Spacer(minLength: 0)
                            Text("Tax %").font(ZervaFonts.text(13, .medium)).foregroundStyle(PillLook.cream.opacity(0.78))
                            box("0", $tray.invoice.tax).frame(width: 46)
                            Picker("Currency", selection: $tray.invoice.currency) { ForEach(coins, id: \.self) { Text($0).tag($0) } }.labelsHidden().fixedSize()
                        }
                        label("From, kept for next time").padding(.top, 6)
                        box("Your name or business", $tray.invoice.from)
                        box("Your address or email", $tray.invoice.fromMore)
                        box("How to pay you", $tray.invoice.pay)
                    }
                }
                .scrollIndicators(.never)
                HStack {
                    Text("Total").font(ZervaFonts.text(14, .medium)).foregroundStyle(PillLook.cream.opacity(0.78))
                    Spacer()
                    Text(tray.invoice.money(tray.invoice.total)).font(ZervaFonts.text(22, .bold)).foregroundStyle(PillLook.cream).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                }
                go("Paste invoice")
            }
            .frame(width: 340)
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    round("chevron.left", "Design before") { tray.step(-1) }
                    round("chevron.right", "Next design") { tray.step(1) }
                    Spacer(minLength: 0)
                    round("square.and.arrow.down", "Save as a PDF") { tray.save() }
                    round("xmark", "Close") { tray.close() }
                }
                KDMadePreview(values: tray.invoice, page: tray.invoicePage).frame(width: 340, height: 481).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityLabel("The invoice")
                look
            }
            .frame(width: 340)
        }
    }

    private var coins: [String] { KDInvoice.currencies.contains(tray.invoice.currency) ? KDInvoice.currencies : [tray.invoice.currency] + KDInvoice.currencies }
    private func remove(_ id: UUID) { if tray.invoice.lines.count > 1 { tray.invoice.lines.removeAll { $0.id == id } } }

    // MARK: Parts

    private func chip(_ title: String, _ active: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(active ? PillLook.panel : PillLook.cream).lineLimit(1).padding(.horizontal, 11).frame(height: 28)
                .background(active ? PillLook.cream : Color.white.opacity(0.10), in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }

    private func swatches(_ title: String, _ now: String, _ pick: @escaping (String) -> Void) -> some View {
        HStack(spacing: 5) {
            Text(title).font(ZervaFonts.text(13, .medium)).foregroundStyle(PillLook.cream.opacity(0.78)).frame(width: 48, alignment: .leading)
            ForEach(KDPoster.grounds, id: \.self) { hex in
                Button { pick(hex) } label: {
                    Circle().fill(KDToneDot.colour(hex)).frame(width: 20, height: 20)
                        .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
                        .padding(2).overlay(Circle().stroke(now == hex ? PillLook.cream : Color.clear, lineWidth: 2)).contentShape(Circle())
                }
                .buttonStyle(.plain).accessibilityLabel(title + " " + hex)
            }
            Spacer(minLength: 0)
        }
    }

    private var look: some View {
        HStack(spacing: 8) {
            Text(tray.designs.first { $0.id == tray.design }?.title ?? "").font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(PillLook.cream).lineLimit(1)
            Spacer(minLength: 4)
            if !tray.bill { Picker("Picture", selection: $tray.poster.theme) { ForEach(KDPoster.themes, id: \.id) { Text($0.title).tag($0.id) } }.labelsHidden().fixedSize().disabled(!tray.poster.photo.isEmpty).help("What is drawn on it") }
            ForEach(Array(tray.tones.enumerated()), id: \.offset) { index, pair in
                KDToneDot(colours: pair, active: tray.tone % 3 == index && (tray.bill || tray.poster.ground.isEmpty), name: ["First", "Second", "Third"][index % 3] + " colours") { tray.colour(index) }
            }
        }
    }

    private func label(_ text: String) -> some View { Text(text).font(ZervaFonts.text(13, .semibold)).foregroundStyle(PillLook.cream.opacity(0.78)) }

    private func box(_ hint: String, _ words: Binding<String>, strong: Bool = false) -> some View {
        TextField(hint, text: words, prompt: Text(hint).foregroundColor(PillLook.cream.opacity(0.62))).textFieldStyle(.plain).font(ZervaFonts.text(strong ? 15 : 13.5, strong ? .semibold : .medium)).foregroundStyle(PillLook.cream)
            .padding(.horizontal, 10).frame(height: 34).background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityLabel(hint)
    }

    private func go(_ title: String, quiet: Bool = false, _ action: (() -> Void)? = nil) -> some View {
        Button { if let action { action() } else { tray.paste() } } label: {
            Text(tray.busy ? "Making it" : title).font(ZervaFonts.text(14.5, .bold)).foregroundStyle(quiet ? PillLook.cream : Butter.onCoral).lineLimit(1).frame(maxWidth: .infinity).frame(height: 42)
                .background(quiet ? Color.white.opacity(0.12) : PillLook.coral, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(tray.busy)
    }

    private func round(_ symbol: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold)).foregroundStyle(PillLook.cream).frame(width: 34, height: 34).background(Color.white.opacity(0.10), in: Circle()).contentShape(Circle())
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }
}
