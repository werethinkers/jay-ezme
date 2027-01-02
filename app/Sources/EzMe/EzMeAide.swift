// EzMeAide.swift
// The assistant: what a spoken or typed sentence asks for. Only reading happens here, no doing (that is EzMeAideRun.swift),
// so hundreds of sentences can be checked in the page test.
//   "what's my morning brief", "what do I have tomorrow", "read my last mails"
//   "send this poster to Papa on WhatsApp", "mail this to Emma", "post this on LinkedIn"
//   "make an image of a red car", "make a motion graphics video about coffee"
//   "open Claude", "what's today's date", "who should I reply to", "note buy milk"
import Foundation

enum KDAideJob: Equatable {
    case brief
    /// The live numbers of the person's business, Ezyourlife.
    case business
    /// Memory, a new skill, or what KeyDo did by itself: see EzMeBuddy.swift.
    case pal(String)
    /// The day, counted from today.
    case agenda(Int)
    case next
    case mail(Int)
    case followUps
    case whatsapp(to: String, text: String, attach: Bool)
    case email(to: String, about: String, attach: Bool)
    case post(String, String)
    case image(String)
    case film(String)
    case app(String)
    case fact(String)
    case learn(String, String)
    case note(String)
    case notes
    case tips
    case ask(String)
    /// A website to read once, and a poster for a brand KeyDo does not know yet.
    case brand(String)
    case brandPoster(String)
    /// Make something and send it in one sentence: "make a poster for the summer sale and send it to Papa".
    case makeAndSend(String, to: String, mail: Bool)
    case carousel(String)
    case brandCard(String)
    /// `way`: whatsapp, video, facetime, phone, or empty to choose.
    case call(String, way: String)
    case chats
    case answerChat(String)
    case answerMail(String)
    case ad(String)
    case ezy(String)
    /// Talk back and forth: KeyDo asks, the person answers.
    case talk
    case help
    case language(String)
    case accounts
    /// What is on the screen, with a question about it or without.
    case screen(String)
    case replyHere
    case circle
    /// Zerva's writers: hooks, campaign, calendar or prompt, and what for.
    case zerva(String, String)
    /// A small popup: organize, calendar, apps, or the My Files page.
    case tray(String)

    var isAsk: Bool { if case .ask = self { return true }; return false }

    var name: String {
        switch self {
        case .brief: return "brief"
        case .business: return "business"
        case .pal(let words): return "pal " + words
        case .agenda(let day): return "agenda \(day)"
        case .next: return "next"
        case .mail(let count): return "mail \(count)"
        case .followUps: return "followups"
        case .whatsapp(let to, let text, let attach): return "whatsapp " + to + (attach ? " +this" : "") + (text.isEmpty ? "" : ": " + text)
        case .email(let to, let about, let attach): return "email " + to + (attach ? " +this" : "") + (about.isEmpty ? "" : ": " + about)
        case .post(let place, let text): return "post " + place + (text.isEmpty ? "" : ": " + text)
        case .image(let words): return "image " + words
        case .film(let words): return "film " + words
        case .app(let name): return "app " + name
        case .fact(let kind): return "fact " + kind
        case .learn(let wrong, let right): return "learn " + wrong + " = " + right
        case .note(let words): return "note " + words
        case .notes: return "notes"
        case .tips: return "tips"
        case .ask(let words): return "ask " + words
        case .brand(let site): return "brand " + site
        case .brandPoster: return "brandposter"
        case .makeAndSend(let what, let to, let mail): return "send " + to + (mail ? " by mail" : "") + ": " + what
        case .carousel(let words): return "carousel " + words
        case .brandCard(let site): return "brandcard " + site
        case .call(let to, let way): return "call " + to + (way.isEmpty ? "" : " " + way)
        case .chats: return "chats"
        case .answerChat(let who): return "answerchat " + who
        case .answerMail(let who): return "answermail " + who
        case .ad(let words): return "ad " + words
        case .ezy(let words): return "ezy " + words
        case .talk: return "talk"
        case .help: return "help"
        case .language(let id): return "language " + id
        case .accounts: return "accounts"
        case .screen(let words): return "screen" + (words.isEmpty ? "" : " " + words)
        case .replyHere: return "replyhere"
        case .circle: return "circle"
        case .zerva(let kind, let words): return "zerva " + kind + (words.isEmpty ? "" : " " + words)
        case .tray(let which): return "tray " + which
        }
    }
}

enum KDAide {
    private static let this = "(?:this|it|that|the (?:poster|card|picture|image|photo|file|invoice|video|text|message))(?: (?:poster|card|picture|image|photo|file|invoice|video|text|message))?"

    private static var kept: [String: NSRegularExpression] = [:]
    private static let lock = NSLock()

    /// The parts of a match over the whole sentence.
    static func parts(_ pattern: String, _ text: String) -> [String]? {
        lock.lock(); defer { lock.unlock() }
        let rule: NSRegularExpression
        if let have = kept[pattern] { rule = have } else {
            guard let made = try? NSRegularExpression(pattern: "^(?:" + pattern + ")$", options: [.caseInsensitive]) else { return nil }
            kept[pattern] = made
            rule = made
        }
        let whole = text as NSString
        guard let hit = rule.firstMatch(in: text, options: [], range: NSRange(location: 0, length: whole.length)) else { return nil }
        return (0..<hit.numberOfRanges).map { index in
            let range = hit.range(at: index)
            return range.location == NSNotFound ? "" : whole.substring(with: range).trimmingCharacters(in: CharacterSet(charactersIn: " ,.:"))
        }
    }

    /// Without the polite words at both ends. The case is kept, because names and messages need it.
    static func plain(_ spoken: String) -> String {
        var text = spoken.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " .?!\n\t"))
        for _ in 0..<4 {
            let before = text
            text = text.replacingOccurrences(of: "^(?:hey|hi|ok|okay|so|please|keydo|key do|can you|could you|would you|will you|i want you to|i want to|i would like to|i'd like to|i need to|just|now)\\b[, ]*", with: "", options: [.regularExpression, .caseInsensitive])
            text = text.replacingOccurrences(of: "[, ]+(?:please|for me|right now|right away|bro|sir|thanks|thank you)$", with: "", options: [.regularExpression, .caseInsensitive])
            if text == before { break }
        }
        return text.split(separator: " ").joined(separator: " ")
    }

    /// `strict` is for words spoken over another app: a question or a long sentence there is meant for that app and is typed.
    static func read(_ spoken: String, strict: Bool, hasApp: (String) -> Bool = { _ in false }) -> KDAideJob? {
        let text = plain(spoken)
        guard !text.isEmpty, text.count < 600 else { return nil }

        // The small popups: each is said in a word or two.
        // One bare word typed by voice into another app is meant for that app.
        if strict, text.split(separator: " ").count < 2 || text == "my files" || text == "my calendar" || text == "my apps" {} else {
        if parts("(?:open |show |start )?organi[sz]e(?: my)?(?: (?:shortcuts|pictures|images|media|photos|files|videos))?", text) != nil { return .tray("organize") }
        if parts("(?:open |show )?my calendar|(?:open |show )calendar", text) != nil { return .tray("calendar") }
        if parts("(?:open |show )?(?:my )?apps", text) != nil { return .tray("apps") }
        if parts("(?:open |show )?my files", text) != nil { return .tray("files") }
        }

        // Made and sent in one go
        if let hit = parts("((?:make|create|design|generate|draw)\\b.*?\\b(?:poster|card|image|picture|photo)\\b.*?),? (?:and|then|and then) (?:send|share|forward|whatsapp|e-?mail|mail) (?:it |this |that )?(?:to |with )?(.+?)( (?:on|over|via|by|through) (?:whatsapp|e-?mail))?", text), !hit[2].isEmpty, hit[2].split(separator: " ").count <= 4 {
            return .makeAndSend(hit[1], to: who(hit[2]), mail: hit[3].lowercased().contains("mail") || parts(".*\\b(?:and|then) (?:e-?mail|mail) .*", text) != nil)
        }
        // The screen. "Read my screen" is a command everywhere, because nobody types that to a friend.
        if parts("circle (?:to|and) search|(?:search|look up) (?:this|that)(?: part| thing)? on (?:my |the )?screen|let me circle(?: something| it)?|open circle(?: to search)?", text) != nil { return .circle }
        if parts("(?:read|explain|describe|check|look at|see|sum up|summari[sz]e)(?: me)? (?:my|this|the) screen|(?:read|explain|sum up|summari[sz]e) (?:me )?this page|(?:what(?:'s| is)|tell me what(?:'s| is)|see what(?:'s| is)) (?:on|happening on|going on on|happening in) (?:my |this |the )?screen(?: right now| now)?|what am i (?:looking at|seeing)(?: right now| now)?|what(?:'s| is) happening(?: here| on screen)", text) != nil { return .screen("") }
        if let hit = parts("look at (?:my|this|the) screen,? (?:and )?(.+)", text), hit[1].split(separator: " ").count > 1 { return .screen(hit[1]) }
        if parts("(?:write|make|draft)(?: me)? (?:a |an )?(?:reply|answer|response)(?: to this| for this| here| to that)?|(?:reply|answer|respond) (?:to )?(?:this|that|it)(?: message| mail| email| chat)?(?: here)?", text) != nil { return .replyHere }
        // Zerva's writers
        if let hit = parts("(?:make|write|create|give me|plan)(?: me)?(?: an?| the| some| \\d+| ten)? (?:zerva )?(hooks?|captions?)(?: and (?:hooks?|captions?))?(?: (?:for|about|on|of) (.+))?", text) { return .zerva("hooks", hit[2]) }
        if let hit = parts("(?:make|write|create|give me|plan)(?: me)?(?: an?| the| my)? (?:content|posting|social media|post)? ?(?:calendar|content plan|30[- ]day plan|month of posts)(?: (?:for|about|on|of) (.+))?", text), parts(".*\\b(?:content|posting|social|post|posts|30)\\b.*", text) != nil { return .zerva("calendar", hit[1]) }
        if let hit = parts("(?:make|write|create|give me|plan)(?: me)?(?: an?| the| my)? (?:\\w+ )?(?:ad |marketing )?campaign(?: (?:for|about|on|of) (.+))?", text) { return .zerva("campaign", hit[1]) }
        if let hit = parts("(?:make|write|create|give me)(?: me)?(?: an?| the)? (?:zerva (?:prompt|script)|(?:video|ad) script)(?: (?:for|about|on|of) (.+))?", text) { return .zerva("prompt", hit[1]) }
        // Carousels, brand cards and ads
        if let hit = parts("(?:make|create|design|generate|build|give me)(?: me)?(?: an?| the)?(?: \\w+)? carousels?(?: post)?(?: (?:about|on|for|of) (.+))", text) { return .carousel(hit[1]) }
        if let hit = parts("(?:make|create|design)(?: me)?(?: an?| the| my)? (?:brand|logo|business|company) (?:card|poster)(?: (?:for|from|of|with) (.+))?", text) { return .brandCard(hit[1]) }
        if let hit = parts("(?:make|create|generate|shoot|give me)(?: me)?(?: an?| the)?(?: \\w+)? ?(?:video )?(?:ads?|advert|commercial|ugc(?: video| ad)?)(?: video)?(?: (?:about|on|for|of) (.+?))?(?: (?:with|in|on) zerva)?", text) { return .ad(hit[1]) }
        if KDBusiness.heard(text) { return .business }
        if KDDailyPost.asked(text) || KDFilmEdit.asked(text) || KDBoard.asked(text) { return .pal(text) }
        if let hit = parts("(?:use|ask|run|open)(?: the)? (?:ezyourlife|easy your life|ezy your life)(?: apps?)? (?:to |for |and )?(.+)", text) { return .ezy(hit[1]) }
        if let hit = parts("(.+) (?:with|on|using|in) (?:ezyourlife|easy your life|ezy your life)", text) { return .ezy(hit[1]) }

        // Calls
        if let hit = parts("(?:(video) ?)?(?:call|phone|ring|dial) (?!me\\b|us\\b|you\\b|him\\b|her\\b|them\\b|back\\b|it\\b)(.+?) (?:on|over|via|with|through) (whatsapp|face ?time|phone|video)(?: video)?", text), !hit[2].isEmpty, hit[2].split(separator: " ").count <= 3 {
            let way = hit[3].lowercased().replacingOccurrences(of: " ", with: "")
            return .call(who(hit[2]), way: way == "whatsapp" ? (hit[1].isEmpty && !text.lowercased().hasSuffix("video") ? "whatsapp" : "video") : way == "video" ? "video" : way)
        }
        // "Call me later" and "call it a day" are words, not commands.
        if let hit = parts("(?:call|ring|dial) ((?:my )?(?!me\\b|you\\b|it\\b|us\\b|him\\b|her\\b|them\\b|back\\b|the\\b|a\\b|an\\b|for\\b|this\\b|that\\b|off\\b|later\\b|in\\b|out\\b|again\\b|when\\b|if\\b|and\\b)[\\p{L}'.]+(?: (?-i:[A-Z])[\\p{L}'.]+)?)", text) { return .call(who(hit[1]), way: "") }

        // Messages that came in
        if parts("(?:read|show|check|any|what are|sum up)(?: me)?(?: my| the)?(?: new| unread| latest)? ?whatsapps?(?: messages?| chats?)?|who (?:messaged|texted|wrote to) me(?: on whatsapp)?|(?:read|show|check)(?: me)?(?: my)?(?: new| unread)? messages", text) != nil { return .chats }
        if let hit = parts("(?:reply|answer|respond|write back) (?:to )?(.+?)(?:'s message)? on whatsapp", text) { return .answerChat(who(hit[1])) }
        if let hit = parts("(?:reply|answer|respond|write back) (?:to )?(?:my |the )?(?:last |latest )?(?:e-?mails?|mails?)(?: from (.+))?", text) { return .answerMail(hit[1]) }
        if let hit = parts("(?:reply|answer|respond|write back) (?:to )?(.+?)(?:'s)? (?:e-?mail|mail)", text) { return .answerMail(who(hit[1])) }

        // The assistant itself
        if parts("(?:let's|lets|can we) talk|talk (?:to|with) me|be my assistant|(?:open|start|show)(?: my| the)? (?:voice )?assistant|ask me(?: some)? questions?", text) != nil { return .talk }
        if parts("what can you do(?: for me)?(?: today| now)?|(?:how )?can you help(?: me)?(?: today)?|what should i do(?: now| next| today)?|help me with my (?:day|work)", text) != nil { return .help }
        if let hit = parts("(?:switch|change)(?: the| my)?(?: language)? to (\\p{L}+)|(?:listen|speak|understand)(?: to me| me)? in (\\p{L}+)", text), let found = KDLanguages.find(hit[1].isEmpty ? hit[2] : hit[1]) { return .language(found.id) }
        if parts("(?:open|show|connect|link)(?: my)?(?: social(?: media)?)? accounts", text) != nil { return .accounts }

        // A brand by its website
        if let hit = parts("(?:add|save|learn|remember|read|use)(?: my| the| this| a)?(?: new)? ?brand(?: from| of| at)?:? (.+)", text), let site = KDBrandRead.host(hit[1]) { return .brand(site) }
        if parts("(?:make|create|design|generate)\\b.*\\bposters?\\b.*", text) != nil, KDBrandRead.host(text) != nil, KDBrands.named(in: text) == nil { return .brandPoster(text) }

        // The day
        if parts("(?:(?:what(?:'s| is)|show|give|read|tell)(?: me)? )?(?:my |the )?(?:morning |daily |today's )?brief(?:ing)?(?: for today| today)?|brief me|start my day", text) != nil { return .brief }
        // Over another app "good morning" is a greeting to somebody, and is typed.
        if !strict, parts("good morning(?: keydo)?", text) != nil { return .brief }
        if parts("(?:what(?:'s| is)|when(?:'s| is)|show(?: me)?|join|open)?(?: ?my| ?the)? ?next (?:meeting|call|event|appointment)", text) != nil { return .next }
        if let hit = parts("(?:what(?:'s| is| are| do i have)?|show(?: me)?|read(?: me)?|any|do i have(?: any)?|tell me)?(?: ?on)?(?: ?my| ?the)? ?(?:meetings?|calendar|schedule|agenda|appointments?|events?|calls)?(?: do i have| are there| look like)?(?: on| for)? ?(today|tomorrow|day after tomorrow)", text),
           parts(".*\\b(?:meetings?|calendar|schedule|agenda|appointments?|events?|calls|do i have)\\b.*", text) != nil {
            return .agenda(hit[1].lowercased() == "today" ? 0 : hit[1].lowercased() == "tomorrow" ? 1 : 2)
        }
        if parts("(?:what(?:'s| is| are)|show(?: me)?|open)? ?(?:my )(?:meetings?|calendar|schedule|agenda)", text) != nil { return .agenda(0) }

        // Date and time
        if parts("(?:what(?:'s| is)(?: the)? )?(?:today's date|todays date|date today|the date|today date|date)(?: today)?|what date is it(?: today)?", text) != nil { return .fact("date") }
        if parts("what day is (?:it|today)(?: today)?|which day is (?:it|today)", text) != nil { return .fact("day") }
        if parts("what(?:'s| is) the time(?: now)?|what time is it(?: now)?|time now|the time now", text) != nil { return .fact("time") }
        if parts("(?:what(?:'s| is) )?tomorrow's date", text) != nil { return .fact("tomorrow") }

        // Mail
        if let hit = parts("(?:what (?:were|was|are)|show(?: me)?|read(?: me)?|summari[sz]e|sum up|check|any|give me)(?: my| the)? ?(?:last|latest|new|recent|unread|today's)? ?(\\w+)? ?(?:e-?mails?|mails?|inbox)(?: today)?", text) {
            let words = ["one": 1, "two": 2, "three": 3, "five": 5, "ten": 10]
            return .mail(min(20, max(1, Int(hit[1]) ?? words[hit[1].lowercased()] ?? 8)))
        }
        if parts("(?:who (?:should|do) i (?:need to )?(?:reply|respond|write back)(?: to)?|(?:show|make|check|give me)?(?: me)?(?: ?my)? ?follow[- ]?ups?|who is waiting for (?:me|my reply|an answer)|what did i forget)", text) != nil { return .followUps }

        // WhatsApp
        if let hit = parts("(?:send|share|forward|whatsapp) (" + this + ") (?:to|with) (.+?)(?: on| over| via| by| through)? ?(?:whatsapp)?(?: (?:and say|saying|with the message|with) (.+))?", text),
           text.lowercased().contains("whatsapp"), !hit[2].isEmpty { return .whatsapp(to: who(hit[2]), text: hit[3], attach: true) }
        if let hit = parts("(?:whatsapp|message|text) (?!me\\b)([\\w'.]+(?: (?!that\\b|saying\\b|to\\b)[A-Z][\\w'.]+)?)[, ]+(?:on whatsapp )?(?:that |saying |to say )(.+)", text) { return .whatsapp(to: who(hit[1]), text: hit[2], attach: false) }
        if let hit = parts("(?:send|write)(?: a)? (?:whatsapp|message|whatsapp message|text) to (.+?)(?: on whatsapp)?[, ]+(?:that |saying |and say )(.+)", text) { return .whatsapp(to: who(hit[1]), text: hit[2], attach: false) }
        if let hit = parts("tell (.+?) on whatsapp (?:that )?(.+)", text) { return .whatsapp(to: who(hit[1]), text: hit[2], attach: false) }

        // E-mail. It is always opened as a draft.
        if let hit = parts("(?:e-?mail|mail|send) (" + this + ") (?:to|with) (.+?)(?: (?:by|on|via|over) e-?mail)?", text), parts(".*\\be?-?mail\\b.*", text) != nil { return .email(to: who(hit[2]), about: "", attach: true) }
        if let hit = parts("(?:write|draft|send|make)(?: an?)?(?: \\w+)? e?-?mail to (.+?)(?: (?:about|saying|that|to say|telling \\w+ that) (.+))?", text) { return .email(to: who(hit[1]), about: hit[2], attach: false) }

        // Social
        if let hit = parts("(?:post|share|publish|upload)(?: " + this + ")?(?: on| to)(?: my)? (instagram|linkedin|x|twitter|facebook|threads|social media)(?: (?:saying|with|and say|with the caption) (.+))?", text) {
            let place = hit[1].lowercased()
            return .post(place == "twitter" ? "x" : place == "social media" ? "" : place, hit[2])
        }

        // Pictures and films, made in the background
        if let hit = parts("(?:make|create|generate|build|give me)(?: me)?(?: an?| the| some)?(?: \\w+)? ?(?:motion graphics?|animated|animation|explainer)(?: \\w+)?(?: videos?| film| clip)?(?: (?:about|on|for|of) (.+))", text) { return .film(hit[1]) }
        if let hit = parts("(?:make|create|generate|give me)(?: me)?(?: an?)?(?: short)? (?:video|film) (?:about|on|for|of) (.+)", text) { return .film(hit[1]) }
        if let hit = parts("(?:make|create|generate|draw|show|give me)(?: me)?(?: an?| the| some)? (?:ai )?(?:image|picture|photo|pic|drawing|illustration|wallpaper)s? (?:of|with|showing|about|for) (.+)", text) { return .image(hit[1]) }
        if let hit = parts("draw(?: me)? (.+)", text), parts(".*\\b(?:poster|card|invoice|logo|app|collage)\\b.*", text) == nil { return .image(hit[1]) }

        // Names
        if let hit = parts("(?:when i say|if i say) (.+?),? (?:write|type|i mean) (.+)", text) { return .learn(hit[1], hit[2]) }
        if let hit = parts("(?:no,? )?it(?:'s| is) (?:not )(.+?),? (?:it's|it is|but) (.+)", text), hit[1].split(separator: " ").count <= 3, hit[2].split(separator: " ").count <= 3,
           KDMatch.close(hit[1].lowercased().replacingOccurrences(of: " ", with: ""), hit[2].lowercased().replacingOccurrences(of: " ", with: "")) >= 0.55 { return .learn(hit[1], hit[2]) }

        // Notes and tips
        if parts("(?:show|open|read)(?: me)?(?: my)? notes", text) != nil { return .notes }
        if let hit = parts("(?:take a note|make a note|note down|note)(?: that| to|:)? (.+)", text) { return .note(hit[1]) }
        if !strict, let hit = parts("remember(?: that| to|:)? (.+)", text) { return .note(hit[1]) }
        if parts("(?:how can i work faster|give me (?:some )?tips|any tips|what can i improve|how was my day|where did my time go)", text) != nil { return .tips }

        // Apps on this Mac: "open Claude"
        if let hit = parts("(?:open|launch|start)(?: up)?(?: the)? (.+?)(?: app)?", text), hit[1].split(separator: " ").count <= 4, hasApp(hit[1]) { return .app(hit[1]) }

        // A question typed on Today, or asked with KeyDo in front.
        if let hit = parts("ask (?:keydo|ai) (.+)", text) { return .ask(hit[1]) }
        if !strict, text.split(separator: " ").count >= 4, parts("(?:who|what|why|how|when|where|which|explain|tell me|summari[sz]e|translate|suggest|compare|is|are|does|should)\\b.+", text) != nil { return .ask(text) }
        return nil
    }

    private static func who(_ words: String) -> String {
        words.replacingOccurrences(of: "^(?:my|the) ", with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: " (?:on|over|via|by|through)$", with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - Names it learns

/// Words KeyDo heard wrong once and was told about. They are put right in everything that is said later, and given to the microphone. Kept on this Mac.
enum KDNames {
    static let key = "keydoLearnedNames"
    static var all: [String: String] { UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:] }

    static func learn(_ wrong: String, _ right: String) {
        let from = wrong.lowercased().trimmingCharacters(in: .whitespacesAndNewlines), to = right.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !from.isEmpty, !to.isEmpty, from != to else { return }
        var now = all
        now[from] = to
        // Two hundred are plenty, and an endless list would slow the microphone down.
        if now.count > 200, let old = now.keys.sorted().first(where: { $0 != from }) { now[old] = nil }
        UserDefaults.standard.set(now, forKey: key)
    }
    static func forget(_ wrong: String) { var now = all; now[wrong] = nil; UserDefaults.standard.set(now, forKey: key) }

    static func right(_ spoken: String) -> String { right(spoken, all) }
    static func right(_ spoken: String, _ known: [String: String]) -> String {
        var text = spoken
        for (from, to) in known.sorted(by: { $0.key.count > $1.key.count }) {
            guard text.range(of: from, options: .caseInsensitive) != nil else { continue }
            let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: from) + "(?![\\p{L}\\p{N}])"
            text = text.replacingOccurrences(of: pattern, with: NSRegularExpression.escapedTemplate(for: to), options: [.regularExpression, .caseInsensitive])
        }
        return text
    }

    /// Compares what KeyDo typed with what is there now. One word changed into another that sounds like it is a name that was put right.
    static func spot(typed: String, now: String) -> (String, String)? {
        let a = typed.split(whereSeparator: { $0.isWhitespace }).map { clean(String($0)) }.filter { !$0.isEmpty }
        let b = now.split(whereSeparator: { $0.isWhitespace }).map { clean(String($0)) }.filter { !$0.isEmpty }
        guard a.count >= 2, a.count <= 120, b.count >= a.count, b.count < 4000 else { return nil }
        for start in 0...(b.count - a.count) {
            var changed: [(String, String)] = []
            for (index, word) in a.enumerated() where word != b[start + index] {
                changed.append((word, b[start + index]))
                if changed.count > 1 { break }
            }
            guard changed.count == 1, let one = changed.first else { if changed.isEmpty { return nil }; continue }
            guard one.1.count >= 3, one.0.count >= 3, one.0.lowercased() != one.1.lowercased() || one.1.first?.isUppercase == true else { return nil }
            return KDMatch.close(one.0.lowercased(), one.1.lowercased()) >= 0.55 ? one : nil
        }
        return nil
    }
    private static func clean(_ word: String) -> String { word.trimmingCharacters(in: CharacterSet(charactersIn: ".,!?;:\"()")) }
}
