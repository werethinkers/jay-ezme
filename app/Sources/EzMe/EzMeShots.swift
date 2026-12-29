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
            ("Make a picture of a red car", true, "make picture: red car"), ("draw a cat on a skateboard", false, "make picture: cat on a skateboard"), ("make a new shortcut", true, "make shortcut"),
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
            let got = KDUnderstand.decide(words, clips: clips, strict: strict).name
            if got != right { wrong.append("\(words) -> \(got), not \(right)") }
        }
        return wrong.isEmpty ? "all \(cases.count) right" : "WRONG: " + wrong.joined(separator: " | ")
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
