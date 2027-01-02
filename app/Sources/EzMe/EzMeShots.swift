// EzMeShots.swift
// The page test. Started with EZME_SHOTS=<folder> the app opens each page by itself, saves a picture of it and quits.
// It is only for checking a build: app/tests/mac-page-shots.sh runs it with an empty home folder, so nobody's shortcuts are touched.
// In this mode KeyDo does not listen to the keyboard, the microphone or the clipboard.
import SwiftUI
import AppKit
import AVFoundation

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
        place = folder
        await wait(2.5)
        guard let window = NSApp.windows.first(where: { !($0 is NSPanel) && $0.contentView != nil && $0.frame.width > 500 }) else { note("no window"); finish(folder); return }
        window.setFrame(NSRect(x: -4000, y: 100, width: 1180, height: 800), display: true)
        await wait(0.8)
        // "browser" in shots-wanted.txt: only this part, for a quick look.
        if ProcessInfo.processInfo.environment["EZME_ONLY"] == "browser" {
            open(.page("Dashboard")); await wait(1); save(window.contentView, as: "01-today", in: folder)
            open(.page("Browser")); await wait(1.4); save(window.contentView, as: "10-tool-Browser", in: folder)
            await KDBrowserTest.run(open: open, note: note, save: { save($0, as: $1, in: folder) }, wait: wait)
            finish(folder)
            return
        }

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
        // The whole Tools page on one picture, and the board with something on it.
        let whole = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1160, height: 1420), styleMask: [.borderless], backing: .buffered, defer: false)
        whole.isReleasedWhenClosed = false
        whole.contentView = NSHostingView(rootView: KDToolHome(open: { _ in }).padding(24).frame(width: 1160, height: 1420, alignment: .top).background(Butter.butter))
        whole.orderFrontRegardless()
        await wait(1)
        save(whole.contentView, as: "05-tools-whole", in: folder)
        whole.close()
        if let cards = KDCard.folder?.appendingPathComponent("thumbs") {
            await KDBoard.shared.add(files: ["bloom", "poster-summer", "certseal", "sticker", "cover", "poster-sale", "booth"].map { cards.appendingPathComponent($0 + ".jpg") })
            open(.page(KDBoard.page)); await wait(1)
            save(window.contentView, as: "11-board", in: folder)
            let all = KDBoard.shared.all
            let named: Bool = all.allSatisfy { !$0.words.isEmpty }
            if all.count == 7, named { note("board all right, such as " + all[0].words.prefix(4).joined(separator: " ")) } else { note("board WRONG: \(all.count) kept") }
            let best = await KDPhotoPick.best(["booth", "poster-sale"].map { cards.appendingPathComponent($0 + ".jpg") })
            note("best photo " + (best == nil ? "WRONG" : "all right"))
            // Apple's picker opens. Nothing of it is kept as a picture, because it shows the photos of this Mac.
            KDPhotoPick.shared.photos { _ in }
            await wait(1.5)
            note("photo picker " + (KDPhotoPick.shared.shown ? "all right" : "WRONG: it did not open"))
            KDPhotoPick.shared.hide()
            // Only Apple's model on this Mac, never a key: a test must not cost anything.
            let wish = "fresh bread on Saturday at 9 am", asked = Date()
            if let text = try? await KDWriter.onThisMac(KDPosterAI.prompt(wish), role: "You are a poster designer with great taste.", maxTokens: 260) {
                let made = KDPosterAI.read(text, wish: wish, over: KDPoster())
                let took: String = String(format: "AI poster in %.1f s: ", Date().timeIntervalSince(asked))
                var told: String = "WRONG: " + String(text.prefix(200))
                if let one = made?.poster { told = [one.title, one.line, one.foot, one.theme].joined(separator: " | ") }
                note(took + told)
                if let made {
                    KDMadeTray.shared.show(.poster(made.poster), app: nil); KDMadeTray.shared.poster = made.poster
                    await wait(1.2); save(KDMadeTray.shared.view, as: "33-poster-ai", in: folder); KDMadeTray.shared.close(back: false)
                }
            } else { note("AI poster: no Apple model on this Mac") }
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
        await KDBoxTest.run(folder, open: open, note: note, save: { save($0, as: $1, in: folder) }, wait: wait)
        await KDBrowserTest.run(open: open, note: note, save: { save($0, as: $1, in: folder) }, wait: wait)
        note("assistant " + aide())
        note("sentences " + check())
        note("understood " + understood())
        let slips = KDSpeech.cases.filter { KDSpeech.clean($0.0) != $0.1 }.map { "\($0.0) -> \(KDSpeech.clean($0.0))" }
        note("speech " + (slips.isEmpty ? "all \(KDSpeech.cases.count) right" : "WRONG: " + slips.joined(separator: " | ")))
        KDSheet.shared.show("Good morning", text: KDFacts.answer("date") + ". 2 meetings, the first at 10:00.", lines: [KDSheetLine(lead: "10:00", title: "Call with Harbor and Pine", line: "Emma, Leo", action: ("Join", {})), KDSheetLine(lead: "14:30", title: "Design review", line: "Room 4"), KDSheetLine(lead: "Mail", title: "The new price list", line: "Sofia Rossi"), KDSheetLine(lead: "Tip", title: "You copied the same text 4 times", line: "Make it a shortcut")], ask: "What is the one thing that must get done today?", buttons: [KDSheetButton(title: "Read it to me", main: true, run: {}), KDSheetButton(title: "Who to reply to", run: {})])
        await wait(0.7)
        save(KDSheet.shared.view, as: "50-brief", in: folder)
        KDSheet.shared.close()
        // macOS neither speaks nor listens while the screen is locked. The other checks do not wait for it.
        var heard = false
        let listening = Task { @MainActor in await hearing(); heard = true }
        for _ in 0..<90 where !heard { await wait(1) }
        if !heard { listening.cancel(); note("hearing  not finished in 90 s, the screen may be locked") }
        KDSheet.shared.show("Should I send this to Emma?", text: "Winter sale, up to 50% off", image: KDCard.folder.flatMap { NSImage(contentsOf: $0.appendingPathComponent("thumbs/poster-winter.jpg")) }, buttons: [KDSheetButton(title: "Send it", main: true, run: {}), KDSheetButton(title: "Change it", run: {}), KDSheetButton(title: "Don\u{2019}t send", run: {})])
        await wait(0.7)
        save(KDSheet.shared.view, as: "55-should-i-send", in: folder)
        KDSheet.shared.show("Mail", text: "You are reading a mail from Leo Rossi about the new price list. He asks for an answer by Friday.", lines: ["Write an answer to Leo", "Set a reminder for Friday", "Save the price list"].map { KDSheetLine(title: $0, action: ("Do it", {})) }, ask: "Ask about this screen", buttons: [KDSheetButton(title: "Read it to me", main: true, run: {}), KDSheetButton(title: "Write a reply", run: {}), KDSheetButton(title: "Keep as a note", run: {})])
        await wait(0.7)
        save(KDSheet.shared.view, as: "56-my-screen", in: folder)
        KDSheet.shared.close()
        KDMadeTray.shared.show(.poster(KDPoster.read("Make a poster for the winter sale")), app: nil, to: "Emma")
        await wait(1.4)
        save(KDMadeTray.shared.view, as: "57-send-poster", in: folder)
        // The poster that was changed is the one that "send it" means.
        KDMadeTray.shared.poster.title = "Changed by hand"
        let shown = await KDMadeTray.shared.made()
        let copied = NSPasteboard.general.changeCount
        KDMadeTray.shared.close(back: false)
        await wait(1.2)
        let meant = await KDAideRunner.shared.thing()
        note(shown != nil && meant != nil && abs((shown?.count ?? 0) - (meant?.count ?? 0)) < 4000 ? "send it means the changed poster" : NSPasteboard.general.changeCount != copied ? "send it  not judged: something was copied on this Mac during the test, and a new copy counts first" : "send it means the WRONG picture (\(shown?.count ?? 0), \(meant?.count ?? 0))")
        let paper = NSHostingView(rootView: KDHearingView(done: {}))
        paper.frame = NSRect(origin: .zero, size: paper.fittingSize)
        save(paper, as: "58-teach-name", in: folder)
        note("languages \(KDLanguages.all.count): " + KDLanguages.all.map { $0.name }.joined(separator: ", "))
        if await !KDVoiceOut.ready(8) { note("voice  macOS does not answer, KeyDo went on without it") }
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
            // Frames are not drawn behind a locked screen. The rest does not wait for them.
            var made: URL?, problem: Error?, over = false
            let work = Task { @MainActor in do { made = try await KDFilmMaker.shared.make(plan) { _ in } } catch { problem = error }; over = true }
            for _ in 0..<60 where !over { await wait(1) }
            if !over { work.cancel(); throw KDWriterProblem.nothingToUse("not ready in 60 s, the screen may be locked") }
            if let problem { throw problem }
            guard let file = made else { throw KDWriterProblem.nothingToUse("no file") }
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
        for (index, item) in KDCard.certificates.enumerated() {
            var card = KDAsk.card("Certificate for Olivia Carter for finishing the design course from Clara") ?? KDCard()
            card.design = item.id; card.tone = index
            await draw(card, "40-card-" + item.id, folder)
        }
        var other = KDCard()
        other.design = "pretzel"; other.name = "\u{0905}\u{0930}\u{094D}\u{091C}\u{0941}\u{0928}"; other.hindi = true; other.size = "square"
        await draw(other, "41-card-hindi", folder)
        other = KDCard()
        other.design = "big"; other.name = "Christopher"; other.occasion = "congrats"; other.size = "status"; other.from = "All of us"
        await draw(other, "41-card-status", folder)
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
            ("What meetings do I have today?", "agenda 0"), ("What do I have tomorrow?", "agenda 1"), ("Show my calendar", "tray calendar"), ("what's on my calendar tomorrow", "agenda 1"), ("my meetings today", "agenda 0"), ("do I have any meetings tomorrow", "agenda 1"),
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
            ("read my screen", "screen"), ("What's on my screen?", "screen"), ("tell me what's happening on my screen", "screen"), ("what am I looking at", "screen"), ("look at my screen and tell me what to fix", "screen tell me what to fix"), ("sum up this page", "screen"),
            ("circle to search", "circle"), ("write a reply to this", "replyhere"), ("reply to this", "replyhere"), ("draft an answer", "replyhere"),
            ("give me the live report of Ezyourlife", "business"), ("how is Ezyourlife doing today", "business"), ("Ezyourlife sales", "business"), ("use Ezyourlife to write a menu", "ezy write a menu"), ("make an ad", "ad "), ("make a video ad for The Dutch Disc", "ad The Dutch Disc"), ("give me hooks for my bakery", "zerva hooks my bakery"), ("write captions for running shoes", "zerva hooks running shoes"), ("make a content calendar for my cafe", "zerva calendar my cafe"), ("make a campaign for the winter sale", "zerva campaign the winter sale"), ("write a video script about good coffee", "zerva prompt good coffee"),
        ]
        let leaves = [
            "On the screen it says error", "Check this page when you can", "Look at the page I sent", "Give me a reply soon", "What is happening tomorrow", "The campaign was good", "I will write the captions later", "Make a plan for the campaign", "Reply when you can", "The screen is broken",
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
        // Hearing. These are real mishearings of the name, from tests with different voices.
        let plain = Set("i am hello hi my name is orange or in are range arrange jail make a poster for the winter sale call please buy an with jay and it engine ninja our colour ask ai arranged origin send this to on whatsapp now me did you say".split(separator: " ").map(String.init))
        func named(_ words: String, _ sounds: [String] = []) -> String { KDEars.name("Arinjay", in: words, sounds: sounds, known: { plain.contains($0) }) }
        for (words, right) in [("Hello, I am Aaronjay.", "Hello, I am Arinjay."), ("Call aringey now", "Call Arinjay now"), ("I am orange", "I am Arinjay"), ("Send this to Marin J on WhatsApp", "Send this to Arinjay on WhatsApp"), ("Ask Aaron J. now please", "Ask Arinjay now please"), ("Hello arrange ai make a poster", "Hello Arinjay make a poster"), ("Hello orange ai", "Hello Arinjay"), ("I am arranged", "I am arranged"), ("Hello origin", "Hello origin"), ("Hello are in jay, make a poster", "Hello Arinjay, make a poster"), ("Aaron J's poster", "Arinjay\u{2019}s poster"), ("make an orange poster", "make an orange poster"), ("Please buy an orange", "Please buy an orange"), ("our engine is broken", "our engine is broken"), ("Arinjay is here", "Arinjay is here"), ("arrange a call", "arrange a call")] { check(named(words) == right, "name: " + words + " -> " + named(words)) }
        check(named("Hi or in jail", ["or in jail"]) == "Hi Arinjay" && named("he is in jail") == "he is in jail", "taught name")
        check(KDEars.join("Send this to Aaron Jay please", "send this to Arinjay please", names: ["Arinjay"]) == "Send this to Arinjay please" && KDEars.join("I like the green tea", "I like Arinjay", names: ["Arinjay"]) == "I like the green tea" && KDEars.join("", "hello", names: []) == "hello", "two listeners")
        check(KDEars.languages(chosen: "", here: Locale(identifier: "en_US@rg=inzzzz")).first == "en-IN" && KDEars.languages(chosen: "es-ES").first == "es-ES" && KDEars.languages(chosen: "", here: Locale(identifier: "de_DE")).first == "de-DE", "listening language: " + KDEars.languages(chosen: "", here: Locale(identifier: "en_US@rg=inzzzz")).joined(separator: ","))
        // Keys. The examples are made up.
        check(KDSecrets.kind("zrv_live_" + String(repeating: "a1", count: 12))?.name == "Zerva" && KDSecrets.kind("AIza" + String(repeating: "x", count: 35))?.account == "google" && KDSecrets.kind("my key is zrv_live_abcabcabcabc") == nil && KDSecrets.kind("sk-ant-" + String(repeating: "b", count: 40))?.account == "anthropic" && KDSecrets.kind("Meeting at five") == nil, "keys")
        check(KDAide.read("Give me my morning brief.", strict: true) == .brief && KDAide.read("Finish the slides for Leo", strict: true) == nil && KDAide.read("Call the printer about the boxes", strict: true) == nil, "goal or command: \(String(describing: KDAide.read("Give me my morning brief.", strict: true))) \(String(describing: KDAide.read("Finish the slides for Leo", strict: true))) \(String(describing: KDAide.read("Call the printer about the boxes", strict: true)))")
        let post = [BriefMail(id: "m1", sender: "Sofia Rossi", address: "sofia@harbor.example", subject: "The new price list", date: Date(), unread: true, flagged: false), BriefMail(id: "m2", sender: "Sofia Rossi", address: "sofia@harbor.example", subject: "The new price list", date: Date(), unread: true, flagged: false), BriefMail(id: "m3", sender: "Kim", address: "kim@parcel.example", subject: "Drive business growth with faster deliveries", date: Date(), unread: true, flagged: false), BriefMail(id: "m4", sender: "Visa", address: "visa@office.example", subject: "Your verification code", date: Date(), unread: true, flagged: false)]
        check(KDMailSense.worth(post).count == 1, "mail worth reading: \(KDMailSense.worth(post).count)")
        let adverts = ["Protect Your Valuable Parcels with Parcel Secure", "Add your first order and see it arrive", "We Couldn\u{2019}t Reach You, Let\u{2019}s Get Your Account Live", "Happy New Year! Your 2026 Learning Year Wrap"]
        let people = ["The new price list", "Re: Your Offer For Our New Office In Lisbon", "Can we meet on Tuesday?", "Your invoice for December", "Minutes of our call, and the next steps", "Start date for Clara", "Get well soon", "Add the date to the contract"]
        for one in adverts { check(KDMailSense.selling(one), "advert: " + one) }
        for one in people { check(!KDMailSense.selling(one), "not an advert: " + one) }
        let drawn = KDPosterAI.read("TITLE: Warm Bread\nLINE: Straight from the oven\nFOOT: Saturday 9 am\nTHEME: food\nGROUND: F2C14E\nMAIN: FFFFFF\nPICTURE: a loaf on a table", wish: "fresh bread on Saturday at 9 am", over: KDPoster())
        check(drawn?.poster.title == "Warm Bread" && drawn?.poster.foot == "Saturday 9 am" && drawn?.poster.theme == "food" && KDPosterAI.contrast(drawn?.poster.ground ?? "", drawn?.poster.main ?? "") >= 3 && drawn?.picture == "a loaf on a table", "AI poster: \(String(describing: drawn?.poster))")
        check(KDPosterAI.read("TITLE: Warm Bread\nFOOT: Sunday 8 pm", wish: "fresh bread", over: KDPoster())?.poster.foot == "" && KDPosterAI.read("Of course! Here it is", wish: "bread", over: KDPoster()) == nil, "AI poster makes up a day")
        check(KDBoard.asked("save this to my board") && KDBoard.asked("open my ideas board") && KDBoard.keeps("pin this picture on my mood board") && !KDBoard.asked("save this") && !KDBoard.asked("show the board of directors"), "ideas board, sentences")
        check(KDBoard.name(0.9, 0.1, 0.1) == "red" && KDBoard.name(0.1, 0.3, 0.9) == "blue" && KDBoard.name(0.95, 0.95, 0.95) == "white" && KDBoard.columns((0..<9).map { _ in KDIdea(file: "a") }, 4).map(\.count) == [3, 2, 2, 2], "ideas board, colours and columns")
        let edit = KDFilmEdit.read("vertical, cut the first 5 seconds, take out the pauses, captions, warmer, 1.5x, title Summer Sale")
        check(edit.shape == "9:16" && edit.cuts == [KDFilmEdit.Cut(from: 0, to: 5)] && edit.pauses && edit.captions && edit.look == "warm" && edit.speed == 1.5 && edit.title == "Summer Sale", "video by words: \(edit)")
        check(KDFilmEdit.read("cut from 0:10 to 0:20 and remove the last 3 seconds").kept(60) == [KDFilmEdit.Cut(from: 0, to: 10), KDFilmEdit.Cut(from: 20, to: 57)], "video cuts: \(KDFilmEdit.read("cut from 0:10 to 0:20 and remove the last 3 seconds").kept(60))")
        check(KDFilmEdit.asked("make this video vertical with captions") && KDFilmEdit.asked("Edit my video") && KDFilmEdit.asked("make this clip like another video") && !KDFilmEdit.asked("make a video about tea") && !KDFilmEdit.asked("mute this video"), "asks for a video edit")
        let hum = [Double](repeating: 0.2, count: 40) + [Double](repeating: 0.002, count: 30) + [Double](repeating: 0.2, count: 40)
        check(KDFilmWords.quiet(hum, step: 0.05).count == 1 && KDFilmWords.quiet([Double](repeating: 0.2, count: 99), step: 0.05).isEmpty, "pauses: \(KDFilmWords.quiet(hum, step: 0.05))")
        check(KDDailyPost.asked("make today's post") && KDDailyPost.asked("my daily post") && !KDDailyPost.asked("post this on LinkedIn") && KDPostPlan.read("HEADLINE: Warm hands\nLINE: Warmer hearts\nCAPTION: Winter is here. #cosy")?.line == "Warmer hearts" && KDPostPlan.read("Sure!") == nil, "post of the day")
        check(KDBestPhoto.same("Olivia", "Olivia Carter") && KDBestPhoto.same("Zoe", "Zo\u{00EB}") && !KDBestPhoto.same("Olivia Carter", "Olivia Brown") && !KDBestPhoto.same("Liv", "Olivia"), "the right person")
        for (words, name, why, from) in [("Certificate for Olivia Carter for finishing the design course from Clara", "Olivia Carter", "for finishing the design course", "Clara"), ("make a certificate for leo", "Leo", "", ""), ("Create a certificate of appreciation to Mia for her kindness", "Mia", "for her kindness", "")] {
            let made = KDAsk.card(words)
            check(made?.isCertificate == true && made?.name == name && made?.message == why && made?.from == from && KDCard.certificates.contains { $0.id == made?.drawn }, "certificate: " + words + " => " + (made?.name ?? "nil") + " | " + (made?.message ?? "") + " | " + (made?.from ?? ""))
        }
        check(KDAsk.card("open my certificates folder") == nil, "no certificate")
        check(KDCard.shown.count == KDCard.designs.count && KDCard.designs.allSatisfy { KDCard.tones[$0.id]?.count == 3 }, "card designs")
        // The buddy: skills from a sentence, memory, replies, the live report.
        let week = [2, 3, 4, 5, 6]
        for (words, kind, at, days, first) in [("Every weekday at 9 open Slack and Notion", "time", 540, week, "open-apps"), ("every day at 6 pm brief me", "time", 1080, [], "phrase"), ("10 minutes before a meeting tell me to get ready", "meeting", 540, week, "tell"), ("When a PDF lands in Downloads, tell me it is here", "file", 540, week, "tell"), ("when I open Slack tell me to answer Leo", "opens", 540, week, "tell"), ("every monday and thursday at 7:30 am remind me to call home", "time", 450, [2, 5], "tell"), ("every 45 minutes tell me to stand up", "every", 540, [], "tell")] as [(String, String, Int, [Int], String)] {
            let made = KDSkillMaker.read(words).routine
            check(made?.when.kind == kind && made?.when.at == at && made?.when.days == days && made?.steps.first?.tool == first, "skill: " + words + " => " + (made?.sentence ?? KDSkillMaker.read(words).problem))
            check(KDSkillMaker.heard(words) != nil, "heard as a skill: " + words)
        }
        for words in ["When is my next meeting?", "Open Slack", "What do I have every day?", "Tell me a joke"] { check(KDSkillMaker.heard(words) == nil, "not a skill: " + words) }
        check(KDMemory.heard("Remember that my sister is called Clara") == .keep("my sister is called Clara") && KDMemory.heard("what do you know about me?") == .show && KDMemory.heard("remember to call Leo") == nil && !KDMemory.fit("my password is tea"), "memory")
        check(BusinessReply.style(for: "\\reply friendly")?.label == "Friendly" && BusinessReply.style(for: "\\reply friendly say I come at six")?.guidance.contains("say i come at six") == true && BusinessReply.style(for: "\\reply")?.label == "Professional" && BusinessReply.style(for: "\\replying") == nil && BusinessReply.whole("\\reply friendly") && !BusinessReply.whole("\\reply tell"), "reply with a tone")
        check(KDReplyMaker.clean("Sure, here is a reply:\n\n\"See you at six!\"") == "See you at six!", "clean reply: " + KDReplyMaker.clean("Sure, here is a reply:\n\n\"See you at six!\""))
        check(KDWatch.private_("com.1password.1password", "") && KDWatch.private_("com.apple.Safari", "My Bank") && !KDWatch.private_("com.tinyspeck.slackmacgap", "general"), "never read")
        check(KDTalk.pause("open slack", 2) < 1.2 && KDTalk.pause("send this to Leo and", 5) > 2.5, "pause")
        for words in ["give me the live report of Ezyourlife", "Ezyourlife report", "what are the numbers for ezyourlife today", "Ezyourlife sales"] { check(KDBusiness.heard(words), "asks for the report: " + words) }
        check(!KDBusiness.heard("open ezyourlife") && !KDBusiness.heard("write a report about cats"), "no report")
        var n = KDBizNumbers(newToday: 3, newWeek: 20)
        KDBizReader.fold(&n, runs: [["tool_id": "invoice-maker", "status": "succeeded", "user_id": "a", "started_at": KDBizReader.stamp(now)], ["tool_id": "invoice-maker", "status": "failed", "user_id": "b", "started_at": "2020-01-01T00:00:00+00:00"]], credits: nil, packs: [["user_id": "a", "inr_amount": 100, "paid_at": KDBizReader.stamp(now)]], orders: [], day: Calendar.current.startOfDay(for: now), names: { $0 })
        check(n.runs == 1 && n.runsWeek == 2 && n.failedWeek == 1 && n.sales == 100 && n.credits == nil && n.top == ["invoice-maker"] && KDBizReader.total("0-24/318") == 318, "live report: \(n)")
        let covered = KDSecrets.shown("my key is zrv_live_" + String(repeating: "a1", count: 12) + " thanks")
        check(covered == "my key is Zerva key, hidden thanks" && KDSecrets.shown("a task-list for Leo") == "a task-list for Leo" && KDSecrets.shown("risk-" + String(repeating: "b", count: 40)).hasPrefix("risk-"), "covered key: " + covered)
        check(KDAssistant.send("send it") && KDAssistant.send("Yes") && KDAssistant.send("yes, send it") && !KDAssistant.send("send it to Leo tomorrow") && !KDAssistant.send("what") && KDAssistant.change("no, change it") && KDAssistant.change("wait"), "should I send this")
        check(KDAssistant.greets("open", last: now.timeIntervalSince1970 - 4000, now: now) && !KDAssistant.greets("open", last: now.timeIntervalSince1970 - 60, now: now) && !KDAssistant.greets("off", last: 0, now: now) && KDAssistant.greets("day", last: now.timeIntervalSince1970 - 90_000, now: now), "greeting")
        check(KDCircle.area([CGPoint(x: 100, y: 100), CGPoint(x: 300, y: 220)], in: CGSize(width: 1000, height: 800)) == CGRect(x: 94, y: 94, width: 212, height: 132) && KDCircle.area([], in: CGSize(width: 10, height: 10)) == nil && (KDCircle.area([CGPoint(x: 5, y: 5)], in: CGSize(width: 1000, height: 800))?.width ?? 0) > 100, "circle")
        check(KDEyes.split("You are reading a mail.\n> Reply to Leo\n> Add the date").1 == ["Reply to Leo", "Add the date"], "next steps")
        for (typed, wanted) in [("example.com", "https://example.com"), ("red shoes", "https://www.google.com/search?q=red%20shoes"), ("weather", "https://www.google.com/search?q=weather"), ("localhost:3000", "https://localhost:3000"), ("http://a.co/x", "http://a.co/x"), ("bbc.co.uk/news", "https://bbc.co.uk/news"), ("  ", "")] {
            check(KDAddress.target(typed) == wanted, "address " + typed + ": " + KDAddress.target(typed))
        }
        check(KDVoiceHere.sentences("Hi. Good morning, Clara. You have two meetings.").first == "Hi. Good morning, Clara." && KDVoiceHere.speakable("Sale \u{00B7} 50% \u{1F389} https://a.co/x") == "Sale , 50 percent a link", "speaking: " + KDVoiceHere.speakable("Sale \u{00B7} 50% \u{1F389} https://a.co/x"))
        return wrong.isEmpty ? "all \(does.count * 2 + leaves.count + 59) right" : "WRONG: " + wrong.joined(separator: " | ")
    }

    /// Voices of this Mac read sentences into files and KeyDo writes them down again. Nothing is played and no microphone is used.
    private static func hearing() async {
        guard #available(macOS 26.0, *) else { note("hearing  needs macOS 26"); return }
        let ids = ["en-IN", "en-US"]
        note("hearing  newest model: " + (await KDNewEar.prepare(ids)).rawValue)
        guard await KDVoiceOut.ready(8) else { note("hearing  macOS does not give its voices, not tested"); return }
        let voices = KDVoiceOut.voices.filter { $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice) }
        var chosen: [AVSpeechSynthesisVoice] = []
        for language in ["en-IN", "en-US", "en-GB", "en-AU"] { chosen += voices.filter { $0.language == language }.prefix(language == "en-IN" ? 2 : 1) }
        var right = 0, all = 0
        for voice in chosen {
            for (words, wanted) in [("Hello, I am Arinjay.", "Arinjay"), ("Make a poster for the winter sale and send it to Emma.", "winter sale"), ("What do I have tomorrow?", "tomorrow"), ("Send this to Arinjay on WhatsApp.", "Arinjay")] {
                let file = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("keydo-say.caf")
                try? FileManager.default.removeItem(at: file)
                guard await speak(words, voice, to: file) else { continue }
                guard let raw = await KDNewEar.read(file, ids: ids) else { note("hearing  " + voice.name + ": nothing came back"); continue }
                let text = KDEars.name("Arinjay", in: raw.trimmingCharacters(in: .whitespacesAndNewlines), known: KDEars.everyday)
                all += 1
                if text.localizedCaseInsensitiveContains(wanted) { right += 1 }
                note("hearing  " + voice.name + " (" + voice.language + "): " + raw.trimmingCharacters(in: .whitespacesAndNewlines) + (text == raw.trimmingCharacters(in: .whitespacesAndNewlines) ? "" : "  =>  " + text))
            }
        }
        note("hearing  \(right) of \(all) right")
        // KeyDo's own voice, from the download to the sound. Only in the first of the two runs, because it is large.
        guard !Butter.isDark else { return }
        let here = KDVoiceHere.shared, began = Date()
        here.fetch()
        while Date().timeIntervalSince(began) < 100 { if here.state == .ready { break }; if case .failed(let why) = here.state { note("own voice  FAILED: " + why); return }; await wait(0.5) }
        guard here.state == .ready else { note("own voice  not here after 100 s"); return }
        note(String(format: "own voice  downloaded in %.0f s", Date().timeIntervalSince(began)))
        for words in ["Good morning, Clara. This is your morning brief.", "You have two meetings today, the first at ten thirty. Should I make an ad for your shop?"] {
            let start = Date()
            guard let sound = await here.sound(words) else { note("own voice  said nothing"); continue }
            let made = Date().timeIntervalSince(start), long = Double(sound.count - 44) / 88200
            let file = URL(fileURLWithPath: folder ?? NSTemporaryDirectory()).appendingPathComponent("60-voice-\(words.count).wav")
            try? sound.write(to: file)
            note(String(format: "own voice  %.1f s of sound in %.1f s: ", long, made) + (await KDNewEar.read(file, ids: ids) ?? "not read"))
        }
    }
    private static func speak(_ words: String, _ voice: AVSpeechSynthesisVoice, to file: URL) async -> Bool {
        let said = AVSpeechUtterance(string: words), maker = AVSpeechSynthesizer()
        said.voice = voice
        final class Paper: @unchecked Sendable { var file: AVAudioFile?; var over = false }
        let paper = Paper()
        return await withCheckedContinuation { (next: CheckedContinuation<Bool, Never>) in
            maker.write(said) { buffer in
                guard let sound = buffer as? AVAudioPCMBuffer, !paper.over else { return }
                if sound.frameLength == 0 { paper.over = true; paper.file = nil; withExtendedLifetime(maker) {}; next.resume(returning: true); return }
                if paper.file == nil { paper.file = try? AVAudioFile(forWriting: file, settings: sound.format.settings, commonFormat: sound.format.commonFormat, interleaved: sound.format.isInterleaved) }
                try? paper.file?.write(from: sound)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) { if !paper.over { paper.over = true; paper.file = nil; next.resume(returning: false) } }
        }
    }

    private static func draw(_ card: KDCard, _ name: String, _ folder: String) async {
        let began = Date()
        guard let data = await KDCardMaker.shared.png(card) else { note(name + "  no picture"); return }
        note(String(format: "%@  drawn in %.2f s", name, Date().timeIntervalSince(began)))
        try? data.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    private static func wait(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
    private static var place = ""
    /// Every line is saved at once, so a run that is stopped still says how far it came.
    private static func note(_ line: String) {
        log.append(line)
        if !place.isEmpty { try? log.joined(separator: "\n").write(toFile: place + "/log.txt", atomically: true, encoding: .utf8) }
    }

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
