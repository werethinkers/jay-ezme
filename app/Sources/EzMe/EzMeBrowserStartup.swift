// Browser "On startup" setting, like Chrome's: open the home tab, continue where you left off, or open a set of pages.
import SwiftUI

enum BrowserStartup {
    static let modeKey = "ezmeBrowserStartupMode"      // "home" (default), "restore", "pages"
    static let pagesKey = "ezmeBrowserStartupPages"    // one web address per line

    static var mode: String { UserDefaults.standard.string(forKey: modeKey) ?? "home" }

    /// The tab to select when the browser starts, for "continue where you left off". Nil means the home tab.
    static func selectedTab(among tabs: [EzMeBrowserTab]) -> String? {
        guard mode == "restore", let data = UserDefaults.standard.data(forKey: "ezmeBrowserTabs"),
              let state = try? JSONDecoder().decode(BrowserPersisted.self, from: data),
              tabs.contains(where: { $0.id == state.selectedID }) else { return nil }
        return state.selectedID
    }

    /// Tabs to add at start for "open a specific set of pages". Pages already open are not added twice.
    static func pageTabs(existing: [EzMeBrowserTab]) -> [EzMeBrowserTab] {
        guard mode == "pages" else { return [] }
        let lines = (UserDefaults.standard.string(forKey: pagesKey) ?? "").components(separatedBy: .newlines)
        var known = Set(existing.map { $0.url.lowercased() })
        var out: [EzMeBrowserTab] = []
        for line in lines {
            let value = line.trimmingCharacters(in: .whitespaces)
            if value.isEmpty { continue }
            let address = value.contains("://") ? value : "https://" + value
            guard let url = URL(string: address), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { continue }
            if known.insert(url.absoluteString.lowercased()).inserted { out.append(EzMeBrowserTab(title: url.host ?? "New tab", url: url.absoluteString)) }
        }
        return out
    }
}

struct BrowserStartupSettings: View {
    @AppStorage(BrowserStartup.modeKey) private var mode = "home"
    @AppStorage(BrowserStartup.pagesKey) private var pages = ""

    private func choice(_ value: String, _ title: String, _ detail: String) -> some View {
        Button { mode = value } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: mode == value ? "largecircle.fill.circle" : "circle").foregroundStyle(Butter.coral)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                    Text(detail).font(KeyDoType.small).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("On startup").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
            choice("home", "Open the home tab", "The browser starts on Home. Your other tabs stay in the tab list.")
            choice("restore", "Continue where you left off", "The browser starts on the tab you were last using, with your tabs as you left them.")
            choice("pages", "Open a specific page or set of pages", "These pages open as tabs when KeyDo starts. One web address per line.")
            if mode == "pages" {
                TextEditor(text: $pages).font(KeyDoType.small).foregroundStyle(Butter.cocoa).scrollContentBackground(.hidden)
                    .padding(6).frame(height: 110)
                    .background(Butter.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Butter.cocoa.opacity(0.2)))
            }
            Text("Applies the next time KeyDo starts.").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
        }
        .padding(16).frame(width: 400)
        .background(Butter.cream)
        .environment(\.colorScheme, Butter.scheme)
    }
}
