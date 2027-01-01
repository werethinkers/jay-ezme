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

    init() {
        seedIfNeeded()
        refreshInstalledApps()
    }

    /// `keydo://dictate` is what the keyboard's Dictate button opens.
    func handle(_ url: URL) {
        if url.host == "dictate" { showDictation = true }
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
            Shortcut(key: "hbd", name: "Happy birthday", text: "Happy birthday! Wishing you a wonderful year ahead."),
            Shortcut(key: "ty", name: "Thank you", text: "Thank you so much, I really appreciate it."),
            Shortcut(key: "brb", name: "Be right back", text: "Be right back, I will reply in a few minutes."),
        ]
        UserDefaults.standard.set(true, forKey: flag)
    }
}
