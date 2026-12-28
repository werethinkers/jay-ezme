// My words: the names and things in a person's life (family, drivers, vendors, places, activities, websites, reels).
// KeyDo asks for them the first time it starts, matches them in what is copied, suggests shortcut names from them,
// learns new words from repeated copies, and feeds the Clipboard dashboard. Everything stays on this Mac, and every word can be renamed.
import SwiftUI
import AppKit

struct LifeWord: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var word: String
    var category: String
    var hits: Int = 0
}

@MainActor
final class LifeWords: ObservableObject {
    static let shared = LifeWords()
    static let askedKey = "keydoLifeWordsAsked"
    static let storeKey = "keydoLifeWords"
    static let categories = ["People and family", "Drivers and vendors", "Places", "Activities", "Websites and apps", "Reels and creators", "Other"]
    static let examples: [String: String] = [
        "People and family": "Liam, Emma, Mom, Mr. Brooks",
        "Drivers and vendors": "Sam the driver, Alex the electrician, Corner Bakery",
        "Places": "Indore, office, Vijay Nagar",
        "Activities": "yoga, cricket, invoice, meeting",
        "Websites and apps": "ezyourlife.com, Zoho, Amazon",
        "Reels and creators": "instagram reels, travel reel, cooking",
        "Other": "anything else you copy often"
    ]

    @Published var items: [LifeWord] = [] { didSet { save() } }

    init() {
        if let data = UserDefaults.standard.data(forKey: LifeWords.storeKey), let saved = try? JSONDecoder().decode([LifeWord].self, from: data) { items = saved }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: LifeWords.storeKey) }
    }

    func word(_ id: String) -> LifeWord? { items.first { $0.id == id } }

    @discardableResult func add(_ raw: String, category: String) -> Bool {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !items.contains(where: { $0.word.caseInsensitiveCompare(clean) == .orderedSame }) else { return false }
        items.append(LifeWord(word: clean, category: category))
        return true
    }

    @discardableResult func addList(_ text: String, category: String) -> Int {
        var added = 0
        for part in text.components(separatedBy: CharacterSet(charactersIn: ",\n;")) where add(part, category: category) { added += 1 }
        return added
    }

    func rename(_ id: String, to name: String) {
        guard let at = items.firstIndex(where: { $0.id == id }) else { return }
        items[at].word = name
    }

    func remove(_ id: String) { items.removeAll { $0.id == id } }

    /// The words found in a piece of text.
    func match(_ text: String) -> [LifeWord] {
        let lowered = text.lowercased()
        if lowered.isEmpty { return [] }
        return items.filter { item in
            let word = item.word.lowercased()
            if word.isEmpty { return false }
            if word.count < 3 {
                return lowered.range(of: "(^|[^a-z0-9])" + NSRegularExpression.escapedPattern(for: word) + "($|[^a-z0-9])", options: .regularExpression) != nil
            }
            return lowered.contains(word)
        }
    }

    func noteHits(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        for id in ids { if let at = items.firstIndex(where: { $0.id == id }) { items[at].hits += 1 } }
    }

    // MARK: Learning

    private static let common: Set<String> = ["the", "this", "that", "and", "for", "with", "from", "hello", "thanks", "thank", "dear", "regards", "please", "sir", "madam", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december", "http", "https", "www", "have", "will", "your", "you", "our", "are", "was", "not", "but", "can", "all", "new", "yes"]

    /// Words and websites copied three or more times that are not in My words yet.
    func suggestions(from entries: [ClipboardEntry]) -> [(word: String, count: Int, category: String)] {
        var counts: [String: Int] = [:]
        var display: [String: String] = [:]
        var isSite: Set<String> = []
        for entry in entries where !entry.isImage {
            var seen = Set<String>()
            if entry.isLink, let host = URL(string: entry.text.trimmingCharacters(in: .whitespacesAndNewlines))?.host {
                let site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
                let key = site.lowercased()
                seen.insert(key); display[key] = site; isSite.insert(key)
            } else if entry.text.count <= 240 {
                for token in entry.text.components(separatedBy: CharacterSet.letters.inverted) where token.count >= 3 && token.count <= 20 {
                    guard let first = token.first, first.isUppercase, token.dropFirst().allSatisfy({ $0.isLowercase }) else { continue }
                    let key = token.lowercased()
                    if LifeWords.common.contains(key) { continue }
                    seen.insert(key); display[key] = token
                }
            }
            for key in seen { counts[key, default: 0] += 1 }
        }
        let known = Set(items.map { $0.word.lowercased() })
        return counts.filter { $0.value >= 3 && !known.contains($0.key) }
            .sorted { $0.value > $1.value }.prefix(8)
            .map { (word: display[$0.key] ?? $0.key, count: $0.value, category: isSite.contains($0.key) ? "Websites and apps" : "Other") }
    }
}

extension ClipboardEntry {
    /// Reels and short videos, recognised by the address.
    var isReel: Bool {
        let t = text.lowercased()
        return t.contains("instagram.com/reel") || t.contains("youtube.com/shorts") || t.contains("facebook.com/reel") || t.contains("tiktok.com") || t.contains("instagram.com/reels")
    }
}

/// The sheet that asks for words the first time and lets the person rename, add and remove them later.
struct LifeWordsSheet: View {
    var first: Bool
    var done: () -> Void
    @ObservedObject private var words = LifeWords.shared
    @State private var pending: [String: String] = [:]

    private func binding(_ category: String) -> Binding<String> {
        Binding(get: { pending[category] ?? "" }, set: { pending[category] = $0 })
    }

    private func commit() {
        for (category, text) in pending { words.addList(text, category: category) }
        pending = [:]
    }

    private func section(_ category: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(category).font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
            ForEach(words.items.filter { $0.category == category }) { item in
                HStack(spacing: 8) {
                    TextField("Word", text: Binding(get: { item.word }, set: { words.rename(item.id, to: $0) }))
                        .textFieldStyle(.plain).font(KeyDoType.body).foregroundStyle(Butter.cocoa)
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    if item.hits > 0 { Text("\(item.hits) copies").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted) }
                    Button { words.remove(item.id) } label: { Image(systemName: "trash") }.buttonStyle(.kdPress).foregroundStyle(Butter.inkMuted).help("Remove")
                }
            }
            TextField(LifeWords.examples[category] ?? "", text: binding(category))
                .textFieldStyle(.plain).font(KeyDoType.body).foregroundStyle(Butter.cocoa)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(Butter.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Butter.cocoa.opacity(0.2)))
                .onSubmit { commit() }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(first ? "Tell KeyDo the words of your life" : "My words").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
            Text("Names, family, drivers and vendors, places, activities, websites, reels and creators. Separate them with commas. When you copy text, a picture or a reel link near these words, KeyDo suggests names and shortcuts and learns your patterns. You can rename or remove any word later. This stays on this Mac.")
                .font(KeyDoType.small).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(LifeWords.categories, id: \.self) { section($0) }
                }
            }
            .frame(height: 380)
            HStack {
                if first { Button("Skip for now") { UserDefaults.standard.set(true, forKey: LifeWords.askedKey); done() } }
                Spacer()
                Button(first ? "Save my words" : "Done") { commit(); UserDefaults.standard.set(true, forKey: LifeWords.askedKey); done() }
                    .buttonStyle(.kdProminent).tint(Butter.coral)
            }
        }
        .padding(20).frame(width: 620)
        .background(Butter.cream)
        .environment(\.colorScheme, Butter.scheme)
    }
}

/// Top bar button for My words. The first time KeyDo starts it opens by itself, after What's new has been dealt with.
struct LifeWordsButton: View {
    @State private var showing = false
    @State private var first = false

    var body: some View {
        Button { first = false; showing = true } label: {
            Image(systemName: "text.book.closed").font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.cocoa).padding(5)
        }
        .buttonStyle(.kdPress)
        .help("My words: names and things KeyDo watches for in what you copy")
        .sheet(isPresented: $showing) { LifeWordsSheet(first: first, done: { showing = false }) }
        .onAppear { schedule(attempt: 0) }
    }

    private func schedule(attempt: Int) {
        if UserDefaults.standard.bool(forKey: LifeWords.askedKey) { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + (attempt == 0 ? 5 : 10)) {
            if UserDefaults.standard.bool(forKey: LifeWords.askedKey) || showing { return }
            let whatsNewDone = UserDefaults.standard.bool(forKey: KeyDoTour.skipKey) || UserDefaults.standard.string(forKey: KeyDoTour.seenKey) == KeyDoTour.versionKey || KeyDoTour.notes.isEmpty
            if whatsNewDone || attempt >= 4 { first = true; showing = true } else { schedule(attempt: attempt + 1) }
        }
    }
}

// MARK: - Clipboard dashboard

struct ClipboardDashboardView: View {
    @ObservedObject private var store = KeyDoClipboard.shared
    @ObservedObject private var words = LifeWords.shared
    @State private var kind = "All"
    @State private var app = "All"
    @State private var wordID = "All"
    @State private var period = "All"
    @State private var range = "All"
    @State private var showWords = false
    @State private var notice = ""

    private func kindName(_ entry: ClipboardEntry) -> String { entry.isReel ? "reel" : ClipClassifier.kind(of: entry).rawValue }

    private var filtered: [ClipboardEntry] {
        let since: Date? = {
            switch range {
            case "Today": return Calendar.current.startOfDay(for: Date())
            case "7 days": return Calendar.current.date(byAdding: .day, value: -7, to: Date())
            case "30 days": return Calendar.current.date(byAdding: .day, value: -30, to: Date())
            default: return nil
            }
        }()
        return store.openEntries.filter { entry in
            if let since, entry.date < since { return false }
            if kind != "All" && kindName(entry) != kind { return false }
            if app != "All" && entry.app != app { return false }
            if period != "All" && ClipContext.period(of: entry.date) != period { return false }
            if wordID != "All" && !entry.wordIDs.contains(wordID) { return false }
            return true
        }
    }

    private func counts(_ keys: [String]) -> [(name: String, count: Int)] {
        var table: [String: Int] = [:]
        for key in keys where !key.isEmpty { table[key, default: 0] += 1 }
        return table.map { (name: $0.key, count: $0.value) }.sorted { $0.count > $1.count }
    }

    private func tile(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
            Text(title).font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
        }
        .padding(12).frame(minWidth: 110, alignment: .leading)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func bars(_ title: String, _ rows: [(name: String, count: Int)], limit: Int = 6) -> some View {
        let top = Array(rows.prefix(limit))
        let biggest = max(top.first?.count ?? 1, 1)
        return VStack(alignment: .leading, spacing: 4) {
            Text(title).font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
            if top.isEmpty { Text("Nothing for this filter.").font(KeyDoType.small).foregroundStyle(Butter.inkMuted) }
            ForEach(top, id: \.name) { row in
                HStack(spacing: 8) {
                    Text(row.name).font(KeyDoType.small).foregroundStyle(Butter.cocoa).frame(width: 130, alignment: .leading).lineLimit(1)
                    RoundedRectangle(cornerRadius: 3).fill(Butter.coral).frame(width: max(6, 180 * CGFloat(row.count) / CGFloat(biggest)), height: 10)
                    Text("\(row.count)").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                }
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func menu(_ title: String, _ selection: Binding<String>, _ options: [String]) -> some View {
        Picker(title, selection: selection) { ForEach(options, id: \.self) { Text($0).tag($0) } }
            .pickerStyle(.menu).frame(width: 190)
    }

    private var filters: some View {
        let apps = ["All"] + Array(Set(store.openEntries.map { $0.app }.filter { !$0.isEmpty })).sorted()
        let kinds = ["All"] + ClipKind.allCases.map { $0.rawValue } + ["reel"]
        return HStack(spacing: 10) {
            menu("Type", $kind, kinds)
            menu("App", $app, apps)
            menu("Time", $period, ["All", "Morning", "Afternoon", "Evening", "Night"])
            menu("When", $range, ["All", "Today", "7 days", "30 days"])
            Picker("Word", selection: $wordID) {
                Text("All words").tag("All")
                ForEach(words.items) { Text($0.word).tag($0.id) }
            }.pickerStyle(.menu).frame(width: 190)
            if kind != "All" || app != "All" || period != "All" || range != "All" || wordID != "All" {
                Button("Clear filters") { kind = "All"; app = "All"; period = "All"; range = "All"; wordID = "All" }
            }
        }
    }

    private var learned: some View {
        let found = words.suggestions(from: store.openEntries)
        return VStack(alignment: .leading, spacing: 6) {
            Text("Words KeyDo noticed").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
            if found.isEmpty { Text("When you copy the same name or website three times, it is suggested here.").font(KeyDoType.small).foregroundStyle(Butter.inkMuted) }
            ForEach(found, id: \.word) { item in
                HStack {
                    Text(item.word).font(KeyDoType.body).foregroundStyle(Butter.cocoa)
                    Text("\(item.count) copies \u{00B7} \(item.category)").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                    Spacer()
                    Button("Add to My words") { words.add(item.word, category: item.category) }.buttonStyle(.kdBordered)
                }
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func row(_ entry: ClipboardEntry) -> some View {
        let names = entry.wordIDs.compactMap { words.word($0)?.word }
        return HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.isImage ? "Picture" : String(entry.text.prefix(90)).replacingOccurrences(of: "\n", with: " ")).font(KeyDoType.body).foregroundStyle(Butter.cocoa).lineLimit(1)
                Text([entry.app, ClipContext.period(of: entry.date), entry.date.formatted(date: .abbreviated, time: .shortened)].filter { !$0.isEmpty }.joined(separator: " \u{00B7} "))
                    .font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                if !names.isEmpty { Text("Words: " + names.joined(separator: ", ")).font(KeyDoType.caption).foregroundStyle(Butter.coralInk) }
            }
            Spacer()
            if !names.isEmpty {
                Button("Shortcut") {
                    if let key = store.addShortcut(entry) { notice = "Shortcut \(key) saved." } else { notice = "Could not save the shortcut." }
                }.buttonStyle(.kdBordered).help("Make a shortcut named from your word")
            }
            Button { store.copy(entry) } label: { Image(systemName: "doc.on.doc") }.buttonStyle(.kdPress).foregroundStyle(Butter.coral).help("Copy again")
        }
        .padding(10).background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    var body: some View {
        let list = filtered
        let today = Calendar.current.startOfDay(for: Date())
        let week = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? today
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Clipboard dashboard").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
                    Spacer()
                    Button { showWords = true } label: { Label("My words", systemImage: "text.book.closed") }.buttonStyle(.kdBordered)
                }
                Text("What you copy, where, when and with which of your words. Use the filters to see a pattern.").font(KeyDoType.small).foregroundStyle(Butter.inkMuted)
                HStack(spacing: 10) {
                    tile("Saved in clipboard", store.openEntries.count)
                    tile("Today", store.openEntries.filter { $0.date >= today }.count)
                    tile("Last 7 days", store.openEntries.filter { $0.date >= week }.count)
                    tile("With my words", store.openEntries.filter { !$0.wordIDs.isEmpty }.count)
                    tile("Reels", store.openEntries.filter { $0.isReel }.count)
                    tile("Pinned", store.openEntries.filter { $0.pinned }.count)
                }
                filters
                Text("\(list.count) of \(store.openEntries.count) items match").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                HStack(alignment: .top, spacing: 12) {
                    bars("By type", counts(list.map { kindName($0) }))
                    bars("By app", counts(list.map { $0.app }))
                }
                HStack(alignment: .top, spacing: 12) {
                    bars("By time of day", counts(list.map { ClipContext.period(of: $0.date) }), limit: 4)
                    bars("By my word", counts(list.flatMap { $0.wordIDs.compactMap { words.word($0)?.word } }))
                }
                learned
                if !notice.isEmpty { Text(notice).font(KeyDoType.small).foregroundStyle(Butter.coral) }
                Text("Latest matches").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                ForEach(list.prefix(40)) { row($0) }
            }
            .padding(24).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Butter.cream)
        .sheet(isPresented: $showWords) { LifeWordsSheet(first: false, done: { showWords = false }) }
    }
}

/// Home dashboard card with links to the Clipboard history and the Clipboard dashboard.
struct ClipboardDashboardLinks: View {
    var go: (String) -> Void
    @ObservedObject private var store = KeyDoClipboard.shared
    @State private var showWords = false

    private func link(_ title: String, _ detail: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(Butter.coral).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                    Text(detail).font(KeyDoType.small).foregroundStyle(Butter.inkMuted)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Butter.inkMuted)
            }
            .padding(12).frame(maxWidth: .infinity)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
    }

    var body: some View {
        let today = Calendar.current.startOfDay(for: Date())
        let todayCount = store.openEntries.filter { $0.date >= today }.count
        return VStack(alignment: .leading, spacing: 8) {
            Text("Clipboard").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
            link("Clipboard history", "\(store.openEntries.count) saved, \(todayCount) today. Search and copy again.", "doc.on.clipboard") { go("Clipboard") }
            link("Clipboard dashboard", "Counts, patterns and filters by type, app, time and your words.", "chart.bar.xaxis") { go("Clipboard Dashboard") }
            link("My words", "The names and things KeyDo watches for in what you copy.", "text.book.closed") { showWords = true }
        }
        .sheet(isPresented: $showWords) { LifeWordsSheet(first: false, done: { showWords = false }) }
    }
}
