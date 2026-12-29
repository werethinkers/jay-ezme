// EzMeShots.swift
// The page test. Started with EZME_SHOTS=<folder> the app opens each page by itself, saves a picture of it and quits.
// It is only for checking a build: app/tests/mac-page-shots.sh runs it with an empty home folder, so nobody's shortcuts are touched.
// In this mode KeyDo does not listen to the keyboard, the microphone or the clipboard.
import SwiftUI
import AppKit

@MainActor enum KDShots {
    nonisolated static let folder: String? = {
        let path = ProcessInfo.processInfo.environment["EZME_SHOTS"] ?? ""
        return path.isEmpty ? nil : path
    }()
    nonisolated static var on: Bool { folder != nil }
    private static var log: [String] = []

    static func run(open: @escaping (KDToolTarget) -> Void, editor: @escaping (Bool) -> Void) async {
        guard let folder else { return }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        await wait(2.5)
        guard let window = NSApp.windows.first(where: { !($0 is NSPanel) && $0.contentView != nil && $0.frame.width > 500 }) else { note("no window"); finish(folder); return }
        window.setFrame(NSRect(x: -4000, y: 100, width: 1180, height: 800), display: true)
        await wait(0.8)

        let sample = NSTemporaryDirectory() + "keydo-sample.txt"
        try? "Sample".write(toFile: sample, atomically: true, encoding: .utf8)
        var steps: [(String, () -> Void)] = [
            ("01-today", { open(.page("Dashboard")) }),
            ("02-today-convert", { KDTodayWords.shared.words = "12 km in miles" }),
            ("03-today-card", { KDTodayWords.shared.words = "birthday card for Rahul" }),
            ("04-today-timer", { KDTodayWords.shared.words = "remind me in 20 minutes to call home" }),
            ("05-tools", { open(.page(KDPlaces.tools)) }),
            ("06-shortcuts", { open(.page("My shortcuts")) }),
        ]
        for (index, page) in ["General", "Keyboard", "Voice", "Island", "AI", "Account", "Backup", "Help"].enumerated() {
            steps.append(("07-settings-\(index)-\(page)", { UserDefaults.standard.set(page, forKey: "keydoSettingsPage"); open(.page("Settings")) }))
        }
        var seen = Set<String>()
        for tool in KDCatalog.all {
            switch tool.target {
            case .page(let id): guard seen.insert(id).inserted, id != "My shortcuts" else { continue }
            case .builder(let id): guard seen.insert(id).inserted else { continue }
            case .studio(let id): guard seen.insert(id).inserted else { continue }
            default: continue
            }
            let target = tool.target
            steps.append(("10-tool-" + tool.title, { open(target) }))
        }
        for page in ["API configuration", "KeyDo credits", "Learn", "User guide"] { steps.append(("20-" + page, { open(.page(page)) })) }

        for (name, step) in steps {
            let began = Date()
            step()
            await wait(0.05)
            let opened = Date().timeIntervalSince(began)
            await wait(name.contains("Cards") || name.contains("tool-") ? 1.1 : 0.7)
            save(window.contentView, as: name, in: folder)
            note(String(format: "%@  opened in %.2f s", name, opened))
        }
        // A second visit shows what is slow every time and what only happens once.
        for (name, step) in steps where name.hasPrefix("10-") {
            let began = Date()
            step()
            await wait(0.05)
            note(String(format: "%@  again in %.2f s", name, Date().timeIntervalSince(began)))
            await wait(0.3)
        }

        // The shortcut editor is a sheet on the window.
        open(.page("My shortcuts"))
        editor(true)
        await wait(1.2)
        save(window.attachedSheet?.contentView, as: "25-editor", in: folder)
        editor(false)
        await wait(0.6)

        // The island, one state after another.
        let island = PillCenter.shared
        UserDefaults.standard.set(PillPlace.below.rawValue, forKey: PillPlace.key)
        for state in ["rest", "home", "list"] { island.preview(state); await wait(0.9); save(island.window.contentView, as: "29-top-" + state, in: folder) }
        UserDefaults.standard.removeObject(forKey: PillPlace.key)
        island.preview("rest")
        await wait(0.9)
        save(island.window.contentView, as: "30-island-rest", in: folder)
        for state in ["open", "type", "list", "sum", "talk", "hands", "offer", "choose", "home", "shelf", "alarm", "done", "live"] {
            if state == "home" { KDTimers.shared.add(seconds: 1500, label: "Call home"); KDShelf.shared.add([URL(fileURLWithPath: sample)]) }
            island.preview(state)
            await wait(0.9)
            save(island.window.contentView, as: "30-island-" + state, in: folder)
        }
        KDTimers.shared.removeAll()
        // The small list where someone types.
        island.preview("list")
        KDMini.shared.show(at: NSRect(x: 500, y: 600, width: 1, height: 18))
        await wait(0.7)
        save(KDMini.shared.view, as: "31-small-list", in: folder)
        KDMini.shared.hide()
        var small = KDCard()
        small.name = "Emma"; small.from = "Leo"; small.design = "marker"
        KDCardTray.shared.show(small, app: nil) { _ in }
        await wait(1.6)
        save(KDCardTray.shared.view, as: "32-card-over-apps", in: folder)
        // Every kind of greeting opens in the same window. One picture each for a few, and a check that all the short words are understood.
        for (word, occasion) in [("xmas-emma", "christmas"), ("thanks-leo", "thanks"), ("eid-amira", "eid"), ("newyear-sofia-and-noah", "newyear")] {
            guard case .card(var greeting)? = KDMade.typed("\\" + word), greeting.occasion == occasion else { note("greeting  NOT understood: " + word); continue }
            greeting.from = "Leo"
            KDCardTray.shared.show(greeting, app: nil) { _ in }
            await wait(1.4)
            save(KDCardTray.shared.view, as: "32-card-" + occasion, in: folder)
        }
        let known = Set(KDCard.occasions.map { $0.id }), lost = KDMade.greetings.filter { !known.contains($0.value) }.map { $0.key }
        note(lost.isEmpty ? "greetings all \(KDMade.greetings.count) words lead to a card" : "greetings WITHOUT a card: " + lost.joined(separator: ", "))
        KDCardTray.shared.close(back: false)
        KDMadeTray.shared.show(.poster(KDPoster.read("Make a poster for summer")), app: nil)
        await wait(1.6)
        save(KDMadeTray.shared.view, as: "33-poster-over-apps", in: folder)
        KDMadeTray.shared.start("Winter Sale", "Up to 50% off", "wintersale")
        KDMadeTray.shared.own()
        await wait(1.2)
        save(KDMadeTray.shared.view, as: "33-poster-own", in: folder)
        KDMadeTray.shared.close(back: false)
        var bill = KDInvoice.read("Make an invoice for Harbor and Pine for 3 logos at 200 dollars each and hosting 50 with 10 percent tax")
        bill.from = "Clara Studio"; bill.fromMore = "clara@studio.com"; bill.pay = "First Bank, Clara Studio"
        KDMadeTray.shared.show(.invoice(bill), app: nil)
        await wait(1.8)
        save(KDMadeTray.shared.view, as: "34-invoice-over-apps", in: folder)
        KDMadeTray.shared.close(back: false, keep: false)
        // This window once grew until the app was stopped, so it is opened again and again here, in every shape.
        var steady = true
        for round in 0..<40 {
            if round % 2 == 0 { KDMadeTray.shared.show(.invoice(bill), app: nil) } else { KDMadeTray.shared.show(.poster(KDPoster.read("Make a poster for summer")), app: nil); if round % 4 == 1 { KDMadeTray.shared.own() } }
            await wait(0.22)
            let size = KDMadeTray.shared.view?.window?.frame.size ?? .zero
            if size.height > 800 || size.width > 800 { steady = false; note("window WRONG size \(size) in round \(round)") }
            KDMadeTray.shared.close(back: false, keep: false)
        }
        note(steady ? "windows kept their size 40 times" : "windows did NOT keep their size")
        note("assistant " + aide())
        KDSheet.shared.show("Good morning", text: KDFacts.answer("date") + ". 2 meetings, the first at 10:00.", lines: [KDSheetLine(lead: "10:00", title: "Call with Harbor and Pine", line: "Emma, Leo", action: ("Join", {})), KDSheetLine(lead: "14:30", title: "Design review", line: "Room 4"), KDSheetLine(lead: "Mail", title: "The new price list", line: "Sofia Rossi"), KDSheetLine(lead: "Tip", title: "You copied the same text 4 times", line: "Make it a shortcut")], ask: "What is the one thing that must get done today?", buttons: [KDSheetButton(title: "Read it to me", main: true, run: {}), KDSheetButton(title: "Who to reply to", run: {})])
        await wait(0.7)
        save(KDSheet.shared.view, as: "50-brief", in: folder)
        KDSheet.shared.close()
        note("languages \(KDLanguages.all.count): " + KDLanguages.all.map { $0.name }.joined(separator: ", "))
        note("voice " + (KDVoiceOut.best(for: "Good morning, this is your day.")?.name ?? "none") + (KDVoiceOut.plain ? ", the small one" : ", a good one"))
        KDSheet.shared.show("Can I do this for you?", text: "From your calendar, mail and contacts. Nothing goes out before you approve it.", lines: [KDSheetLine(title: "Leo Rossi wrote: The new price list. Shall I write an answer?", action: ("Write it", {})), KDSheetLine(title: "Design review is over. Shall I write the follow-up?", action: ("Write it", {})), KDSheetLine(title: "It is Emma\u{2019}s birthday today. Shall I make a card?", action: ("Make a card", {}))], buttons: [KDSheetButton(title: "Talk it through", main: true, run: {})])
        await wait(0.7)
        save(KDSheet.shared.view, as: "52-offers", in: folder)
        KDSheet.shared.show("Answer to Leo Rossi", text: "Hi Leo,\n\nThank you for the new price list. It looks clear. Could you confirm by [ ] whether the old prices still count for orders placed this month?\n\nBest regards,\nClara", ask: "Change something?", answered: { _ in }, buttons: [KDSheetButton(title: "Approve and send", main: true, run: {}), KDSheetButton(title: "Copy", run: {}), KDSheetButton(title: "Read it to me", run: {})])
        await wait(0.7)
        save(KDSheet.shared.view, as: "53-approve", in: folder)
        KDSheet.shared.close()
        do {
            let began = Date(), plan = KDCarousel(slides: [.init(big: "Five coffee mistakes", small: "And how to fix each one"), .init(big: "Grind before you brew", small: "Ground coffee loses its smell quickly."), .init(big: "Weigh, do not guess", small: "Use 60 grams for one litre."), .init(big: "Try one tomorrow", small: "Pick the easiest first.")], topic: "coffee")
            if let made = await KDCarousel.make(plan.posters(brand: nil, tone: 0), name: "KeyDo test", progress: { _ in }) {
                note(String(format: "carousel of %d slides in %.1f s", made.files.count, Date().timeIntervalSince(began)))
                KDSheet.shared.show("Your carousel, 4 slides", image: made.sheet, buttons: [KDSheetButton(title: "Copy all", main: true, run: {}), KDSheetButton(title: "Show the files", run: {}), KDSheetButton(title: "Other colours", run: {})])
                await wait(0.7)
                save(KDSheet.shared.view, as: "54-carousel", in: folder)
                KDSheet.shared.close()
                try? FileManager.default.removeItem(at: made.folder)
            } else { note("carousel FAILED") }
            if let data = await KDCardMaker.shared.png(KDBrands.card(KDBrand(name: "Oak and Rye", site: "oakandrye.com", line: "Slow bread, every morning", ground: "F2B233", main: "7A2E12"))) { try? data.write(to: URL(fileURLWithPath: folder).appendingPathComponent("55-brand-card.png")) } else { note("brand card FAILED") }
        }
        do {
            let began = Date()
            var plan = KDFilmPlan.bare("good coffee, fresh beans, four quiet minutes"); plan.brand = "Oak and Rye"
            let file = try await KDFilmMaker.shared.make(plan) { _ in }
            let bytes = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
            note(String(format: "film %.0f s long, made in %.0f s, %d KB", plan.length, Date().timeIntervalSince(began), (bytes ?? 0) / 1024))
            try? FileManager.default.moveItem(at: file, to: URL(fileURLWithPath: folder).appendingPathComponent("51-film.mp4"))
        } catch { note("film FAILED: " + error.localizedDescription) }
        // An earlier test run left its example business behind. Only those exact words are taken out.
        for (key, example) in [("keydoInvoiceFrom", "Clara Studio"), ("keydoInvoiceFromMore", "clara@studio.com"), ("keydoInvoicePay", "First Bank, Clara Studio"), ("keydoInvoiceTax", "10")] where UserDefaults.standard.string(forKey: key) == example { UserDefaults.standard.removeObject(forKey: key) }
        if let data = await KDCardMaker.shared.pdf(bill) { try? data.write(to: URL(fileURLWithPath: folder).appendingPathComponent("35-invoice.pdf")) } else { note("35-invoice  no PDF") }
        for item in KDPoster.designs {
            var one = KDPoster.read("Make a poster for summer")
            one.design = item.id
            if let data = await KDCardMaker.shared.png(one) { try? data.write(to: URL(fileURLWithPath: folder).appendingPathComponent("36-poster-" + item.id + ".png")) } else { note("36-poster-" + item.id + "  no picture") }
        }
        // Every card, drawn the way it is shared.
        for (index, item) in KDCard.designs.enumerated() {
            var card = KDCard()
            card.design = item.id; card.name = ["Emma", "Leo", "Olivia & Noah", "Sofia"][index % 4]; card.from = "Clara"; card.tone = index % 3
            await draw(card, "40-card-" + item.id, folder)
        }
        var other = KDCard()
        other.design = "pretzel"; other.name = "\u{0905}\u{0930}\u{094D}\u{091C}\u{0941}\u{0928}"; other.hindi = true; other.size = "square"
        await draw(other, "41-card-hindi", folder)
        other = KDCard()
        other.design = "big"; other.name = "Christopher"; other.occasion = "congrats"; other.size = "status"; other.from = "All of us"
        await draw(other, "41-card-status", folder)
        note("sentences " + check())
        note("understood " + understood())
        let slips = KDSpeech.cases.filter { KDSpeech.clean($0.0) != $0.1 }.map { "\($0.0) -> \(KDSpeech.clean($0.0))" }
        note("speech " + (slips.isEmpty ? "all \(KDSpeech.cases.count) right" : "WRONG: " + slips.joined(separator: " | ")))
        finish(folder)
    }

    /// A few sentences with known answers.
    private static func check() -> String {
        let now = Date()
        let cases: [(String, KDHandy.Job?)] = [
            ("12 km in miles", .answer("7.46 miles", "Converted")), ("5 lakh in crore", .answer("0.05 crore", "Converted")), ("100 f in c", .answer("37.78\u{00B0}C", "Converted")),
            ("how many feet in 2 metres", .answer("6.56 feet", "Converted")), ("5kg in pounds", .answer("11.02 pounds", "Converted")),
            ("Timer 10 minutes", .timer(seconds: 600, label: "")), ("Remind me in 20 minutes to call Rahul", .timer(seconds: 1200, label: "Call Rahul")),
            ("set a timer for an hour and a half", .timer(seconds: 5400, label: "")), ("remind me to check the oven in 5 min", .timer(seconds: 300, label: "Check the oven")),
            ("pick a colour", .pickColour), ("copy text from screen", .screenText), ("keep my Mac awake", .awake(true)), ("open clipboard", nil), ("hello", nil),
        ]
        var wrong: [String] = []
        for (words, wanted) in cases {
            let got = KDHandy.read(words, now: now)
            if got != wanted { wrong.append("\(words) -> \(String(describing: got))") }
        }
        if KDAsk.sum("18 percent of 2400") != "432" { wrong.append("18 percent of 2400 -> \(KDAsk.sum("18 percent of 2400") ?? "nil")") }
        if KDAsk.card("birthday card for Rahul")?.name != "Rahul" { wrong.append("card name") }
        if case .answer? = KDHandy.read("time in london", now: now) {} else { wrong.append("time in london") }
        if case .answer? = KDHandy.read("days until 15 march", now: now) {} else { wrong.append("days until 15 march") }
        if case .timer(let seconds, let label)? = KDHandy.read("remind me at 11:30 pm to lock the door", now: now), seconds > 0, label == "Lock the door" {} else { wrong.append("remind me at -> \(String(describing: KDHandy.read("remind me at 11:30 pm to lock the door", now: now)))") }
        return wrong.isEmpty ? "all right" : "WRONG: " + wrong.joined(separator: " | ")
    }

    /// Sentences as a microphone hears them, and what KeyDo should make of them.
    private static func understood() -> String {
        func clip(_ key: String, _ name: String) -> Clip { Clip(key: "/" + key, name: name, text: "text", group: "Personal") }
        let clips = [clip("home", "Home address"), clip("upi", "UPI ID"), clip("bank", "Bank details"), clip("minutes", "Meeting minutes"), clip("rahul", "Rahul Sharma"), clip("leave", "Leave application"), clip("ritu", "Ritu phone number"), clip("rohit", "Rohit phone number"), clip("karan", "Karan phone number")]
        // The words, whether they were spoken over another app, and what is right.
        let cases: [(String, Bool, String)] = [
            ("Make a birthday card for Rahul", true, "card birthday Rahul"), ("make a birthday card", true, "card birthday"), ("Hey KeyDo, make a birth day card for Meera please", true, "card birthday Meera"),
            ("create a birthday cart for Priya", true, "card birthday Priya"), ("Rahul ke liye birthday card banao", true, "card birthday Rahul"), ("make a thank you card for the team", false, "card thanks Team"),
            ("Make a card", true, "card birthday"), ("Happy birthday Meera, have a great day", true, "words"),
            ("Make an app", true, "make app"), ("make an up", true, "make app"), ("make an app that counts water", true, "make app: counts water"), ("create a water tracker app", true, "make app: water tracker"), ("app banao", true, "make app"),
            ("Make a picture of a red car", true, "image a red car"), ("draw a cat on a skateboard", false, "image a cat on a skateboard"), ("make a new shortcut", true, "make shortcut"),
            ("make an invoice for Harbor and Pine for 3 logos at 200 dollars each and hosting 50", true, "invoice Harbor and Pine $650.00"), ("Make a poster for summer", true, "poster Summer"), ("make a summer sale poster", true, "poster Summer Sale"), ("make a bill splitting app", true, "make app: bill splitting"), ("make a leave application", true, "make document: leave application"), ("make a photo collage", true, "make collage: photo"),
            ("home adress", true, "clip Home address"), ("paste my bank detail", true, "clip Bank details"), ("you pi id", true, "clip UPI ID"), ("rahool sharma", true, "clip Rahul Sharma"), ("meeting minute", false, "clip Meeting minutes"),
            ("open clip board", true, "tool Clipboard"), ("open prom builder", true, "tool Prompt Builder"), ("photo college", false, "tool Photo Collage"), ("open WhatsApp", true, "open whatsapp"),
            ("18 percent of 2400", true, "sum 432"), ("set a timer for 10 minutes", true, "handy"), ("remind me in 20 minutes to call home", true, "handy"),
            ("I will be late today", true, "words"), ("Send me the address of the office", true, "words"), ("What is the plan for tomorrow", true, "words"), ("Thanks, let us meet on Monday at ten", true, "words"),
            ("paste upeye id", true, "clip UPI ID"), ("ritu phone number", true, "clip Ritu phone number"), ("reetu phone number", true, "choose"), ("farhan phone number", true, "words"), ("make a video prompt", true, "make prompt: video"),
            ("Can you make a birthday card for my brother and also write a long message about how much he means to all of us", true, "words"),
        ]
        var wrong: [String] = []
        for (words, strict, right) in cases {
            let got = KDUnderstand.decide(words, clips: clips, strict: strict, hasApp: { _ in false }).name
            if got != right { wrong.append("\(words) -> \(got), not \(right)") }
        }
        return wrong.isEmpty ? "all \(cases.count) right" : "WRONG: " + wrong.joined(separator: " | ")
    }

    /// The assistant: everything it must do, and everything it must leave alone because it is meant for somebody else.
    private static func aide() -> String {
        let does: [(String, String)] = [
            ("What's my morning brief?", "brief"), ("Brief me", "brief"), ("Give me my brief for today", "brief"), ("start my day", "brief"),
            ("What meetings do I have today?", "agenda 0"), ("What do I have tomorrow?", "agenda 1"), ("Show my calendar", "agenda 0"), ("what's on my calendar tomorrow", "agenda 1"), ("my meetings today", "agenda 0"), ("do I have any meetings tomorrow", "agenda 1"),
            ("When is my next meeting?", "next"), ("next meeting", "next"), ("join my next meeting", "next"),
            ("What's today's date?", "fact date"), ("today's date", "fact date"), ("what day is it today", "fact day"), ("What time is it?", "fact time"), ("what is tomorrow's date", "fact tomorrow"),
            ("What were my last mails?", "mail 8"), ("read my last five emails", "mail 5"), ("summarize my inbox", "mail 8"), ("show me my last 10 mails", "mail 10"), ("check my mail", "mail 8"),
            ("Who should I reply to?", "followups"), ("my follow ups", "followups"),
            ("Send this poster to Papa on WhatsApp", "whatsapp Papa +this"), ("send this to Emma on WhatsApp please", "whatsapp Emma +this"), ("Tell Emma on WhatsApp that I am late", "whatsapp Emma: I am late"), ("send it to my mom on WhatsApp saying happy new year", "whatsapp mom +this: happy new year"),
            ("mail this to Emma", "email Emma +this"), ("Write an email to Leo about the invoice", "email Leo: the invoice"), ("send an email to Sofia saying the order is ready", "email Sofia: the order is ready"),
            ("Post this on Instagram", "post instagram"), ("post this to my LinkedIn", "post linkedin"), ("share this on Twitter", "post x"), ("post this on x saying we are open", "post x: we are open"),
            ("Make an image of a red bicycle", "image a red bicycle"), ("make the image of a famous cricketer", "image a famous cricketer"), ("generate a picture of the sea at night", "image the sea at night"), ("draw me a cat", "image a cat"),
            ("Make a motion graphics video about coffee", "film coffee"), ("create an animated video about my bakery", "film my bakery"), ("make a video about running shoes", "film running shoes"),
            ("when I say aringey write Arinjay", "learn aringey = Arinjay"), ("note buy milk", "note buy milk"), ("take a note that the door code changed", "note the door code changed"), ("show my notes", "notes"),
            ("how can I work faster", "tips"), ("open Claude", "app Claude"), ("launch claude", "app claude"), ("Add my brand example.com", "brand example.com"),
            ("Make a poster for the summer sale and send it to Papa", "send Papa: Make a poster for the summer sale"), ("Make a birthday card for Emma and then email it to Leo", "send Leo by mail: Make a birthday card for Emma"), ("make an image of a red car and send it to Sofia on WhatsApp", "send Sofia: make an image of a red car"),
            ("Make a carousel about better coffee", "carousel better coffee"), ("make a brand card for example.com", "brandcard example.com"), ("make my logo card", "brandcard "), ("Make an ad for my coffee shop", "ad my coffee shop"), ("create a UGC video about running shoes", "ad running shoes"),
            ("use ezyourlife to write a quotation", "ezy write a quotation"), ("Call Papa on WhatsApp", "call Papa whatsapp"), ("video call Emma on WhatsApp", "call Emma video"), ("call my mom", "call mom"), ("call Leo Rossi", "call Leo Rossi"),
            ("read my WhatsApp messages", "chats"), ("who messaged me?", "chats"), ("reply to Emma on WhatsApp", "answerchat Emma"), ("reply to my last email", "answermail "), ("reply to the email from Leo", "answermail Leo"), ("answer Sofia's mail", "answermail Sofia"),
            ("let's talk", "talk"), ("what can you do for me today?", "help"), ("switch to Spanish", "language " + (KDLanguages.find("spanish")?.id ?? "none")), ("connect my social accounts", "accounts"), ("make a poster for example.com summer sale", "brandposter"),
        ]
        let leaves = [
            "Call me later", "please call me on WhatsApp", "Call me when you are home", "I will call Emma", "Reply to me soon", "Answer the phone", "Let's talk tomorrow", "Talk to you later", "I saw your ad", "He speaks in French", "Check your messages", "call the office", "Send the poster to Leo", "The carousel looks good",
            "We can talk on WhatsApp", "Change it to Friday", "Make a poster and tell me what you think", "Call us back", "Answer my question", "Switch to the blue one", "Can we talk about the price",
            "Good morning", "Good morning Emma, how are you", "Please send me the report today", "I will be late today", "Message me when you are home", "Can we move the meeting to tomorrow", "What do you think about the price", "It's not red, it's blue", "It is not Monday, it is Tuesday",
            "The meeting is at five", "I sent the mail yesterday", "Did you get my email", "Send me the address of the office", "Remember to call me", "I made an image for you", "Thanks for the brief", "Open the door please", "Let us start tomorrow", "My calendar is full", "I need to open a bank account",
            "Tell Emma that I am late", "The poster looks great", "Post it tomorrow", "Share your thoughts", "The time is right", "What a day", "We have a date", "He wrote an email to Leo", "Who is coming", "Make sure you reply", "Show me the way", "I like this picture of you", "No, it is fine", "See you on WhatsApp",
        ]
        var wrong: [String] = []
        for (words, right) in does { for strict in [true, false] { let got = KDUnderstand.decide(words, clips: [], strict: strict, hasApp: { $0.lowercased() == "claude" }).name; if got != right { wrong.append(words + " -> " + got + (strict ? " (over an app)" : "")) } } }
        for words in leaves { let got = KDUnderstand.decide(words, clips: [], strict: true, hasApp: { $0.lowercased() == "claude" }).name; if got != "words" { wrong.append("TOOK " + words + " -> " + got) } }
        let now = Date()
        func check(_ fine: Bool, _ what: String) { if !fine { wrong.append(what) } }
        check(KDDay.nudge(now.addingTimeInterval(599), now: now) == 10 && KDDay.nudge(now.addingTimeInterval(290), now: now) == 5 && KDDay.nudge(now.addingTimeInterval(900), now: now) == nil && KDDay.nudge(now.addingTimeInterval(-120), now: now) == nil, "meeting times")
        check(KDMeeting.link(in: [nil, "Room 4", "Join: https://us02web.zoom.us/j/123?pwd=a1 now"])?.absoluteString == "https://us02web.zoom.us/j/123?pwd=a1", "zoom link")
        check(KDMeeting.link(in: ["https://meet.google.com/abc-defg-hij"]) != nil && KDMeeting.link(in: ["https://example.com/x"]) == nil, "meet link")
        check(KDNames.right("Call aringey now, Aringey!", ["aringey": "Arinjay"]) == "Call Arinjay now, Arinjay!" && KDNames.right("aringeys", ["aringey": "Arinjay"]) == "aringeys", "names")
        check(KDNames.spot(typed: "Ask Aringey about it", now: "Hi. Ask Arinjay about it")?.1 == "Arinjay" && KDNames.spot(typed: "Ask Emma about it", now: "Ask Emma about it") == nil && KDNames.spot(typed: "Ask Emma about it", now: "Ask Peter about it") == nil, "name spotting")
        check(KDPeople.digits("+44 7700 900123", region: "IN") == "447700900123" && KDPeople.digits("(415) 555-0134", region: "US") == "14155550134" && KDPeople.digits("07700 900123", region: "GB") == "447700900123", "phone numbers")
        check(KDFilmPlan.read("1. Start slow | Four quiet minutes\n2. Grind it | It smells good\n3. Come by | We open at seven", topic: "coffee")?.scenes.count == 3 && KDFilmPlan.read("Sorry, no.", topic: "x") == nil, "film lines")
        check(KDBrandRead.host("make a poster for https://www.Example.com/shop") == "example.com" && KDBrandRead.host("summer sale") == nil, "website")
        let page = "<title>Oak and Rye | Bread</title><meta property=\"og:site_name\" content=\"Oak &amp; Rye\"><style>a{color:#C4501B}b{color:#C4501B}i{color:#1B4D3E}p{color:#333333}</style>"
        check(KDBrandRead.name(page, "oak.com") == "Oak & Rye" && KDBrandRead.colours(page) == ["C4501B", "1B4D3E"], "brand reading")
        let oak = KDBrand(name: "The Dutch Disc", site: "thedutchdisc.in", ground: "F2B233", main: "7A2E12")
        let hit = KDBrands.named(in: "I would like to make a poster for Dutch Disc summer sale", among: [oak])
        check(hit?.said.lowercased() == "dutch disc", "brand name")
        let told = KDPoster.read(KDBrands.strip("make a poster for Dutch Disc summer sale sale it's happening on 29th of September and it's an offline event scheme no 140", hit?.said ?? ""))
        check(told.title == "Summer Sale" && told.foot.contains("29th of September") && told.foot.contains("Scheme No 140"), "poster: " + told.title + " / " + told.line + " / " + told.foot)
        for token in ["{=TODAY()}", "{=Date+7}", "{=Date+30}", "{{date}}", "{{today}}", "{{weekday}}", "{{time}}", "{{date+1}}", "{{month}}", "{{year}}", "{{greeting}}", "{{worldclock:London}}"] { let made = LiveValues.expand(token, clipboard: ""); check(!made.isEmpty && !made.contains("{") && !made.contains("}"), "value " + token + " gave " + made) }
        check(KDAssistant.yes("Yes, please do") && KDAssistant.yes("ok") && !KDAssistant.yes("yesterday was fine") && KDAssistant.no("no, not today") && KDAssistant.over("that's all") && !KDAssistant.over("nothing is ready for the call"), "yes and no")
        check(KDAssistant.quiet(hour: 10, idle: 5, count: 0, last: 0, now: 100_000) == nil && KDAssistant.quiet(hour: 23, idle: 5, count: 0, last: 0, now: 100_000) != nil && KDAssistant.quiet(hour: 10, idle: 5, count: 4, last: 0, now: 100_000) != nil && KDAssistant.quiet(hour: 10, idle: 5, count: 1, last: 99_000, now: 100_000) != nil && KDAssistant.quiet(hour: 10, idle: 500, count: 0, last: 0, now: 100_000) != nil, "when it may ask")
        let feed = "<?xml version=\"1.0\"?><feed><title>Gmail</title><entry><title>Price list &amp; dates</title><summary>Hi, here is</summary><link href=\"https://mail.google.com/mail?account_id=a&amp;message_id=18c2f0a1b2c3d4e5&amp;view=conv\"/><author><name>Leo Rossi</name><email>leo@example.com</email></author></entry></feed>"
        let first = KDFeed.read(Data(feed.utf8))?.first
        check(first?.sender == "Leo Rossi" && first?.address == "leo@example.com" && first?.id == "18c2f0a1b2c3d4e5" && first?.subject == "Price list & dates" && KDFeed.read(Data("<html><p>".utf8)) == nil, "gmail list")
        let engines: [[String: Any]] = [["id": "still", "kind": "image", "credits_each": 2], ["id": "long", "kind": "video", "seconds": [8, 30], "credits_per_second": 2.5], ["id": "omni", "name": "Omni", "kind": "video", "seconds": [15], "credits_each": 40]]
        check(KDZerva.pick(engines) == KDZerva.Engine(id: "omni", name: "Omni", seconds: 15, cost: 40) && KDZerva.pick(Array(engines.prefix(2)))?.cost == 75 && KDZerva.pick([["id": "a", "kind": "video", "seconds": [5]]]) == nil, "zerva price")
        let cookie = HTTPCookie(properties: [.name: "sessionid", .value: "x", .domain: ".instagram.com", .path: "/"]), strange = HTTPCookie(properties: [.name: "sessionid", .value: "x", .domain: ".notinstagram.com", .path: "/"])
        let insta = KDAccount.all.first { $0.id == "instagram" }
        check(insta?.signed([cookie].compactMap { $0 }) == true && insta?.signed([strange].compactMap { $0 }) == false && insta?.signed([]) == false, "signed in")
        check(KDVoiceOut.wav(Data(count: 100), rate: 24000).count == 144 && KDVoiceOut.rate("audio/L16;codec=pcm;rate=16000") == 16000 && KDVoiceOut.rate("audio/pcm") == 24000, "voice file")
        check(KDCarousel.read("1. Stop here | It matters\n2. Do this | It helps\n3. Try it | Start now", topic: "x")?.slides.count == 3 && KDCarousel.read("I cannot do that.", topic: "x") == nil, "carousel lines")
        let some = [(id: "es-ES", name: "Spanish (Spain)"), (id: "es-MX", name: "Spanish (Mexico)"), (id: "hi-IN-translit", name: "Hinglish"), (id: "hi-IN", name: "Hindi (India)")]
        check(KDLanguages.find("Spanish", among: some, region: "MX")?.id == "es-MX" && KDLanguages.find("spanish", among: some, region: "IN")?.id == "es-ES" && KDLanguages.find("Hinglish", among: some)?.id == "hi-IN-translit" && KDLanguages.find("Friday", among: some) == nil, "languages")
        check(KDHello.opening(Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: now) ?? now, name: "Clara") == "Good morning, Clara" && KDHello.line() != KDHello.line(), "hello")
        check(KDMailSense.split("Subject: Hello\n\nHi Leo").0 == "Hello", "mail subject")
        return wrong.isEmpty ? "all \(does.count * 2 + leaves.count + 34) right" : "WRONG: " + wrong.joined(separator: " | ")
    }

    private static func draw(_ card: KDCard, _ name: String, _ folder: String) async {
        let began = Date()
        guard let data = await KDCardMaker.shared.png(card) else { note(name + "  no picture"); return }
        note(String(format: "%@  drawn in %.2f s", name, Date().timeIntervalSince(began)))
        try? data.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    private static func wait(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
    private static func note(_ line: String) { log.append(line) }

    private static func save(_ view: NSView?, as name: String, in folder: String) {
        guard let view, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { note(name + "  no picture"); return }
        view.cacheDisplay(in: view.bounds, to: rep)
        let clean = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: " ", with: "-")
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: URL(fileURLWithPath: folder).appendingPathComponent(clean + ".png"))
    }

    private static func finish(_ folder: String) {
        try? log.joined(separator: "\n").write(toFile: folder + "/log.txt", atomically: true, encoding: .utf8)
        exit(0)
    }
}
