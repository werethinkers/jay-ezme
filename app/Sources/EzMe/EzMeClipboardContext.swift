// Clipboard context: where something was copied (app and window), when (time of day), what else was open,
// a one-time question before adult-looking text is kept, and a small analytics card with suggestions.
// It runs on this Mac only. KeyDo does not record what you type: it keeps the app, the window title and the app names open.
import SwiftUI
import AppKit
import ApplicationServices

enum ClipContext {
    /// Title of the front window of an app. Needs the Accessibility permission KeyDo already asks for; empty without it.
    static func windowTitle(of app: NSRunningApplication?) -> String {
        guard let app, AXIsProcessTrusted() else { return "" }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.25)
        var window: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &window) == .success, let window else { return "" }
        var title: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window as! AXUIElement, kAXTitleAttribute as CFString, &title) == .success else { return "" }
        return String(((title as? String) ?? "").prefix(160))
    }

    /// Names of the apps that had a window on screen, front to back.
    static func openApps() -> String {
        let info = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
        var names: [String] = []
        for item in info {
            guard (item[kCGWindowLayer as String] as? Int) == 0, let owner = item[kCGWindowOwnerName as String] as? String, !names.contains(owner) else { continue }
            names.append(owner)
            if names.count == 8 { break }
        }
        return names.joined(separator: ", ")
    }

    static func period(of date: Date) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<12: return "Morning"
        case 12..<17: return "Afternoon"
        case 17..<21: return "Evening"
        default: return "Night"
        }
    }
}

enum ClipAdult {
    static let choiceKey = "keydoClipAdultChoice"

    /// A simple word check. It cannot judge pictures, and it can be wrong either way.
    static func looksAdult(_ text: String) -> Bool {
        let lowered = text.lowercased()
        let words = ["porn", "pornhub", "xvideos", "xnxx", "xxx", "nsfw", "nude", "nudes", "onlyfans", "erotic", "hentai", "sex video"]
        return words.contains { word in
            lowered.range(of: "(^|[^a-z])" + NSRegularExpression.escapedPattern(for: word) + "($|[^a-z])", options: .regularExpression) != nil
        }
    }

    /// Asks once. The answer is remembered; true means keep saving such items.
    @MainActor static func allowed() -> Bool {
        if let choice = UserDefaults.standard.string(forKey: choiceKey) { return choice == "keep" }
        // Nobody is stopped in the middle of copying to be asked. Such text is simply not kept until the person decides.
        if KDQuiet.on { return false }
        let alert = NSAlert()
        alert.messageText = "This looks like adult content"
        alert.informativeText = "KeyDo noticed copied text that may be adult content. Keep saving items like this in Clipboard history? You are asked only once. KeyDo only checks words in text, not pictures."
        alert.addButton(withTitle: "Keep saving")
        alert.addButton(withTitle: "Don\u{2019}t save these")
        let keep = alert.runModal() == .alertFirstButtonReturn
        UserDefaults.standard.set(keep ? "keep" : "skip", forKey: choiceKey)
        return keep
    }
}

struct ClipboardAnalyticsCard: View {
    let entries: [ClipboardEntry]
    @State private var open = false

    private func counts(_ keys: [String]) -> [(name: String, count: Int)] {
        var table: [String: Int] = [:]
        for key in keys where !key.isEmpty { table[key, default: 0] += 1 }
        return table.map { (name: $0.key, count: $0.value) }.sorted { $0.count > $1.count }
    }

    private var apps: [(name: String, count: Int)] { counts(entries.map { $0.app }) }
    private var periods: [(name: String, count: Int)] { counts(entries.map { ClipContext.period(of: $0.date) }) }
    private var kinds: [(name: String, count: Int)] { counts(entries.map { ClipClassifier.kind(of: $0).rawValue }) }

    private var suggestions: [String] {
        var out: [String] = []
        let total = max(entries.count, 1)
        if let top = apps.first, Double(top.count) / Double(total) >= 0.4, entries.count >= 10 {
            out.append("Most of your copying (\(top.count) of \(entries.count)) comes from \(top.name). Make shortcuts for the things you copy there again and again.")
        }
        if let night = periods.first(where: { $0.name == "Night" }), Double(night.count) / Double(total) >= 0.3, entries.count >= 10 {
            out.append("About a third of your copying happens at night. Use Clipboard tasks to queue those items for the morning.")
        }
        if let links = kinds.first(where: { $0.name == "link" }), links.count >= 5 {
            out.append("You copy many links. Press Next on one to read the page and keep its details.")
        }
        if let mail = kinds.first(where: { $0.name == "email" }), mail.count >= 3 {
            out.append("You copy email addresses often. Save the ones you use as shortcuts.")
        }
        if out.isEmpty { out.append("Keep copying and KeyDo will suggest shortcuts and tasks from what it sees here.") }
        return out
    }

    private func bars(_ rows: [(name: String, count: Int)], limit: Int) -> some View {
        let top = Array(rows.prefix(limit))
        let biggest = max(top.first?.count ?? 1, 1)
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(top, id: \.name) { row in
                HStack(spacing: 8) {
                    Text(row.name).font(KeyDoType.small).foregroundStyle(Butter.cocoa).frame(width: 120, alignment: .leading).lineLimit(1)
                    RoundedRectangle(cornerRadius: 3).fill(Butter.coral).frame(width: max(6, 160 * CGFloat(row.count) / CGFloat(biggest)), height: 10)
                    Text("\(row.count)").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                }
            }
        }
    }

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Where you copy").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                bars(apps, limit: 5)
                Text("When you copy").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                bars(periods, limit: 4)
                Text("What you copy").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                bars(kinds, limit: 5)
                Text("Suggestions").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                ForEach(suggestions, id: \.self) { Text("\u{2022} " + $0).font(KeyDoType.small).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true) }
                Text("Latest").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                ForEach(entries.filter { !$0.app.isEmpty }.prefix(5)) { entry in
                    let detail = [entry.app, entry.window, ClipContext.period(of: entry.date)].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
                    VStack(alignment: .leading, spacing: 1) {
                        Text(detail).font(KeyDoType.small).foregroundStyle(Butter.cocoa).lineLimit(1)
                        if !entry.openApps.isEmpty { Text("Open then: " + entry.openApps).font(KeyDoType.caption).foregroundStyle(Butter.inkMuted).lineLimit(1) }
                    }
                }
                Text("Window titles need the Accessibility permission. KeyDo does not record what you type.").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
            }
            .padding(.top, 6)
        } label: {
            Label("Clipboard analytics and suggestions", systemImage: "chart.bar.xaxis").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
        }
        .padding(10)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
