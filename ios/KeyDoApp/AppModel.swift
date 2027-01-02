import SwiftUI
import UIKit

/// The app's state. Shortcuts and tool switches are saved to the shared store, so the keyboard sees them.
final class AppModel: ObservableObject {
    /// The four places in the dock, the same as the Mac app's dock.
    enum Tab: String, CaseIterable {
        case today = "Today", shortcuts = "Shortcuts", tools = "Tools", settings = "Settings"

        var symbol: String {
            switch self {
            case .today: return "sun.max.fill"
            case .shortcuts: return "bolt.fill"
            case .tools: return "square.grid.2x2.fill"
            case .settings: return "gearshape.fill"
            }
        }
    }

    @Published var tab: Tab = .today
    @Published var shortcuts: [Shortcut] = SharedStore.shortcuts {
        didSet { SharedStore.shortcuts = shortcuts }
    }
    @Published var disabledFeatures: Set<String> = SharedStore.disabledFeatureIDs {
        didSet { SharedStore.disabledFeatureIDs = disabledFeatures }
    }
    @Published var installedSchemes: Set<String> = SharedStore.installedSchemes
    @Published var showDictation = false
    @Published var toast: String?
    @Published var dictateForKeyboard = false
    /// Typed on Today and sent: the talk page answers it instead of listening.
    var firstWords = ""
    @Published var card: Card?
    @Published var reply: String?
    @Published var poster: Poster?
    var posterWish = ""
    /// What KeyDo was asked to remember, and today's one thing. Only on this phone.
    @Published var facts: [String] = UserDefaults.standard.stringArray(forKey: "keydo.facts") ?? [] { didSet { UserDefaults.standard.set(facts, forKey: "keydo.facts") } }
    @Published var plan: String = UserDefaults.standard.string(forKey: "keydo.plan." + AppModel.today) ?? "" { didSet { UserDefaults.standard.set(plan, forKey: "keydo.plan." + AppModel.today) } }
    static var today: String { let day = Calendar.current.dateComponents([.year, .month, .day], from: Date()); return "\(day.year ?? 0)-\(day.month ?? 0)-\(day.day ?? 0)" }

    func openCard(_ made: Card) { later { self.card = made } }
    func openPoster(_ wish: String) { posterWish = wish; later { self.poster = Poster() } }
    func openReply(_ tone: String) { later { self.reply = tone } }
    /// One sheet has to be gone before the next can come.
    private func later(_ work: @escaping () -> Void) { showDictation = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.55, execute: work) }
    func remember(_ fact: String) { guard !facts.contains(fact) else { return }; facts.append(fact) }
    func day() -> String {
        let soon = birthdays.filter { $0.days < 2 }.map { $0.name + "\u{2019}s birthday is " + $0.when.lowercased() }
        return (plan.isEmpty ? "You haven\u{2019}t told me the main plan yet. What is it?" : "Main plan: " + plan + ".") + (soon.isEmpty ? "" : " And " + soon.joined(separator: ", ") + ".")
    }
    @Published var birthdays: [Birthday] = []

    init() {
        seedIfNeeded()
        refreshInstalledApps()
    }

    /// `keydo://dictate` is what the keyboard's Dictate button opens.
    func handle(_ url: URL) {
        if url.host == "dictate" { dictateForKeyboard = true; showDictation = true }
        if url.host == "reply" { reply = "friendly" }
        if url.host == "card" { card = Card() }
        if url.host == "poster" { poster = Poster() }
    }

    /// Check which of the apps KeyDo can send to are installed, and leave the answer for the keyboard.
    func refreshInstalledApps() {
        let probes: [String: String] = [
            "whatsapp": "whatsapp://", "tg": "tg://", "sms": "sms:", "mailto": "mailto:",
        ]
        var found = Set<String>()
        for (scheme, probe) in probes {
            if let url = URL(string: probe), UIApplication.shared.canOpenURL(url) { found.insert(scheme) }
        }
        installedSchemes = found
        SharedStore.installedSchemes = found
    }

    /// Copy a shortcut's text, so it can be pasted anywhere.
    func copy(_ shortcut: Shortcut) {
        UIPasteboard.general.string = shortcut.text
        say("Copied \(shortcut.name)")
    }

    func say(_ message: String) {
        toast = message
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            if self?.toast == message { self?.toast = nil }
        }
    }

    private func seedIfNeeded() {
        let flag = "keydo.seeded.shortcuts"
        guard !UserDefaults.standard.bool(forKey: flag), shortcuts.isEmpty else { return }
        shortcuts = [
            Shortcut(key: "hb", name: "Happy birthday", text: "Happy birthday! Wishing you a wonderful year ahead."),
            Shortcut(key: "ty", name: "Thank you", text: "Thank you so much, I really appreciate it."),
            Shortcut(key: "brb", name: "Be right back", text: "Be right back, I will reply in a few minutes."),
        ]
        UserDefaults.standard.set(true, forKey: flag)
    }
}
