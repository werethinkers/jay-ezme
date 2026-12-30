// EzMeMarketplaceCatalog.swift
// Twenty more free shortcut collections for the Marketplace: emoji sets, symbols, greetings, work messages, and two live ones
// (latest songs and latest news) that read a public feed when you add them and again when you press Refresh.
// Each collection is added to the person's own collections as ordinary shortcuts, so nothing here needs a service to keep working.
import SwiftUI
import Foundation

typealias CatalogItem = (key: String, name: String, text: String)

enum CatalogLive { case songs, news }

struct CatalogPack: Identifiable {
    let id: String
    let title: String
    let group: String
    let preview: String
    let category: String      // "Emoji", "Messages" or "Live"
    let blurb: String
    let tryIt: String
    let items: [CatalogItem]
    var live: CatalogLive? = nil
}

enum MarketplaceCatalog {
    static let categories = ["Emoji", "Messages", "Live"]

    static let packs: [CatalogPack] = [
        CatalogPack(id: "emoji-faces", title: "Emoji Faces Plus", group: "Emoji Faces", preview: "😀🤩😴", category: "Emoji",
                    blurb: "Twenty more faces for every mood, one short shortcut each.", tryIt: "\\grin or \\mindblown",
                    items: [("grin", "Grin", "😀"), ("joy", "Tears of joy", "🤣"), ("blush", "Blush", "😊"), ("melt", "Melting", "🫠"), ("mindblown", "Mind blown", "🤯"), ("starstruck", "Star struck", "🤩"), ("think", "Thinking", "🤔"), ("shush", "Shush", "🤫"), ("sleepy", "Sleepy", "😴"), ("sick", "Unwell", "🤒"), ("angry", "Angry", "😠"), ("cry", "Crying", "😭"), ("shock", "Shocked", "😱"), ("eyeroll", "Eye roll", "🙄"), ("salute", "Salute", "🫡"), ("hug", "Hug", "🤗"), ("nerd", "Nerd", "🤓"), ("zany", "Zany", "🤪"), ("halo", "Angel", "😇"), ("devil", "Cheeky devil", "😈")]),
        CatalogPack(id: "emoji-animals", title: "Emoji Animals", group: "Emoji Animals", preview: "🐶🦁🐼", category: "Emoji",
                    blurb: "Pets, wildlife and birds for friendly messages.", tryIt: "\\dog or \\panda",
                    items: [("dog", "Dog", "🐶"), ("cat", "Cat", "🐱"), ("lion", "Lion", "🦁"), ("tiger", "Tiger", "🐯"), ("panda", "Panda", "🐼"), ("monkey", "Monkey", "🐵"), ("fox", "Fox", "🦊"), ("bear", "Bear", "🐻"), ("rabbit", "Rabbit", "🐰"), ("elephant", "Elephant", "🐘"), ("owl", "Owl", "🦉"), ("peacock", "Peacock", "🦚"), ("butterfly", "Butterfly", "🦋"), ("dolphin", "Dolphin", "🐬"), ("turtle", "Turtle", "🐢"), ("unicorn", "Unicorn", "🦄")]),
        CatalogPack(id: "emoji-food", title: "Emoji Food & Drink", group: "Emoji Food", preview: "🍕☕🍰", category: "Emoji",
                    blurb: "Meals, snacks and drinks for lunch plans and celebrations.", tryIt: "\\pizza or \\chai",
                    items: [("pizza", "Pizza", "🍕"), ("burger", "Burger", "🍔"), ("fries", "Fries", "🍟"), ("coffee", "Coffee", "☕"), ("chai", "Tea", "🍵"), ("cake", "Cake", "🍰"), ("icecream", "Ice cream", "🍦"), ("cookie", "Cookie", "🍪"), ("mango", "Mango", "🥭"), ("apple", "Apple", "🍎"), ("banana", "Banana", "🍌"), ("juice", "Juice", "🧃"), ("cheers", "Cheers", "🥂"), ("noodles", "Noodles", "🍜"), ("rice", "Rice bowl", "🍚"), ("sweet", "Sweets", "🍬")]),
        CatalogPack(id: "emoji-hands", title: "Emoji Hands & Gestures", group: "Emoji Hands", preview: "👍🙌🤝", category: "Emoji",
                    blurb: "Thumbs, claps and handshakes for quick replies.", tryIt: "\\thumbs or \\deal",
                    items: [("thumbs", "Thumbs up", "👍"), ("ok", "OK", "👌"), ("raise", "Raised hands", "🙌"), ("deal", "Handshake", "🤝"), ("fist", "Fist bump", "🤜🤛"), ("muscle", "Strong", "💪"), ("peace", "Peace", "✌️"), ("cross", "Fingers crossed", "🤞"), ("point", "Point up", "☝️"), ("wave", "Wave", "👋"), ("namaste", "Namaste", "🙏"), ("write", "Writing", "✍️"), ("call", "Call me", "🤙"), ("rock", "Rock on", "🤘")]),
        CatalogPack(id: "emoji-hearts", title: "Emoji Hearts & Symbols", group: "Emoji Hearts", preview: "❤️✨🔥", category: "Emoji",
                    blurb: "Hearts, sparkles and little signs that add warmth.", tryIt: "\\redheart or \\fire",
                    items: [("redheart", "Red heart", "❤️"), ("orangeheart", "Orange heart", "🧡"), ("yellowheart", "Yellow heart", "💛"), ("greenheart", "Green heart", "💚"), ("blueheart", "Blue heart", "💙"), ("purpleheart", "Purple heart", "💜"), ("sparkle", "Sparkles", "✨"), ("fire", "Fire", "🔥"), ("hundred", "Hundred", "💯"), ("star", "Star", "⭐"), ("rocket", "Rocket", "🚀"), ("tick", "Check mark", "✅"), ("rainbow", "Rainbow", "🌈"), ("gift", "Gift", "🎁")]),
        CatalogPack(id: "emoji-travel", title: "Emoji Travel & Weather", group: "Emoji Travel", preview: "✈️🌧️🏖️", category: "Emoji",
                    blurb: "Trips, places and weather for plans and updates.", tryIt: "\\plane or \\rain",
                    items: [("plane", "Plane", "✈️"), ("train", "Train", "🚆"), ("car", "Car", "🚗"), ("bike", "Bike", "🚲"), ("ship", "Ship", "🚢"), ("hotel", "Hotel", "🏨"), ("beach", "Beach", "🏖️"), ("mountain", "Mountain", "⛰️"), ("sun", "Sunny", "☀️"), ("rain", "Rain", "🌧️"), ("snow", "Snow", "❄️"), ("storm", "Thunder", "⛈️"), ("moon", "Moon", "🌙"), ("map", "Map", "🗺️"), ("camera", "Camera", "📷"), ("luggage", "Luggage", "🧳")]),
        CatalogPack(id: "kaomoji", title: "Text Faces (Kaomoji)", group: "Text Faces", preview: "¯\\_(ツ)_/¯", category: "Emoji",
                    blurb: "Classic text faces that work in any app, even without emoji.", tryIt: "\\shrug or \\tableflip",
                    items: [("shrug", "Shrug", "¯\\_(ツ)_/¯"), ("tableflip", "Table flip", "(╯°□°)╯︵ ┻━┻"), ("unflip", "Put table back", "┬─┬ ノ( ゜-゜ノ)"), ("happy", "Happy", "(◕‿◕)"), ("cute", "Cute", "(｡◕‿◕｡)"), ("hug", "Hug", "(づ｡◕‿‿◕｡)づ"), ("lenny", "Cheeky", "( ͡° ͜ʖ ͡°)"), ("cheer", "Cheer", "\\(^o^)/"), ("sleep", "Sleepy", "(-_-) zzZ"), ("sparkle", "Sparkle", "(ﾉ◕ヮ◕)ﾉ*:･ﾟ✧")]),
        CatalogPack(id: "symbols", title: "Special Symbols", group: "Symbols", preview: "© ™ ₹ →", category: "Emoji",
                    blurb: "Copyright, currency, arrows and maths signs you can never find on the keyboard.", tryIt: "\\rupee or \\arrow",
                    items: [("copyright", "Copyright", "©"), ("trademark", "Trademark", "™"), ("registered", "Registered", "®"), ("rupee", "Rupee", "₹"), ("euro", "Euro", "€"), ("pound", "Pound", "£"), ("dollar", "Dollar", "$"), ("arrow", "Right arrow", "→"), ("leftarrow", "Left arrow", "←"), ("bullet", "Bullet", "•"), ("degree", "Degree", "°"), ("plusminus", "Plus or minus", "±"), ("approx", "Approximately", "≈"), ("infinity", "Infinity", "∞"), ("tick", "Tick", "✓"), ("cross", "Cross", "✗")]),

        CatalogPack(id: "festival", title: "Festival Wishes", group: "Festival Wishes", preview: "🪔🎆🎄", category: "Messages",
                    blurb: "Ready wishes for Diwali, Holi, Eid, Christmas and New Year.", tryIt: "\\diwali or \\eid",
                    items: [("diwali", "Diwali", "Wishing you and your family a very happy Diwali! May the festival of lights bring joy, health and prosperity to your home. 🪔"),
                            ("holi", "Holi", "Happy Holi! May your life be filled with colours, laughter and good times. 🎨"),
                            ("eid", "Eid", "Eid Mubarak! Wishing you peace, happiness and blessings today and always. 🌙"),
                            ("christmas", "Christmas", "Merry Christmas! Wishing you warmth, joy and a wonderful time with the people you love. 🎄"),
                            ("newyear", "New Year", "Happy New Year! May the year ahead bring you good health, success and many happy moments. 🎆"),
                            ("rakhi", "Raksha Bandhan", "Happy Raksha Bandhan! Thank you for the love and care that make our bond special. 🧿"),
                            ("navratri", "Navratri", "Wishing you a joyful and blessed Navratri. May the nine days bring you strength and happiness. 🙏"),
                            ("ganesh", "Ganesh Chaturthi", "Ganpati Bappa Morya! Wishing you a blessed Ganesh Chaturthi full of happiness and new beginnings. 🙏"),
                            ("pongal", "Pongal", "Happy Pongal! May the harvest festival bring you a year of abundance and happiness. 🌾"),
                            ("onam", "Onam", "Happy Onam! Wishing you joy, a lovely feast and time with the people you care about. 🌼")]),
        CatalogPack(id: "birthday", title: "Birthday & Anniversary", group: "Birthday Wishes", preview: "🎂🎈💐", category: "Messages",
                    blurb: "Warm wishes for birthdays, anniversaries and milestones.", tryIt: "\\bday or \\anniversary",
                    items: [("bday", "Birthday", "Happy birthday! Wishing you a wonderful day and a year full of good things. 🎂"),
                            ("bdayboss", "Birthday (manager)", "Happy birthday! Thank you for your guidance and support. Wishing you a great year ahead."),
                            ("bdayfriend", "Birthday (friend)", "Happy birthday to someone who makes every day better! Let's celebrate soon. 🥳"),
                            ("belated", "Belated birthday", "So sorry I'm late. Belated happy birthday! I hope it was a lovely day. 🎈"),
                            ("anniversary", "Anniversary", "Happy anniversary! Wishing you both many more years of love and happiness together. 💐"),
                            ("workanniv", "Work anniversary", "Congratulations on your work anniversary! Thank you for everything you bring to the team."),
                            ("congrats", "Congratulations", "Congratulations! This is wonderful news and well deserved. 🎉"),
                            ("getwell", "Get well soon", "Wishing you a quick recovery. Take good rest and let me know if I can help with anything. 🌿")]),
        CatalogPack(id: "email-lines", title: "Email Openers & Closers", group: "Email Lines", preview: "✉️📧🤝", category: "Messages",
                    blurb: "Polite starts and endings so emails are quicker to write.", tryIt: "\\hope or \\regards",
                    items: [("hope", "Opening", "Hi, I hope you are doing well."),
                            ("thanksreply", "Thanks for replying", "Thank you for getting back to me so quickly."),
                            ("following", "Following up", "I'm following up on my earlier email in case it got buried. Could you let me know when you get a chance?"),
                            ("attached", "Attachment", "Please find the document attached. Let me know if you need anything else."),
                            ("regards", "Closing", "Kind regards,"),
                            ("bestwishes", "Closing warm", "Warm regards and thank you,"),
                            ("lookforward", "Looking forward", "I look forward to hearing from you."),
                            ("ooo", "Out of office", "Thank you for your email. I am out of the office and will reply when I return. For anything urgent, please contact my team.")]),
        CatalogPack(id: "meeting", title: "Meeting & Follow-up", group: "Meeting Replies", preview: "📅🗓️✅", category: "Messages",
                    blurb: "Scheduling, confirming and following up without retyping.", tryIt: "\\confirm or \\resched",
                    items: [("confirm", "Confirm meeting", "Confirmed. I will see you at the scheduled time."),
                            ("resched", "Reschedule", "Something has come up. Could we move our meeting to another time? Please suggest what suits you."),
                            ("decline", "Decline politely", "Thank you for the invitation. Unfortunately I am not able to attend, but please share the notes afterwards."),
                            ("agenda", "Ask for agenda", "Could you share the agenda before the meeting so I can prepare?"),
                            ("recap", "Meeting recap", "Thank you for your time today. A quick recap of what we agreed, with owners and dates, is below."),
                            ("nextsteps", "Next steps", "Next steps: 1) 2) 3). Please tell me if I missed anything."),
                            ("running", "Running late", "I am running a few minutes late and will join as soon as I can."),
                            ("gotit", "Acknowledge", "Got it, thank you. I will take care of this and update you.")]),
        CatalogPack(id: "whatsapp", title: "WhatsApp Quick Replies", group: "WhatsApp Replies", preview: "💬📲👍", category: "Messages",
                    blurb: "Short replies for busy chats.", tryIt: "\\onmyway or \\callyou",
                    items: [("onmyway", "On my way", "On my way, will be there soon."),
                            ("callyou", "Will call", "I will call you in a few minutes."),
                            ("busy", "Busy", "I am in a meeting right now. I will reply as soon as I am free."),
                            ("noted", "Noted", "Noted, thank you."),
                            ("sendloc", "Ask for location", "Could you please share your location?"),
                            ("thanksvm", "Thanks a lot", "Thanks a lot, I really appreciate it!"),
                            ("okdone", "Done", "Done, please check and let me know."),
                            ("goodnight", "Good night", "Good night, talk to you tomorrow. 🌙")]),
        CatalogPack(id: "support", title: "Customer Support Replies", group: "Support Replies", preview: "🎧🛠️😊", category: "Messages",
                    blurb: "Calm, clear answers for customers.", tryIt: "\\sorry or \\resolved",
                    items: [("greet", "Greeting", "Hello, thank you for contacting us. How can I help you today?"),
                            ("sorry", "Apology", "I am sorry for the trouble this has caused. I will look into it right away."),
                            ("details", "Ask for details", "To help you faster, could you share your order number and a short description of the problem?"),
                            ("working", "Working on it", "Thank you for your patience. We are working on this and will update you within 24 hours."),
                            ("resolved", "Resolved", "Good news: this is now resolved. Please check and tell us if anything still looks wrong."),
                            ("refund", "Refund started", "We have started your refund. It usually reaches your account in 5 to 7 working days."),
                            ("escalate", "Escalating", "I have passed this to our senior team and they will contact you shortly."),
                            ("closing", "Closing", "Is there anything else I can help you with? Thank you for choosing us.")]),
        CatalogPack(id: "sales", title: "Sales Outreach", group: "Sales Outreach", preview: "📈🤝📞", category: "Messages",
                    blurb: "Introductions, follow-ups and gentle nudges.", tryIt: "\\intro or \\nudge",
                    items: [("intro", "Introduction", "Hi, I am reaching out because we help teams like yours save time on repeat work. Would a short call this week suit you?"),
                            ("nudge", "Gentle follow-up", "Just checking in on my last note. Happy to answer any questions or send more details."),
                            ("demo", "Offer a demo", "I would be glad to show you a 15 minute demo. What day works for you?"),
                            ("quote", "Sending a quote", "Please find our quote attached. It is valid for 15 days. I am happy to adjust it if needed."),
                            ("referral", "Ask for referral", "If you know anyone who could benefit from this, I would be grateful for an introduction."),
                            ("thanksbuy", "Thank a customer", "Thank you for your order. We will keep you updated until it reaches you."),
                            ("closeloop", "Closing the loop", "I have not heard back, so I will assume this is not a priority right now. Please reach out any time."),
                            ("pricing", "Pricing reply", "Thank you for asking. Our pricing depends on your needs. Could you tell me a little about your team so I can suggest the right plan?")]),
        CatalogPack(id: "jobs", title: "Job Search Messages", group: "Job Search", preview: "💼📄🎯", category: "Messages",
                    blurb: "Applications, thank-yous and polite follow-ups.", tryIt: "\\apply or \\thankint",
                    items: [("apply", "Applying", "Hello, I would like to apply for the open role. My resume is attached and I would be glad to discuss how I can help."),
                            ("thankint", "After interview", "Thank you for taking the time to speak with me today. I enjoyed learning more about the role and the team."),
                            ("followapp", "Follow up on application", "I wanted to follow up on my application and check if there is any update. I remain very interested."),
                            ("accept", "Accepting an offer", "Thank you for the offer. I am happy to accept and look forward to joining the team."),
                            ("negotiate", "Discussing the offer", "Thank you for the offer. I am excited about the role. Could we discuss the compensation before I decide?"),
                            ("decline", "Declining an offer", "Thank you for the offer and for your time. After careful thought I have decided not to proceed. I wish you all the best."),
                            ("referask", "Ask for a reference", "Would you be willing to act as a reference for me? I would be grateful for your support."),
                            ("network", "Reaching out", "Hi, I admire the work your team does. I would love to learn how you got started in this field if you have 10 minutes.")]),
        CatalogPack(id: "greetings", title: "Good Morning & Good Night", group: "Daily Greetings", preview: "🌅🌙💐", category: "Messages",
                    blurb: "Friendly daily greetings for family and groups.", tryIt: "\\gm or \\gn",
                    items: [("gm", "Good morning", "Good morning! Wishing you a bright and happy day. ☀️"),
                            ("gn", "Good night", "Good night! Sleep well and see you tomorrow. 🌙"),
                            ("ga", "Good afternoon", "Good afternoon! Hope your day is going well."),
                            ("ge", "Good evening", "Good evening! Hope you had a good day."),
                            ("weekend", "Happy weekend", "Happy weekend! Rest well and enjoy your time. 🎉"),
                            ("monday", "Monday", "Happy Monday! A fresh week and a fresh start. 💪"),
                            ("friday", "Friday", "Happy Friday! Almost there. 🙌"),
                            ("blessed", "Blessed day", "Have a blessed day! 🙏")]),
        CatalogPack(id: "motivation", title: "Motivation Lines", group: "Motivation", preview: "💡⭐🏆", category: "Messages",
                    blurb: "Short original lines to cheer a team or a friend.", tryIt: "\\keepgoing or \\proud",
                    items: [("keepgoing", "Keep going", "Small steps every day add up to big results. Keep going."),
                            ("proud", "Proud of you", "I am proud of how far you have come."),
                            ("teamwin", "Team win", "Great work, team. This win belongs to all of us."),
                            ("nevermind", "Setback", "A setback is just a detour. You will get there."),
                            ("focus", "Focus", "Focus on what you can do today and let the rest wait."),
                            ("believe", "Believe", "You are more capable than you think."),
                            ("thankteam", "Thank the team", "Thank you for the effort you put in. It shows, and it matters."),
                            ("monday2", "Start of week", "New week, clear goals. Let's make it a good one.")]),
    ]

    static let totalItems: Int = packs.reduce(0) { $0 + $1.items.count }

    /// The two live collections. Their shortcuts are filled when the person adds them or presses Refresh.
    static let livePacks: [CatalogPack] = [
        CatalogPack(id: "live-songs", title: "Latest Songs", group: "Latest Songs", preview: "🎵🎧🔥", category: "Live",
                    blurb: "The most played songs right now. Add it, then press Refresh any time to update.", tryIt: "\\songs or \\song1",
                    items: [], live: .songs),
        CatalogPack(id: "live-news", title: "Latest News", group: "Latest News", preview: "📰🌍⚡", category: "Live",
                    blurb: "Today's top headlines with links. Add it, then press Refresh any time to update.", tryIt: "\\headlines or \\news1",
                    items: [], live: .news),
    ]

    static var allPacks: [CatalogPack] { packs + livePacks }

    @MainActor static func trigger(_ item: CatalogItem, group: String) -> String { collectionTrigger("/" + item.key, collection: group) }

    @MainActor static func isInstalled(_ pack: CatalogPack, in db: DB) -> Bool {
        if pack.live != nil { return db.clips.contains { $0.group == pack.group } }
        let have = keys(in: db)
        return pack.items.allSatisfy { have.contains(trigger($0, group: pack.group).lowercased()) }
    }

    @MainActor private static var known: (count: Int, last: UUID?, at: Date, keys: Set<String>)?
    /// Every shortcut key once, in lower case. Kept for a moment, because a page asks for it many times while it is drawn.
    @MainActor static func keys(in db: DB) -> Set<String> {
        if let known, known.count == db.clips.count, known.last == db.clips.last?.id, Date().timeIntervalSince(known.at) < 0.5 { return known.keys }
        let keys = Set(db.clips.map { $0.key.lowercased() })
        known = (db.clips.count, db.clips.last?.id, Date(), keys)
        return keys
    }

    /// Adds the items as shortcuts. With replace, shortcuts that already exist in this collection are updated in place (used by Refresh).
    @MainActor @discardableResult
    static func install(_ items: [CatalogItem], group: String, into db: DB, replace: Bool) -> Int {
        var updated = db.clips
        var added = 0
        for item in items.reversed() {
            let key = trigger(item, group: group)
            if let index = updated.firstIndex(where: { $0.key.caseInsensitiveCompare(key) == .orderedSame }) {
                guard replace else { continue }
                updated[index].text = item.text
                updated[index].name = item.name
                added += 1
            } else {
                updated.insert(Clip(key: key, name: item.name, text: item.text, group: group), at: 0)
                added += 1
            }
        }
        if !db.collections.contains(where: { $0.caseInsensitiveCompare(group) == .orderedSame }) { db.collections.append(group) }
        db.clips = updated
        return added
    }
}

// MARK: Live feeds

enum MarketplaceLive {
    static var region: String { Locale.current.region?.identifier ?? "US" }

    private static func load(_ address: String) async throws -> Data {
        guard let url = URL(string: address) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { throw URLError(.badServerResponse) }
        return data
    }

    /// Most played songs. Tries Apple's current charts feed, then the older one.
    static func songs() async throws -> [CatalogItem] {
        let code = region.lowercased()
        let addresses = ["https://rss.applemarketingtools.com/api/v2/\(code)/music/most-played/10/songs.json",
                         "https://itunes.apple.com/\(code)/rss/topsongs/limit=10/json"]
        for address in addresses {
            guard let data = try? await load(address),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let feed = object["feed"] as? [String: Any] else { continue }
            var rows: [(String, String, String)] = []
            if let results = feed["results"] as? [[String: Any]] {
                for r in results { rows.append((r["name"] as? String ?? "", r["artistName"] as? String ?? "", r["url"] as? String ?? "")) }
            } else if let entries = feed["entry"] as? [[String: Any]] {
                for e in entries {
                    let name = (e["im:name"] as? [String: Any])?["label"] as? String ?? ""
                    let artist = (e["im:artist"] as? [String: Any])?["label"] as? String ?? ""
                    let link = (e["id"] as? [String: Any])?["label"] as? String ?? ""
                    rows.append((name, artist, link))
                }
            }
            rows = rows.filter { !$0.0.isEmpty }
            guard !rows.isEmpty else { continue }
            var items: [CatalogItem] = []
            var lines: [String] = []
            for (index, row) in rows.prefix(10).enumerated() {
                let title = row.1.isEmpty ? row.0 : "\(row.0) – \(row.1)"
                lines.append("\(index + 1). \(title)")
                items.append(("song\(index + 1)", title, row.2.isEmpty ? title : "\(title)\n\(row.2)"))
            }
            items.insert(("songs", "Top songs now", "Top songs right now:\n" + lines.joined(separator: "\n")), at: 0)
            return items
        }
        throw URLError(.cannotLoadFromNetwork)
    }

    /// Top headlines from Google News for the person's region.
    static func news() async throws -> [CatalogItem] {
        let r = region
        let data = try await load("https://news.google.com/rss?hl=en-\(r)&gl=\(r)&ceid=\(r):en")
        let parser = RSSItems()
        let xml = XMLParser(data: data)
        xml.delegate = parser
        xml.parse()
        let stories = parser.items.prefix(10)
        guard !stories.isEmpty else { throw URLError(.cannotParseResponse) }
        var items: [CatalogItem] = []
        var lines: [String] = []
        for (index, story) in stories.enumerated() {
            lines.append("\(index + 1). \(story.title)")
            let name = story.title.count > 60 ? String(story.title.prefix(57)) + "…" : story.title
            items.append(("news\(index + 1)", name, "\(story.title)\n\(story.link)"))
        }
        items.insert(("headlines", "Top headlines now", "Top headlines right now:\n" + lines.joined(separator: "\n")), at: 0)
        return items
    }
}

private final class RSSItems: NSObject, XMLParserDelegate {
    var items: [(title: String, link: String)] = []
    private var inItem = false
    private var current = ""
    private var title = ""
    private var link = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        current = ""
        if elementName == "item" { inItem = true; title = ""; link = "" }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { current += string }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) { current += String(data: CDATABlock, encoding: .utf8) ?? "" }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        guard inItem else { return }
        let value = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if elementName == "title" { title = value }
        else if elementName == "link" { link = value }
        else if elementName == "item" {
            inItem = false
            if !title.isEmpty { items.append((title, link)) }
        }
    }
}

// MARK: Marketplace section

struct MarketplaceCatalogSection: View {
    @ObservedObject var db: DB
    var search: String
    var category: String
    @State private var status: [String: String] = [:]
    @State private var busy: Set<String> = []
    @AppStorage("keydoLiveRefreshed") private var refreshedAt = 0.0

    private var shown: [CatalogPack] {
        MarketplaceCatalog.allPacks.filter { pack in
            let categoryMatch = category == "All" || category.caseInsensitiveCompare(pack.category) == .orderedSame
            guard categoryMatch, !search.isEmpty else { return categoryMatch }
            return pack.title.localizedCaseInsensitiveContains(search) || pack.blurb.localizedCaseInsensitiveContains(search) || pack.items.contains { ($0.name + " " + $0.key).localizedCaseInsensitiveContains(search) }
        }
    }

    var body: some View {
        let shown = shown
        if shown.isEmpty {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("More shortcut apps").font(KeyDoType.title)
                    Spacer()
                    Text("\(shown.count) free collections").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 290), spacing: 16, alignment: .top)], spacing: 16) {
                    ForEach(shown) { pack in card(pack) }
                }
            }
            .task { await refreshInstalledLive() }
        }
    }

    private func card(_ pack: CatalogPack) -> some View {
        let installed = MarketplaceCatalog.isInstalled(pack, in: db)
        let working = busy.contains(pack.id)
        let isLive = pack.live != nil
        let count = isLive ? 11 : pack.items.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(pack.preview).font(ZervaFonts.text(20))
                    .frame(width: 58, height: 58)
                    .background(Butter.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                Spacer()
                Text(isLive ? "LIVE" : "FREE").font(ZervaFonts.text(11.5, .bold)).foregroundStyle(isLive ? Butter.coralInk : Butter.leaf)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background((isLive ? Butter.coral : Butter.leaf).opacity(0.12), in: Capsule())
            }
            Text(pack.title).font(KeyDoType.section).lineLimit(1)
            Text(pack.blurb).font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted)
                .lineLimit(3).fixedSize(horizontal: false, vertical: true)
            Text("Try \(pack.tryIt)").font(ZervaFonts.text(11.5, .semibold)).foregroundStyle(Butter.coralInk).lineLimit(1)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Text(isLive ? "10 live items" : "\(count) shortcuts").font(ZervaFonts.text(11.5)).foregroundStyle(Butter.inkMuted)
                Spacer()
                if working {
                    ProgressView().controlSize(.small)
                } else if installed && isLive {
                    Button("Refresh", systemImage: "arrow.clockwise") { Task { await run(pack) } }.buttonStyle(.kdBordered)
                } else if installed {
                    Label("Added", systemImage: "checkmark.circle.fill").font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(Butter.leaf)
                } else {
                    Button("Add to my shortcuts", systemImage: "plus") { Task { await run(pack) } }.buttonStyle(.kdProminent).tint(Butter.coral)
                }
            }
            if let message = status[pack.id] {
                Text(message).font(ZervaFonts.text(11.5)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 230, alignment: .topLeading)
        .background(.background, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(.quaternary))
    }

    @MainActor private func run(_ pack: CatalogPack) async {
        busy.insert(pack.id)
        defer { busy.remove(pack.id) }
        if let live = pack.live {
            do {
                let items: [CatalogItem]
                if live == .songs { items = try await MarketplaceLive.songs() } else { items = try await MarketplaceLive.news() }
                let n = MarketplaceCatalog.install(items, group: pack.group, into: db, replace: true)
                refreshedAt = Date().timeIntervalSince1970
                status[pack.id] = "Updated \(n) shortcuts in \(pack.group). Find them in Collections."
            } catch {
                status[pack.id] = "Could not reach the feed. Check your internet and press the button again."
            }
        } else {
            let n = MarketplaceCatalog.install(pack.items, group: pack.group, into: db, replace: false)
            status[pack.id] = n > 0 ? "Added \(n) shortcuts to \(pack.group). Find them in Collections." : "Already in your shortcuts."
        }
    }

    /// Opening the Marketplace brings an installed live collection up to date when it is more than six hours old.
    @MainActor private func refreshInstalledLive() async {
        let age = Date().timeIntervalSince1970 - refreshedAt
        guard age > 6 * 3600 else { return }
        for pack in MarketplaceCatalog.livePacks where MarketplaceCatalog.isInstalled(pack, in: db) { await run(pack) }
    }
}
