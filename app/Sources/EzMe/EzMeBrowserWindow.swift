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

    private static let pillGradient = LinearGradient(colors: [Color(red: 0.98, green: 0.45, blue: 0.35), Color(red: 0.92, green: 0.30, blue: 0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)

    private func goToKeyDo() {
        NSApp.activate(ignoringOtherApps: true)
        (NSApp.windows.first { $0.title != "KeyDo Browser" && $0.canBecomeMain })?.makeKeyAndOrderFront(nil)
    }

    /// Same bar as the KeyDo window: the same logo, the same round pills, the same mic and the same cream surface.
    private var header: some View {
        HStack(spacing: 12) {
            if let logo = ezMeBrandImage() {
                Image(nsImage: logo).resizable().scaledToFit().frame(width: 136, height: 39).help("KeyDo")
            } else {
                KeyDoBrandMark(height: 30)
            }
            Button { goToKeyDo() } label: {
                Label("Home", systemImage: "house.fill").font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa)
                    .padding(.horizontal, 16).frame(height: 38)
                    .background(Butter.cream, in: Capsule()).overlay(Capsule().stroke(Butter.honey, lineWidth: 1))
            }
            .buttonStyle(.plain).help("Go to KeyDo")
            Label("Browse", systemImage: "globe").font(ZervaFonts.text(14, .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 16).frame(height: 38)
                .background(Self.pillGradient, in: Capsule())
            Spacer()
            KeyDoMicButton(yielding: false)
            Menu {
                Picker("Browser opens in", selection: $opens) {
                    Text("New window").tag("window")
                    Text("This KeyDo window").tag("here")
                    Text("Side panel").tag("panel")
                }
                Divider()
                Button("Go to KeyDo") { goToKeyDo() }
            } label: {
                Label("Options", systemImage: "slider.horizontal.3").font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa)
                    .padding(.horizontal, 16).frame(height: 38)
                    .background(Butter.cream, in: Capsule()).overlay(Capsule().stroke(Butter.honey, lineWidth: 1))
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }
        .padding(.horizontal, 16).padding(.vertical, 9)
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
