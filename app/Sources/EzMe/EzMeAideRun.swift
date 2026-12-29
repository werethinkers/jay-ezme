// EzMeAideRun.swift
// The assistant, doing. Work happens in the background; the island says what is going on, and one small window brings the result.
// Rules it always keeps: an e-mail and a post are only prepared, the person sends them. A WhatsApp message goes out only on the person's own command,
// a new person is confirmed once, and each send can be stopped for a few seconds.
import SwiftUI
import AppKit
import Contacts
import WebKit

@MainActor final class KDAideRunner {
    static let shared = KDAideRunner()
    /// The last thing KeyDo made: "send this to Emma".
    var last: Data?
    private let pill = PillCenter.shared
    private var sending: DispatchWorkItem?

    func run(_ job: KDAideJob, into app: NSRunningApplication?) {
        switch job {
        case .brief: brief()
        case .agenda(let day): agenda(day)
        case .next: nextMeeting()
        case .mail(let count): mail(count)
        case .followUps: followUps()
        case .whatsapp(let to, let text, let attach): whatsapp(to, text, attach)
        case .email(let to, let about, let attach): email(to, about, attach)
        case .post(let place, let text): post(place, text)
        case .image(let words): image(words, app)
        case .film(let words): film(words)
        case .app(let name): KDMacApps.open(name)
        case .fact(let kind): fact(kind)
        case .learn(let wrong, let right): KDNames.learn(wrong, right); pill.done("I will write " + right)
        case .note(let words): KDNotes.add(words); pill.done("Noted")
        case .notes: notes()
        case .tips: tips()
        case .ask(let words): ask(words, app)
        case .brand(let site): brand(site) { made in KDSheet.shared.show(made.name, text: "Saved. Posters and films for " + made.name + " now use its colours and logo." + (made.line.isEmpty ? "" : "\n\n" + made.line), buttons: [KDSheetButton(title: "Make a poster", main: true, run: { KDMadeTray.shared.show(.poster(KDPoster.read("make a poster for " + made.name)), app: app) })]) }
        case .brandPoster(let words): brand(KDBrandRead.host(words) ?? "") { _ in KDMadeTray.shared.show(.poster(KDPoster.read(words)), app: app) }
        }
    }

    // MARK: The day

    private func fact(_ kind: String) {
        let words = KDFacts.answer(kind)
        copy(words)
        pill.say(words + ", copied")
    }

    func brief() {
        Task { @MainActor in
            let day = KDDay.shared, may = await day.allow()
            let mail = await Task.detached(priority: .userInitiated) { MacMail.recent(days: 2) }.value
            let meetings = day.meetings(on: 0).filter { !$0.allDay }, unread = KDMailSense.real(mail.items).filter { $0.unread }
            var lines = meetings.map { row($0) }
            lines += unread.prefix(4).map { KDSheetLine(lead: "Mail", title: $0.subject.isEmpty ? "(no subject)" : $0.subject, line: $0.sender) }
            lines += KDTimers.shared.items.prefix(2).map { KDSheetLine(lead: KDFacts.clock($0.end), title: $0.title, line: "Reminder") }
            if let tip = KDHabits.shared.tips().first { lines.append(KDSheetLine(lead: "Tip", title: tip.title, line: tip.line)) }
            if !may { lines.append(KDSheetLine(lead: "Setup", title: "Let KeyDo see your calendar", line: "System Settings, Privacy, Calendars", action: ("Open", { KDDay.openSettings() }))) }
            if mail.needsAccess { lines.append(KDSheetLine(lead: "Setup", title: "Let KeyDo see your mail", line: "Add your account to Apple Mail, then allow Full Disk Access", action: ("Open", { FullDiskAccess.openSettings() }))) }
            let free = meetings.isEmpty ? (may ? "Nothing on the calendar today." : "") : "\(meetings.count) meeting" + (meetings.count == 1 ? "" : "s") + ", the first at " + KDFacts.clock(meetings[0].start) + "."
            let opening = [KDFacts.answer("date") + ".", free, unread.isEmpty ? "" : "\(unread.count) unread mail" + (unread.count == 1 ? "" : "s") + " that look important."].filter { !$0.isEmpty }.joined(separator: " ")
            let spoken = KDFacts.greeting(Date()) + ". " + opening + " " + meetings.prefix(5).map { KDFacts.clock($0.start) + ", " + $0.title + "." }.joined(separator: " ")
            KDSheet.shared.show(KDFacts.greeting(Date()), text: opening + (day.focus.isEmpty ? "" : "\nToday\u{2019}s one thing: " + day.focus), lines: lines, ask: day.focus.isEmpty ? "What is the one thing that must get done today?" : "", answered: { day.setFocus($0); PillCenter.shared.done("Set for today") },
                                buttons: [KDSheetButton(title: "Read it to me", main: true, stays: true, run: { KDSheet.shared.say(spoken) }), KDSheetButton(title: "Who to reply to", run: { self.followUps() })])
        }
    }

    private func row(_ meeting: KDMeeting) -> KDSheetLine {
        let who = meeting.people.prefix(3).joined(separator: ", ")
        return KDSheetLine(lead: meeting.allDay ? "All day" : KDFacts.clock(meeting.start), title: meeting.title, line: [meeting.link == nil ? String(meeting.place.prefix(60)) : "", who].filter { !$0.isEmpty }.joined(separator: " \u{00B7} "), action: meeting.link.map { link in ("Join", { NSWorkspace.shared.open(link) }) })
    }
    private func agenda(_ day: Int) {
        Task { @MainActor in
            guard await calendar() else { return }
            let found = KDDay.shared.meetings(on: day), title = ["Today", "Tomorrow", "The day after tomorrow"][min(2, max(0, day))]
            if found.isEmpty { pill.say(title + ": nothing on the calendar"); return }
            KDSheet.shared.show(title, lines: found.map { row($0) })
        }
    }
    private func nextMeeting() {
        Task { @MainActor in
            guard await calendar() else { return }
            guard let next = KDDay.shared.next else { pill.say("No meetings in the next seven days"); return }
            let when = Calendar.current.isDateInToday(next.start) ? "at " + KDFacts.clock(next.start) : next.start.formatted(.dateTime.weekday(.wide).hour().minute())
            if let link = next.link { pill.offer(next.title + ", " + when, "Join") { NSWorkspace.shared.open(link) } } else { pill.say(next.title + ", " + when) }
        }
    }
    private func calendar() async -> Bool {
        if await KDDay.shared.allow() { return true }
        pill.offer("KeyDo can\u{2019}t see your calendar", "Allow") { KDDay.openSettings() }
        return false
    }

    // MARK: Mail

    private func mail(_ count: Int) {
        pill.say("Reading your mail")
        Task { @MainActor in
            let found = await Task.detached(priority: .userInitiated) { MacMail.recent(days: 14) }.value
            guard !found.items.isEmpty else {
                if found.needsAccess { pill.offer("KeyDo needs to see Apple Mail", "Allow") { FullDiskAccess.openSettings() } } else { pill.say("No recent mail found") }
                return
            }
            let list = Array(found.items.sorted { $0.date > $1.date }.prefix(count))
            let lines = list.map { mail in KDSheetLine(lead: Calendar.current.isDateInToday(mail.date) ? KDFacts.clock(mail.date) : mail.date.formatted(.dateTime.day().month(.abbreviated)), title: mail.subject.isEmpty ? "(no subject)" : mail.subject, line: mail.sender + (mail.unread ? " \u{00B7} unread" : ""), action: ("Reply", { self.compose(to: [mail.address], subject: "Re: " + mail.subject, body: "", picture: nil) })) }
            let waiting = KDMailSense.real(list).filter { $0.unread }
            let text = "\(list.count) mails, \(list.filter { $0.unread }.count) unread. " + (waiting.isEmpty ? "None of them look like they are waiting for you." : "Worth a look: " + waiting.prefix(3).map { $0.sender }.joined(separator: ", ") + ".")
            let plain = list.map { "From \($0.sender), \($0.unread ? "unread" : "read"): \($0.subject)" }.joined(separator: "\n")
            KDSheet.shared.show("Your last mails", text: text, lines: lines, buttons: [
                KDSheetButton(title: "Sum it up with AI", main: true, run: { self.write("Your mail, summed up", "Here are the senders and subjects of my last mails. In at most six short lines tell me what needs me today and what can wait. Use only what is here. Do not guess what the mails say.\n\n" + plain) }),
                KDSheetButton(title: "Read it to me", stays: true, run: { KDSheet.shared.say(text) }),
            ])
        }
    }

    private func followUps() {
        Task { @MainActor in
            let found = await Task.detached(priority: .userInitiated) { MacMail.recent(days: 14) }.value
            if found.items.isEmpty, found.needsAccess { pill.offer("KeyDo needs to see Apple Mail", "Allow") { FullDiskAccess.openSettings() }; return }
            let list = KDMailSense.waiting(found.items, now: Date())
            guard !list.isEmpty else { pill.say("Nobody seems to be waiting for you"); return }
            KDSheet.shared.show("Worth a reply", text: "People who wrote, and mails you flagged or have not opened.", lines: list.prefix(8).map { mail in
                let days = max(0, Calendar.current.dateComponents([.day], from: mail.date, to: Date()).day ?? 0)
                return KDSheetLine(lead: days == 0 ? "Today" : "\(days) day" + (days == 1 ? "" : "s"), title: mail.sender, line: mail.subject, action: ("Follow up", { self.compose(to: [mail.address], subject: "Re: " + mail.subject, body: "Hi " + (mail.sender.split(separator: " ").first.map(String.init) ?? "") + ",\n\nThank you for your message about \u{201C}" + mail.subject + "\u{201D}. ", picture: nil) }))
            })
        }
    }

    private func email(_ to: String, _ about: String, _ attach: Bool) {
        Task { @MainActor in
            let people = await KDPeople.find(to)
            let address = to.contains("@") ? [to] : people.compactMap { $0.mails.first }.prefix(1).map { $0 }
            if attach || about.isEmpty {
                var picture: Data?
                if attach { picture = await thing() }
                compose(to: address, subject: "", body: "", picture: picture)
                return
            }
            pill.say("Writing it")
            let name = to.contains("@") ? "" : to
            let made = try? await KDWriter.write("Write a short, professional e-mail" + (name.isEmpty ? "" : " to " + name) + " about: " + about + "\nFirst line: Subject: ... Then an empty line, then the e-mail. Plain words. Do not invent facts, names or dates. Write in the language of the request.", maxTokens: 500, cheap: true)
            let (subject, body) = KDMailSense.split(made ?? "")
            compose(to: address, subject: subject.isEmpty ? about.prefix(1).uppercased() + about.dropFirst() : subject, body: made == nil ? about : body, picture: nil)
        }
    }
    /// Always a draft. The person reads it and presses Send.
    private func compose(to: [String], subject: String, body: String, picture: Data?) {
        guard let service = NSSharingService(named: .composeEmail) else { pill.say("No mail app is set up on this Mac"); return }
        service.recipients = to
        service.subject = subject
        var items: [Any] = [body as NSString]
        if let picture, let file = KDPeople.file(picture) { items.append(file as NSURL) }
        guard service.canPerform(withItems: items) else {
            var link = URLComponents(string: "mailto:" + (to.first ?? "").replacingOccurrences(of: " ", with: ""))
            link?.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
            if let url = link?.url { NSWorkspace.shared.open(url) }
            return
        }
        service.perform(withItems: items)
        pill.done("Draft ready")
    }

    // MARK: WhatsApp

    private func thing() async -> Data? {
        // What is open right now comes first: "send this poster to Emma".
        if KDMadeTray.shared.on, !KDMadeTray.shared.bill { return await KDMadeTray.shared.made() }
        if KDCardTray.shared.on { return await KDCardMaker.shared.png(KDCardTray.shared.card) }
        if let last { return last }
        let board = NSPasteboard.general
        if let png = board.data(forType: .png) { return png }
        guard let tiff = board.data(forType: .tiff), let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    private func whatsapp(_ to: String, _ text: String, _ attach: Bool) {
        Task { @MainActor in
            var held: Data?
            if attach { held = await thing() }
            let picture = held, copied = NSPasteboard.general.string(forType: .string) ?? ""
            let words = attach && picture == nil ? [copied, text].filter { !$0.isEmpty }.joined(separator: "\n") : text
            guard picture != nil || !words.isEmpty else { pill.say("There is nothing to send yet. Make or copy something first."); return }
            if let saved = WhatsAppBook.find(to), !saved.number.isEmpty { ready(saved.name.isEmpty ? to : saved.name, saved.number, words, picture); return }
            let people = await KDPeople.find(to).filter { !$0.numbers.isEmpty }
            guard !people.isEmpty else { pill.offer("I don\u{2019}t have a number for " + to, "Open Contacts") { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Contacts.app")) }; return }
            // The first time, the person is shown before anything goes out, and then remembered.
            let rows = people.prefix(3).flatMap { person in person.numbers.prefix(2).map { number in
                PillRow(id: person.name + number, title: "Send to " + person.name, text: number, key: "", symbol: "paperplane", run: {
                    var list = WhatsAppBook.load()
                    let digits = KDPeople.digits(number)
                    list.removeAll { WhatsAppBook.normal($0.code) == WhatsAppBook.normal(to) }
                    list.append(WAContact(code: WhatsAppBook.normal(to), name: person.name, number: digits))
                    WhatsAppBook.save(list)
                    self.ready(person.name, digits, words, picture)
                })
            } }
            pill.choose(Array(rows.prefix(4)), title: "Is this the right person?", stay: 20)
        }
    }

    /// Four seconds to stop it. Then it goes, in the background.
    private func ready(_ name: String, _ number: String, _ text: String, _ picture: Data?) {
        sending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.pill.say("Sending to " + name)
                switch await KDWhatsApp.shared.send(to: number, text: text, picture: picture) {
                case .sent: self.pill.done("Sent to " + name)
                case .needsLink: self.pill.offer("Link WhatsApp once with your phone", "Show the code") { KDWhatsApp.shared.showLink() }
                case .noChat: self.pill.say("That number is not on WhatsApp")
                case .changed:
                    // Never a second try by itself: it may have gone out. The person looks and decides.
                    if let picture { NSPasteboard.general.clearContents(); NSPasteboard.general.setData(picture, forType: .png) }
                    self.pill.offer("I can\u{2019}t tell if it was sent. Please check", "Open WhatsApp") { WhatsAppLauncher.open(contact: nil, number: number, message: "") }
                }
            }
        }
        sending = work
        pill.offer("Sending to " + name + (picture == nil ? ": " + String(text.prefix(40)) : ""), "Stop") { [weak self] in self?.sending?.cancel(); self?.sending = nil; PillCenter.shared.say("Not sent") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.4, execute: work)
    }

    // MARK: Posting

    private func post(_ place: String, _ text: String) {
        Task { @MainActor in
        let picture = await thing()
        if let picture { NSPasteboard.general.clearContents(); NSPasteboard.general.setData(picture, forType: .png) } else if !text.isEmpty { copy(text) }
        var link = URLComponents(string: ["x": "https://x.com/intent/post", "linkedin": "https://www.linkedin.com/feed/", "facebook": "https://www.facebook.com/", "threads": "https://www.threads.net/intent/post", "instagram": "https://www.instagram.com/"][place] ?? "https://www.instagram.com/")
        if !text.isEmpty { switch place { case "x", "threads": link?.queryItems = [URLQueryItem(name: "text", value: text)]; case "linkedin": link?.queryItems = [URLQueryItem(name: "shareActive", value: "true"), URLQueryItem(name: "text", value: text)]; default: break } }
        if let url = link?.url { NSWorkspace.shared.open(url) }
        pill.say(picture == nil ? "Ready. Check it and press Post" : "Picture copied. Press \u{2318}V, check it, then Post")
        }
    }

    // MARK: Making things

    private func image(_ words: String, _ app: NSRunningApplication?) {
        guard let key = KeyStore.load(account: "google"), !key.isEmpty else {
            if let other = KeyStore.load(account: "openai"), !other.isEmpty { picture(words, "OpenAI", other, ["gpt-image-1"], app); return }
            pill.offer("Pictures need a Google or OpenAI key", "Add a key") { KDMainWindow.show(); NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": "API configuration"]) }
            return
        }
        picture(words, "Google Gemini", key, ["gemini-nano-banana-2.1", "gemini-3.1-flash-image"], app)
    }
    private func picture(_ words: String, _ provider: String, _ key: String, _ models: [String], _ app: NSRunningApplication?) {
        pill.say("Making " + String(words.prefix(34)) + ". Keep working")
        Task { @MainActor in
            var problem = "The picture could not be made"
            for model in models {
                do {
                    let data = try await BuilderMediaGenerator.generateImage(provider: provider, key: key, modelID: model, prompt: words, referencePaths: [], aspectRatio: "1:1", resolution: "1K")
                    guard let image = NSImage(data: data) else { continue }
                    let png = image.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) } ?? data
                    last = png
                    copy(png)
                    KDSheet.shared.show(words.prefix(1).uppercased() + words.dropFirst(), image: image, buttons: [
                        KDSheetButton(title: "Paste it", main: true, run: { self.copy(png); if let app { KDKeys.paste(into: app) } else { PillCenter.shared.done("Copied") } }),
                        KDSheetButton(title: "Save", stays: true, run: { if let file = KDPeople.file(png, name: words, keep: true) { NSWorkspace.shared.activateFileViewerSelecting([file]) } }),
                        KDSheetButton(title: "Another", run: { self.image(words, app) }),
                    ])
                    return
                } catch { problem = error.localizedDescription; if !(problem.contains("not found") || problem.contains("404") || problem.contains("not supported")) { break } }
            }
            pill.say(String(problem.prefix(120)))
        }
    }

    private func film(_ words: String) {
        pill.say("Making your film. Keep working")
        Task { @MainActor in
            let brand = KDBrands.named(in: words), topic = brand.map { KDBrands.strip(words, $0.said) } ?? words
            let text = try? await KDWriter.write(KDFilmPlan.prompt(topic.isEmpty ? words : topic), maxTokens: 400, cheap: true)
            var plan = text.flatMap { KDFilmPlan.read($0, topic: words) } ?? KDFilmPlan.bare(topic.isEmpty ? words : topic)
            plan.palette = Int.random(in: 0..<3)
            if let brand = brand?.brand { plan.brand = brand.name; plan.ground = brand.ground; plan.main = brand.main }
            do {
                let file = try await KDFilmMaker.shared.make(plan) { done in if done > 0, done % 20 == 0 { PillCenter.shared.say("Film \(done)% ready") } }
                KDSheet.shared.show(plan.scenes[0].big, film: file, buttons: [
                    KDSheetButton(title: "Show the file", main: true, run: { NSWorkspace.shared.activateFileViewerSelecting([file]) }),
                    KDSheetButton(title: "Another", run: { self.film(words) }),
                    KDSheetButton(title: "Make it an ad in Zerva", run: { self.copy(words); if let url = URL(string: "https://zerva-ai.pages.dev") { NSWorkspace.shared.open(url) }; PillCenter.shared.say("Your words are copied") }),
                ])
            } catch { pill.say(error.localizedDescription) }
        }
    }

    private func brand(_ site: String, then: @escaping (KDBrand) -> Void) {
        pill.say("Reading " + site)
        Task { @MainActor in
            do { let made = try await KDBrandRead.read(site); KDBrands.save(made); then(made) } catch { pill.say("I could not read " + site + ". Is the address right?") }
        }
    }

    // MARK: Words

    private func ask(_ words: String, _ app: NSRunningApplication?) {
        write(words.prefix(1).uppercased() + words.dropFirst(), "Answer in plain words, short and direct, in the language of the question. Say so when you are not sure or when the answer may have changed.\nToday is " + KDFacts.answer("date") + ".\n\n" + words)
    }
    private func write(_ title: String, _ prompt: String) {
        pill.say("Thinking")
        Task { @MainActor in
            do {
                let text = try await KDWriter.write(prompt, maxTokens: 900).replacingOccurrences(of: "**", with: "")
                KDSheet.shared.show(String(title.prefix(80)), text: text, buttons: [KDSheetButton(title: "Copy", main: true, run: { self.copy(text); PillCenter.shared.done("Copied") }), KDSheetButton(title: "Read it to me", stays: true, run: { KDSheet.shared.say(text) })])
            } catch { pill.say(String(error.localizedDescription.prefix(120))) }
        }
    }
    private func notes() {
        let all = KDNotes.all
        guard !all.isEmpty else { pill.say("No notes yet. Say: note, and the words"); return }
        KDSheet.shared.show("Notes", lines: all.prefix(30).map { note in KDSheetLine(lead: note.day.formatted(.dateTime.day().month(.abbreviated)), title: note.words, action: ("Done", { KDNotes.remove(note); self.notes() })) })
    }
    private func tips() {
        let found = KDHabits.shared.tips(), time = KDHabits.shared.today()
        KDSheet.shared.show("Your day on this Mac", text: time.isEmpty ? "KeyDo has just started counting. Ask again later today." : "Counted on this Mac only: which app was in front and for how long. Nothing you type is read.", lines: time.prefix(5).map { KDSheetLine(lead: KDHabits.show($0.seconds), title: $0.name) } + found.map { KDSheetLine(lead: "Tip", title: $0.title, line: $0.line) })
    }

    private func copy(_ words: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(words, forType: .string) }
    private func copy(_ png: Data) { NSPasteboard.general.clearContents(); NSPasteboard.general.setData(png, forType: .png) }
}

// MARK: - Mail, read with plain rules

enum KDMailSense {
    private static let machines = ["noreply", "no-reply", "donotreply", "do-not-reply", "newsletter", "notification", "marketing", "mailer", "updates@", "news@", "info@", "hello@", "support@", "alerts@", "team@", "offers"]
    static func real(_ list: [BriefMail]) -> [BriefMail] { list.filter { mail in let from = (mail.address + " " + mail.sender).lowercased(); return !machines.contains { from.contains($0) } } }
    static func waiting(_ list: [BriefMail], now: Date) -> [BriefMail] {
        var seen = Set<String>()
        return real(list).filter { ($0.unread || $0.flagged) && now.timeIntervalSince($0.date) > 4 * 3600 }.sorted { $0.flagged != $1.flagged ? $0.flagged : $0.date > $1.date }.filter { seen.insert($0.address.lowercased()).inserted }
    }
    static func split(_ text: String) -> (String, String) {
        let lines = text.components(separatedBy: "\n")
        guard let at = lines.firstIndex(where: { $0.lowercased().hasPrefix("subject:") }) else { return ("", text) }
        return (lines[at].dropFirst(8).trimmingCharacters(in: .whitespaces), lines.dropFirst(at + 1).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

// MARK: - People, notes, apps, habits

struct KDPerson { var name: String; var numbers: [String]; var mails: [String] }

enum KDPeople {
    /// The Mac's own contacts. macOS asks once.
    static func find(_ name: String) async -> [KDPerson] {
        let store = CNContactStore()
        if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined { _ = try? await store.requestAccess(for: .contacts) }
        return await Task.detached(priority: .userInitiated) { () -> [KDPerson] in
            let keys = [CNContactFormatter.descriptorForRequiredKeys(for: .fullName), CNContactNicknameKey as CNKeyDescriptor, CNContactPhoneNumbersKey as CNKeyDescriptor, CNContactEmailAddressesKey as CNKeyDescriptor]
            var found: [(KDPerson, Double)] = []
            let wanted = name.lowercased(), family: [String: [String]] = ["papa": ["dad", "father", "daddy"], "dad": ["papa", "father", "daddy"], "mom": ["mummy", "mum", "mother", "mama"], "mum": ["mom", "mummy", "mother", "mama"]]
            let words = [wanted] + (family[wanted] ?? [])
            try? store.enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { contact, _ in
                let full = CNContactFormatter.string(from: contact, style: .fullName) ?? "", names = [full, contact.nickname].filter { !$0.isEmpty }.map { $0.lowercased() }
                var best = 0.0
                for word in words { for name in names { if name == word { best = max(best, word == wanted ? 1 : 0.95) } else if name.split(separator: " ").contains(where: { String($0) == word }) { best = max(best, 0.9) } else { best = max(best, KDMatch.close(word, name) * 0.9) } } }
                if best >= 0.78 { found.append((KDPerson(name: full.isEmpty ? contact.nickname : full, numbers: contact.phoneNumbers.map { $0.value.stringValue }, mails: contact.emailAddresses.map { $0.value as String }), best)) }
            }
            return found.sorted { $0.1 > $1.1 }.map { $0.0 }
        }.value
    }
    /// Digits with a country code. A number saved without one gets the code of this Mac's own region.
    static func digits(_ raw: String, region: String = Locale.current.region?.identifier ?? "US") -> String {
        let bare = raw.filter { $0.isNumber }
        if raw.trimmingCharacters(in: .whitespaces).hasPrefix("+") { return bare }
        if bare.hasPrefix("00") { return String(bare.dropFirst(2)) }
        let codes = ["US": "1", "CA": "1", "IN": "91", "GB": "44", "AE": "971", "AU": "61", "SG": "65", "DE": "49", "FR": "33", "ES": "34", "IT": "39", "NL": "31", "BR": "55", "MX": "52", "SA": "966", "ID": "62", "MY": "60", "PH": "63", "ZA": "27", "NG": "234", "PK": "92", "BD": "880", "IE": "353", "NZ": "64", "PT": "351", "SE": "46", "CH": "41", "JP": "81", "KR": "82", "TR": "90"]
        guard let code = codes[region], bare.count <= 11 else { return bare }
        if bare.count == 11, code == "1", bare.hasPrefix("1") { return bare }
        return code + (region == "IT" ? bare : String(bare.drop(while: { $0 == "0" })))
    }
    static func file(_ png: Data, name: String = "KeyDo", keep: Bool = false) -> URL? {
        let folder = keep ? (FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory) : FileManager.default.temporaryDirectory
        let clean = name.components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted).joined().prefix(40).trimmingCharacters(in: .whitespaces)
        let file = folder.appendingPathComponent((clean.isEmpty ? "KeyDo" : clean) + " " + UUID().uuidString.prefix(4) + ".png")
        return (try? png.write(to: file)) == nil ? nil : file
    }
}

struct KDNote: Codable, Equatable { var words: String; var day: Date }
enum KDNotes {
    static let key = "keydoQuickNotes"
    static var all: [KDNote] { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([KDNote].self, from: $0) } ?? [] }
    static func add(_ words: String) { save([KDNote(words: words.prefix(1).uppercased() + words.dropFirst(), day: Date())] + all) }
    static func remove(_ note: KDNote) { save(all.filter { $0 != note }) }
    private static func save(_ list: [KDNote]) { if let data = try? JSONEncoder().encode(Array(list.prefix(300))) { UserDefaults.standard.set(data, forKey: key) } }
}

/// The apps on this Mac by name, so "open Claude" opens Claude and nothing else.
enum KDMacApps {
    static let found: [String: URL] = {
        var list: [String: URL] = [:]
        let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
        for folder in [home, "/System/Applications/Utilities", "/System/Applications", "/Applications/Utilities", "/Applications"] {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] where name.hasSuffix(".app") { list[String(name.dropLast(4)).lowercased()] = URL(fileURLWithPath: folder + "/" + name) }
        }
        return list
    }()
    static func match(_ said: String) -> URL? {
        let name = said.lowercased().trimmingCharacters(in: .whitespaces)
        if let exact = found[name] { return exact }
        let other = ["chrome": "google chrome", "word": "microsoft word", "excel": "microsoft excel", "powerpoint": "microsoft powerpoint", "teams": "microsoft teams", "zoom": "zoom.us", "code": "visual studio code", "vs code": "visual studio code", "cloud": "claude", "clawed": "claude", "clod": "claude"]
        if let known = other[name], let app = found[known] { return app }
        guard name.count > 3 else { return nil }
        let near = found.map { ($0.value, KDMatch.close(name.replacingOccurrences(of: " ", with: ""), $0.key.replacingOccurrences(of: " ", with: ""))) }.max { $0.1 < $1.1 }
        return near.flatMap { $0.1 >= 0.86 ? $0.0 : nil }
    }
    @MainActor static func open(_ said: String) {
        guard let app = match(said) else { PillCenter.shared.say("I can\u{2019}t find " + said + " on this Mac"); return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        PillCenter.shared.done(app.deletingPathExtension().lastPathComponent)
    }
}

/// Which app was in front and for how long, today. Only names and seconds, only on this Mac.
@MainActor final class KDHabits {
    static let shared = KDHabits()
    private var name = "", since = Date(), watching = false
    private var seconds: [String: Double] = [:]
    private var switches = 0
    private var day = KDDay.stamp(Date())

    func start() {
        guard !watching else { return }
        watching = true
        if let kept = UserDefaults.standard.dictionary(forKey: "keydoHabits"), kept["day"] as? String == day { seconds = kept["apps"] as? [String: Double] ?? [:]; switches = kept["switches"] as? Int ?? 0 }
        name = NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let next = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.localizedName ?? ""
            MainActor.assumeIsolated { self?.change(next) }
        }
        center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.change("") } }
    }
    private func change(_ next: String) {
        let now = Date(), stamp = KDDay.stamp(now)
        if stamp != day { day = stamp; seconds = [:]; switches = 0 }
        // Half an hour without a change is most likely somebody who left.
        if !name.isEmpty { seconds[name, default: 0] += min(1800, now.timeIntervalSince(since)) }
        if next != name { switches += 1 }
        name = next
        since = now
        UserDefaults.standard.set(["day": day, "apps": seconds, "switches": switches], forKey: "keydoHabits")
    }
    func today() -> [(name: String, seconds: Double)] { if watching { change(name) }; return seconds.map { (name: $0.key, seconds: $0.value) }.filter { $0.seconds > 60 }.sorted { $0.seconds > $1.seconds } }
    static func show(_ seconds: Double) -> String { let minutes = Int(seconds / 60); return minutes >= 60 ? "\(minutes / 60) h \(minutes % 60)" : "\(minutes) min" }

    func tips() -> [(title: String, line: String)] {
        var list: [(title: String, line: String)] = []
        var count: [String: Int] = [:]
        for entry in KeyDoClipboard.shared.entries.prefix(300) { let text = entry.text.trimmingCharacters(in: .whitespacesAndNewlines); if text.count > 12, text.count < 600 { count[text, default: 0] += 1 } }
        if let most = count.max(by: { $0.value < $1.value }), most.value >= 3 { list.append((title: "You copied the same text \(most.value) times", line: "Make it a shortcut: \u{201C}" + most.key.prefix(50) + "\u{201D}")) }
        let used = today()
        if let chat = used.first(where: { ["whatsapp", "slack", "messages", "telegram", "mail", "discord"].contains($0.name.lowercased()) }), chat.seconds > 2700 { list.append((title: KDHabits.show(chat.seconds) + " in " + chat.name + " today", line: "Copy a message and type \\reply-professional. KeyDo writes the answer.")) }
        if switches > 150 { list.append((title: "You changed apps \(switches) times today", line: "Say \u{201C}tell Emma on WhatsApp that\u{2026}\u{201D} without leaving your work.")) }
        return list
    }
}
