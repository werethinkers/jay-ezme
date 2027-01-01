// EzMeDailyPost.swift
// A post for today, made before it is asked for: a picture in the brand's colours and the words under it. Each weekday has its own kind of post, so a week never looks the same.
// KeyDo gets everything ready and opens the page. The person looks at it and presses Post.
import SwiftUI
import AppKit

struct KDPostPlan: Equatable {
    var headline: String
    var line: String
    var words: String

    /// Sunday first, as the calendar counts.
    static let kinds: [(name: String, ask: String)] = [
        ("A small story", "a small true-sounding moment from the work, without inventing facts, names or numbers"), ("One useful tip", "one tip the reader can use today"), ("A question", "one easy question people like to answer"),
        ("A myth", "a common belief about the subject and what is true instead"), ("Behind the scenes", "how something is made or done, step by step"), ("Three ways", "three short ways to do something better"), ("A thank you", "a warm line for the people who buy, read or help"),
    ]
    static func prompt(_ about: String, kind: Int) -> String {
        "Write one social media post for: \(about)\nKind of post: \(kinds[kind].ask).\nAnswer in exactly three lines:\nHEADLINE: 2 to 5 words for the picture\nLINE: at most 9 words under it\nCAPTION: 2 or 3 short sentences that sound like a person, then 3 hashtags\nNo prices, offers, numbers or promises that were not given. Write in the language of the subject."
    }
    static func read(_ text: String) -> KDPostPlan? {
        func part(_ name: String) -> String {
            guard let rule = try? NSRegularExpression(pattern: "(?m)^\\W*" + name + "\\W*:\\s*(.+?)\\s*$", options: .caseInsensitive), let hit = rule.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let range = Range(hit.range(at: 1), in: text) else { return "" }
            return String(text[range]).replacingOccurrences(of: "*", with: "").trimmingCharacters(in: CharacterSet(charactersIn: " \"\u{201C}\u{201D}"))
        }
        let made = KDPostPlan(headline: part("HEADLINE"), line: part("LINE"), words: part("CAPTION"))
        return made.headline.isEmpty || made.headline.count > 60 || made.words.isEmpty ? nil : made
    }
    /// Without any writer on this Mac: honest, short, and easy to change.
    static func bare(_ name: String, kind: Int) -> KDPostPlan {
        [KDPostPlan(headline: "A quiet Sunday", line: "What a week it was", words: "A little look back at the week at \(name). What was the best part of yours?"),
         KDPostPlan(headline: "Start small", line: "One thing today is enough", words: "One tip from \(name): do the smallest useful thing first. The rest gets easier. What is yours today?"),
         KDPostPlan(headline: "This or that?", line: "Tell us below", words: "We want to know from you. What should \(name) show next?"),
         KDPostPlan(headline: "True or not?", line: "We get asked this a lot", words: "There is one thing many people believe about what we do. Ask \(name) anything in the comments and we answer."),
         KDPostPlan(headline: "How it is made", line: "A look behind the scenes", words: "This is where the work at \(name) happens. Want to see more of it?"),
         KDPostPlan(headline: "Made with care", line: "Every single time", words: "The small things make the difference. That is how we work at \(name)."),
         KDPostPlan(headline: "Thank you", line: "For being here", words: "To everyone who bought, shared or just said hello this week: thank you from \(name).")][kind]
    }
}

@MainActor enum KDDailyPost {
    nonisolated static func asked(_ words: String) -> Bool {
        words.range(of: "^(?:make|create|prepare|write|show|give me|open)?(?: me)? ?(?:today's|todays|my daily|the daily|a daily|my|daily) (?:social media |social |instagram )?post(?: for today| ready)?$", options: [.regularExpression, .caseInsensitive]) != nil
    }
    private static var busy = false
    private static var turn = 0

    /// The brand for today. More than one takes turns. Without a brand: the work the person told KeyDo about.
    private static func subject() -> (about: String, name: String, brand: KDBrand?)? {
        let day = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 0
        if !KDBrands.all.isEmpty { let brand = KDBrands.all[day % KDBrands.all.count]; return (brand.name + (brand.line.isEmpty ? "" : ", " + brand.line), brand.name, brand) }
        if let work = KDMemory.shared.facts.map(\.words).last(where: { $0.hasPrefix("My work: ") }) { return (String(work.dropFirst(9)), "us", nil) }
        return nil
    }

    static func make(again: Bool = false) {
        guard !busy else { return }
        guard let (about, name, brand) = subject() else { KDAssistant.knowYou(force: true)?.run(); return }
        busy = true
        if again { turn += 1 }
        let today = Calendar.current.component(.weekday, from: Date()) - 1, kind = (today + turn) % 7
        PillCenter.shared.say("Making today\u{2019}s post. Keep working")
        Task { @MainActor in
            defer { busy = false }
            let text = try? await KDWriter.write(KDPostPlan.prompt(about, kind: kind), maxTokens: 260, cheap: true, free: true)
            let plan = text.flatMap { KDPostPlan.read($0) } ?? KDPostPlan.bare(name, kind: kind)
            await show(plan, kind, brand, tone: (today + turn) % 3)
        }
    }

    private static func show(_ plan: KDPostPlan, _ kind: Int, _ brand: KDBrand?, tone: Int) async {
        var poster = KDPoster()
        poster.design = KDPoster.designs[(kind + tone) % KDPoster.designs.count].id
        poster.title = plan.headline; poster.line = plan.line; poster.tone = tone; poster.seed = kind
        poster.theme = KDPoster.theme(for: plan.headline + " " + plan.line)
        if let brand { poster = KDBrands.dress(poster, brand); poster.photo = "" }
        guard let data = await KDCardMaker.shared.png(poster), let image = NSImage(data: data) else { PillCenter.shared.say("The picture could not be drawn"); return }
        KDDiary.add("Made a post: " + plan.headline)
        let go = { (place: String) in KDSheetButton(title: ["instagram": "Instagram", "linkedin": "LinkedIn", "x": "X", "facebook": "Facebook"][place] ?? place, main: place == "instagram", stays: true, run: { open(place, plan.words, data) }) }
        KDSheet.shared.show(KDPostPlan.kinds[kind].name + " for today", text: plan.words, image: image, buttons: [go("instagram"), go("linkedin"), go("x"), go("facebook"),
            KDSheetButton(title: "Another", run: { make(again: true) }),
            KDSheetButton(title: "As a film", run: { KDAideRunner.shared.run(.film(plan.headline + ". " + plan.line), into: nil) }),
        ])
        if KDAssistant.spoken, KDQuietGate.open { await KDVoiceOut.shared.say(KDPal.buddy ? "Today\u{2019}s post is ready. Have a look, and press Post if you like it." : "Today\u{2019}s post is ready.") }
    }

    /// The picture is copied, the words go along where the page takes them. Posting is the person's own press.
    private static func open(_ place: String, _ words: String, _ png: Data) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setData(png, forType: .png)
        _ = KDPeople.file(png, name: "Post", keep: true)
        var link = URLComponents(string: ["x": "https://x.com/intent/post", "linkedin": "https://www.linkedin.com/feed/", "facebook": "https://www.facebook.com/"][place] ?? "https://www.instagram.com/")
        if place == "x" { link?.queryItems = [URLQueryItem(name: "text", value: words)] }
        if place == "linkedin" { link?.queryItems = [URLQueryItem(name: "shareActive", value: "true"), URLQueryItem(name: "text", value: words)] }
        guard let url = link?.url else { return }
        Task { @MainActor in
            if await KDAccount.has(place) { KDAccount.open(url.absoluteString) } else { NSWorkspace.shared.open(url) }
            if place == "x" || place == "linkedin" { PillCenter.shared.say("Paste the picture with \u{2318}V, check it, then Post") } else {
                PillCenter.shared.offer("The picture is in Downloads and copied. After it, take the words", "Copy the words", stay: 60) { board.clearContents(); board.setString(words, forType: .string); PillCenter.shared.done("Words copied") }
            }
        }
    }
}
