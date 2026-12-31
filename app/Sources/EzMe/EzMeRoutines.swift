// EzMeRoutines.swift
// Tools that run by themselves. A routine is one sentence: "When a file lands in Downloads, make pictures JPG."
// Everything is off until the person turns it on. A routine never sends, buys or deletes anything: tools that cannot be taken back
// ask every time, here too. What ran, and what went wrong, is written under each routine.
import SwiftUI
import AppKit
import IOKit.ps

struct KDWhen: Codable, Equatable {
    /// time, month, every, meeting, opens, quits, file, wake, charger, unplugged, battery, screen, disk or start
    var kind = "time"
    /// Minutes after midnight.
    var at = 540
    /// 1 is Sunday, as in the Mac's calendar. Empty means every day.
    var days: [Int] = [2, 3, 4, 5, 6]
    var every = 45
    var until = 1080
    var app = ""
    var folder = ""
    /// Only these file endings; empty means all.
    var ends = ""
    /// Per cent for the battery, minutes for a meeting.
    var level = 20
    var date = 1
}

struct KDRoutine: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name = ""
    var on = false
    var when = KDWhen()
    var steps: [KDBoxStep] = []
    var last: Date?
    var note = ""

    @MainActor var sentence: String {
        let does = steps.compactMap { step in KDToolBox.tool(step.tool).map { Self.doing(step, $0) } }
        return KDRoutine.words(when) + ", " + (does.isEmpty ? "do nothing yet" : does.count < 3 ? does.joined(separator: " and ") : does.dropLast().joined(separator: ", ") + " and " + (does.last ?? "")) + "."
    }

    /// One step in words, as somebody would say it.
    @MainActor static func doing(_ step: KDBoxStep, _ tool: KDBoxTool) -> String {
        let value = { (id: String) in step.values[id] ?? "" }, name = KDBoxStore.shared.name(tool)
        if name == tool.name {
            switch tool.id {
            case "tell": return "tell me \u{201C}" + value("text") + "\u{201D}"
            case "phrase":
                let known = ["brief me": "give me my brief", "my meetings tomorrow": "show tomorrow\u{2019}s meetings", "my follow ups": "show who still waits for an answer"]
                return known[value("text").lowercased()] ?? "do \u{201C}" + value("text") + "\u{201D}"
            case "open-apps":
                let names = value("names").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                return names.isEmpty ? "open my apps" : "open " + (names.count < 2 ? names.joined() : names.dropLast().joined(separator: ", ") + " and " + (names.last ?? ""))
            case "loudness" where !value("to").isEmpty: return "set the sound to " + value("to")
            case "dark" where !value("to").isEmpty: return "switch to the " + value("to").lowercased() + " look"
            default: if let words = Self.said[tool.id] { return words }
            }
        }
        // A name such as "PDF to pictures" keeps its capitals.
        let second = name.dropFirst().first
        return second?.isUppercase == true ? name : name.prefix(1).lowercased() + name.dropFirst()
    }
    private static let said = ["day-plan": "start a plan for the day", "my-day": "show what I did today", "week-review": "start a look back at the week", "weekly-update": "start the weekly report", "meeting-notes": "start the notes",
        "to-jpg": "make it a JPG", "to-png": "make it a PNG", "to-heic": "make it a HEIC", "unzip": "unpack it", "zip": "zip it", "rename-date": "put the date in front of its name", "sort-folder": "tidy the folder by kind", "sort-month": "tidy the folder by month",
        "biggest": "show the biggest files", "storage": "show the free space", "mic-on": "turn the microphone on", "mic-off": "turn the microphone off", "mute": "turn the sound off", "unmute": "turn the sound on", "bring-place": "put my windows in their places",
        "darker": "make the screen darker", "brighter": "make the screen brighter", "hide-others": "hide the other apps", "music-stop": "stop the music", "play": "play or pause the music", "wifi-off": "turn Wi-Fi off", "wifi-on": "turn Wi-Fi on",
        "pdf-words": "take the words out", "pic-smaller": "make it smaller", "pic-light": "make the file lighter", "fix": "fix the spelling", "translate": "translate it"]

    static func clock(_ minutes: Int) -> String { String(format: "%d:%02d", minutes / 60 % 24, minutes % 60) }
    static func dayNames(_ days: [Int]) -> String {
        let all = ["Sundays", "Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays"], set = Set(days)
        if set.isEmpty || set.count == 7 { return "Every day" }
        if set == [2, 3, 4, 5, 6] { return "On workdays" }
        if set == [1, 7] { return "On weekends" }
        // Days in a row are said from the first to the last.
        let firsts = set.filter { !set.contains(($0 + 5) % 7 + 1) }
        if set.count > 2, firsts.count == 1, let first = firsts.first { return String(all[first - 1].dropLast()) + " to " + String(all[(first + set.count - 2) % 7].dropLast()) }
        let names = days.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }.map { all[($0 - 1) % 7] }
        return "On " + (names.count < 2 ? names.joined() : names.dropLast().joined(separator: ", ") + " and " + (names.last ?? ""))
    }
    static func words(_ when: KDWhen) -> String {
        let folder = when.folder.isEmpty ? "Downloads" : URL(fileURLWithPath: when.folder).lastPathComponent
        switch when.kind {
        case "time": return dayNames(when.days) + " at " + clock(when.at)
        case "month": return "On day \(when.date) of the month at " + clock(when.at)
        case "every": return dayNames(when.days) + " every \(when.every) minutes from " + clock(when.at) + " to " + clock(when.until)
        case "meeting": return when.level < 1 ? "When a meeting starts" : "\(when.level) minute" + (when.level == 1 ? "" : "s") + " before a meeting"
        case "opens": return "When " + (when.app.isEmpty ? "an app" : when.app) + " opens"
        case "quits": return "When " + (when.app.isEmpty ? "an app" : when.app) + " closes"
        case "file": return "When a " + (when.ends.isEmpty ? "file" : when.ends.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).uppercased() }.joined(separator: " or ") + " file") + " lands in " + folder
        case "wake": return "When the Mac wakes up"
        case "charger": return "When the charger goes in"
        case "unplugged": return "When the charger comes out"
        case "battery": return "When the battery falls under \(when.level)%"
        case "screen": return "When a second screen is there"
        case "disk": return "When a disk or stick goes in"
        default: return "When KeyDo starts"
        }
    }

    /// Is this meeting near enough? Once for each meeting, and never for one that was already near when the routine was turned on.
    static func near(_ start: Date, _ minutes: Int, _ now: Date, last: Date?) -> Bool {
        let from = start.addingTimeInterval(-Double(minutes) * 60)
        return now >= from && now < start.addingTimeInterval(60) && (last.map { $0 < from } ?? true)
    }

    /// Is it time? Asked once a minute.
    static func due(_ when: KDWhen, _ now: Date, last: Date?, calendar: Calendar = .current) -> Bool {
        let part = calendar.dateComponents([.hour, .minute, .weekday, .day], from: now), minute = (part.hour ?? 0) * 60 + (part.minute ?? 0)
        if let last, now.timeIntervalSince(last) < 50 { return false }
        let today = when.days.isEmpty || when.days.contains(part.weekday ?? 0)
        switch when.kind {
        // A Mac that slept at that minute still does it within a quarter of an hour, but only once.
        case "time", "month":
            guard when.kind == "month" ? part.day == when.date : today, minute >= when.at, minute < when.at + 15 else { return false }
            guard let last else { return true }
            let start = calendar.startOfDay(for: now).addingTimeInterval(Double(when.at) * 60)
            return last < start
        case "every":
            guard today, minute >= when.at, minute <= when.until else { return false }
            guard let last else { return true }
            return now.timeIntervalSince(last) >= Double(max(1, when.every)) * 60 - 20
        default: return false
        }
    }
}

@MainActor final class KDRoutines: ObservableObject {
    static let shared = KDRoutines()
    private static let key = "keydoRoutines"
    @Published private(set) var all: [KDRoutine]
    @Published var editing: KDRoutine?
    private var clock: Timer?
    private var bag: [NSObjectProtocol] = []
    private var folders: [String: (source: DispatchSourceFileSystemObject, seen: Set<String>)] = [:]
    private var plugged: Bool?, low = false, screens = NSScreen.screens.count, running: Set<String> = [], begun = Date()

    private init() { all = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([KDRoutine].self, from: $0) } ?? [] }

    // MARK: Keeping

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: Self.key); watch() }
    func keep(_ made: KDRoutine) {
        var one = made
        // A time that has already passed today waits for tomorrow, so turning it on does not set it off.
        if one.on { one.last = Date() }
        if let at = all.firstIndex(where: { $0.id == one.id }) { all[at] = one } else { all.append(one) }
        save()
    }
    func remove(_ one: KDRoutine) { all.removeAll { $0.id == one.id }; save() }
    func turn(_ one: KDRoutine, _ on: Bool) { var next = one; next.on = on; keep(next) }
    /// The Mac's calendar is only asked for when a routine needs it.
    static func needs(_ one: KDRoutine) {
        guard one.when.kind == "meeting", !KDDay.shared.allowed else { return }
        Task { @MainActor in if !(await KDDay.shared.allow()) { PillCenter.shared.say("Turn on Calendar for KeyDo in System Settings"); KDDay.openSettings() } }
    }
    func draft(with tool: KDBoxTool) { editing = KDRoutine(on: true, steps: [KDBoxStep(tool: tool.id)]) }

    // MARK: Watching

    func start() {
        guard clock == nil, !KDShots.on else { return }
        let timer = Timer(timeInterval: 20, repeats: true) { _ in MainActor.assumeIsolated { KDRoutines.shared.tick() } }
        timer.tolerance = 4
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
        let desk = NSWorkspace.shared.notificationCenter
        func on(_ center: NotificationCenter, _ name: Notification.Name, _ work: @escaping @MainActor (Notification) -> Void) { bag.append(center.addObserver(forName: name, object: nil, queue: .main) { note in MainActor.assumeIsolated { work(note) } }) }
        func app(_ note: Notification) -> String { (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.localizedName ?? "" }
        on(desk, NSWorkspace.didLaunchApplicationNotification) { [weak self] note in self?.happened("opens") { !$0.app.isEmpty && app(note).lowercased() == $0.app.lowercased() } }
        on(desk, NSWorkspace.didTerminateApplicationNotification) { [weak self] note in self?.happened("quits") { !$0.app.isEmpty && app(note).lowercased() == $0.app.lowercased() } }
        on(desk, NSWorkspace.didWakeNotification) { [weak self] _ in DispatchQueue.main.asyncAfter(deadline: .now() + 6) { MainActor.assumeIsolated { self?.happened("wake") { _ in true }; self?.tick() } } }
        on(desk, NSWorkspace.didMountNotification) { [weak self] _ in self?.happened("disk") { _ in true } }
        on(.default, NSApplication.didChangeScreenParametersNotification) { [weak self] _ in
            guard let self else { return }
            let now = NSScreen.screens.count
            if now > screens, now > 1 { happened("screen") { _ in true } }
            screens = now
        }
        watch()
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in MainActor.assumeIsolated { self?.happened("start") { _ in true } } }
    }

    private func tick() {
        let now = Date()
        for one in all where one.on && KDRoutine.due(one.when, now, last: one.last) { run(one) }
        if all.contains(where: { $0.on && $0.when.kind == "meeting" }) {
            let meetings = KDDay.shared.today.filter { !$0.allDay }
            for one in all where one.on && one.when.kind == "meeting" { if meetings.contains(where: { KDRoutine.near($0.start, one.when.level, now, last: one.last) }) { run(one) } }
        }
        // Power is only asked for when a routine wants to know.
        guard all.contains(where: { $0.on && ["charger", "unplugged", "battery"].contains($0.when.kind) }), let power = Self.power() else { return }
        if let before = plugged, before != power.plugged { happened(power.plugged ? "charger" : "unplugged") { _ in true } }
        plugged = power.plugged
        for one in all where one.on && one.when.kind == "battery" {
            let under = !power.plugged && power.level <= one.when.level
            if under, !low { run(one) }
        }
        low = !power.plugged && all.contains { $0.on && $0.when.kind == "battery" && power.level <= $0.when.level }
    }

    private static func power() -> (plugged: Bool, level: Int)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef], let first = list.first, let about = IOPSGetPowerSourceDescription(info, first)?.takeUnretainedValue() as? [String: Any] else { return nil }
        return ((about[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue, about[kIOPSCurrentCapacityKey] as? Int ?? 100)
    }

    private func happened(_ kind: String, _ fits: (KDWhen) -> Bool) { for one in all where one.on && one.when.kind == kind && fits(one.when) { run(one) } }

    static func folder(_ when: KDWhen) -> URL { when.folder.isEmpty ? KDBoxFiles.downloads : URL(fileURLWithPath: when.folder) }

    /// Looks at the folders that routines ask for, and only at those.
    private func watch() {
        guard clock != nil else { return }
        let wanted = Set(all.filter { $0.on && $0.when.kind == "file" }.map { Self.folder($0.when).path })
        for (path, one) in folders where !wanted.contains(path) { one.source.cancel(); folders[path] = nil }
        for path in wanted where folders[path] == nil {
            let place = Darwin.open(path, O_EVTONLY)
            guard place >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: place, eventMask: .write, queue: .main)
            source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.look(path) } }
            source.setCancelHandler { Darwin.close(place) }
            folders[path] = (source, Self.names(path))
            source.resume()
        }
    }
    private static func names(_ path: String) -> Set<String> { Set(((try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []).filter { !$0.hasPrefix(".") }) }

    private func look(_ path: String) {
        guard let kept = folders[path] else { return }
        let now = Self.names(path), fresh = now.subtracting(kept.seen).filter { !KDBoxFiles.unfinished.contains(($0 as NSString).pathExtension.lowercased()) }
        folders[path]?.seen = now.filter { !KDBoxFiles.unfinished.contains(($0 as NSString).pathExtension.lowercased()) }
        for name in fresh {
            let url = URL(fileURLWithPath: path).appendingPathComponent(name)
            // What KeyDo itself just made there is not a new file, or it would go on for ever.
            guard !made.contains(url.standardizedFileURL.path) else { continue }
            Task { @MainActor in
                // Waits until the file has stopped growing.
                var size: Int64 = -1
                for _ in 0..<600 {
                    let next = Int64((try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? -2)
                    if next == size { break }
                    size = next
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }
                // A new name that a routine gave just now is known once that routine is done.
                while !running.isEmpty { try? await Task.sleep(nanoseconds: 300_000_000) }
                guard FileManager.default.fileExists(atPath: url.path), !made.contains(url.standardizedFileURL.path) else { return }
                for one in all where one.on && one.when.kind == "file" && Self.folder(one.when).path == path {
                    let ends = one.when.ends.lowercased().split(separator: ",").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .")) }.filter { !$0.isEmpty }
                    if ends.isEmpty || ends.contains(url.pathExtension.lowercased()) { wait(one, url) }
                }
            }
        }
    }
    private var made: Set<String> = []
    private var waiting: [String: [URL]] = [:]
    /// Ten photos at once are done in one go, and one that comes while the routine works has its turn after it.
    private func wait(_ one: KDRoutine, _ file: URL) {
        let first = waiting[one.id] == nil
        waiting[one.id, default: []].append(file)
        guard first else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            while running.contains(one.id) { try? await Task.sleep(nanoseconds: 300_000_000) }
            let files = (waiting.removeValue(forKey: one.id) ?? []).filter { FileManager.default.fileExists(atPath: $0.path) && !made.contains($0.standardizedFileURL.path) }
            if !files.isEmpty { run(one, files: files) }
        }
    }

    // MARK: Doing

    func run(_ one: KDRoutine, files: [URL] = [], by hand: Bool = false) {
        guard !running.contains(one.id) else { return }
        running.insert(one.id)
        write(one.id) { $0.last = Date() }
        Task { @MainActor in
            let start = files.isEmpty && one.steps.first.flatMap { KDToolBox.tool($0.tool) }?.fields.first?.hint == "folder" ? [Self.folder(one.when)] : files
            let done = await KDBoxDo.chain(one.steps, text: "", files: start, app: NSWorkspace.shared.frontmostApplication)
            for file in done.files { made.insert(file.standardizedFileURL.path) }
            for path in folders.keys { folders[path]?.seen = Self.names(path) }
            running.remove(one.id)
            let time = Date().formatted(date: .abbreviated, time: .shortened)
            write(one.id) { $0.note = done.problem.map { time + ": " + $0 } ?? time + ": done" }
            let pill = PillCenter.shared, title = one.name.isEmpty ? "Routine" : one.name
            if let problem = done.problem { pill.say(problem); return }
            if !done.files.isEmpty { KDBoxDo.filed(done) } else if let text = done.text, !text.isEmpty {
                pill.offer(title + " is ready", "Show", stay: 12) { KDSheet.shared.show(title, text: text, buttons: [KDSheetButton(title: "Copy", main: true, run: { KDBoxDo.copy(text); pill.done("Copied") }), KDSheetButton(title: "Read it to me", stays: true, run: { KDSheet.shared.say(text) })]) }
            } else if hand, !done.quiet { pill.done(done.note.isEmpty ? "Done" : done.note) }
        }
    }
    private func write(_ id: String, _ edit: (inout KDRoutine) -> Void) { guard let at = all.firstIndex(where: { $0.id == id }) else { return }; edit(&all[at]); UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: Self.key) }

    // MARK: Ready ones

    private static func ready(_ name: String, _ when: KDWhen, _ steps: [(String, [String: String])]) -> KDRoutine { KDRoutine(name: name, when: when, steps: steps.map { KDBoxStep(tool: $0.0, values: $0.1) }) }
    private static func at(_ hour: Int, _ minute: Int = 0, _ days: [Int] = [2, 3, 4, 5, 6]) -> KDWhen { KDWhen(kind: "time", at: hour * 60 + minute, days: days) }
    private static func every(_ minutes: Int) -> KDWhen { KDWhen(kind: "every", at: 540, every: minutes, until: 1080) }

    static let ideas: [(title: String, list: [KDRoutine])] = [
        ("The day", [
            ready("Morning brief", at(8, 45), [("phrase", ["text": "brief me"])]),
            ready("Start of work", at(9), [("open-apps", ["names": "Mail, Calendar, Notes"])]),
            ready("Plan for the day", at(9, 5), [("day-plan", [:])]),
            ready("End of work", at(18), [("my-day", [:]), ("tell", ["text": "That is enough for today"])]),
            ready("Tomorrow\u{2019}s meetings", at(17, 30, [1, 2, 3, 4, 5]), [("phrase", ["text": "my meetings tomorrow"])]),
            ready("Look back at the week", at(16, 30, [6]), [("week-review", [:])]),
            ready("Weekly report", at(15, 0, [6]), [("weekly-update", [:])]),
            ready("Who waits for an answer?", at(14), [("phrase", ["text": "my follow ups"])]),
        ]),
        ("Health", [
            ready("Stand up", every(50), [("tell", ["text": "Stand up and stretch"])]),
            ready("Rest my eyes", every(20), [("tell", ["text": "Look far away for 20 seconds"])]),
            ready("Drink water", every(90), [("tell", ["text": "Drink some water"])]),
            ready("Lunch", at(12, 30), [("tell", ["text": "Lunch. The work will still be there"])]),
            ready("Time for bed", at(22, 30, []), [("dark", ["to": "Dark"]), ("tell", ["text": "Time for bed"])]),
        ]),
        ("Files", [
            ready("Photos from the phone to JPG", KDWhen(kind: "file", ends: "heic"), [("to-jpg", [:])]),
            ready("Unpack zip files", KDWhen(kind: "file", ends: "zip"), [("unzip", [:])]),
            ready("Date in front of PDF names", KDWhen(kind: "file", ends: "pdf"), [("rename-date", [:])]),
            ready("Tidy Downloads", at(18, 0, [6]), [("sort-folder", [:])]),
            ready("What fills Downloads?", KDWhen(kind: "month", at: 600, days: [], date: 1), [("biggest", [:])]),
        ]),
        ("Calls", [
            ready("Quiet for Zoom", KDWhen(kind: "opens", app: "zoom.us"), [("music-stop", [:]), ("loudness", ["to": "60"])]),
            ready("Ready for Teams", KDWhen(kind: "opens", app: "Microsoft Teams"), [("mic-on", [:]), ("loudness", ["to": "60"])]),
            ready("Two minutes before a meeting", KDWhen(kind: "meeting", level: 2), [("music-stop", [:]), ("tell", ["text": "Your meeting starts in two minutes"])]),
            ready("Agenda before a meeting", KDWhen(kind: "meeting", level: 15), [("agenda", [:])]),
            ready("Notes after a call", KDWhen(kind: "quits", app: "zoom.us"), [("meeting-notes", [:])]),
        ]),
        ("The Mac", [
            ready("Light in the morning", at(7, 0, []), [("dark", ["to": "Light"])]),
            ready("Dark in the evening", at(19, 30, []), [("dark", ["to": "Dark"])]),
            ready("My windows on the big screen", KDWhen(kind: "screen"), [("bring-place", ["name": "Work"])]),
            ready("Save the battery", KDWhen(kind: "battery", level: 20), [("darker", [:]), ("tell", ["text": "Battery under 20%. Plug me in"])]),
            ready("Free space", KDWhen(kind: "month", at: 600, days: [], date: 1), [("storage", [:])]),
            ready("Clean desk for a talk", KDWhen(kind: "opens", app: "Keynote"), [("hide-others", [:])]),
        ]),
        ("Money", [
            ready("Send the invoices", KDWhen(kind: "month", at: 600, days: [], date: 1), [("tell", ["text": "First of the month: send the invoices"])]),
            ready("Who has not paid?", at(10, 0, [2]), [("tell", ["text": "Check who has not paid yet"])]),
        ]),
    ]
}

// MARK: - The page

@MainActor struct KDRoutinesView: View {
    @ObservedObject private var routines = KDRoutines.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            if let one = routines.editing { KDRoutineEditor(draft: one).id(one.id) } else {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("When this happens, do that").font(ZervaFonts.display(30)).tracking(-1.3).foregroundStyle(Butter.cocoa)
                        Text("They run while KeyDo is open. Nothing is sent, bought or deleted without asking you.").font(ZervaFonts.text(14.5)).foregroundStyle(Butter.cocoa)
                    }
                    Spacer(minLength: 12)
                    Button("New routine") { routines.editing = KDRoutine(on: true) }.buttonStyle(.kdProminent)
                }
                if !routines.all.isEmpty { VStack(spacing: 8) { ForEach(routines.all) { one in mine(one) } } }
                ForEach(KDRoutines.ideas, id: \.title) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(group.title).font(ZervaFonts.text(17, .bold)).foregroundStyle(Butter.cocoa)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 10, alignment: .top)], spacing: 10) { ForEach(group.list) { one in idea(one) } }
                    }
                }
            }
        }
        .frame(maxWidth: 1060, alignment: .leading).frame(maxWidth: .infinity)
    }

    private func mine(_ one: KDRoutine) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Toggle("", isOn: Binding(get: { one.on }, set: { routines.turn(one, $0) })).toggleStyle(.kdSwitch).labelsHidden().accessibilityLabel(one.name.isEmpty ? one.sentence : one.name)
            VStack(alignment: .leading, spacing: 3) {
                if !one.name.isEmpty { Text(one.name).font(ZervaFonts.text(15.5, .bold)).foregroundStyle(Butter.cocoa) }
                Text(one.sentence).font(ZervaFonts.text(14)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
                if !one.note.isEmpty { Text(one.note).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).lineLimit(2) }
            }
            Spacer(minLength: 8)
            Button("Try once") { routines.run(one, by: true) }.buttonStyle(.kdBordered)
            Button("Change") { routines.editing = one }.buttonStyle(.kdBordered)
        }
        .padding(16).background(Butter.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func idea(_ one: KDRoutine) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(one.name).font(ZervaFonts.text(15, .bold)).foregroundStyle(Butter.cocoa)
                Text(one.sentence).font(ZervaFonts.text(13.5)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            if routines.all.contains(where: { $0.name == one.name }) { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Butter.leaf).frame(width: 30, height: 30).accessibilityLabel("Added") } else {
                Button("Turn on") { var next = one; next.id = UUID().uuidString; next.on = true; routines.keep(next); KDRoutines.needs(next) }.buttonStyle(.kdBordered)
            }
        }
        .padding(14).frame(maxWidth: .infinity, minHeight: 88, maxHeight: .infinity, alignment: .topLeading).background(Butter.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

@MainActor struct KDRoutineEditor: View {
    @State var draft: KDRoutine
    @ObservedObject private var routines = KDRoutines.shared
    @State private var time = ""
    @State private var end = ""
    @State private var problem = ""

    private let kinds: [(id: String, name: String)] = [("time", "At a time"), ("every", "Again and again"), ("month", "Once a month"), ("meeting", "Before a meeting"), ("file", "A file arrives"), ("opens", "An app opens"), ("quits", "An app closes"), ("wake", "The Mac wakes up"), ("screen", "A second screen"), ("charger", "Charger in"), ("unplugged", "Charger out"), ("battery", "Battery is low"), ("disk", "A disk goes in"), ("start", "KeyDo starts")]
    private let days = [(2, "Mon"), (3, "Tue"), (4, "Wed"), (5, "Thu"), (6, "Fri"), (7, "Sat"), (1, "Sun")]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text(draft.sentence).font(ZervaFonts.display(28)).tracking(-1.1).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
            part("When") {
                KDFlow(spacing: 6) { ForEach(kinds, id: \.id) { one in KDChoice(title: one.name, active: draft.when.kind == one.id) { draft.when.kind = one.id; if one.id == "meeting" { draft.when.level = 10 }; if one.id == "battery" { draft.when.level = 20 }; if one.id == "every" { if draft.when.until <= draft.when.at { draft.when.until = 1080 } }; show() } } }
                if ["time", "every", "month"].contains(draft.when.kind) {
                    HStack(alignment: .bottom, spacing: 14) {
                        if draft.when.kind == "every" { box("Minutes", Binding(get: { "\(draft.when.every)" }, set: { draft.when.every = max(1, min(720, Int($0.filter(\.isNumber)) ?? 1)) })).frame(width: 90) }
                        if draft.when.kind == "month" { box("Day (1 to 28)", Binding(get: { "\(draft.when.date)" }, set: { draft.when.date = max(1, min(28, Int($0.filter(\.isNumber)) ?? 1)) })).frame(width: 110) }
                        box(draft.when.kind == "every" ? "From" : "At", $time).frame(width: 90).onChange(of: time) { _, now in if let at = Self.read(now) { draft.when.at = at } }
                        if draft.when.kind == "every" { box("To", $end).frame(width: 90).onChange(of: end) { _, now in if let at = Self.read(now) { draft.when.until = at } } }
                    }
                    if draft.when.kind != "month" { HStack(spacing: 6) { ForEach(days, id: \.0) { day in KDChoice(title: day.1, active: draft.when.days.contains(day.0)) { if let at = draft.when.days.firstIndex(of: day.0) { draft.when.days.remove(at: at) } else { draft.when.days.append(day.0) } } } } }
                }
                if ["opens", "quits"].contains(draft.when.kind) { box("App", $draft.when.app, "Its name, such as Safari").frame(width: 280) }
                if draft.when.kind == "meeting" { box("Minutes before", Binding(get: { "\(draft.when.level)" }, set: { draft.when.level = max(0, min(120, Int($0.filter(\.isNumber)) ?? 0)) })).frame(width: 130) }
                if draft.when.kind == "battery" { box("Under %", Binding(get: { "\(draft.when.level)" }, set: { draft.when.level = max(5, min(95, Int($0.filter(\.isNumber)) ?? 20)) })).frame(width: 110) }
                if draft.when.kind == "file" {
                    HStack(alignment: .bottom, spacing: 14) {
                        VStack(alignment: .leading, spacing: 5) { Text("Folder").font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(Butter.inkMuted); Button(KDRoutines.folder(draft.when).lastPathComponent) { choose() }.buttonStyle(.kdBordered) }
                        box("Only these kinds", $draft.when.ends, "All, or: pdf, zip").frame(width: 200)
                    }
                }
            }
            part("Do") { KDStepList(steps: $draft.steps).frame(maxWidth: 620) }
            part("Name") { KDBoxEntry(prompt: "If you like", text: $draft.name) {}.frame(width: 280) }
            if !problem.isEmpty { Text(problem).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.burnt) }
            HStack(spacing: 8) {
                Button("Save") { save() }.buttonStyle(.kdProminent)
                Button("Try once") { if check() { routines.run(draft, by: true) } }.buttonStyle(.kdBordered)
                Button("Cancel") { routines.editing = nil }.buttonStyle(.kdBordered)
                if routines.all.contains(where: { $0.id == draft.id }) { Spacer(minLength: 0); Button("Remove") { routines.remove(draft); routines.editing = nil }.buttonStyle(.kdBordered) }
            }
        }
        .onAppear(perform: show)
    }

    private func show() { time = KDRoutine.clock(draft.when.at); end = KDRoutine.clock(draft.when.until) }
    static func read(_ words: String) -> Int? { let part = words.trimmingCharacters(in: .whitespaces).split(whereSeparator: { $0 == ":" || $0 == "." }).compactMap { Int($0) }; guard let hour = part.first, hour < 24 else { return nil }; let minute = part.count > 1 ? part[1] : 0; return minute < 60 ? hour * 60 + minute : nil }
    private func check() -> Bool {
        if draft.steps.isEmpty { problem = "Add something to do first"; return false }
        if ["opens", "quits"].contains(draft.when.kind), draft.when.app.trimmingCharacters(in: .whitespaces).isEmpty { problem = "Type the name of the app"; return false }
        if ["time", "every", "month"].contains(draft.when.kind), Self.read(time) == nil { problem = "Type a time like 9:30"; return false }
        problem = ""; return true
    }
    private func save() {
        guard check() else { return }
        // The name the Mac uses, so "Zoom" and "zoom.us" both work.
        if ["opens", "quits"].contains(draft.when.kind), let app = KDMacApps.match(draft.when.app) { draft.when.app = app.deletingPathExtension().lastPathComponent }
        draft.on = true
        routines.keep(draft); routines.editing = nil
        KDRoutines.needs(draft)
    }
    private func choose() {
        let chooser = NSOpenPanel()
        chooser.canChooseDirectories = true; chooser.canChooseFiles = false; chooser.prompt = "Use"
        chooser.directoryURL = KDRoutines.folder(draft.when)
        if chooser.runModal() == .OK, let url = chooser.url { draft.when.folder = url.path == KDBoxFiles.downloads.path ? "" : url.path }
    }
    private func box(_ title: String, _ text: Binding<String>, _ prompt: String = "") -> some View { VStack(alignment: .leading, spacing: 5) { Text(title).font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(Butter.inkMuted); KDBoxEntry(prompt: prompt, text: text) {} } }
    private func part<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View { VStack(alignment: .leading, spacing: 12) { Text(title).font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.cocoa); content() }.frame(maxWidth: .infinity, alignment: .leading) }
}
