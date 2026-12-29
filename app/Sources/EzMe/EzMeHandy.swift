// EzMeHandy.swift
// Small jobs KeyDo does from a sentence, on this Mac and without an account or the internet:
//   "12 km in miles", "5 lakh in crore"        convert
//   "time in London"                           the time somewhere else
//   "days until 15 March"                      count days
//   "timer 10 minutes", "remind me in 20 minutes to call Rahul"
//   "pick a colour", "copy text from screen", "keep my Mac awake"
// The reading part (KDHandy) is plain functions. The doing part is KDTimers, KDShelf and KDMacTools.
import SwiftUI
import AppKit
import Vision

// MARK: - Reading the sentence

enum KDHandy {
    /// What was understood, ready to do.
    enum Job: Equatable {
        /// An answer to show and copy.
        case answer(String, String)
        case timer(seconds: Int, label: String)
        case pickColour, screenText, awake(Bool), stopTimers
    }

    static func read(_ spoken: String, now: Date = Date()) -> Job? {
        let text = tidy(spoken)
        guard !text.isEmpty else { return nil }
        if ["pick a colour", "pick a color", "pick colour", "pick color", "colour picker", "color picker", "choose a colour", "choose a color"].contains(text) { return .pickColour }
        if ["copy text from screen", "copy text from the screen", "text from screen", "text from the screen", "read the screen", "read my screen", "screen text", "copy screen text", "grab text"].contains(text) { return .screenText }
        if ["keep my mac awake", "keep the mac awake", "keep mac awake", "keep awake", "stay awake", "do not sleep", "don't sleep"].contains(text) { return .awake(true) }
        if ["let my mac sleep", "let the mac sleep", "let mac sleep", "stop keeping awake", "stop keeping my mac awake", "allow sleep"].contains(text) { return .awake(false) }
        if ["stop timer", "stop the timer", "cancel timer", "cancel the timer", "stop timers", "cancel timers", "clear timers"].contains(text) { return .stopTimers }
        if let timer = timer(text, original: spoken, now: now) { return timer }
        if let made = convert(text) { return .answer(made, "Converted") }
        if let time = timeIn(text, now: now) { return time }
        if let days = days(text, now: now) { return days }
        return nil
    }

    static func tidy(_ spoken: String) -> String {
        spoken.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
            .trimmingCharacters(in: CharacterSet(charactersIn: " .?!\n\t"))
            .split(separator: " ").joined(separator: " ")
    }

    // MARK: Numbers

    private static let words: [String: Double] = [
        "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
        "eleven": 11, "twelve": 12, "fifteen": 15, "twenty": 20, "twenty-five": 25, "thirty": 30, "forty": 40, "forty-five": 45, "fifty": 50, "sixty": 60, "ninety": 90, "half": 0.5,
    ]
    static func number(_ word: String) -> Double? {
        if let value = words[word] { return value }
        return Double(word.replacingOccurrences(of: ",", with: ""))
    }

    static func show(_ value: Double) -> String {
        let format = NumberFormatter()
        format.numberStyle = .decimal
        // Two decimals are enough, except for very small numbers.
        if abs(value) < 1 { format.usesSignificantDigits = true; format.maximumSignificantDigits = 3 } else { format.maximumFractionDigits = abs(value) < 100 ? 2 : 1 }
        return format.string(from: NSNumber(value: value)) ?? String(value)
    }

    // MARK: Convert

    private struct Unit { let kind: String; let size: Double; let name: String; var shift: Double = 0 }
    private static let units: [String: Unit] = {
        var all: [String: Unit] = [:]
        func add(_ kind: String, _ size: Double, _ name: String, _ words: String, shift: Double = 0) {
            for word in words.split(separator: ",") { all[String(word)] = Unit(kind: kind, size: size, name: name, shift: shift) }
        }
        add("length", 1000, "km", "km,kms,kilometre,kilometres,kilometer,kilometers")
        add("length", 1, "m", "m,metre,metres,meter,meters")
        add("length", 0.01, "cm", "cm,cms,centimetre,centimetres,centimeter,centimeters")
        add("length", 0.001, "mm", "mm,millimetre,millimetres,millimeter,millimeters")
        add("length", 1609.344, "miles", "mi,mile,miles")
        add("length", 0.3048, "feet", "ft,foot,feet")
        add("length", 0.0254, "inches", "inch,inches")
        add("length", 0.9144, "yards", "yd,yard,yards")
        add("weight", 1, "kg", "kg,kgs,kilo,kilos,kilogram,kilograms")
        add("weight", 0.001, "g", "g,gm,gms,gram,grams")
        add("weight", 0.000001, "mg", "mg,milligram,milligrams")
        add("weight", 0.45359237, "pounds", "lb,lbs,pound,pounds")
        add("weight", 0.028349523125, "ounces", "oz,ounce,ounces")
        add("weight", 6.35029318, "stone", "stone,stones")
        add("weight", 1000, "tonnes", "tonne,tonnes")
        add("heat", 1, "\u{00B0}C", "c,\u{00B0}c,celsius,centigrade")
        add("heat", 5.0 / 9.0, "\u{00B0}F", "f,\u{00B0}f,fahrenheit", shift: -32)
        add("volume", 1, "litres", "l,litre,litres,liter,liters")
        add("volume", 0.001, "ml", "ml,millilitre,millilitres,milliliter,milliliters")
        add("volume", 3.785411784, "US gallons", "gallon,gallons")
        add("volume", 0.2365882365, "US cups", "cup,cups")
        add("volume", 0.01478676478, "tablespoons", "tbsp,tablespoon,tablespoons")
        add("volume", 0.00492892159, "teaspoons", "tsp,teaspoon,teaspoons")
        add("speed", 1, "km/h", "km/h,kmh,kph,kmph")
        add("speed", 1.609344, "mph", "mph")
        add("area", 1, "square metres", "sqm,m2,sq_m,square_metre,square_metres,square_meter,square_meters")
        add("area", 0.09290304, "square feet", "sqft,sq_ft,square_foot,square_feet")
        add("area", 4046.8564224, "acres", "acre,acres")
        add("area", 10000, "hectares", "hectare,hectares")
        add("data", 1, "MB", "mb,megabyte,megabytes")
        add("data", 0.001, "KB", "kb,kilobyte,kilobytes")
        add("data", 1000, "GB", "gb,gigabyte,gigabytes")
        add("data", 1_000_000, "TB", "tb,terabyte,terabytes")
        add("time", 1, "seconds", "sec,secs,second,seconds")
        add("time", 60, "minutes", "min,mins,minute,minutes")
        add("time", 3600, "hours", "hr,hrs,hour,hours")
        add("time", 86400, "days", "day,days")
        add("time", 604800, "weeks", "week,weeks")
        add("count", 100_000, "lakh", "lakh,lakhs,lac,lacs")
        add("count", 10_000_000, "crore", "crore,crores")
        add("count", 1_000_000, "million", "million,millions")
        add("count", 1_000_000_000, "billion", "billion,billions")
        add("count", 1000, "thousand", "thousand,thousands")
        return all
    }()

    /// "12 km in miles", "convert 5 lakh to crore", "how many feet in 2 metres".
    static func convert(_ tidy: String) -> String? {
        var text = tidy.replacingOccurrences(of: "square ", with: "square_").replacingOccurrences(of: "sq ", with: "sq_").replacingOccurrences(of: "degrees ", with: "").replacingOccurrences(of: "degree ", with: "")
        for lead in ["what is ", "what's ", "convert ", "how much is "] where text.hasPrefix(lead) { text = String(text.dropFirst(lead.count)) }
        if text.hasPrefix("how many ") {
            // how many feet in 2 metres  ->  2 metres in feet
            let rest = text.dropFirst(9).components(separatedBy: " in ")
            guard rest.count == 2, rest[0].split(separator: " ").count == 1 else { return nil }
            text = rest[1] + " in " + rest[0]
        }
        var parts = text.split(separator: " ").map(String.init)
        // 12km -> 12 km
        if let first = parts.first, number(first) == nil, let cut = first.firstIndex(where: { !($0.isNumber || $0 == "." || $0 == ",") }), cut > first.startIndex {
            parts.replaceSubrange(0..<1, with: [String(first[..<cut]), String(first[cut...])])
        }
        guard parts.count == 4, ["in", "to", "into"].contains(parts[2]), let amount = number(parts[0]), let from = units[parts[1]], let to = units[parts[3]], from.kind == to.kind, from.name != to.name else { return nil }
        let result: Double = from.kind == "heat" ? (amount + from.shift) * from.size / to.size - to.shift : amount * from.size / to.size
        return show(result) + (to.name.hasPrefix("\u{00B0}") ? "" : " ") + to.name
    }

    // MARK: Time somewhere else

    private static let places: [String: String] = [
        "india": "Asia/Kolkata", "delhi": "Asia/Kolkata", "new delhi": "Asia/Kolkata", "mumbai": "Asia/Kolkata", "bangalore": "Asia/Kolkata", "bengaluru": "Asia/Kolkata", "indore": "Asia/Kolkata", "chennai": "Asia/Kolkata", "pune": "Asia/Kolkata", "hyderabad": "Asia/Kolkata", "gurugram": "Asia/Kolkata",
        "uk": "Europe/London", "england": "Europe/London", "uae": "Asia/Dubai", "abu dhabi": "Asia/Dubai", "japan": "Asia/Tokyo", "china": "Asia/Shanghai", "beijing": "Asia/Shanghai", "france": "Europe/Paris", "germany": "Europe/Berlin", "italy": "Europe/Rome", "spain": "Europe/Madrid", "netherlands": "Europe/Amsterdam",
        "san francisco": "America/Los_Angeles", "california": "America/Los_Angeles", "seattle": "America/Los_Angeles", "las vegas": "America/Los_Angeles", "boston": "America/New_York", "miami": "America/New_York", "washington": "America/New_York", "atlanta": "America/New_York", "texas": "America/Chicago", "houston": "America/Chicago", "dallas": "America/Chicago", "austin": "America/Chicago",
        "tanzania": "Africa/Dar_es_Salaam", "zanzibar": "Africa/Dar_es_Salaam", "kenya": "Africa/Nairobi", "nepal": "Asia/Kathmandu", "thailand": "Asia/Bangkok", "phuket": "Asia/Bangkok", "bali": "Asia/Makassar",
    ]

    static func zone(_ place: String) -> TimeZone? {
        if let known = places[place] { return TimeZone(identifier: known) }
        let wanted = place.replacingOccurrences(of: " ", with: "_")
        return TimeZone.knownTimeZoneIdentifiers.first { $0.lowercased().split(separator: "/").last.map(String.init) == wanted }.flatMap { TimeZone(identifier: $0) }
    }

    static func timeIn(_ tidy: String, now: Date) -> Job? {
        guard let at = tidy.range(of: "time in ") ?? tidy.range(of: "time is it in "), tidy.hasPrefix("time in") || tidy.hasPrefix("what") || tidy.hasPrefix("the time in") || tidy.hasPrefix("current time in") else { return nil }
        let place = String(tidy[at.upperBound...]).replacingOccurrences(of: " now", with: "").replacingOccurrences(of: " right", with: "").trimmingCharacters(in: .whitespaces)
        guard let zone = zone(place) else { return nil }
        let format = DateFormatter()
        format.timeZone = zone
        format.dateFormat = "h:mm a, EEEE"
        return .answer(format.string(from: now), "in " + place.capitalized)
    }

    // MARK: Days

    static func date(in text: String, now: Date) -> Date? {
        guard let finder = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
        return finder.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))?.date
    }

    static func days(_ tidy: String, now: Date) -> Job? {
        let calendar = Calendar.current
        for (lead, forward) in [("how many days until ", true), ("how many days till ", true), ("how many days to ", true), ("days until ", true), ("days till ", true), ("days to ", true), ("how many days since ", false), ("days since ", false)] where tidy.hasPrefix(lead) {
            guard var day = date(in: String(tidy.dropFirst(lead.count)), now: now) else { return nil }
            let today = calendar.startOfDay(for: now)
            if forward, calendar.startOfDay(for: day) < today, tidy.range(of: #"\d{4}"#, options: .regularExpression) == nil { day = calendar.date(byAdding: .year, value: 1, to: day) ?? day }
            if !forward, calendar.startOfDay(for: day) > today, tidy.range(of: #"\d{4}"#, options: .regularExpression) == nil { day = calendar.date(byAdding: .year, value: -1, to: day) ?? day }
            let count = abs(calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: day)).day ?? 0)
            let format = DateFormatter()
            format.dateFormat = "EEEE, d MMMM yyyy"
            return .answer("\(count) \(count == 1 ? "day" : "days")", (forward ? "until " : "since ") + format.string(from: day))
        }
        for lead in ["what day is ", "which day is "] where tidy.hasPrefix(lead) {
            guard let day = date(in: String(tidy.dropFirst(lead.count)), now: now) else { return nil }
            let format = DateFormatter()
            format.dateFormat = "EEEE"
            let long = DateFormatter()
            long.dateStyle = .long
            return .answer(format.string(from: day), long.string(from: day))
        }
        return nil
    }

    // MARK: Timers and reminders

    /// Reads "10 minutes", "an hour and a half", "1 hour 20 minutes", "90 seconds", "5 min". Gives the seconds and what is left of the words.
    static func length(_ text: String) -> (seconds: Int, rest: String)? {
        let list = text.replacingOccurrences(of: "half an hour", with: "30 minutes").replacingOccurrences(of: "half hour", with: "30 minutes")
            .replacingOccurrences(of: "hour and a half", with: "hour 30 minutes").replacingOccurrences(of: "-minute", with: " minute").replacingOccurrences(of: "-hour", with: " hour")
            .split(separator: " ").map(String.init)
        var seconds = 0.0, used = Set<Int>(), index = 0
        while index < list.count {
            var word = list[index], unit: String? = index + 1 < list.count ? list[index + 1] : nil, step = 2
            if number(word) == nil, let cut = word.firstIndex(where: { $0.isLetter }), cut > word.startIndex, number(String(word[..<cut])) != nil {
                unit = String(word[cut...]); word = String(word[..<cut]); step = 1
            }
            if let amount = number(word), let unit, let size = ["s": 1.0, "sec": 1, "secs": 1, "second": 1, "seconds": 1, "m": 60, "min": 60, "mins": 60, "minute": 60, "minutes": 60, "h": 3600, "hr": 3600, "hrs": 3600, "hour": 3600, "hours": 3600][unit] {
                seconds += amount * size
                for place in index..<(index + step) { used.insert(place) }
                index += step
            } else { index += 1 }
        }
        guard seconds >= 1, seconds <= 86_400 else { return nil }
        let rest = list.enumerated().filter { !used.contains($0.offset) }.map(\.element)
        return (Int(seconds), rest.joined(separator: " "))
    }

    static func timer(_ tidy: String, original: String, now: Date) -> Job? {
        let remind = tidy.hasPrefix("remind me") || tidy.hasPrefix("reminder")
        let timing = tidy.hasPrefix("timer") || tidy.hasPrefix("set a timer") || tidy.hasPrefix("set timer") || tidy.hasPrefix("start a timer") || tidy.hasPrefix("start timer") || tidy.hasPrefix("countdown") || tidy.hasSuffix(" timer") || tidy.hasPrefix("set an alarm") || tidy.hasPrefix("alarm")
        guard remind || timing else { return nil }
        // Keep the capital letters a person used, for the label.
        let spoken = original.split(whereSeparator: { $0 == " " || $0.isNewline }).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " .?!"))
        func label(_ rest: String) -> String {
            let small: Set<String> = ["timer", "timers", "set", "start", "a", "an", "for", "in", "remind", "reminder", "me", "to", "and", "of", "countdown", "alarm", "at", "that", "about", "please", "my", "called"]
            var list = rest.split(separator: " ").map(String.init)
            while let first = list.first, small.contains(first) { list.removeFirst() }
            while let last = list.last, ["in", "for", "at", "timer", "and", "a", "an"].contains(last) { list.removeLast() }
            let found = list.joined(separator: " ")
            guard !found.isEmpty else { return "" }
            if let range = spoken.range(of: found, options: .caseInsensitive) { let own = String(spoken[range]); return own.prefix(1).uppercased() + own.dropFirst() }
            return found.prefix(1).uppercased() + found.dropFirst()
        }
        if let made = length(tidy) { return .timer(seconds: made.seconds, label: label(made.rest)) }
        // "remind me at 5 pm to call Rahul"
        guard let at = tidy.range(of: #"\bat \d{1,2}([:.]\d{2})? ?(am|pm)?\b"#, options: .regularExpression) else { return nil }
        let clock = String(tidy[at]).dropFirst(3).replacingOccurrences(of: ".", with: ":")
        let numbers = clock.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard var hour = numbers.first, hour < 24 else { return nil }
        let minute = numbers.count > 1 ? numbers[1] : 0
        if clock.hasSuffix("pm"), hour < 12 { hour += 12 }
        if clock.hasSuffix("am"), hour == 12 { hour = 0 }
        let calendar = Calendar.current
        guard minute < 60, var when = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) else { return nil }
        // "at 5" in the afternoon means 5 pm, not 5 tomorrow morning.
        if when <= now, !clock.hasSuffix("am"), !clock.hasSuffix("pm"), hour < 12, let later = calendar.date(byAdding: .hour, value: 12, to: when), later > now { when = later }
        if when <= now { when = calendar.date(byAdding: .day, value: 1, to: when) ?? when }
        return .timer(seconds: max(1, Int(when.timeIntervalSince(now).rounded())), label: label(tidy.replacingCharacters(in: at, with: "")))
    }

    /// 600 -> "10:00", 5400 -> "1:30:00".
    static func clock(_ seconds: Int) -> String {
        let value = max(0, seconds)
        return value >= 3600 ? String(format: "%d:%02d:%02d", value / 3600, value / 60 % 60, value % 60) : String(format: "%d:%02d", value / 60, value % 60)
    }
    static func spokenLength(_ seconds: Int) -> String {
        let format = DateComponentsFormatter()
        format.allowedUnits = [.hour, .minute, .second]
        format.unitsStyle = .full
        format.maximumUnitCount = 2
        return format.string(from: TimeInterval(seconds)) ?? clock(seconds)
    }
}

// MARK: - Doing it

@MainActor enum KDHandyRunner {
    /// Does what the sentence asked and gives back the words to show. Nil when the sentence is about something else.
    static func run(_ spoken: String) -> String? {
        // The Poster and Invoice tools: the same window, with nothing filled in yet.
        if let made = KDMade.heard(spoken, tidy: KDUnderstand.tidy(spoken)) { KDMadeTray.shared.show(made, app: nil); return nil }
        guard let job = KDHandy.read(spoken) else { return nil }
        switch job {
        case .answer(let answer, _):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(answer, forType: .string)
            return answer + ", copied"
        case .timer(let seconds, let label):
            KDTimers.shared.add(seconds: seconds, label: label)
            return (label.isEmpty ? "Timer" : label) + " in " + KDHandy.spokenLength(seconds)
        case .stopTimers: KDTimers.shared.removeAll(); return "Timers stopped"
        case .pickColour: KDMacTools.pickColour(); return "Point at any colour"
        case .screenText: KDMacTools.screenText(); return "Drag over the words"
        case .awake(let on): KDMacTools.keepAwake(on); return on ? "Staying awake" : "Can sleep again"
        }
    }

    /// The row under the box on Today while a person types: what Return will do.
    static func preview(_ typed: String) -> (symbol: String, title: String, line: String)? {
        guard let job = KDHandy.read(typed) else { return nil }
        switch job {
        case .answer(let answer, let about): return ("equal", answer, about == "Converted" ? "Press Return to copy it" : about.prefix(1).uppercased() + about.dropFirst() + ". Return copies it")
        case .timer(let seconds, let label): return ("timer", label.isEmpty ? "Timer, " + KDHandy.spokenLength(seconds) : label, label.isEmpty ? "Press Return to start it" : "Rings in " + KDHandy.spokenLength(seconds) + ". Press Return to start")
        case .stopTimers: return ("timer", "Stop every timer", "Press Return")
        case .pickColour: return ("eyedropper", "Pick a colour", "Press Return, then click any colour on the screen")
        case .screenText: return ("text.viewfinder", "Copy text from the screen", "Press Return, then drag over the words")
        case .awake(let on): return ("cup.and.saucer", on ? "Keep this Mac awake" : "Let this Mac sleep", "Press Return")
        }
    }
}

/// Words another page wants in the box on Today.
@MainActor final class KDTodayWords: ObservableObject {
    static let shared = KDTodayWords()
    @Published var words = ""
}

// MARK: - Timers

/// Timers and reminders. They keep their end time, so they are still right after KeyDo is opened again.
@MainActor final class KDTimers: ObservableObject {
    static let shared = KDTimers()
    struct Item: Codable, Identifiable, Equatable {
        var id = UUID()
        var label: String
        var end: Date
        var total: Int
        var title: String { label.isEmpty ? "Timer" : label }
    }
    private static let key = "keydoTimers"
    @Published private(set) var items: [Item] = []
    /// Changes every second while a timer runs, so the island and the pages count down.
    @Published private(set) var now = Date()
    private var clock: Timer?
    private var bell: NSSound?

    private init() {
        if let data = UserDefaults.standard.data(forKey: KDTimers.key), let saved = try? JSONDecoder().decode([Item].self, from: data) {
            items = saved.filter { $0.end > Date().addingTimeInterval(-3600) }
        }
        run()
    }

    var next: Item? { items.min { $0.end < $1.end } }
    func left(_ item: Item) -> Int { max(0, Int(item.end.timeIntervalSince(now).rounded(.up))) }

    func add(seconds: Int, label: String) {
        now = Date()
        items.append(Item(label: label, end: now.addingTimeInterval(TimeInterval(seconds)), total: seconds))
        save(); run()
    }
    func remove(_ item: Item) { items.removeAll { $0.id == item.id }; save(); run() }
    func removeAll() { items = []; save(); run() }

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(items), forKey: KDTimers.key) }

    private func run() {
        guard !items.isEmpty else { clock?.invalidate(); clock = nil; return }
        guard clock == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { _ in MainActor.assumeIsolated { KDTimers.shared.tick() } }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
    }

    private func tick() {
        now = Date()
        let over = items.filter { $0.end <= now }
        guard !over.isEmpty else { return }
        items.removeAll { $0.end <= now }
        save(); run()
        ring()
        PillCenter.shared.ring(over.map(\.title).joined(separator: ", "))
    }

    private func ring() {
        bell = NSSound(named: "Glass")
        bell?.play()
        for wait in [1.1, 2.2] { DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in MainActor.assumeIsolated { self?.bell?.stop(); self?.bell?.play() } } }
    }
}

// MARK: - The shelf

/// Files dropped on the notch wait here until they are needed. KeyDo keeps their place, not a copy: nothing is moved or changed.
@MainActor final class KDShelf: ObservableObject {
    static let shared = KDShelf()
    private static let key = "keydoShelf"
    @Published private(set) var files: [URL] = []

    private init() {
        files = (UserDefaults.standard.stringArray(forKey: KDShelf.key) ?? []).map { URL(fileURLWithPath: $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) && !$0.path.hasPrefix(NSTemporaryDirectory()) }
    }

    func add(_ urls: [URL]) {
        for url in urls where url.isFileURL && !files.contains(url) { files.append(url) }
        if files.count > 12 { files.removeFirst(files.count - 12) }
        save()
    }
    func remove(_ url: URL) { files.removeAll { $0 == url }; save() }
    func clear() { files = []; save() }
    private func save() { UserDefaults.standard.set(files.map(\.path), forKey: KDShelf.key) }

    /// Puts the files themselves on the clipboard, to paste in Finder or a message.
    func copyAll() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(files.map { $0 as NSURL })
    }
    func airDrop() {
        guard !files.isEmpty, let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: files) else { NSSound.beep(); return }
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: files)
    }
}

// MARK: - Things the Mac does

@MainActor enum KDMacTools {
    private static var awake: NSObjectProtocol?
    private static var sampler: NSColorSampler?
    static var isAwake: Bool { awake != nil }

    static func keepAwake(_ on: Bool) {
        if let awake { ProcessInfo.processInfo.endActivity(awake) }
        awake = on ? ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .idleSystemSleepDisabled], reason: "Asked for in KeyDo") : nil
        PillCenter.shared.objectWillChange.send()
        PillCenter.shared.done(on ? "Staying awake" : "Can sleep again")
    }

    /// The system's own magnifier. The colour is copied as #RRGGBB.
    static func pickColour() {
        let tool = NSColorSampler()
        sampler = tool
        tool.show { colour in
            MainActor.assumeIsolated {
                sampler = nil
                guard let rgb = colour?.usingColorSpace(.sRGB) else { return }
                let hex = String(format: "#%02X%02X%02X", Int((rgb.redComponent * 255).rounded()), Int((rgb.greenComponent * 255).rounded()), Int((rgb.blueComponent * 255).rounded()))
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(hex, forType: .string)
                PillCenter.shared.done(hex)
            }
        }
    }

    /// Drag a box over anything on the screen and its words are copied. The picture itself is thrown away.
    static func screenText() {
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            PillCenter.shared.say("Allow Screen Recording for KeyDo, then try again.")
            if let page = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(page) }
            return
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("keydo-read-" + UUID().uuidString + ".png")
        Task { @MainActor in
            let text = await Task.detached(priority: .userInitiated) { () -> String? in
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                process.arguments = ["-i", "-x", file.path]
                do { try process.run() } catch { return nil }
                process.waitUntilExit()
                defer { try? FileManager.default.removeItem(at: file) }
                guard let image = NSImage(contentsOf: file)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
                return TextExtractor.recognize(image)
            }.value
            guard let text else { return }
            guard !text.isEmpty else { PillCenter.shared.say("There were no words in that part."); return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            PillCenter.shared.done("Text copied")
        }
    }
}

// MARK: - Starting a timer by hand

@MainActor struct KDTimerPicker: View {
    var close: () -> Void
    @ObservedObject private var timers = KDTimers.shared
    @State private var words = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Timer").font(ZervaFonts.text(19, .bold)).foregroundStyle(Butter.cocoa)
            HStack(spacing: 6) {
                ForEach([5, 10, 25, 60], id: \.self) { minutes in
                    Button(minutes == 60 ? "1 hour" : "\(minutes) min") { timers.add(seconds: minutes * 60, label: words.trimmingCharacters(in: .whitespaces)); close() }.buttonStyle(.kdBordered)
                }
            }
            KDField(prompt: "Or say it: 40 minutes to check the oven", text: $words).onSubmit(start)
            ForEach(timers.items) { item in
                HStack(spacing: 10) {
                    Text(KDHandy.clock(timers.left(item))).font(ZervaFonts.text(17, .bold)).monospacedDigit().foregroundStyle(Butter.cocoa)
                    Text(item.title).font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                    Spacer(minLength: 8)
                    Button("Stop") { timers.remove(item) }.buttonStyle(.kdBordered).controlSize(.small)
                }
            }
        }
        .padding(18).frame(width: 360)
        .background(Butter.surface)
    }

    private func start() {
        guard case .timer(let seconds, let label)? = KDHandy.timer("timer " + KDHandy.tidy(words), original: words, now: Date()) else { return }
        timers.add(seconds: seconds, label: label)
        close()
    }
}
