// EzMeAssistant.swift
// The part that speaks first. It looks at what is already on this Mac (today's meetings, mail that waits, birthdays, reminders), and asks: can I do this for you?
// At most four times a day by itself, one quiet line on the island. Everything it offers is started only by a yes, and nothing it writes goes out without Approve.
import SwiftUI
import AppKit
import Contacts

struct KDOffer {
    let id: String
    /// Said aloud and shown: "Emma wrote yesterday. Shall I write an answer?"
    let ask: String
    let button: String
    let run: @MainActor () -> Void
}

@MainActor final class KDAssistant: ObservableObject {
    static let shared = KDAssistant()
    static let key = "keydoOffersHelp"
    static var on: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
    private var clock: Timer?
    private var session = 0
    private(set) var talking = false

    func start() {
        guard clock == nil else { return }
        clock = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
    }

    // MARK: What could be taken over

    /// `quick` is for a look by itself: nothing is loaded and nothing is asked for.
    func offers(quick: Bool) async -> [KDOffer] {
        var list: [KDOffer] = []
        let day = KDDay.shared, now = Date()
        for meeting in day.meetings(on: 0) where !meeting.allDay && !meeting.people.isEmpty && meeting.end < now && now.timeIntervalSince(meeting.end) < 3600 {
            list.append(KDOffer(id: "after-" + meeting.id, ask: meeting.title + " is over. Shall I write the follow-up?", button: "Write it") {
                KDAideRunner.shared.run(.email(to: meeting.people[0], about: "a thank you and the next steps after our meeting \u{201C}" + meeting.title + "\u{201D} today, with an empty line where the next steps go", attach: false), into: nil)
            })
        }
        for name in Self.birthdays(now) {
            list.append(KDOffer(id: "birthday-" + name, ask: "It is " + name + "\u{2019}s birthday today. Shall I make a card?", button: "Make a card") {
                var card = KDCard()
                card.name = name
                KDMadeTray.shared.show(.card(card), app: nil)
            })
        }
        let web = quick ? await KDGmail.shared.feed() : await KDGmail.shared.inbox()
        let mails = web ?? []
        if let first = mails.first(where: { one in one.unread && KDMailSense.real([one.asBrief]).count == 1 }) {
            list.append(KDOffer(id: "mail-" + first.id, ask: first.sender + " wrote: " + String(first.subject.prefix(60)) + ". Shall I write an answer?", button: "Write it") { KDAideRunner.shared.answer(first) })
        } else if web == nil, let first = await Task.detached(priority: .utility, operation: { KDMailSense.waiting(MacMail.recent(days: 7).items, now: Date()).first }).value {
            list.append(KDOffer(id: "mail-" + first.id, ask: first.sender + " is waiting for a reply. Shall I write it?", button: "Write it") {
                KDAideRunner.shared.run(.email(to: first.address, about: "a short answer to their mail with the subject \u{201C}" + first.subject + "\u{201D}", attach: false), into: nil)
            })
        }
        if !quick, day.focus.isEmpty { list.append(KDOffer(id: "focus", ask: "You have not picked today\u{2019}s one thing. Shall I plan the day with you?", button: "Plan it") { KDAssistant.shared.talk() }) }
        return list
    }

    /// Only when contacts were already allowed.
    private static func birthdays(_ now: Date) -> [String] {
        guard CNContactStore.authorizationStatus(for: .contacts) == .authorized else { return [] }
        let today = Calendar.current.dateComponents([.day, .month], from: now)
        var found: [String] = []
        let ask = CNContactFetchRequest(keysToFetch: [CNContactGivenNameKey as CNKeyDescriptor, CNContactBirthdayKey as CNKeyDescriptor])
        try? CNContactStore().enumerateContacts(with: ask) { one, _ in
            if let birth = one.birthday, birth.day == today.day, birth.month == today.month, !one.givenName.isEmpty { found.append(one.givenName) }
        }
        return found
    }

    /// Nil when it may speak now, else why not. Kept apart so it can be checked.
    nonisolated static func quiet(hour: Int, idle: Double, count: Int, last: Double, now: Double) -> String? {
        if hour < 8 || hour >= 21 { return "too early or too late" }
        if idle > 60 { return "nobody is here" }
        if count >= 4 { return "enough for today" }
        return now - last < 5400 ? "asked a moment ago" : nil
    }

    private func look() {
        guard Self.on, PillLook.on, !talking, !KDTalk.shared.on else { return }
        let store = UserDefaults.standard, now = Date(), mark = KDDay.stamp(now)
        if store.string(forKey: "keydoOfferDay") != mark { store.set(mark, forKey: "keydoOfferDay"); store.set(0, forKey: "keydoOfferCount"); store.set([String](), forKey: "keydoOfferDone") }
        let idle = min(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .mouseMoved), CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown))
        guard Self.quiet(hour: Calendar.current.component(.hour, from: now), idle: idle, count: store.integer(forKey: "keydoOfferCount"), last: store.double(forKey: "keydoOfferLast"), now: now.timeIntervalSince1970) == nil else { return }
        Task { @MainActor in
            let done = store.stringArray(forKey: "keydoOfferDone") ?? []
            guard let next = await offers(quick: true).first(where: { !done.contains($0.id) }), !KDTalk.shared.on else { return }
            store.set(done + [next.id], forKey: "keydoOfferDone")
            store.set(store.integer(forKey: "keydoOfferCount") + 1, forKey: "keydoOfferCount")
            store.set(now.timeIntervalSince1970, forKey: "keydoOfferLast")
            PillCenter.shared.offer(next.ask, next.button, run: next.run)
        }
    }

    /// "What can you do for me today?": everything at once, each with its own yes.
    func help() {
        PillCenter.shared.say("Looking at your day")
        Task { @MainActor in
            let found = await offers(quick: false), tips = KDHabits.shared.tips().prefix(2)
            let lines = found.map { one in KDSheetLine(title: one.ask, action: (one.button, { KDSheet.shared.close(); one.run() })) } + tips.map { KDSheetLine(lead: "Tip", title: $0.title, line: $0.line) }
            KDSheet.shared.show("Can I do this for you?", text: lines.isEmpty ? "Nothing is waiting. Your day looks clear." : "From your calendar, mail and contacts. Nothing goes out before you approve it.", lines: Array(lines.prefix(7)),
                                buttons: [KDSheetButton(title: "Talk it through", main: true, run: { self.talk() })])
        }
    }

    // MARK: A conversation

    nonisolated static func yes(_ words: String) -> Bool { words.range(of: "^\\W*(?:yes|yeah|yep|yup|sure|ok|okay|please|do it|go ahead|go on|of course|absolutely|haan?|ha ji|ji|si|s\u{00ED}|oui|ja|claro)\\b", options: [.regularExpression, .caseInsensitive]) != nil }
    nonisolated static func no(_ words: String) -> Bool { words.range(of: "^\\W*(?:no|nope|nah|not now|later|skip|never mind|nahi|nein|non)\\b", options: [.regularExpression, .caseInsensitive]) != nil }
    nonisolated static func over(_ words: String) -> Bool { words.range(of: "^\\W*(?:stop|that(?:'s| is) (?:all|it)|bye|goodbye|enough|nothing(?: else)?|no thanks|no thank you|cancel|i(?:'m| am) done)(?: for (?:now|today)|,? thanks|,? thank you|,? please)?\\W*$", options: [.regularExpression, .caseInsensitive]) != nil }

    /// Says something, then listens for the answer. Empty when nothing was said.
    private func ask(_ words: String) async -> String {
        KDSheet.shared.show("KeyDo", text: words, buttons: [KDSheetButton(title: "Stop", run: { self.stop() })])
        await KDVoiceOut.shared.say(words)
        guard talking else { return "" }
        return await KDTalk.shared.listen()
    }
    func stop() { talking = false; session += 1; KDVoiceOut.shared.stop(); if KDTalk.shared.on { KDTalk.shared.cancel() } }

    /// The window was closed in the middle of a talk: the microphone goes off with it.
    func closed() { if talking { stop() } }

    func talk() {
        if talking { stop() }
        talking = true
        session += 1
        let mine = session
        Task { @MainActor in
            defer { if mine == self.session { self.talking = false } }
            let day = KDDay.shared, me = KDMe.name
            let meetings = day.meetings(on: 0).filter { !$0.allDay && $0.end > Date() }
            let opening = KDHello.opening(Date(), name: me) + ". " + (meetings.first.map { "Next is " + $0.title + " at " + KDFacts.clock($0.start) + ". " } ?? "")
            if day.focus.isEmpty {
                let said = await self.ask(opening + "What is the one thing you want done today?")
                guard mine == self.session else { return }
                if Self.over(said) { self.close("All right. I am here when you need me."); return }
                if said.isEmpty { self.close("I did not hear you. Say \u{201C}let\u{2019}s talk\u{201D} to try again."); return }
                if !Self.no(said) { day.setFocus(said) }
            }
            for offer in await self.offers(quick: false).prefix(3) where offer.id != "focus" {
                guard mine == self.session else { return }
                let said = await self.ask(offer.ask)
                guard mine == self.session else { return }
                if Self.over(said) { self.close("All right."); return }
                // The answer opens a window of its own, so the talk ends there.
                if Self.yes(said) { KDSheet.shared.close(); offer.run(); return }
            }
            var first = true
            for _ in 0..<8 {
                guard mine == self.session else { return }
                let said = await self.ask(first ? "What can I do for you?" : "Anything else?")
                first = false
                guard mine == self.session else { return }
                if said.isEmpty || Self.no(said) || Self.over(said) { self.close("Good. Have a good one" + (me.isEmpty ? "." : ", " + me + ".")); return }
                if let job = KDAide.read(said, strict: false, hasApp: { KDMacApps.match($0) != nil }) {
                    // A question is answered aloud and the talk goes on. Anything else opens its own window.
                    if case .ask(let words) = job {
                        let answer = (try? await KDWriter.write("Answer in at most three short spoken sentences, in the language of the question, with no lists. Say so when you are not sure.\nToday is " + KDFacts.answer("date") + ".\n\n" + words, maxTokens: 260, cheap: true)) ?? "I need an AI key for that. You can add one in Settings."
                        guard mine == self.session else { return }
                        KDSheet.shared.show("KeyDo", text: answer, buttons: [KDSheetButton(title: "Stop", run: { self.stop() })])
                        await KDVoiceOut.shared.say(answer)
                        continue
                    }
                    KDSheet.shared.close()
                    KDAideRunner.shared.run(job, into: nil)
                    return
                }
                if let made = KDMade.heard(said, tidy: KDUnderstand.tidy(said)) { KDSheet.shared.close(); KDMadeTray.shared.show(made, app: nil); return }
                if let card = KDAsk.card(said) { KDSheet.shared.close(); KDMadeTray.shared.show(.card(card), app: nil); return }
                KDNotes.add(said)
                KDSheet.shared.show("KeyDo", text: "I kept that as a note.")
                await KDVoiceOut.shared.say("I kept that as a note.")
            }
        }
    }
    private func close(_ words: String) {
        talking = false
        KDSheet.shared.show("KeyDo", text: words)
        let mine = session
        Task { @MainActor in
            await KDVoiceOut.shared.say(words)
            try? await Task.sleep(nanoseconds: 900_000_000)
            if mine == self.session, KDSheet.shared.text == words { KDSheet.shared.close() }
        }
    }
}
