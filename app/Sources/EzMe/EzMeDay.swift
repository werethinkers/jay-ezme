// EzMeDay.swift
// The day: meetings from the Mac's own calendar (Google, Outlook and iCloud accounts added to the Mac are in it), a nudge ten and five minutes before,
// and the morning brief. Everything is read on this Mac and nothing is sent anywhere.
import SwiftUI
import AppKit
import EventKit

struct KDMeeting: Identifiable, Equatable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var allDay: Bool
    var place: String
    var link: URL?
    var people: [String]

    /// The video call hidden in an invitation: its address, its place or its notes.
    static func link(in texts: [String?]) -> URL? {
        let known = "https?://[^\\s<>\"')\\]]*(?:zoom\\.us/|zoom\\.com/|meet\\.google\\.com/|teams\\.microsoft\\.com/|teams\\.live\\.com/|webex\\.com/|whereby\\.com/|gotomeet|facetime\\.apple\\.com/|chime\\.aws/|around\\.co/|meet\\.jit\\.si/)[^\\s<>\"')\\]]*"
        for text in texts.compactMap({ $0 }) { if let hit = text.range(of: known, options: [.regularExpression, .caseInsensitive]) { return URL(string: String(text[hit])) } }
        return nil
    }
}

@MainActor final class KDDay: ObservableObject {
    static let shared = KDDay()
    static let nudgeKey = "keydoMeetingNudge", briefKey = "keydoMorningBrief"
    static var nudges: Bool { UserDefaults.standard.object(forKey: nudgeKey) as? Bool ?? true }
    static var briefs: Bool { UserDefaults.standard.object(forKey: briefKey) as? Bool ?? true }

    @Published private(set) var today: [KDMeeting] = []
    @Published var focus = UserDefaults.standard.string(forKey: "keydoFocus") ?? ""
    private let store = EKEventStore()
    private var clock: Timer?
    private var told = Set<String>()

    var allowed: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    /// Asks only when somebody wants to see their meetings.
    func allow() async -> Bool {
        if allowed { return true }
        let status = EKEventStore.authorizationStatus(for: .event)
        if status == .denied || status == .restricted || status == .writeOnly { return false }
        let yes = (try? await store.requestFullAccessToEvents()) ?? false
        if yes { refresh() }
        return yes
    }
    static func openSettings() { if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") { NSWorkspace.shared.open(url) } }

    func meetings(on day: Int) -> [KDMeeting] {
        guard allowed else { return [] }
        let calendar = Calendar.current
        guard let from = calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: Date())), let to = calendar.date(byAdding: .day, value: 1, to: from) else { return [] }
        return find(from, to)
    }
    private func find(_ from: Date, _ to: Date) -> [KDMeeting] {
        store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: nil)).filter { event in
            event.status != .canceled && !(event.attendees ?? []).contains { $0.isCurrentUser && $0.participantStatus == .declined }
        }.map { event in
            KDMeeting(id: (event.eventIdentifier ?? event.title ?? "") + String(Int(event.startDate.timeIntervalSince1970)), title: (event.title ?? "").isEmpty ? "Meeting" : event.title, start: event.startDate, end: event.endDate, allDay: event.isAllDay,
                      place: event.location ?? "", link: KDMeeting.link(in: [event.url?.absoluteString, event.location, event.notes]), people: (event.attendees ?? []).filter { !$0.isCurrentUser }.compactMap { $0.name })
        }.sorted { $0.start < $1.start }
    }
    var next: KDMeeting? { guard allowed else { return nil }; return find(Date(), Date().addingTimeInterval(7 * 86400)).first { !$0.allDay && $0.end > Date() } }

    func refresh() { let now = meetings(on: 0); if now != today { today = now } }

    func start() {
        guard clock == nil else { return }
        refresh()
        clock = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in MainActor.assumeIsolated { self?.morning() } }
    }

    /// What to say about a meeting now, if anything: ten minutes before, and again with the link at five. Late starts of the Mac are covered.
    nonisolated static func nudge(_ start: Date, now: Date) -> Int? {
        let left = start.timeIntervalSince(now)
        if left > 300, left <= 600 { return 10 }
        if left > -60, left <= 300 { return 5 }
        return nil
    }

    private func tick() {
        if Calendar.current.component(.second, from: Date()) < 21 { refresh() }
        morning()
        guard Self.nudges, !KDTalk.shared.on else { return }
        for meeting in today where !meeting.allDay {
            guard let mark = Self.nudge(meeting.start, now: Date()) else { continue }
            let id = meeting.id + "-\(mark)"
            guard told.insert(id).inserted else { continue }
            let minutes = max(0, Int((meeting.start.timeIntervalSince(Date()) / 60).rounded(.up)))
            let when = minutes == 0 ? "now" : "in \(minutes) min"
            if mark == 5, let link = meeting.link { offer(meeting, link, when) } else { PillCenter.shared.say(meeting.title + " " + when) }
        }
    }

    private func offer(_ meeting: KDMeeting, _ link: URL, _ when: String) {
        var rows = [PillRow(id: "join", title: "Join " + meeting.title, text: "Starts " + when, key: "", symbol: "video", run: { NSWorkspace.shared.open(link) })]
        for app in Self.browsers().prefix(3) { rows.append(PillRow(id: app.path, title: "Join in " + app.deletingPathExtension().lastPathComponent, text: "", key: "", symbol: "globe", run: { Self.open(link, with: app) })) }
        PillCenter.shared.choose(rows, title: "Your meeting starts " + when, stay: 40)
    }
    static func browsers() -> [URL] {
        guard let test = URL(string: "https://example.com") else { return [] }
        return ["com.google.Chrome", "com.apple.Safari", "company.thebrowser.Browser", "com.microsoft.edgemac", "org.mozilla.firefox", "com.brave.Browser"].compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.filter { NSWorkspace.shared.urlsForApplications(toOpen: test).contains($0) }
    }
    static func open(_ link: URL, with app: URL) { NSWorkspace.shared.open([link], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) }

    /// Once a day, the first time this Mac is used between five and noon. One quiet line on the island; the brief opens only when it is pressed.
    private func morning() {
        guard Self.briefs, !KDTalk.shared.on, PillLook.on else { return }
        let now = Date(), hour = Calendar.current.component(.hour, from: now), mark = Self.stamp(now), store = UserDefaults.standard
        guard hour >= 5, hour < 12, store.string(forKey: "keydoBriefDay") != mark else { return }
        // Not while the Mac sits there alone.
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .mouseMoved)
        guard idle < 60 else { return }
        store.set(mark, forKey: "keydoBriefDay")
        setFocus("")
        let count = today.filter { !$0.allDay }.count
        PillCenter.shared.offer(KDHello.opening(now, name: KDMe.name) + (count == 0 ? "" : ". \(count) meeting" + (count == 1 ? "" : "s") + " today"), "Your brief") { KDAideRunner.shared.brief() }
    }
    static func stamp(_ date: Date) -> String { let form = DateFormatter(); form.locale = Locale(identifier: "en_US_POSIX"); form.dateFormat = "yyyy-MM-dd"; return form.string(from: date) }

    func setFocus(_ words: String) { focus = words; UserDefaults.standard.set(words, forKey: "keydoFocus") }
}

enum KDFacts {
    static func greeting(_ now: Date) -> String {
        let hour = Calendar.current.component(.hour, from: now)
        return hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening"
    }
    static func answer(_ kind: String, now: Date = Date()) -> String {
        switch kind {
        case "day": return now.formatted(.dateTime.weekday(.wide))
        case "time": return now.formatted(date: .omitted, time: .shortened)
        case "tomorrow": return (Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now).formatted(date: .complete, time: .omitted)
        default: return now.formatted(date: .complete, time: .omitted)
        }
    }
    static func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
}
