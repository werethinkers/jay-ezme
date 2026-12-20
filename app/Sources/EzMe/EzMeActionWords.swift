// Action words for the Daily Brief. KeyDo does not decide the command names: each time the Daily Brief opens it asks what word the
// person uses for a purpose (block the calendar, schedule a meeting, reply, follow up...), with four suggestions and a box to write their own.
// An answer is remembered only when the person ticks the consent box. Remembered words show up on the Daily Brief items they suit.
import SwiftUI

struct ActionPurpose: Identifiable {
    let id: String
    let title: String
    let options: [String]
    let keywords: [String]
    let template: String   // {item} is replaced by the Daily Brief item
}

struct ActionChoice: Codable, Identifiable, Equatable {
    var id: String          // the purpose id, or "custom-..." for a purpose the person wrote
    var title: String
    var word: String
    var uses: Int = 0
    var keywords: [String] = []
    var template: String = ""
}

enum ActionCatalog {
    static let all: [ActionPurpose] = [
        ActionPurpose(id: "block-calendar", title: "block my calendar", options: ["block", "hold", "busy", "calblock"], keywords: ["meeting", "call", "invite", "appointment", "event", "schedule", "calendar"], template: "Help me block time on my calendar for: {item}. Suggest the best slot and a short event title."),
        ActionPurpose(id: "schedule-meeting", title: "schedule a meeting", options: ["schedule", "meet", "book", "setup"], keywords: ["meeting", "meet", "discuss", "catch up", "call", "demo", "visit"], template: "Draft a short message to schedule a meeting about: {item}. Offer three time slots."),
        ActionPurpose(id: "reply-email", title: "reply to an email", options: ["reply", "email", "draft", "respond"], keywords: ["email", "mail", "re:", "question", "please", "request", "regards"], template: "Draft a clear, professional reply about: {item}."),
        ActionPurpose(id: "follow-up", title: "follow up", options: ["followup", "nudge", "remind", "chase"], keywords: ["invoice", "payment", "pending", "reminder", "due", "overdue", "waiting", "status"], template: "Write a polite follow-up about: {item}."),
        ActionPurpose(id: "call-back", title: "call someone back", options: ["callback", "ring", "dial", "phone"], keywords: ["missed call", "call", "whatsapp call", "phone"], template: "I missed this call: {item}. Help me plan what to say when I call back."),
        ActionPurpose(id: "summarize", title: "summarize", options: ["summarize", "tldr", "gist", "recap"], keywords: ["thread", "report", "update", "notes", "minutes", "group"], template: "Summarize into key points: {item}."),
        ActionPurpose(id: "next-steps", title: "decide the next steps", options: ["next-steps", "next", "todo", "act"], keywords: ["action", "decision", "pending", "urgent", "important", "deadline"], template: "Suggest the best next actions for: {item}."),
        ActionPurpose(id: "plan", title: "plan something", options: ["plan", "roadmap", "outline", "steps"], keywords: ["project", "event", "launch", "trip", "plan", "proposal"], template: "Build an actionable plan for: {item}."),
        ActionPurpose(id: "explain", title: "explain it simply", options: ["explain", "simple", "clarify", "eli5"], keywords: ["terms", "policy", "contract", "agreement", "notice"], template: "Explain this in simple words: {item}."),
        ActionPurpose(id: "research", title: "look something up", options: ["research", "lookup", "find", "dig"], keywords: ["company", "vendor", "quote", "offer", "profile"], template: "Research and give me the useful facts about: {item}.")
    ]

    static func purpose(_ id: String) -> ActionPurpose? { all.first { $0.id == id } }
}

@MainActor
final class ActionWords: ObservableObject {
    static let shared = ActionWords()
    private static let choicesKey = "keydoActionChoices"
    private static let askedKey = "keydoActionAskedDay"

    @Published private(set) var choices: [ActionChoice] = []
    /// purpose id -> the day it was last asked (answered or "not now"), so every visit brings new questions.
    @Published private var asked: [String: String] = [:]

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.choicesKey), let saved = try? JSONDecoder().decode([ActionChoice].self, from: data) { choices = saved }
        asked = (UserDefaults.standard.dictionary(forKey: Self.askedKey) as? [String: String]) ?? [:]
    }

    private func save() {
        if let data = try? JSONEncoder().encode(choices) { UserDefaults.standard.set(data, forKey: Self.choicesKey) }
        UserDefaults.standard.set(asked, forKey: Self.askedKey)
    }

    private var today: String { Date().formatted(.iso8601.year().month().day()) }

    func choice(_ id: String) -> ActionChoice? { choices.first { $0.id == id } }

    /// Purposes not answered yet and not asked today, most suitable for today's items first. At most `limit`.
    func questions(for items: [BriefItem], limit: Int = 2) -> [ActionPurpose] {
        let pool = ActionCatalog.all.filter { choice($0.id) == nil && asked[$0.id] != today }
        func fit(_ purpose: ActionPurpose) -> Int {
            items.reduce(0) { sum, item in
                let text = (item.title + " " + item.detail + " " + item.source).lowercased()
                return sum + (purpose.keywords.contains { text.contains($0) } ? 1 : 0)
            }
        }
        return Array(pool.sorted { fit($0) > fit($1) }.prefix(limit))
    }

    /// consented: the person ticked "Remember my choice". Without it nothing is stored except that it was asked today.
    func answer(_ purpose: ActionPurpose, word: String, consented: Bool) {
        let clean = word.trimmingCharacters(in: CharacterSet(charactersIn: "/ ").union(.whitespacesAndNewlines))
        asked[purpose.id] = today
        if consented, !clean.isEmpty {
            choices.removeAll { $0.id == purpose.id }
            choices.append(ActionChoice(id: purpose.id, title: purpose.title, word: clean, keywords: purpose.keywords, template: purpose.template))
        }
        save()
    }

    func notNow(_ purpose: ActionPurpose) { asked[purpose.id] = today; save() }

    func addCustom(purpose: String, word: String) {
        let title = purpose.trimmingCharacters(in: .whitespacesAndNewlines)
        let clean = word.trimmingCharacters(in: CharacterSet(charactersIn: "/ ").union(.whitespacesAndNewlines))
        guard !title.isEmpty, !clean.isEmpty else { return }
        let words = title.lowercased().split(separator: " ").map(String.init).filter { $0.count > 3 }
        choices.append(ActionChoice(id: "custom-" + UUID().uuidString, title: title, word: clean, keywords: words, template: "Help me with \(title): {item}."))
        save()
    }

    func rename(_ id: String, to word: String) {
        guard let at = choices.firstIndex(where: { $0.id == id }) else { return }
        choices[at].word = word.trimmingCharacters(in: CharacterSet(charactersIn: "/ ").union(.whitespacesAndNewlines))
        save()
    }

    func forget(_ id: String) { choices.removeAll { $0.id == id }; save() }

    /// Remembered words that suit an item: words in its text first, then the ones used most. At most three.
    func suggestions(for item: BriefItem) -> [ActionChoice] {
        let text = (item.title + " " + item.detail + " " + item.source).lowercased()
        let suited = choices.filter { choice in choice.keywords.contains { text.contains($0) } }
        return Array(suited.sorted { $0.uses > $1.uses }.prefix(3))
    }

    /// Sends the purpose's prompt for this item to the Prompt Builder and counts the use, so the most used words rise.
    func use(_ choice: ActionChoice, on item: BriefItem) {
        if let at = choices.firstIndex(where: { $0.id == choice.id }) { choices[at].uses += 1; save() }
        PromptPrefill.pending = choice.template.replacingOccurrences(of: "{item}", with: item.title + (item.detail.isEmpty ? "" : " (" + item.detail + ")"))
        NotificationCenter.default.post(name: .keydoPromptFill, object: nil)
    }
}

/// The question card at the top of the Daily Brief.
struct ActionWordsCard: View {
    let items: [BriefItem]
    @ObservedObject private var words = ActionWords.shared
    @State private var picked: [String: String] = [:]
    @State private var typed: [String: String] = [:]
    @State private var consent: [String: Bool] = [:]
    @State private var customPurpose = ""
    @State private var customWord = ""
    @State private var showMine = false

    private func chosen(_ purpose: ActionPurpose) -> String {
        let own = (typed[purpose.id] ?? "").trimmingCharacters(in: .whitespaces)
        return own.isEmpty ? (picked[purpose.id] ?? "") : own
    }

    private func question(_ purpose: ActionPurpose) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What word do you use to \(purpose.title)?").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
            HStack(spacing: 8) {
                ForEach(purpose.options, id: \.self) { option in
                    let on = picked[purpose.id] == option && (typed[purpose.id] ?? "").isEmpty
                    Button { picked[purpose.id] = option; typed[purpose.id] = "" } label: {
                        Text(option).font(KeyDoType.small).foregroundStyle(Butter.cocoa)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(on ? Butter.honey : Butter.surface, in: Capsule())
                            .overlay(Capsule().stroke(on ? Butter.coral : Butter.cocoa.opacity(0.25), lineWidth: on ? 2 : 1))
                    }.buttonStyle(.kdPress)
                }
                TextField("or write your own", text: Binding(get: { typed[purpose.id] ?? "" }, set: { typed[purpose.id] = $0 }))
                    .textFieldStyle(.plain).font(KeyDoType.small).foregroundStyle(Butter.cocoa)
                    .padding(.horizontal, 10).padding(.vertical, 6).frame(width: 170)
                    .background(Butter.surface, in: Capsule()).overlay(Capsule().stroke(Butter.cocoa.opacity(0.25)))
            }
            HStack {
                Toggle(isOn: Binding(get: { consent[purpose.id] ?? false }, set: { consent[purpose.id] = $0 })) {
                    Text("Remember my choice and learn from it").font(KeyDoType.small).foregroundStyle(Butter.cocoa)
                }.toggleStyle(.checkbox)
                Spacer()
                Button("Not now") { words.notNow(purpose) }
                Button("Save") { words.answer(purpose, word: chosen(purpose), consented: consent[purpose.id] ?? false) }
                    .buttonStyle(.borderedProminent).tint(Butter.coral).disabled(chosen(purpose).isEmpty)
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var mine: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(words.choices) { choice in
                HStack(spacing: 8) {
                    Text(choice.title).font(KeyDoType.small).foregroundStyle(Butter.cocoa).frame(width: 200, alignment: .leading).lineLimit(1)
                    TextField("word", text: Binding(get: { choice.word }, set: { words.rename(choice.id, to: $0) }))
                        .textFieldStyle(.plain).font(KeyDoType.small).foregroundStyle(Butter.cocoa)
                        .padding(.horizontal, 8).padding(.vertical, 4).frame(width: 140)
                        .background(Butter.cream, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    if choice.uses > 0 { Text("used \(choice.uses)\u{00D7}").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted) }
                    Spacer()
                    Button { words.forget(choice.id) } label: { Image(systemName: "trash") }.buttonStyle(.kdPress).foregroundStyle(Butter.inkMuted)
                }
            }
            Text("Add a purpose of your own").font(KeyDoType.small).foregroundStyle(Butter.inkMuted)
            HStack(spacing: 8) {
                TextField("for example blocking the calendar, or sending a quote", text: $customPurpose)
                    .textFieldStyle(.plain).font(KeyDoType.small).foregroundStyle(Butter.cocoa)
                    .padding(.horizontal, 10).padding(.vertical, 6).background(Butter.cream, in: Capsule())
                TextField("your word", text: $customWord).textFieldStyle(.plain).font(KeyDoType.small).foregroundStyle(Butter.cocoa)
                    .padding(.horizontal, 10).padding(.vertical, 6).frame(width: 130).background(Butter.cream, in: Capsule())
                Button("Add") { words.addCustom(purpose: customPurpose, word: customWord); customPurpose = ""; customWord = "" }
                    .disabled(customPurpose.trimmingCharacters(in: .whitespaces).isEmpty || customWord.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    var body: some View {
        let pending = words.questions(for: items)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Your action words", systemImage: "text.cursor").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
                Spacer()
                Button(showMine ? "Hide mine" : "My words (\(words.choices.count))") { showMine.toggle() }.buttonStyle(.bordered)
            }
            Text("You choose the words. KeyDo suggests four for each purpose, or write your own, and remembers a choice only when you tick the box.")
                .font(KeyDoType.small).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
            ForEach(pending) { question($0) }
            if pending.isEmpty && !showMine { Text("No new questions today. Open My words to change or add words.").font(KeyDoType.small).foregroundStyle(Butter.inkMuted) }
            if showMine { mine }
        }
    }
}

/// Chips under a Daily Brief item: the remembered words that suit it. Tapping one sends its prompt to the Prompt Builder.
struct ActionChips: View {
    let item: BriefItem
    @ObservedObject private var words = ActionWords.shared

    var body: some View {
        let chips = words.suggestions(for: item)
        if !chips.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "sparkle").font(.system(size: 10)).foregroundStyle(Butter.coral)
                ForEach(chips) { choice in
                    Button { words.use(choice, on: item) } label: {
                        Text("/" + choice.word).font(KeyDoType.caption).foregroundStyle(Butter.cocoa)
                            .padding(.horizontal, 9).padding(.vertical, 3)
                            .background(Butter.honey.opacity(0.7), in: Capsule()).overlay(Capsule().stroke(Butter.coral, lineWidth: 1))
                    }.buttonStyle(.kdPress).help(choice.title)
                }
                Spacer(minLength: 0)
            }
        }
    }
}
