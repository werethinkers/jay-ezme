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
    @AppStorage(BrowserOpenMode.key) private var opens = "window"

    /// The same cream bar as the KeyDo window, so the browser reads as one part of the app.
    private var header: some View {
        HStack(spacing: 10) {
            if let icon = keyDoIconImage() {
                Image(nsImage: icon).resizable().scaledToFit().padding(4).frame(width: 30, height: 30)
                    .background(Butter.cream, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Butter.cocoa.opacity(0.12), lineWidth: 0.5))
            }
            Text("Browse").font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa)
            Spacer()
            KeyDoMicButton(yielding: false)
            Menu {
                Picker("Browser opens in", selection: $opens) {
                    Text("New window").tag("window")
                    Text("This KeyDo window").tag("here")
                    Text("Side panel").tag("panel")
                }
                Divider()
                Button("Go to KeyDo") { NSApp.activate(ignoringOtherApps: true); (NSApp.windows.first { $0.title != "KeyDo Browser" && $0.canBecomeMain })?.makeKeyAndOrderFront(nil) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "slider.horizontal.3")
                    Text("Options")
                }
                .font(ZervaFonts.text(12, .semibold)).foregroundColor(Butter.cocoa)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Butter.cocoa.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Butter.cream)
        .environment(\.colorScheme, .light)
        .overlay(alignment: .bottom) { Rectangle().fill(Butter.cocoa.opacity(0.1)).frame(height: 0.5) }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            BrowserWorkspace(state: state, showControls: $showControls)
                .padding(10)
        }
        .background(Butter.butter)
        .overlay(alignment: .bottom) { KeyDoVoiceHUD().padding(.bottom, 14) }
        .frame(minWidth: 720, minHeight: 520)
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
