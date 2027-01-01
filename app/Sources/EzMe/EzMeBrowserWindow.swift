// The browser in its own window. Every window has its own tab list, selected tab, split view and web pages
// (its own EzMeBrowserTabs). Sign-ins are shared with the main browser, because all windows use the same website data.
// A separate window does not save its tabs: closing it closes them. Bookmarks are read from the main browser.
import SwiftUI
import AppKit

/// Where a website or the browser opens. "window" is the default: a separate browser window beside KeyDo, so the two can be used together.
enum BrowserOpenMode {
    static let key = "keydoBrowserOpens"
    static var current: String { UserDefaults.standard.string(forKey: key) ?? "window" }
}

struct BrowserWindowView: View {
    @StateObject private var state = EzMeBrowserTabs.standaloneInstance()
    @State private var showControls = true

    var body: some View {
        BrowserWorkspace(state: state, showControls: $showControls, window: true)
            .ignoresSafeArea(.container, edges: .top)
            .background(Butter.butter)
            .overlay(alignment: .bottom) { KeyDoVoiceHUD().padding(.bottom, 14) }
            .frame(minWidth: 760, minHeight: 520)
            .background(KDWindowFinder { window in KDBrowserChrome.adopt(window) })
            .onAppear {
                if let url = EzMeBrowserTabs.pendingWindowURL { EzMeBrowserTabs.pendingWindowURL = nil; state.newTab(url) }
            }
    }
}

/// Opens a website or the browser the way the person chose (browser menu: New window, This KeyDo window, Side panel).
extension EzMeBrowserTabs {
    static var pendingWindowURL: String?
    static weak var lastWindow: EzMeBrowserTabs?

    /// Sends the address to the browser window that is already open, or reports that a new one has to be opened.
    @MainActor static func reuseWindow(url: String?) -> Bool {
        guard let existing = lastWindow else { return false }
        if let url { existing.newTab(url) }
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first { $0.title == "KeyDo Browser" }?.makeKeyAndOrderFront(nil)
        return true
    }
}

extension EzMeBrowserTabs {
    /// A browser that starts on its own Home tab and never writes to the main browser's saved tabs.
    static func standaloneInstance() -> EzMeBrowserTabs {
        let browser = EzMeBrowserTabs()
        browser.standalone = true
        browser.resetForWindow()
        lastWindow = browser
        return browser
    }

    func resetForWindow() {
        let home = EzMeBrowserTab(id: Self.homeTabID, title: "Home", url: Self.homeURL)
        tabs = [home]
        selectedID = Self.homeTabID
        address = Self.homeURL
        splitEnabled = false
        secondaryID = ""
    }
}
