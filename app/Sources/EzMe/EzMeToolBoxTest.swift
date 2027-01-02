// EzMeToolBoxTest.swift
// The part of the page test that tries the tool library on a real Mac: every example, every icon, every settings page, every web address,
// and the picture, PDF, video and file tools on small samples in a folder of their own. Nothing of the person is read or changed.
import SwiftUI
import AppKit
import AVFoundation
import PDFKit

@MainActor enum KDBoxTest {
    static func run(_ folder: String, open: @escaping (KDToolTarget) -> Void, note: @escaping (String) -> Void, save: @escaping (NSView?, String) -> Void, wait: @escaping (Double) async -> Void) async {
        let began = Date()
        guard let check = KDToolBox.check() else { note("tools  the library did NOT load: " + KDToolBox.problem); return }
        note("tools  \(check.tools) in the library, \(check.done) examples, " + (check.wrong.isEmpty ? "all right" : "WRONG: " + check.wrong.joined(separator: " | ")) + String(format: ", %.1f s", Date().timeIntervalSince(began)))
        let lost = Set((KDToolBox.all.map { $0.symbol } + []).filter { NSImage(systemSymbolName: $0, accessibilityDescription: nil) == nil })
        note("tool icons " + (lost.isEmpty ? "all there" : "MISSING: " + lost.sorted().joined(separator: ", ")))
        speed(note)
        let typed = [("loan 5000 7 3", "loan"), ("resize picture 800", "pic-smaller"), ("translate french", "translate"), ("I will be there in 20 minutes", "")].filter { (KDToolBox.typed($0.0)?.id ?? "") != $0.1 }
        note("typed " + (typed.isEmpty ? "all right" : "WRONG: " + typed.map { $0.0 }.joined(separator: ", ")))
        note("routines " + routines())
        note("windows " + windows())
        // Copied words never go to a website by themselves, selected ones do, and a copied link fits a box for links.
        if let ask = KDToolBox.tool("chatgpt"), let find = KDToolBox.tool("google"), let share = KDToolBox.tool("share-facebook") {
            let copied = KDBoxInput(text: "old secret"), chosen = KDBoxInput(text: "green tea", selected: true), link = KDBoxInput(text: "https://example.com/a")
            let fine = KDBoxDo.fill(ask, [:], copied).isEmpty && KDBoxDo.fill(find, [:], copied).isEmpty && KDBoxDo.fill(ask, [:], chosen)["text"] == "green tea" && KDBoxDo.fill(find, [:], chosen)["text"] == "green tea" && KDBoxDo.fill(share, [:], link)["link"] == "https://example.com/a"
            note("copied words " + (fine ? "stay here, all right" : "WRONG"))
        }
        // The signs of the twenty apps, fetched once like on a new Mac.
        let sites = KDToolShelf.place(KDToolShelf.apps, KDToolBox.all).compactMap { $0.site }
        sites.forEach { SiteIconStore.shared.ensure($0) }
        for _ in 0..<40 { if sites.allSatisfy({ SiteIconCache.lookup($0) != nil }) { break }; await wait(0.5) }
        var signs: [String] = []
        for site in sites {
            let name = SiteIconCache.host(site) ?? site, wide = SiteIconCache.lookup(site)?.size.width ?? 0
            signs.append(wide > 0 ? "\(name) \(Int(wide))" : "\(name) MISSING")
        }
        note("app signs " + signs.joined(separator: ", "))
        await looks(open, save, wait)
        // Once is enough for the slow ones.
        guard !Butter.isDark else { return }
        await words(note)
        note("file tools " + (await files(folder)))
        note("web " + (await web()))
        let money = await KDBoxMac.run(["do": "currency", "amount": 100, "from": "USD", "to": "EUR"], app: nil)
        note("currency " + (money.text?.replacingOccurrences(of: "\n", with: ", ") ?? "FAILED: " + (money.problem ?? "")))
    }

    private static func speed(_ note: (String) -> Void) {
        let began = Date()
        for word in ["p", "pd", "pdf", "left", "translate", "make smaller", "zzz"] { _ = KDToolBox.find(word) }
        let one = Date().timeIntervalSince(began) / 7
        let next = Date()
        for words in ["tip on 84", "make this shorter", "I will be late today", "search youtube for green tea"] { _ = KDToolBox.hear(words, strict: true) }
        note(String(format: "tool search %.1f ms, sentence %.1f ms", one * 1000, Date().timeIntervalSince(next) / 4 * 1000))
    }

    // MARK: Pictures of the pages

    private static func looks(_ open: (KDToolTarget) -> Void, _ save: (NSView?, String) -> Void, _ wait: (Double) async -> Void) async {
        guard let window = NSApp.windows.first(where: { !($0 is NSPanel) && $0.contentView != nil && $0.frame.width > 500 }) else { return }
        let library = KDLibrary.shared, panel = KDBoxPanel.shared
        open(.page(KDLibrary.page)); await wait(1.2)
        save(window.contentView, "60-library")
        library.chosen = "translate"; await wait(1.2)
        save(window.attachedSheet?.contentView, "62-library-change")
        library.chosen = nil; await wait(0.9)
        library.making = KDBoxOwn(name: "Clean and post", kind: "chain", steps: [KDBoxStep(tool: "tidy"), KDBoxStep(tool: "spelling"), KDBoxStep(tool: "case")]); await wait(1.2)
        save(window.attachedSheet?.contentView, "63-library-own")
        library.making = nil; await wait(0.8)
        open(.page(KDLibrary.routines)); await wait(1.0)
        save(window.contentView, "64-routines")
        KDRoutines.shared.editing = KDRoutine(name: "Photos to JPG", on: true, when: KDWhen(kind: "file", ends: "heic"), steps: [KDBoxStep(tool: "pic-convert"), KDBoxStep(tool: "tell", values: ["text": "The photo is ready"])]); await wait(0.9)
        save(window.contentView, "65-routine-edit")
        KDRoutines.shared.editing = nil
        for (name, words, id, values, text) in [
            ("70-panel-empty", "", "", [:], "Hi Leo, thank you for the new price list."), ("71-panel-find", "picture", "", [:], ""), ("72-panel-sum", "", "loan", ["amount": "5000"], ""),
            ("73-panel-text", "", "count", [:], "Hi Leo, thank you for the new price list. It looks clear. Could you confirm by Friday?"), ("74-panel-files", "", "pic-smaller", [:], ""), ("75-panel-ai", "", "translate", [:], "Hi Leo, thank you for the new price list."), ("76-panel-choices", "", "currency", [:], ""),
        ] as [(String, String, String, [String: String], String)] {
            panel.preview(words, tool: id, values: values, text: text); await wait(0.6)
            save(panel.view, name)
        }
        panel.preview("", text: "Words from this morning", blind: true); await wait(0.6)
        save(panel.view, "77-panel-permission")
        panel.close()
    }

    // MARK: Sums that need no Mac

    private static func routines() -> String {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        func at(_ day: Int, _ hour: Int, _ minute: Int) -> Date { calendar.date(from: DateComponents(year: 2027, month: 1, day: day, hour: hour, minute: minute)) ?? Date() }
        var wrong: [String] = []
        func want(_ name: String, _ got: Bool, _ right: Bool) { if got != right { wrong.append(name) } }
        let nine = KDWhen(kind: "time", at: 540)
        // 1 January 2027 is a Friday, the 2nd a Saturday.
        want("on time", KDRoutine.due(nine, at(1, 9, 0), last: nil, calendar: calendar), true)
        want("too early", KDRoutine.due(nine, at(1, 8, 59), last: nil, calendar: calendar), false)
        want("late but near", KDRoutine.due(nine, at(1, 9, 10), last: nil, calendar: calendar), true)
        want("much too late", KDRoutine.due(nine, at(1, 9, 30), last: nil, calendar: calendar), false)
        want("only once", KDRoutine.due(nine, at(1, 9, 5), last: at(1, 9, 0), calendar: calendar), false)
        want("again next day", KDRoutine.due(nine, at(4, 9, 0), last: at(1, 9, 0), calendar: calendar), true)
        want("not on Saturday", KDRoutine.due(nine, at(2, 9, 0), last: nil, calendar: calendar), false)
        let often = KDWhen(kind: "every", at: 540, days: [], every: 45, until: 1080)
        want("every, first", KDRoutine.due(often, at(1, 9, 0), last: nil, calendar: calendar), true)
        want("every, too soon", KDRoutine.due(often, at(1, 9, 30), last: at(1, 9, 0), calendar: calendar), false)
        want("every, again", KDRoutine.due(often, at(1, 9, 45), last: at(1, 9, 0), calendar: calendar), true)
        want("every, evening", KDRoutine.due(often, at(1, 19, 0), last: at(1, 9, 0), calendar: calendar), false)
        want("month", KDRoutine.due(KDWhen(kind: "month", at: 600, date: 1), at(1, 10, 0), last: nil, calendar: calendar), true)
        want("month, other day", KDRoutine.due(KDWhen(kind: "month", at: 600, date: 1), at(2, 10, 0), last: nil, calendar: calendar), false)
        want("meeting, near", KDRoutine.near(at(1, 10, 0), 10, at(1, 9, 50), last: nil), true)
        want("meeting, not yet", KDRoutine.near(at(1, 10, 0), 10, at(1, 9, 49), last: nil), false)
        want("meeting, once", KDRoutine.near(at(1, 10, 0), 10, at(1, 9, 51), last: at(1, 9, 50)), false)
        want("meeting, the next one", KDRoutine.near(at(1, 10, 5), 10, at(1, 9, 55), last: at(1, 9, 50)), true)
        want("meeting, over", KDRoutine.near(at(1, 10, 0), 10, at(1, 10, 5), last: nil), false)
        want("days in a row", KDRoutine.dayNames([1, 2, 3, 4, 5]) == "Sunday to Thursday" && KDRoutine.dayNames([2, 3, 4]) == "Monday to Wednesday" && KDRoutine.dayNames([2, 4, 6]) == "On Mondays, Wednesdays and Fridays", true)
        if KDToolShelf.place(KDToolShelf.apps, KDToolBox.all).count != 20 { wrong.append("the twenty apps are not in the library") }
        for one in KDRoutines.ideas { for step in one.steps where KDToolBox.tool(step.tool) == nil { wrong.append(one.name + ": no tool " + step.tool) }; if one.sentence.contains("nothing yet") { wrong.append(one.name + " is empty") } }
        let count = KDRoutines.ideas.count
        return wrong.isEmpty ? "\(count) ready ones, times all right" : "WRONG: " + wrong.joined(separator: " | ")
    }

    private static func windows() -> String {
        let room = CGRect(x: 0, y: 25, width: 1440, height: 875), now = CGRect(x: 100, y: 100, width: 800, height: 600)
        var wrong: [String] = []
        for place in ["left", "right", "top", "bottom", "top-left", "top-right", "bottom-left", "bottom-right", "left-third", "middle-third", "right-third", "left-two-thirds", "right-two-thirds", "full", "almost", "reading", "bigger", "smaller", "centre"] {
            let box = KDWindows.target(place, now, room)
            if !room.insetBy(dx: -1, dy: -1).contains(box) || box.width < 200 { wrong.append(place + " \(box)") }
        }
        if KDWindows.target("right", now, room) != CGRect(x: 720, y: 25, width: 720, height: 875) { wrong.append("right half") }
        return wrong.isEmpty ? "all 19 places right" : "WRONG: " + wrong.joined(separator: " | ")
    }

    /// Spelling and translation, with what is on this Mac.
    private static func words(_ note: (String) -> Void) async {
        var wrong: [String] = [], slow = 0.0
        for (given, wanted) in [("I recieve teh mail tomorow and i will anwser it.", "I receive the mail tomorrow and I will answer it."), ("This is fine.", "This is fine."), ("Please send it to Arinjay and Zoya at keydo.app", "Please send it to Arinjay and Zoya at keydo.app"), ("The the shop opens at 9.", "The shop opens at 9."),
            ("Je vous envoie le fichier demain matin.", "Je vous envoie le fichier demain matin."), ("kya kar rahe ho bhai aaj kal milte hain", "kya kar rahe ho bhai aaj kal milte hain"), ("bhai yeh wala poster kal tak bhej dena please", "bhai yeh wala poster kal tak bhej dena please"), ("\u{0928}\u{092E}\u{0938}\u{094D}\u{0924}\u{0947} \u{0926}\u{0941}\u{0928}\u{093F}\u{092F}\u{093E}", "\u{0928}\u{092E}\u{0938}\u{094D}\u{0924}\u{0947} \u{0926}\u{0941}\u{0928}\u{093F}\u{092F}\u{093E}")] {
            note("spelling of: " + given)
            let began = Date(), got = KDWords.fix(given).0
            slow = max(slow, Date().timeIntervalSince(began))
            if got != wanted { wrong.append(given + " => " + got) }
        }
        note((wrong.isEmpty ? "spelling all right" : "spelling WRONG: " + wrong.joined(separator: " | ")) + String(format: ", the slowest in %.2f s", slow))
        var tongues: [String] = []
        for (name, code) in KDWords.codes.sorted(by: { $0.key < $1.key }) where code != "en" { if let made = await KDWords.here("Good morning, the meeting is at three.", code) { tongues.append(name + ": " + made) } }
        note("translation on this Mac: " + (tongues.isEmpty ? "no languages yet, KeyDo asks to fetch one" : tongues.joined(separator: " | ")))
    }

    private static func web() async -> String {
        let all = KDToolBox.addresses()
        var gone: [String] = [], unsure = 0
        await withTaskGroup(of: (String, Int).self) { group in
            var next = all.makeIterator()
            func add() { if let one = next.next(), one.count == 2 { group.addTask { (one[0] + " " + one[1], await again(one[1])) } } }
            for _ in 0..<12 { add() }
            for await (name, code) in group { if code == 404 || code == 410 || code == 0 { gone.append(name + " (\(code))") } else if !(200..<400).contains(code) { unsure += 1 }; add() }
        }
        return "\(all.count) addresses, \(all.count - gone.count - unsure) open, \(unsure) want a real browser" + (gone.isEmpty ? "" : ", GONE: " + gone.joined(separator: " | "))
    }
    /// A slow answer gets a second chance, and a dictionary is asked for a word it knows.
    nonisolated private static func again(_ address: String) async -> Int {
        let first = await ask(address)
        guard first == 0 || first == 404 else { return first }
        return await ask(address.replacingOccurrences(of: "green%20tea", with: "happy"))
    }
    private nonisolated static func ask(_ address: String) async -> Int {
        guard let url = URL(string: address) else { return 0 }
        var request = URLRequest(url: url, timeoutInterval: 14)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        return ((try? await URLSession.shared.data(for: request))?.1 as? HTTPURLResponse)?.statusCode ?? 0
    }

    // MARK: Files

    private static func files(_ out: String) async -> String {
        let manager = FileManager.default, base = URL(fileURLWithPath: out).appendingPathComponent("tool-files")
        try? manager.removeItem(at: base); try? manager.createDirectory(at: base, withIntermediateDirectories: true)
        func fresh(_ name: String) -> URL { let place = base.appendingPathComponent(name); try? manager.createDirectory(at: place, withIntermediateDirectories: true); return place }
        let samples = fresh("samples")
        var wrong: [String] = [], done = 0, tried = Set<String>()
        // Two pictures, one with words and a code on it.
        func picture(_ name: String, _ width: Int, _ height: Int, _ colour: CGColor, _ words: String) -> URL {
            let url = samples.appendingPathComponent(name)
            if let image = KDBoxFiles.draw(width, height, { context, box in
                context.setFillColor(colour); context.fill(box); context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fillEllipse(in: box.insetBy(dx: box.width * 0.3, dy: box.height * 0.36))
                let before = NSGraphicsContext.current; NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
                NSAttributedString(string: words, attributes: [.font: NSFont.boldSystemFont(ofSize: 90), .foregroundColor: NSColor.black]).draw(at: CGPoint(x: 60, y: 60)); NSGraphicsContext.current = before
            }) { try? KDBoxFiles.write(image, url) }
            return url
        }
        let one = picture("Sun.png", 1600, 1000, CGColor(srgbRed: 0.99, green: 0.47, blue: 0.3, alpha: 1), "Summer sale"), two = picture("Sea.jpg", 1200, 1200, CGColor(srgbRed: 0.1, green: 0.33, blue: 0.82, alpha: 1), "Blue sea")
        let coded = samples.appendingPathComponent("Code.png"); try? KDBoxMac.drawn("https://example.com/tea", bar: false)?.write(to: coded)
        let note = samples.appendingPathComponent("Note.txt"); try? "One two three.\nFour five.".write(to: note, atomically: true, encoding: .utf8)

        func job(_ name: String, _ values: [String: String], _ files: [URL], _ right: (KDBoxDo.Made) -> Bool) async -> KDBoxDo.Made {
            // Only what is on the shelf counts.
            guard let tool = KDToolBox.tool(name) else { return KDBoxDo.Made() }
            done += 1; tried.insert(name)
            let made = await KDBoxDo.work(tool, values, files: files, app: nil)
            if let problem = made.problem { wrong.append(name + ": " + problem) } else if !right(made) { wrong.append(name + " gave " + (made.text?.replacingOccurrences(of: "\n", with: " / ").prefix(120).description ?? made.files.map(\.lastPathComponent).joined(separator: ", "))) }
            return made
        }
        func size(_ made: KDBoxDo.Made) -> CGSize { made.files.first.flatMap { KDBoxFiles.picture($0) }.map { CGSize(width: $0.width, height: $0.height) } ?? .zero }
        func pages(_ made: KDBoxDo.Made) -> Int { made.files.first.flatMap { PDFDocument(url: $0) }?.pageCount ?? 0 }
        func inside(_ made: KDBoxDo.Made) -> Int { made.files.first.flatMap { try? manager.contentsOfDirectory(atPath: $0.path).count } ?? 0 }

        for (type, end) in [("JPG", "jpg"), ("PNG", "png"), ("HEIC", "heic"), ("TIFF", "tiff")] { _ = await job("pic-convert", ["type": type], [one]) { size($0) == CGSize(width: 1600, height: 1000) && $0.files[0].pathExtension == end } }
        // A drawing with a clear figure on it, for cutting out.
        var cut = false
        for name in ["KeyDoArt-welcome", "KeyDoArt-home", "KeyDoArt-search", "KeyDoArt-create"] where !cut {
            guard let art = Bundle.main.url(forResource: name, withExtension: "png") else { continue }
            let copy = samples.appendingPathComponent(name + ".png")
            try? manager.copyItem(at: art, to: copy)
            let made = await KDBoxDo.work(KDToolBox.tool("pic-cut-out")!, [:], files: [copy], app: nil)
            cut = !made.files.isEmpty && size(made).width > 0
        }
        done += 1; tried.insert("pic-cut-out")
        if !cut { wrong.append("pic-cut-out found nothing on four drawings") }
        _ = await job("pic-smaller", ["size": "800"], [one, two]) { $0.files.count == 2 && size($0) == CGSize(width: 800, height: 800) }
        _ = await job("pic-light", [:], [one]) { !$0.files.isEmpty && $0.note.contains("is now") }
        _ = await job("pic-crop", ["shape": "9:16 story"], [one]) { let s = size($0); return abs(s.width / s.height - 9.0 / 16) < 0.01 }
        _ = await job("pic-fit", [:], [one]) { size($0) == CGSize(width: 1600, height: 1600) }
        _ = await job("pic-turn", [:], [one]) { size($0) == CGSize(width: 1000, height: 1600) }
        for name in ["pic-mirror", "pic-grey", "pic-better", "pic-blur", "pic-round", "pic-no-place"] { _ = await job(name, [:], [one]) { size($0) == CGSize(width: 1600, height: 1000) } }
        if let plain = CIImage(contentsOf: one), KDAutoLook.gentle(plain).extent != plain.extent { wrong.append("the gentle correction changed the size") }
        _ = await job("pic-mark", ["words": "Clara"], [one]) { size($0).width == 1600 }
        _ = await job("pic-info", [:], [one]) { $0.text?.contains("1600 \u{00D7} 1000") == true }
        _ = await job("pic-text", [:], [one]) { $0.text?.lowercased().contains("summer") == true }
        _ = await job("pic-code", [:], [coded]) { $0.text == "https://example.com/tea" }
        _ = await job("pic-colours", [:], [one]) { $0.text?.hasPrefix("#F") == true }
        _ = await job("pic-join", [:], [one, two]) { size($0).width > 2000 }
        _ = await job("pic-sheet", [:], [one, two]) { size($0).width > 800 }
        _ = await job("pic-icons", [:], [two]) { inside($0) == 13 }
        let paper = await job("pic-pdf", [:], [one, two]) { pages($0) == 2 }
        if let file = paper.files.first {
            let more = await job("pdf-join", [:], [file, file]) { pages($0) == 4 }
            _ = await job("pdf-pages", ["pages": "2-3"], more.files) { pages($0) == 2 }
            _ = await job("pdf-drop", ["pages": "1"], more.files) { pages($0) == 3 }
            _ = await job("pdf-split", [:], more.files) { inside($0) == 4 }
            for name in ["pdf-turn", "pdf-back", "pdf-numbers", "pdf-mark"] { _ = await job(name, [:], [file]) { pages($0) == 2 } }
            _ = await job("pdf-words", [:], [file]) { $0.text?.lowercased().contains("summer") == true }
            _ = await job("pdf-pictures", [:], [file]) { inside($0) == 2 }
            _ = await job("pdf-info", [:], [file]) { $0.text?.contains("2 pages") == true }
            let locked = await job("pdf-lock", ["password": "green-tea"], [file]) { $0.files.first.flatMap { PDFDocument(url: $0) }?.isLocked == true }
            _ = await job("pdf-open", ["password": "green-tea"], locked.files) { $0.files.first.flatMap { PDFDocument(url: $0) }?.isLocked == false && pages($0) == 2 }
            // Two flat pictures may already be as small as they get, and then it has to say so.
            let small = await KDBoxDo.work(KDToolBox.tool("pdf-small")!, [:], files: [file], app: nil); done += 1; tried.insert("pdf-small")
            if small.files.isEmpty && small.problem?.contains("already") != true { wrong.append("pdf-small: " + (small.problem ?? "nothing")) }
        }
        let word = await job("file-kind", ["type": "Word (docx)"], [note]) { $0.files.first?.pathExtension == "docx" }
        _ = await job("file-words", [:], [note] + word.files) { $0.text?.contains("5 words  Note.txt") == true && $0.text?.contains("10 words together") == true }
        let zip = await job("zip", [:], [one, note]) { $0.files.first?.pathExtension == "zip" }
        _ = await job("unzip", [:], zip.files) { inside($0) == 2 }
        _ = await job("size", [:], [samples]) { $0.text?.contains("files)") == true }
        _ = await job("file-code", [:], [note]) { ($0.text?.split(separator: " ").first?.count ?? 0) == 64 }
        _ = await job("names", [:], [samples]) { $0.text?.contains("Note.txt") == true }
        _ = await job("folder-tree", [:], [samples]) { $0.text?.contains("Sun.png") == true }
        _ = await job("biggest", [:], [samples]) { !($0.text ?? "").isEmpty }
        _ = await job("oldest", [:], [samples]) { $0.text?.contains("Everything was opened") == true }
        let same = samples.appendingPathComponent("Note copy.txt"); try? manager.copyItem(at: note, to: same)
        _ = await job("doubles", [:], [samples]) { $0.text?.contains("Note copy.txt") == true }
        _ = await job("join-text", [:], [note, same]) { $0.files.count == 1 }
        // Names and places, and all of it back again.
        let play = fresh("play")
        func fill() -> [URL] { for file in (try? manager.contentsOfDirectory(at: play, includingPropertiesForKeys: nil)) ?? [] { try? manager.removeItem(at: file) }; return ["b.txt", "a.txt", "c.pdf"].map { name in let url = play.appendingPathComponent(name); try? "x".write(to: url, atomically: true, encoding: .utf8); return url } }
        func names() -> [String] { ((try? manager.contentsOfDirectory(atPath: play.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted() }
        _ = await job("rename", ["name": "Trip"], fill()) { _ in names() == ["Trip 01.txt", "Trip 02.txt", "Trip 03.pdf"] }
        _ = await job("undo-files", [:], []) { _ in names() == ["a.txt", "b.txt", "c.pdf"] }
        _ = await job("rename-words", ["find": "a", "to": "z"], fill()) { _ in names().contains("z.txt") }
        _ = await job("rename-date", [:], fill()) { _ in names().allSatisfy { $0.hasPrefix("20") } }
        _ = fill()
        _ = await job("sort-folder", [:], [play]) { _ in names() == ["Documents", "PDFs"] }
        _ = await job("undo-files", [:], []) { _ in names() == ["a.txt", "b.txt", "c.pdf"] }
        _ = fill()
        _ = await job("sort-month", [:], [play]) { _ in names().count == 1 && names()[0].hasPrefix("20") }
        _ = await job("undo-files", [:], []) { _ in names() == ["a.txt", "b.txt", "c.pdf"] }
        _ = await job("paths", [:], [note]) { $0.text?.contains(note.lastPathComponent) == true }
        for (name, values) in [("new-text", ["text": "Hello", "name": "KeyDo test"]), ("new-folder", ["name": "KeyDo test"])] {
            let made = await job(name, values, []) { _ in true }
            // Taken away again. The test has a home folder of its own, so nothing of the person is near.
            for file in made.files where file.path.contains("KeyDo test") { try? manager.removeItem(at: file) }
        }
        // A small film with sound.
        if let film = await film(samples) {
            _ = await job("film-info", [:], [film]) { $0.text?.contains("320 \u{00D7} 240") == true }
            for name in ["film-mp4", "film-mute", "film-frame", "film-gif", "film-small", "film-fast"] { _ = await job(name, name == "film-frame" ? ["at": "0:01"] : [:], [film]) { !$0.files.isEmpty && $0.files.allSatisfy { ((try? manager.attributesOfItem(atPath: $0.path)[.size] as? Int) ?? 0) ?? 0 > 200 } } }
            _ = await job("film-cut", ["from": "0:00", "to": "0:01"], [film]) { $0.files.count == 1 }
            _ = await job("film-join", [:], [film, film]) { $0.files.count == 1 }
            _ = await job("film-words", ["words": "vertical, twice as fast, warmer, small zooms, title Hello there"], [film]) { $0.files.count == 1 }
            let tall = samples.appendingPathComponent("Tall.mp4"), again = samples.appendingPathComponent("Like.mp4")
            do {
                try await KDFilmWords.make(film, KDFilmEdit.read("vertical, title Hello there, black and white"), to: tall) { _ in }
                let track = try await AVURLAsset(url: tall).loadTracks(withMediaType: .video).first, size = try await track?.load(.naturalSize) ?? .zero
                if size != CGSize(width: 1080, height: 1920) { wrong.append("video by words is \(size)") }
                try await KDFilmWords.make(film, KDFilmEdit(), example: tall, to: again) { _ in }
                let other = try await AVURLAsset(url: again).loadTracks(withMediaType: .video).first, like = try await other?.load(.naturalSize) ?? .zero
                if like != size { wrong.append("like another video is \(like)") }
                // The picture itself has to be there, not only the right size.
                let before = await colour(film), grey = await colour(tall), plain = samples.appendingPathComponent("Plain.mp4"), warm = samples.appendingPathComponent("Warm.mp4")
                try await KDFilmWords.make(film, KDFilmEdit.read("square"), to: plain) { _ in }
                try await KDFilmWords.make(film, KDFilmEdit.read("warmer"), to: warm) { _ in }
                let same = await colour(plain), warmer = await colour(warm)
                print("video colours  before \(before), square \(same), warmer \(warmer), grey \(grey)")
                if before.count < 3 || same.count < 3 || Swift.zip(before, same).contains(where: { abs($0 - $1) > 14 }) { wrong.append("a reshaped video changed colour from \(before) to \(same), warmer \(warmer), grey \(grey)") }
                if grey.count < 3 || abs(grey[0] - grey[2]) > 8 || grey[1] < 70 || grey[1] > 170 { wrong.append("the black and white video is \(grey)") }
                if warmer.count < 3 || before.count < 3 || warmer[0] < before[0] + 3 || warmer[2] > before[2] { wrong.append("the warmer video is \(warmer)") }
                // One picture of it, to look at.
                if let folder = ProcessInfo.processInfo.environment["EZME_SHOTS"] {
                    let maker = AVAssetImageGenerator(asset: AVURLAsset(url: tall)); maker.maximumSize = CGSize(width: 540, height: 960)
                    let frame = try await maker.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)).image
                    try NSBitmapImageRep(cgImage: frame).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder).appendingPathComponent("90-video-words.png"))
                }
            } catch { wrong.append("video by words: " + error.localizedDescription) }
        } else { wrong.append("no sample film") }
        let spoken = await job("say-file", ["text": "Good morning"], []) { $0.files.first?.pathExtension == "m4a" }
        // The same film with a voice on it, and then only the voice.
        if let sound = spoken.files.first, let voiced = await voiced(samples.appendingPathComponent("Film.mov"), sound, samples) { _ = await job("film-sound", [:], [voiced]) { $0.files.count == 1 }; _ = await job("film-words", ["words": "take out the pauses, captions, square"], [voiced]) { $0.files.count == 1 } } else { wrong.append("no film with sound") }
        if !spoken.files.isEmpty { for type in ["WAV", "AIFF"] { _ = await job("sound-type", ["type": type], spoken.files) { $0.files.first?.pathExtension == type.lowercased() } }; for file in spoken.files { try? manager.removeItem(at: file) } }
        let left = KDBoxStore.shared.tools.filter { $0.kind == "file" && !tried.contains($0.id) }.map(\.id)
        if !left.isEmpty { wrong.append("not tried: " + left.joined(separator: ", ")) }
        return "\(done) tried, " + (wrong.isEmpty ? "all right" : "WRONG: " + wrong.joined(separator: " | "))
    }

    private static func voiced(_ film: URL, _ sound: URL, _ folder: URL) async -> URL? {
        let mix = AVMutableComposition(), out = folder.appendingPathComponent("Voiced.mov")
        for (url, type) in [(film, AVMediaType.video), (sound, AVMediaType.audio)] {
            let asset = AVURLAsset(url: url)
            guard let track = try? await asset.loadTracks(withMediaType: type).first, let length = try? await asset.load(.duration), let room = mix.addMutableTrack(withMediaType: type, preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
            do { try room.insertTimeRange(CMTimeRange(start: .zero, duration: length), of: track, at: .zero) } catch { return nil }
        }
        guard let export = AVAssetExportSession(asset: mix, presetName: AVAssetExportPresetHighestQuality) else { return nil }
        export.outputURL = out; export.outputFileType = .mov
        await export.export()
        return export.status == .completed ? out : nil
    }

    /// Two seconds of moving colour, written frame by frame.
    /// The middle colour of the lower part of a film, half a second in.
    private static func colour(_ film: URL) async -> [Int] {
        let maker = AVAssetImageGenerator(asset: AVURLAsset(url: film))
        maker.requestedTimeToleranceBefore = .zero; maker.requestedTimeToleranceAfter = .zero
        guard let frame = try? await maker.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)).image,
              let part = frame.cropping(to: CGRect(x: frame.width / 4, y: frame.height * 2 / 3, width: frame.width / 2, height: frame.height / 4)) else { return [] }
        var bytes = [UInt8](repeating: 0, count: 4)
        guard let page = CGContext(data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
        page.interpolationQuality = .medium
        page.draw(part, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return bytes.prefix(3).map(Int.init)
    }

    private static func film(_ folder: URL) async -> URL? {
        let url = folder.appendingPathComponent("Film.mov")
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mov) else { return nil }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 240,
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]])
        let room = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 320, kCVPixelBufferHeightKey as String: 240])
        writer.add(input)
        guard writer.startWriting() else { return nil }
        writer.startSession(atSourceTime: .zero)
        for index in 0..<60 {
            for _ in 0..<200 where !input.isReadyForMoreMediaData { try? await Task.sleep(nanoseconds: 5_000_000) }
            var made: CVPixelBuffer?
            guard let pool = room.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess, let frame = made else { return nil }
            CVPixelBufferLockBaseAddress(frame, [])
            if let base = CVPixelBufferGetBaseAddress(frame)?.assumingMemoryBound(to: UInt8.self) {
                // Orange that gets lighter: a picture that can be measured after a change.
                let row = CVPixelBufferGetBytesPerRow(frame), more = UInt8(index)
                for y in 0..<240 { for x in 0..<320 { let at = y * row + x * 4; base[at] = 40 + more; base[at + 1] = 90 + more; base[at + 2] = 180 + more; base[at + 3] = 255 } }
            }
            CVPixelBufferUnlockBaseAddress(frame, [])
            room.append(frame, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: 30))
        }
        input.markAsFinished()
        await writer.finishWriting()
        return writer.status == .completed ? url : nil
    }
}
