// Clipboard: Next actions. KeyDo works out what a copy is (link, picture, email, phone, number, date, file, code, text),
// suggests what to do next with it, learns which actions you pick for each kind, and can turn a copy into a task.
// Everything runs on this Mac.
import SwiftUI
import AppKit

extension Notification.Name {
    static let keydoPromptFill = Notification.Name("KeyDoPromptFill")
}

/// Text waiting for the Prompt Builder (sent from the Clipboard page).
enum PromptPrefill {
    @MainActor static var pending: String?
}

// MARK: - What was copied

enum ClipKind: String, CaseIterable {
    case image, link, email, phone, number, date, file, code, longText, text

    var title: String {
        switch self {
        case .image: return "a picture"
        case .link: return "a link"
        case .email: return "an email address"
        case .phone: return "a phone number"
        case .number: return "a number or amount"
        case .date: return "a date or time"
        case .file: return "a file on your Mac"
        case .code: return "code"
        case .longText: return "a long text"
        case .text: return "a short text"
        }
    }

    var icon: String {
        switch self {
        case .image: return "photo"
        case .link: return "link"
        case .email: return "envelope"
        case .phone: return "phone"
        case .number: return "number"
        case .date: return "calendar"
        case .file: return "doc"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .longText: return "text.alignleft"
        case .text: return "text.quote"
        }
    }

    var tint: Color {
        switch self {
        case .image: return Color(wishHex: "#F0529C")
        case .link: return Color(wishHex: "#3B9BFF")
        case .email: return Color(wishHex: "#E8832A")
        case .phone: return Color(wishHex: "#2FA866")
        case .number: return Color(wishHex: "#E8B923")
        case .date: return Color(wishHex: "#9B6BFF")
        case .file: return Color(wishHex: "#B07A4A")
        case .code: return Color(wishHex: "#14B8A6")
        case .longText: return Color(wishHex: "#7C8AA5")
        case .text: return Color(wishHex: "#E5484D")
        }
    }
}

enum ClipClassifier {
    static func kind(of entry: ClipboardEntry) -> ClipKind {
        if entry.isImage { return .image }
        let text = entry.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if entry.isLink { return .link }
        if fileURL(of: entry) != nil { return .file }
        if text.range(of: "^[^\\s@]+@[^\\s@]+\\.[A-Za-z]{2,}$", options: .regularExpression) != nil { return .email }
        let digits = text.filter { $0.isNumber }
        if !text.contains("\n"), digits.count >= 8, digits.count <= 15, text.range(of: "^\\+?[\\d\\s().-]+$", options: .regularExpression) != nil { return .phone }
        if text.range(of: "^[\\u20B9$\\u20AC\\u00A3]?\\s?[\\d,]+(\\.\\d+)?\\s?(k|m|lakh|crore|rs|inr|usd)?$", options: [.regularExpression, .caseInsensitive]) != nil, !digits.isEmpty { return .number }
        if date(in: text, whole: true) != nil { return .date }
        let lines = text.components(separatedBy: "\n")
        let marks = ["{", "}", ";", "func ", "def ", "import ", "=>", "</", "#include", "console.log", "SELECT ", "return "]
        if marks.filter({ text.contains($0) }).count >= 2 || (lines.count >= 3 && lines.filter { $0.hasPrefix("  ") || $0.hasPrefix("\t") }.count >= 2) { return .code }
        if text.count > 400 || lines.count >= 5 { return .longText }
        return .text
    }

    static func fileURL(of entry: ClipboardEntry) -> URL? {
        let text = entry.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.contains("\n") || text.isEmpty || text.count > 500 { return nil }
        var path = text
        if path.hasPrefix("file://"), let url = URL(string: path) { path = url.path }
        if path.hasPrefix("~") { path = (path as NSString).expandingTildeInPath }
        guard path.hasPrefix("/"), FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(fileURLWithPath: path)
    }

    static func date(in text: String, whole: Bool) -> Date? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
        let ns = text as NSString
        guard let match = detector.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)), let found = match.date else { return nil }
        if whole, match.range.length < ns.length - 2 { return nil }
        return found
    }

    static func host(of entry: ClipboardEntry) -> String {
        guard let url = URL(string: entry.text.trimmingCharacters(in: .whitespacesAndNewlines)), let host = url.host else { return "" }
        return host.replacingOccurrences(of: "www.", with: "")
    }
}

// MARK: - Actions

struct ClipAction: Identifiable, Equatable {
    let id: String
    let title: String
    let icon: String
    /// Shown on hover: why this helps.
    let why: String
}

enum ClipActionCatalog {
    private static func a(_ id: String, _ title: String, _ icon: String, _ why: String) -> ClipAction { ClipAction(id: id, title: title, icon: icon, why: why) }

    static func candidates(for kind: ClipKind) -> [ClipAction] {
        switch kind {
        case .link:
            return [a("open", "Open the link", "arrow.up.right.square", "See the page now."),
                    a("browser", "Open in KeyDo browser", "globe", "Open it in KeyDo's own browser, next to your work."),
                    a("details", "Get website details", "doc.text.magnifyingglass", "Reads the page (title, summary, main text) and sends it to the Prompt Builder so the AI knows what it is about."),
                    a("summarize", "Summarize the page", "text.append", "Opens the Prompt Builder with a request to summarize this page, ready to send to an AI site."),
                    a("shortcut", "Save as shortcut", "bolt", "Type a short code later to paste this link anywhere."),
                    a("task", "Read later (task)", "checklist", "Adds a task so it is not forgotten.")]
        case .image:
            return [a("shortcut", "Save as shortcut", "bolt", "Keep this picture and paste it anywhere with a short code."),
                    a("reveal", "Show in Finder", "folder", "Find the picture file on your Mac."),
                    a("task", "Use this picture (task)", "checklist", "Adds a task to do something with this picture."),
                    a("copy", "Copy again", "doc.on.doc", "Put the picture back on the clipboard.")]
        case .email:
            return [a("mail", "Write an email", "envelope", "Opens a new email to this address."),
                    a("shortcut", "Save as shortcut", "bolt", "Paste this address anywhere with a short code."),
                    a("task", "Reply to this person (task)", "checklist", "Adds a task to write to them.")]
        case .phone:
            return [a("whatsapp-number", "Open on WhatsApp", "message", "Opens WhatsApp on a chat with this number."),
                    a("call", "Call", "phone", "Starts a call with your phone through FaceTime."),
                    a("shortcut", "Save as shortcut", "bolt", "Paste this number anywhere with a short code."),
                    a("task", "Call back (task)", "checklist", "Adds a task to call this number.")]
        case .number:
            return [a("shortcut", "Save as shortcut", "bolt", "Paste this number anywhere with a short code."),
                    a("task", "Check this (task)", "checklist", "Adds a task to check or pay this."),
                    a("search", "Search the web", "magnifyingglass", "Look this up on the web.")]
        case .date:
            return [a("calendar", "Add to Calendar", "calendar.badge.plus", "Makes an event for this date and opens it in Calendar."),
                    a("task", "Prepare for it (task)", "checklist", "Adds a task so you are ready.")]
        case .file:
            return [a("openfile", "Open the file", "arrow.up.right.square", "Open it with its app."),
                    a("reveal", "Show in Finder", "folder", "Find it on your Mac."),
                    a("task", "Review this file (task)", "checklist", "Adds a task to look at it.")]
        case .code:
            return [a("explain", "Explain this code", "questionmark.bubble", "Opens the Prompt Builder asking for a plain explanation."),
                    a("bugs", "Find problems", "ladybug", "Opens the Prompt Builder asking for bugs and fixes."),
                    a("shortcut", "Save as shortcut", "bolt", "Keep the snippet and paste it with a short code."),
                    a("task", "Test this (task)", "checklist", "Adds a task to run and test it.")]
        case .longText:
            return [a("summarize", "Summarize", "text.append", "Opens the Prompt Builder with a request for a short summary."),
                    a("translate", "Translate", "character.book.closed", "Opens the Prompt Builder with a request to translate it."),
                    a("rewrite", "Rewrite it clearly", "pencil.and.outline", "Opens the Prompt Builder with a request to improve the writing."),
                    a("shortcut", "Save as shortcut", "bolt", "Keep it and paste it anywhere with a short code."),
                    a("task", "Act on this (task)", "checklist", "Adds a task to deal with it.")]
        case .text:
            return [a("translate", "Translate", "character.book.closed", "Opens the Prompt Builder with a request to translate it."),
                    a("rewrite", "Make it better", "pencil.and.outline", "Opens the Prompt Builder with a request to improve it."),
                    a("shortcut", "Save as shortcut", "bolt", "Keep it and paste it anywhere with a short code."),
                    a("search", "Search the web", "magnifyingglass", "Look this up on the web."),
                    a("task", "Follow up (task)", "checklist", "Adds a task to follow up on this.")]
        }
    }

    /// A first suggestion for the task title, from what was copied.
    static func taskTitle(kind: ClipKind, entry: ClipboardEntry) -> String {
        let text = entry.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let short = text.count > 60 ? String(text.prefix(57)) + "\u{2026}" : text
        switch kind {
        case .link: let host = ClipClassifier.host(of: entry); return "Read " + (host.isEmpty ? "the link" : host)
        case .image: return "Use the copied picture" + (entry.app.isEmpty ? "" : " from " + entry.app)
        case .email: return "Reply to " + short
        case .phone: return "Call " + short
        case .number: return "Check " + short
        case .date: return "Get ready for " + short
        case .file: return "Review " + ((text as NSString).lastPathComponent)
        case .code: return "Test the copied code"
        case .longText: return "Act on: " + short
        case .text: return "Follow up: " + short
        }
    }
}

// MARK: - Learning

/// Remembers, for each kind of copy, which actions you pick, so the ones you use most come first.
@MainActor final class ClipboardLearning: ObservableObject {
    static let shared = ClipboardLearning()
    private let key = "keydoClipboardLearning"
    @Published private(set) var counts: [String: Int]

    init() { counts = (UserDefaults.standard.dictionary(forKey: "keydoClipboardLearning") as? [String: Int]) ?? [:] }

    func record(kind: ClipKind, action: String) {
        counts[kind.rawValue + "|" + action, default: 0] += 1
        UserDefaults.standard.set(counts, forKey: key)
    }

    func score(kind: ClipKind, action: String) -> Int { counts[kind.rawValue + "|" + action] ?? 0 }

    /// The same actions, the most used first. Ties keep their first order.
    func ranked(for kind: ClipKind) -> [ClipAction] {
        let list = ClipActionCatalog.candidates(for: kind)
        return list.enumerated().sorted { left, right in
            let a = score(kind: kind, action: left.element.id), b = score(kind: kind, action: right.element.id)
            return a != b ? a > b : left.offset < right.offset
        }.map { $0.element }
    }

    /// "You usually ..." once an action has been picked at least twice.
    func habit(for kind: ClipKind) -> ClipAction? {
        let best = ClipActionCatalog.candidates(for: kind).max { score(kind: kind, action: $0.id) < score(kind: kind, action: $1.id) }
        guard let best, score(kind: kind, action: best.id) >= 2 else { return nil }
        return best
    }

    func reset() { counts = [:]; UserDefaults.standard.removeObject(forKey: key) }
}

// MARK: - Tasks

struct KeyDoTask: Identifiable, Codable, Equatable {
    var id = UUID().uuidString
    var title: String
    var kind: String = ""
    var created = Date()
    var done = false
}

@MainActor final class KeyDoTasks: ObservableObject {
    static let shared = KeyDoTasks()
    @Published private(set) var items: [KeyDoTask] = []

    private var file: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("KeyDoDev", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("tasks.json")
    }

    init() {
        if let data = try? Data(contentsOf: file), let list = try? JSONDecoder().decode([KeyDoTask].self, from: data) { items = list }
    }

    private func save() { if let data = try? JSONEncoder().encode(items) { try? data.write(to: file, options: .atomic) } }

    func add(_ title: String, kind: ClipKind) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return }
        items.insert(KeyDoTask(title: clean, kind: kind.rawValue), at: 0)
        save()
    }

    func toggle(_ task: KeyDoTask) { if let i = items.firstIndex(where: { $0.id == task.id }) { items[i].done.toggle(); save() } }
    func remove(_ task: KeyDoTask) { items.removeAll { $0.id == task.id }; save() }
    func clearDone() { items.removeAll { $0.done }; save() }
}

// MARK: - Doing it

@MainActor enum ClipActionRunner {
    static func run(_ action: ClipAction, kind: ClipKind, entry: ClipboardEntry, taskTitle: String) -> String {
        ClipboardLearning.shared.record(kind: kind, action: action.id)
        let store = KeyDoClipboard.shared
        let text = entry.text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch action.id {
        case "open":
            if let url = URL(string: text) { NSWorkspace.shared.open(url) }
            return "Opened the link."
        case "browser":
            NotificationCenter.default.post(name: .ezmeOpenSite, object: nil, userInfo: ["url": text])
            return "Opened in the KeyDo browser."
        case "openfile":
            if let url = ClipClassifier.fileURL(of: entry) { NSWorkspace.shared.open(url) }
            return "Opened the file."
        case "reveal":
            if entry.isImage { NSWorkspace.shared.activateFileViewerSelecting([KeyDoClipboard.imageFolder.appendingPathComponent(entry.imageFile)]) }
            else if let url = ClipClassifier.fileURL(of: entry) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            return "Shown in Finder."
        case "copy":
            store.copy(entry)
            return "Copied."
        case "shortcut":
            if let key = store.addShortcut(entry) { return "Saved as shortcut \(key)." }
            return "Could not save the shortcut."
        case "task":
            KeyDoTasks.shared.add(taskTitle, kind: kind)
            return "Task added."
        case "mail":
            if let url = URL(string: "mailto:" + text) { NSWorkspace.shared.open(url) }
            return "Opened a new email."
        case "call":
            let number = text.filter { $0.isNumber || $0 == "+" }
            if let url = URL(string: "tel:" + number) { NSWorkspace.shared.open(url) }
            return "Calling through FaceTime."
        case "whatsapp-number":
            return WhatsAppLauncher.open(contact: nil, number: text, message: "")
        case "search":
            let query = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            if let url = URL(string: "https://www.google.com/search?q=" + query) { NSWorkspace.shared.open(url) }
            return "Searching the web."
        case "calendar":
            return addToCalendar(text)
        case "details":
            Task { let details = await WebContext.fetch(text); PromptPrefill.pending = details.promptBlock + "\n\nUsing these details, "; NotificationCenter.default.post(name: .keydoPromptFill, object: nil) }
            return "Reading the website\u{2026} it will appear in the Prompt Builder."
        case "summarize":
            return toPrompt(kind == .link ? "Open this page and summarize it in 5 short bullet points:\n\n" + text : "Summarize this in 5 short bullet points:\n\n" + text)
        case "translate":
            return toPrompt("Translate this into simple English (or into Hindi if it is already English), keeping the tone:\n\n" + text)
        case "rewrite":
            return toPrompt("Rewrite this so it is clear, friendly and short. Keep the meaning:\n\n" + text)
        case "explain":
            return toPrompt("Explain what this code does in plain words, step by step:\n\n" + text)
        case "bugs":
            return toPrompt("Find bugs or risks in this code and show the fixed version:\n\n" + text)
        default:
            return ""
        }
    }

    private static func toPrompt(_ text: String) -> String {
        PromptPrefill.pending = text
        NotificationCenter.default.post(name: .keydoPromptFill, object: nil)
        return "Sent to the Prompt Builder."
    }

    private static func addToCalendar(_ text: String) -> String {
        guard let start = ClipClassifier.date(in: text, whole: false) else { return "No date found." }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let end = start.addingTimeInterval(3600)
        let ics = "BEGIN:VCALENDAR\nVERSION:2.0\nPRODID:-//KeyDo//EN\nBEGIN:VEVENT\nUID:\(UUID().uuidString)@keydo\nDTSTAMP:\(formatter.string(from: Date()))\nDTSTART:\(formatter.string(from: start))\nDTEND:\(formatter.string(from: end))\nSUMMARY:\(text.replacingOccurrences(of: "\n", with: " "))\nEND:VEVENT\nEND:VCALENDAR\n"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("KeyDo-event-\(UUID().uuidString.prefix(6)).ics")
        do { try ics.write(to: url, atomically: true, encoding: .utf8) } catch { return "Could not make the event." }
        NSWorkspace.shared.open(url)
        return "Opened the event in Calendar."
    }
}

// MARK: - Next actions popover

struct ClipboardNextButton: View {
    let entry: ClipboardEntry
    @ObservedObject private var learning = ClipboardLearning.shared
    @State private var open = false

    var body: some View {
        let kind = ClipClassifier.kind(of: entry)
        let top = learning.ranked(for: kind).first
        Button { open.toggle() } label: {
            Image(systemName: top?.icon ?? "sparkles").font(.system(size: 13, weight: .semibold)).foregroundStyle(Butter.cocoa)
                .frame(width: 26, height: 24).background(Circle().fill(kind.tint.opacity(0.28)))
        }
        .buttonStyle(.kdPress)
        .help("Next actions for \(kind.title)" + (top.map { ". Suggested: " + $0.title } ?? ""))
        .popover(isPresented: $open, arrowEdge: .bottom) { ClipboardNextPanel(entry: entry, kind: kind, close: { open = false }) }
    }
}

struct ClipboardNextPanel: View {
    let entry: ClipboardEntry
    let kind: ClipKind
    var close: () -> Void
    @ObservedObject private var learning = ClipboardLearning.shared
    @ObservedObject private var tasks = KeyDoTasks.shared
    @State private var result = ""
    @State private var taskTitle = ""
    @State private var contacts = WhatsAppBook.load()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: kind.icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.cocoa)
                    .frame(width: 30, height: 30).background(Circle().fill(kind.tint.opacity(0.3)))
                VStack(alignment: .leading, spacing: 1) {
                    Text("This looks like \(kind.title)").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                    if let habit = learning.habit(for: kind) {
                        Text("You usually: " + habit.title).font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                    } else {
                        Text("Pick what to do next. KeyDo learns your choices.").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                    }
                }
            }
            Divider()
            ForEach(learning.ranked(for: kind)) { action in
                Button { result = ClipActionRunner.run(action, kind: kind, entry: entry, taskTitle: taskTitle) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: action.icon).font(.system(size: 14)).frame(width: 22).foregroundStyle(kind.tint)
                        Text(action.title).font(KeyDoType.body).foregroundStyle(Butter.cocoa)
                        Spacer(minLength: 8)
                        if learning.score(kind: kind, action: action.id) > 0 { Text("\u{00D7}\(learning.score(kind: kind, action: action.id))").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted) }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 5).contentShape(Rectangle())
                }
                .buttonStyle(.kdPress).help(action.why)
            }
            if !contacts.isEmpty {
                Divider()
                HStack(spacing: 6) {
                    Image(systemName: "message.fill").foregroundStyle(Color(red: 0.14, green: 0.7, blue: 0.4)).help("Send this on WhatsApp")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(contacts) { contact in
                                Button { sendOnWhatsApp(contact) } label: {
                                    Text("wa-" + contact.code).font(KeyDoType.small).foregroundStyle(Butter.cocoa)
                                        .padding(.horizontal, 9).padding(.vertical, 4)
                                        .background(Capsule().fill(Color(red: 0.14, green: 0.7, blue: 0.4).opacity(0.2)))
                                }.buttonStyle(.kdPress).help("Copy this and open WhatsApp on " + (contact.name.isEmpty ? "wa-" + contact.code : contact.name))
                            }
                        }
                    }
                }
            }
            Divider()
            HStack(spacing: 6) {
                Image(systemName: "checklist").foregroundStyle(Butter.coral).help("Make a task from this")
                TextField("Task", text: $taskTitle).textFieldStyle(.plain).font(KeyDoType.body).foregroundStyle(Butter.cocoa)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(Butter.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Butter.cocoa.opacity(0.2), lineWidth: 1))
                    .onSubmit { addTask() }
                Button { addTask() } label: {
                    Image(systemName: "plus").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(red: 0.1, green: 0.08, blue: 0.07))
                        .frame(width: 26, height: 26).background(Circle().fill(Butter.coral))
                }.buttonStyle(.kdPress).help("Add the task")
            }
            if !result.isEmpty { Text(result).font(KeyDoType.small).foregroundStyle(Butter.coral) }
        }
        .padding(14).frame(width: 340)
        .background(Butter.cream)
        .environment(\.colorScheme, Butter.scheme)
        .onAppear { taskTitle = ClipActionCatalog.taskTitle(kind: kind, entry: entry); contacts = WhatsAppBook.load() }
    }

    private func addTask() {
        tasks.add(taskTitle, kind: kind)
        learning.record(kind: kind, action: "task")
        result = "Task added."
    }

    private func sendOnWhatsApp(_ contact: WAContact) {
        learning.record(kind: kind, action: "whatsapp")
        if entry.isImage {
            KeyDoClipboard.shared.copy(entry)
            _ = WhatsAppLauncher.open(contact: contact, message: "")
            result = "Picture copied. WhatsApp is open: press \u{2318}V in the chat."
        } else {
            result = WhatsAppLauncher.open(contact: contact, message: entry.text)
        }
    }
}

// MARK: - Tasks card on the Clipboard page

struct ClipboardTasksCard: View {
    @ObservedObject private var tasks = KeyDoTasks.shared
    @State private var showDone = false
    @State private var expanded = true

    var body: some View {
        let open = tasks.items.filter { !$0.done }
        let done = tasks.items.filter { $0.done }
        if !tasks.items.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Button { withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() } } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "checklist").foregroundStyle(Butter.coral)
                            Text("Tasks").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
                            Text("\(open.count) open").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                            Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.system(size: 10)).foregroundStyle(Butter.inkMuted)
                        }
                    }.buttonStyle(.kdPress).help("Tasks you made from what you copied")
                    Spacer()
                    if !done.isEmpty {
                        Button { showDone.toggle() } label: { Image(systemName: showDone ? "eye.slash" : "eye") }.buttonStyle(.kdPress).foregroundStyle(Butter.inkMuted).help(showDone ? "Hide finished tasks" : "Show \(done.count) finished")
                        Button { tasks.clearDone() } label: { Image(systemName: "trash") }.buttonStyle(.kdPress).foregroundStyle(Butter.inkMuted).help("Remove finished tasks")
                    }
                }
                if expanded {
                    ForEach(open + (showDone ? done : [])) { task in
                        HStack(spacing: 8) {
                            Button { tasks.toggle(task) } label: { Image(systemName: task.done ? "checkmark.circle.fill" : "circle").foregroundStyle(task.done ? Butter.coral : Butter.inkMuted) }
                                .buttonStyle(.kdPress).help(task.done ? "Mark as not done" : "Mark as done")
                            Text(task.title).font(KeyDoType.body).foregroundStyle(Butter.cocoa).strikethrough(task.done).lineLimit(1)
                            Spacer()
                            Button { tasks.remove(task) } label: { Image(systemName: "xmark") }.buttonStyle(.kdPress).foregroundStyle(Butter.inkMuted).help("Remove")
                        }
                    }
                }
            }
            .padding(12)
            .background(Butter.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Butter.coral.opacity(0.25), lineWidth: 1))
        }
    }
}
