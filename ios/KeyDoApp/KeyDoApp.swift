import SwiftUI
import UIKit

@main
struct KeyDoApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .tint(Brand.coralDark)
                .onOpenURL { model.handle($0) }
                .onChange(of: scenePhase) { phase in
                    if phase == .active { model.refreshInstalledApps() }
                }
        }
    }
}

/// The app's state. Shortcuts and feature switches are saved to the shared store, so the keyboard sees them.
final class AppModel: ObservableObject {
    @Published var shortcuts: [Shortcut] = SharedStore.shortcuts {
        didSet { SharedStore.shortcuts = shortcuts }
    }
    @Published var disabledFeatures: Set<String> = SharedStore.disabledFeatureIDs {
        didSet { SharedStore.disabledFeatureIDs = disabledFeatures }
    }
    @Published var installedSchemes: Set<String> = SharedStore.installedSchemes
    @Published var showDictation = false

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

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Home", systemImage: "house.fill") }
            FeaturesView()
                .tabItem { Label("Features", systemImage: "square.grid.2x2.fill") }
            ShortcutsView()
                .tabItem { Label("Shortcuts", systemImage: "bolt.fill") }
        }
        .sheet(isPresented: $model.showDictation) {
            DictationView()
        }
    }
}
