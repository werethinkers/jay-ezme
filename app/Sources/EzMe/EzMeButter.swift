import SwiftUI
import AppKit

/// "Butter Desk" look: butter and cocoa, coral accents, top tabs instead of a sidebar.
enum Butter {
    /// The whole app follows one look switch: light (butter and cocoa, the default) or dark (Zerva). See brand/ZERVA-DESIGN.md.
    static let darkKey = "keydoDarkLook"
    static var isDark: Bool { UserDefaults.standard.bool(forKey: darkKey) }
    static var butter: Color { isDark ? Zerva.panel2 : Color(red: 0.957, green: 0.925, blue: 0.859) }
    static var cream: Color { isDark ? Zerva.bg : Color(red: 1.0, green: 0.980, blue: 0.945) }
    static var cocoa: Color { isDark ? Zerva.text : Color(red: 0.106, green: 0.227, blue: 0.208) }
    static var coral: Color { Color(red: 0.933, green: 0.541, blue: 0.294) }
    static var honey: Color { isDark ? Color.white.opacity(0.16) : Color(red: 0.906, green: 0.867, blue: 0.788) }
    static var dustyBlue: Color { isDark ? Color(red: 0.20, green: 0.29, blue: 0.36) : Color(red: 0.725, green: 0.851, blue: 0.827) }
    static var sage: Color { isDark ? Color(red: 0.22, green: 0.30, blue: 0.22) : Color(red: 0.867, green: 0.933, blue: 0.890) }
    static var blush: Color { isDark ? Color(red: 0.36, green: 0.23, blue: 0.20) : Color(red: 0.949, green: 0.808, blue: 0.647) }
    /// Cards, fields and sheets that used plain white.
    static var surface: Color { isDark ? Zerva.panel : Color.white }
    static var scheme: ColorScheme { isDark ? .dark : .light }
    /// Status and tag colours in the same family (they replace the bright system blue, green, purple and pink).
    static var leaf: Color { isDark ? Color(red: 0.435, green: 0.749, blue: 0.604) : Color(red: 0.184, green: 0.478, blue: 0.361) }
    static var teal: Color { isDark ? Color(red: 0.431, green: 0.757, blue: 0.788) : Color(red: 0.122, green: 0.435, blue: 0.471) }
    static var plum: Color { isDark ? Color(red: 0.663, green: 0.608, blue: 0.902) : Color(red: 0.416, green: 0.353, blue: 0.682) }
    static var rose: Color { isDark ? Color(red: 0.941, green: 0.549, blue: 0.651) : Color(red: 0.722, green: 0.290, blue: 0.404) }
    /// Deep green-black for window chrome and dark art (the "ink" of the illustrations).
    static var deep: Color { isDark ? Zerva.panel : Color(red: 0.090, green: 0.188, blue: 0.180) }
    /// Burnt orange for the second line of a headline and small accents on cream (4.8:1 on cream).
    static var burnt: Color { isDark ? Zerva.accent : Color(red: 0.710, green: 0.325, blue: 0.165) }
}

/// Sun / moon icon in the top bar: switches the whole app between the light and the dark look.
struct ButterThemeToggle: View {
    @AppStorage(Butter.darkKey) private var dark = false
    @State private var hover = false
    var body: some View {
        Button {
            dark.toggle()
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        } label: {
            Image(systemName: dark ? "sun.max.fill" : "moon.fill")
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(Butter.cocoa)
                .frame(width: 36, height: 36)
                .background(Circle().fill(hover ? Butter.honey : Butter.surface.opacity(0.7)))
                .overlay(Circle().stroke(Butter.honey, lineWidth: 1))
        }
        .buttonStyle(.kdPress).onHover { hover = $0 }
        .help(dark ? "Light look" : "Dark look")
    }
}

/// The five top-level tabs, built from the same list the old sidebar used so nothing goes missing.
struct ButterArea: Identifiable {
    var id: String
    var title: String
    var icon: String
    var items: [EzMeNavigation.Item]
    /// Shown as a round icon with no words (Setup).
    var iconOnly = false
}

enum ButterNav {
    static let areas: [ButterArea] = {
        let src = EzMeNavigation.areas
        func items(_ i: Int) -> [EzMeNavigation.Item] { i < src.count ? src[i].items : [] }
        let collectionBuilder = EzMeNavigation.Item(id: "Collection Builder", title: "Shortcut Builder", hint: "Make a whole set of shortcuts with AI.")
        let myFiles = EzMeNavigation.Item(id: "My Files", title: "My Files", hint: "Browse every folder like Finder, and organize files, contacts, links and tables.")
        let clipboard = EzMeNavigation.Item(id: "Clipboard", title: "Clipboard", hint: "Everything you copied, searchable, to copy again.")
        let clipboardDashboard = EzMeNavigation.Item(id: "Clipboard Dashboard", title: "Clipboard Dashboard", hint: "Counts and patterns of what you copy, with filters by type, app, time and your words.")
        let dailyBrief = EzMeNavigation.Item(id: "Daily Brief", title: "Daily Brief", hint: "What matters today from your mail, calls and WhatsApp, and your WhatsApp groups.")
        let cloudShare = EzMeNavigation.Item(id: "Cloud Share", title: "Cloud Share", hint: "Share files through your cloud. Other devices remind you to save them, with #tags and a shortcut.")
        let ezTools = EzMeNavigation.Item(id: "Ez Studio", title: "Ez Tools", hint: "Draw and fix pictures, resize media, edit video and more.")
        let appItems = items(3).filter { $0.id != "Browser" }
        let browser = items(3).filter { $0.id == "Browser" }
        // Home, Create, Manage, Browse, Setup. Collection Builder is in both Create and Manage; Ez Tools, My Files and the apps
        // and web links live in Manage; the browser is Browse; Setup is the last, icon-only tab.
        return [
            ButterArea(id: "Home", title: "Home", icon: "house", items: items(0)),
            ButterArea(id: "Create", title: "Create", icon: "wand.and.stars", items: items(2).filter { $0.id != "Ez Studio" } + [collectionBuilder]),
            ButterArea(id: "Manage", title: "Manage", icon: "books.vertical", items: items(1) + [myFiles, cloudShare, clipboard, clipboardDashboard, dailyBrief, collectionBuilder, ezTools] + appItems),
            ButterArea(id: "Browse", title: "Browse", icon: "globe", items: browser),
            ButterArea(id: "Setup", title: "Setup", icon: "gearshape", items: items(4), iconOnly: true),
        ]
    }()

    static func item(for section: String) -> EzMeNavigation.Item? {
        for a in areas { if let i = a.items.first(where: { $0.id == section }) { return i } }
        return nil
    }

    static func area(containing section: String) -> ButterArea {
        areas.first(where: { $0.items.contains(where: { $0.id == section }) }) ?? areas[0]
    }
}

/// Top tabs, with a row of sub-tab pills for the open tab. Replaces the purple sidebar and header.
struct ButterTopBar: View {
    @Binding var section: String
    var browserPanelVisible: Bool
    var browserWidth: CGFloat
    var onSidebarToggle: (() -> Void)? = nil
    var onPanelSize: (CGFloat) -> Void
    var onFullScreen: () -> Void
    var onToggleBrowser: () -> Void
    var onOpen: (String) -> Void
    /// Browser-only buttons (bookmarks bar, options) shown at the right of the top row.
    var browserExtra: AnyView? = nil
    /// The row of sub-menus and the tip row under the top bar can each be hidden to give the page more room. Remembered across launches.
    @AppStorage("keydoHideTipRow") private var hideTipRow = false
    /// The tip (suggestion) row slides in when you open a tab and slides away by itself after 3 seconds.
    @AppStorage(PillLook.key) private var dynamicIsland = true
    @AppStorage(KeyDoSimple.key) private var simpleHome = true
    @AppStorage("keydoTipsAutoHide") private var tipsAutoHide = true
    @State private var tipFlash = true
    @State private var tipWork: DispatchWorkItem?
    private func flashTip() {
        tipWork?.cancel()
        withAnimation(.easeInOut(duration: 0.22)) { tipFlash = true }
        let work = DispatchWorkItem { withAnimation(.easeInOut(duration: 0.3)) { tipFlash = false } }
        tipWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }
    @AppStorage(KeyDoTour.liveKey) private var liveGuidelines = false
    @State private var showStartup = false
    /// Where the browser opens: a new window (default), this KeyDo window or the side panel.
    @AppStorage("keydoBrowserOpens") private var browserOpens = "window"
    @Environment(\.openWindow) private var openWindow
    /// Width of the bar. Below about 1,000 points the logo is shown as its icon only, to leave room for the tabs.
    @State private var barWidth: CGFloat = 1400

    @ViewBuilder private var topBarLogo: some View {
        if barWidth >= 1000, let logo = ezMeBrandImage() {
            Image(nsImage: logo).resizable().scaledToFit().frame(width: 136, height: 39).help("KeyDo")
        } else if let icon = keyDoIconImage() {
            Image(nsImage: icon).resizable().scaledToFit().padding(5).frame(width: 36, height: 36)
                .background(Butter.cream, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Butter.honey, lineWidth: 1))
                .help("KeyDo")
        } else {
            Text("KeyDo").font(.system(size: 20, weight: .bold, design: .serif)).foregroundStyle(Butter.cocoa)
        }
    }

    @State private var openArea: String?
    /// The highlighted tab pill is one shape that glides from tab to tab.
    @Namespace private var pillNS
    @ObservedObject private var history = KeyDoNavHistory.shared

    /// One round icon per page, so the drop-down menus read at a glance.
    static func symbol(for id: String) -> String {
        switch id {
        case "Dashboard": return "house.fill"
        case "My shortcuts": return "bolt.fill"
        case "Collections": return "square.stack.3d.up.fill"
        case "Sound & media": return "photo.on.rectangle.angled"
        case "Live & dynamic": return "clock.badge.checkmark.fill"
        case "AppDesigner": return "paintpalette.fill"
        case "AppBuilder": return "wand.and.stars"
        case "WishStudio": return "party.popper.fill"
        case "Ez Studio": return "wrench.and.screwdriver.fill"
        case "My Files": return "folder.fill"
        case "Cloud Share": return "icloud.and.arrow.down.fill"
        case "Clipboard": return "doc.on.clipboard.fill"
        case "Daily Brief": return "sun.max.fill"
        case "Clipboard Dashboard": return "chart.bar.xaxis"
        case "Collection Builder": return "square.stack.3d.up.fill"
        case "Ask KeyDo": return "bubble.left.and.text.bubble.right.fill"
        case "Shortcut ideas": return "lightbulb.fill"
        case "Marketplace": return "storefront.fill"
        case "Ezyourlife apps": return "sparkles"
        case "Apps & links": return "link"
        case "Desktop apps": return "macwindow"
        case "Browser": return "globe"
        case "Learn": return "graduationcap.fill"
        case "Connectors": return "puzzlepiece.extension.fill"
        case "API configuration": return "key.fill"
        case "KeyDo credits": return "bolt.circle.fill"
        case "Ezyourlife credits": return "leaf.fill"
        case "Settings": return "gearshape.fill"
        case "User guide": return "book.fill"
        default: return "circle.fill"
        }
    }

    private static let pillGradient = LinearGradient(colors: [Color(red: 0.98, green: 0.45, blue: 0.35), Color(red: 0.92, green: 0.30, blue: 0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)

    /// One Browse button holds every browser choice: open it, where it opens, the side panel and its size, full screen.
    private func browsePill(_ area: ButterArea, active: Bool) -> some View {
        Menu {
            Button("Open browser") { onOpen("Browser") }
            Button("New browser window") { openWindow(id: "browser") }
            Divider()
            Picker("Browser opens in", selection: $browserOpens) {
                Text("New window").tag("window")
                Text("This KeyDo window").tag("here")
                Text("Side panel").tag("panel")
            }
            Divider()
            Button(browserPanelVisible ? "Hide browser panel" : "Show browser panel", action: onToggleBrowser)
            Button("Small panel") { onPanelSize(360) }
            Button("Medium panel") { onPanelSize(560) }
            Button("Large panel") { onPanelSize(820) }
            Button("Huge panel") { onPanelSize(1100) }
            Divider()
            Button("Full screen browser") { onFullScreen() }
            Divider()
            Button("Browser on startup…") { showStartup = true }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: area.icon).font(.system(size: 12, weight: .bold))
                Text(browserPanelVisible ? "Browse \u{00B7} panel" : "Browse").font(ZervaFonts.text(13, .semibold))
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).opacity(0.7)
            }
            .padding(.horizontal, 13).padding(.vertical, 8)
            .foregroundStyle(active ? Color.white : Butter.cocoa)
            .background { glidingPill(active: active, glow: false) }
            .overlay(Capsule().stroke(active ? Color.clear : Butter.honey.opacity(0.8), lineWidth: 1))
            .contentShape(Capsule())
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .popover(isPresented: $showStartup, arrowEdge: .bottom) { BrowserStartupSettings() }
    }

    /// The pill behind a tab. Only the active tab draws the gradient, and because every tab uses the same matched id the gradient slides from the old tab to the new one.
    private func glidingPill(active: Bool, glow: Bool) -> some View {
        ZStack {
            Capsule().fill(Color.white.opacity(0.55))
            if active {
                Capsule().fill(ButterTopBar.pillGradient)
                    .shadow(color: glow ? Color(red: 0.92, green: 0.30, blue: 0.45).opacity(0.28) : .clear, radius: 6, y: 3)
                    .matchedGeometryEffect(id: "kdActivePill", in: pillNS)
            }
        }
    }

    @ViewBuilder private func areaPill(_ area: ButterArea, current: ButterArea) -> some View {
        if area.id == "Browse" { browsePill(area, active: area.id == current.id) } else { regularAreaPill(area, current: current) }
    }

    private func regularAreaPill(_ area: ButterArea, current: ButterArea) -> some View {
        let active = area.id == current.id
        let here = ButterNav.item(for: section)
        return Button {
            if area.items.count <= 1 {
                if let first = area.items.first { openArea = nil; onOpen(first.id) }
            } else {
                openArea = openArea == area.id ? nil : area.id
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: area.icon).font(.system(size: area.iconOnly ? 14 : 12, weight: .bold))
                if !area.iconOnly { Text(area.title).font(ZervaFonts.text(13, .semibold)) }
                if active, !area.iconOnly, area.items.count > 1, let here, here.title != area.title {
                    Text(here.title).font(ZervaFonts.text(12, .semibold))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Color.white.opacity(0.22), in: Capsule())
                }
                if area.items.count > 1 && !area.iconOnly {
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).opacity(0.7)
                }
            }
            .padding(.horizontal, area.iconOnly ? 11 : 13).padding(.vertical, 8)
            .foregroundStyle(active ? Color.white : Butter.cocoa)
            .background { glidingPill(active: active, glow: true) }
            .overlay(Capsule().stroke(active ? Color.clear : Butter.honey.opacity(0.8), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.kdPress)
        .help(area.iconOnly ? area.title : "")
        .popover(isPresented: Binding(get: { openArea == area.id }, set: { on in if !on && openArea == area.id { openArea = nil } }), arrowEdge: .bottom) {
            areaMenu(area)
        }
    }

    private func areaMenu(_ area: ButterArea) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(area.items) { item in
                Button {
                    openArea = nil
                    onOpen(item.id)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: ButterTopBar.symbol(for: item.id)).font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(section == item.id ? AnyShapeStyle(ButterTopBar.pillGradient) : AnyShapeStyle(Butter.coral.opacity(0.75)), in: RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa)
                            Text(item.hint).font(ZervaFonts.text(10)).foregroundStyle(Butter.cocoa.opacity(0.62)).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        if section == item.id { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Butter.coral) }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .padding(.trailing, AppWindowView.supported.contains(item.id) ? 28 : 0)
                    .frame(width: 300, alignment: .leading)
                    .background(section == item.id ? Butter.honey.opacity(0.35) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.kdPress)
                .overlay(alignment: .trailing) {
                    if AppWindowView.supported.contains(item.id) {
                        Button { openArea = nil; openWindow(id: "app", value: item.id) } label: {
                            Image(systemName: "macwindow.badge.plus").font(.system(size: 12, weight: .medium)).foregroundStyle(Butter.cocoa.opacity(0.7))
                                .frame(width: 24, height: 24).contentShape(Rectangle())
                        }
                        .buttonStyle(.kdPress).padding(.trailing, 6).help("Open \(item.title) in a new window")
                    }
                }
            }
        }
        .padding(10)
        .background(Butter.cream)
        .kdGrowIn(anchor: .top)
    }

    var body: some View {
        let current = ButterNav.area(containing: section)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                if let toggle = onSidebarToggle {
                    Button(action: toggle) {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Butter.cocoa)
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.kdPress)
                    .help("Toggle side menu")
                }
                KeyDoBackForward(history: history, section: $section)
                topBarLogo
                    .padding(.trailing, 10)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ButterNav.areas) { area in
                            areaPill(area, current: current)
                        }
                    }
                    .padding(.vertical, 6).padding(.horizontal, 2)
                    .animation(KDMotion.glide, value: current.id)
                }
                Spacer(minLength: 0)
                Menu {
                    Button("Show the tip for this page") { flashTip() }
                    Toggle("Simple home", isOn: $simpleHome)
                    Toggle("Dynamic Island (the pill at the top of the screen)", isOn: $dynamicIsland)
                    Divider()
                    Toggle("Hide tips after 3 seconds", isOn: $tipsAutoHide)
                    Divider()
                    Button(hideTipRow ? "Show tip row" : "Hide tip row") { hideTipRow.toggle() }
                        .keyboardShortcut("m", modifiers: [.command, .shift])
                } label: {
                    Image(systemName: hideTipRow ? "chevron.down.square" : "chevron.up.square")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Butter.cocoa)
                        .padding(5)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Hide or show the tip row (\u{21E7}\u{2318}M)")
                if let browserExtra { browserExtra }
                KeyDoMicButton()
                ButterThemeToggle()
                LifeWordsButton()
                ButterTourButton(section: $section)
                ButterUpdateButton()
            }
            .padding(.horizontal, 18).padding(.vertical, 10)

            if (tipsAutoHide ? tipFlash : (liveGuidelines || !hideTipRow)), let item = ButterNav.item(for: section) {
                HStack(spacing: 8) {
                    Image(systemName: "lightbulb.fill").foregroundStyle(Butter.coral)
                    Text(liveGuidelines ? item.hint + "  " + KeyDoTour.guideline(for: section) : item.hint).font(ZervaFonts.text(13, .medium)).foregroundStyle(Butter.cocoa)
                    Spacer()
                    Button { tipWork?.cancel(); withAnimation(.easeInOut(duration: 0.22)) { tipFlash = false; if !tipsAutoHide { hideTipRow = true } } } label: {
                        Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Butter.cocoa.opacity(0.55)).padding(4)
                    }
                    .buttonStyle(.kdPress)
                    .help("Close this tip. Bring it back from the arrow button at the top right.")
                }
                .padding(.horizontal, 18).padding(.vertical, 8)
                .background(Butter.honey.opacity(0.35))
            }
            Rectangle().fill(Butter.honey).frame(height: 1)
        }
        .background(Butter.cream)
        .background(GeometryReader { proxy in
            Color.clear
                .onAppear { barWidth = proxy.size.width }
                .onChange(of: proxy.size.width) { barWidth = $0 }
        })
        .animation(.easeInOut(duration: 0.18), value: hideTipRow)
        .animation(.easeInOut(duration: 0.22), value: tipFlash)
        .onChange(of: section) { _ in flashTip() }
        .onAppear { history.visited(section); flashTip() }
        .onChange(of: section) { _, value in history.visited(value) }
    }
}

/// One pill-shaped bar used wherever EzMe asks for a search: it finds things, and takes a plain sentence too.
struct MerlinBar: View {
    @Binding var text: String
    var placeholder: String = "Find a shortcut, or tell Merlin what you need"
    var onSubmit: () -> Void = {}
    /// Extra height for the browser address bar (about 20% taller than the search bars).
    var verticalPadding: CGFloat = 11
    var showsBadge = true
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Butter.coral)
                .scaleEffect(focused ? 1.18 : 1).rotationEffect(.degrees(focused ? -8 : 0))
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .foregroundStyle(Butter.cocoa)
                .focused($focused)
                .onSubmit(onSubmit)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Butter.cocoa.opacity(0.4)) }
                    .buttonStyle(.kdPress)
            }
            if showsBadge {
                Text("Merlin")
                    .font(ZervaFonts.text(11, .bold))
                    .padding(.horizontal, 9).padding(.vertical, 3)
                    .foregroundStyle(Butter.cream)
                    .background(Butter.coral, in: Capsule())
            }
        }
        .padding(.horizontal, 16).padding(.vertical, verticalPadding)
        .background(Butter.cream, in: Capsule())
        .overlay(Capsule().stroke(focused ? Butter.coral : Butter.honey, lineWidth: focused ? 2 : 1.5))
        .shadow(color: Butter.coral.opacity(focused ? 0.22 : 0), radius: 8, y: 2)
        .scaleEffect(focused ? 1.012 : 1, anchor: .leading)
        .animation(KDMotion.glide, value: focused)
    }
}

/// Collapsible section. Use this instead of long open lists.
struct ButterAccordion<Content: View>: View {
    let title: String
    var subtitle: String?
    var icon: String?
    @State private var open: Bool
    private let content: Content

    init(_ title: String, subtitle: String? = nil, icon: String? = nil, open: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self._open = State(initialValue: open)
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { open.toggle() }
            } label: {
                HStack(spacing: 12) {
                    if let icon = icon {
                        Image(systemName: icon)
                            .foregroundStyle(Butter.coral)
                            .frame(width: 30, height: 30)
                            .background(Butter.butter, in: RoundedRectangle(cornerRadius: 9))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(ZervaFonts.text(15, .bold)).foregroundStyle(Butter.cocoa)
                        if let subtitle = subtitle {
                            Text(subtitle).font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa.opacity(0.65))
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Butter.cocoa.opacity(0.6))
                        .rotationEffect(.degrees(open ? 90 : 0))
                }
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.kdPress)
            if open {
                Rectangle().fill(Butter.honey.opacity(0.7)).frame(height: 1)
                content.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Butter.cream, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Butter.honey, lineWidth: 1.5))
    }
}

/// Reads a picture from disk once and remembers it, so screens stop re-reading files on every redraw.
enum EzMeImageCache {
    private static let cache = NSCache<NSString, NSImage>()
    static func load(contentsOfFile path: String) -> NSImage? {
        guard !path.isEmpty else { return nil }
        var stamp: TimeInterval = 0
        if let attrs = try? FileManager.default.attributesOfItem(atPath: path), let d = attrs[.modificationDate] as? Date { stamp = d.timeIntervalSince1970 }
        let key = "\(path)|\(stamp)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let image = NSImage(contentsOfFile: path) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}

/// "Check for updates" in the top bar. Turns coral with "Update ready" when a new build is out.
struct ButterUpdateButton: View {
    @ObservedObject private var updater = EzMeUpdater.shared

    var body: some View {
        Button { updater.checkFromMenu() } label: {
            HStack(spacing: 6) {
                Image(systemName: updater.updateAvailable ? "arrow.down.circle.fill" : "arrow.triangle.2.circlepath")
                Text(updater.updateAvailable ? "Update ready" : "Check for updates")
            }
            .font(ZervaFonts.text(12, .semibold))
            .padding(.horizontal, 11).padding(.vertical, 6)
            .foregroundStyle(updater.updateAvailable ? Butter.cream : Butter.cocoa)
            .background(updater.updateAvailable ? Butter.coral : Color.clear, in: Capsule())
            .overlay(Capsule().stroke(updater.updateAvailable ? Butter.coral : Butter.honey, lineWidth: 1.5))
        }
        .buttonStyle(.kdPress)
        .help("Version \(updater.currentVersion) (build \(updater.currentBuild))")
    }
}

/// Drag this thin bar to make the browser panel as wide as you like.
struct ButterResizeHandle: View {
    @Binding var width: CGFloat
    @State private var startWidth: CGFloat?

    var body: some View {
        Rectangle()
            .fill(Butter.honey)
            .frame(width: 5)
            .overlay(Capsule().fill(Butter.cocoa.opacity(0.35)).frame(width: 3, height: 36))
            .contentShape(Rectangle())
            .onHover { inside in if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() } }
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    if startWidth == nil { startWidth = width }
                    width = min(1400, max(320, (startWidth ?? width) - value.translation.width))
                }
                .onEnded { _ in startWidth = nil })
            .help("Drag to resize the browser")
    }
}

extension Notification.Name {
    static let ezmeOpenBuilderApp = Notification.Name("EzMeOpenBuilderApp")
    static let ezmeOpenSite = Notification.Name("EzMeOpenSite")
}

struct EzMeBuilderHit: Identifiable {
    var id: String { name }
    let name: String
    let detail: String
    let iconPath: String?
    var score: Int = 0
}

/// Things the search can find besides shortcuts: AppBuilder cards and saved websites. Matching understands plain sentences.
enum EzMeSearchSources {
    static var savedSites: () -> [EzMeSavedSite] = { [] }

    static func builderApps(matching query: String) -> [EzMeBuilderHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let json = UserDefaults.standard.string(forKey: "ezmeCustomBuilderAppsJSON") ?? "[]"
        let custom = (try? JSONDecoder().decode([String].self, from: Data(json.utf8))) ?? []
        var names = ["Collection Builder", "MyDatabase"]
        for name in custom where !names.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) { names.append(name) }
        var hits: [EzMeBuilderHit] = []
        for name in names {
            let detail = UserDefaults.standard.string(forKey: "ezmeBuilderDescription." + name)
                ?? UserDefaults.standard.string(forKey: "ezmeBuilderPrompt." + name) ?? "AppBuilder app"
            let score = EzMeWords.looseScore(query: q, title: name, detail: detail)
            if score > 0 || name.localizedCaseInsensitiveContains(q) {
                hits.append(EzMeBuilderHit(name: name, detail: detail, iconPath: UserDefaults.standard.string(forKey: "ezmeBuilderAppIcon." + name), score: max(score, 1)))
            }
        }
        return Array(hits.sorted { $0.score > $1.score }.prefix(6))
    }

    static func score(site: EzMeSavedSite, query: String) -> Int {
        EzMeWords.looseScore(query: query, title: site.title, detail: site.url, extra: site.tags + [site.note, site.collection])
    }

    static func sites(matching query: String) -> [EzMeSavedSite] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let scored = savedSites().map { ($0, score(site: $0, query: q)) }
            .filter { $0.1 > 0 || $0.0.title.localizedCaseInsensitiveContains(q) || $0.0.url.localizedCaseInsensitiveContains(q) }
        return Array(scored.sorted { $0.1 > $1.1 }.prefix(6).map { $0.0 })
    }
}

/// A search result card for things that are not plain shortcuts (AppBuilder cards, websites).
struct ButterHitRow: View {
    let title: String
    let subtitle: String
    let badge: String
    let symbol: String
    var iconPath: String? = nil
    var siteURL: String? = nil
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Group {
                    if let siteURL, iconPath == nil {
                        WebsiteIcon(url: siteURL, title: title, size: 30)
                    } else if let path = iconPath, let image = EzMeImageCache.load(contentsOfFile: path) {
                        Image(nsImage: image).resizable().scaledToFill()
                    } else {
                        Image(systemName: symbol).font(.system(size: 22, weight: .medium)).foregroundStyle(Butter.coral)
                    }
                }
                .frame(width: 56, height: 50)
                .background(Butter.butter)
                .clipShape(RoundedRectangle(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(ZervaFonts.text(15, .bold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                    Text(subtitle).font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa.opacity(0.65)).lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 6)
                Text(badge).font(ZervaFonts.text(10, .semibold)).foregroundStyle(Butter.cocoa)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Butter.honey.opacity(0.7), in: Capsule())
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(hover ? Butter.honey.opacity(0.45) : Butter.cream, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Butter.honey, lineWidth: 1.2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
        .onHover { hover = $0 }
    }
}

/// Lets the search popup ask the main window to open an AppBuilder card or a website.
struct EzMeOpenRequests: ViewModifier {
    @Binding var section: String
    var openSite: (String) -> Void
    var sendPrompt: (PromptDispatchRequest) -> Void = { _ in }

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .ezmeOpenBuilderApp)) { _ in
                section = "AppBuilder"
                UserDefaults.standard.set(true, forKey: "ezmeAppBuilderHasSeenHome")
                NSApp.activate(ignoringOtherApps: true)
            }
            .onReceive(NotificationCenter.default.publisher(for: .keydoNewWishApp)) { _ in
                section = "WishStudio"
                NSApp.activate(ignoringOtherApps: true)
            }
            .onReceive(NotificationCenter.default.publisher(for: .keydoPromptFill)) { _ in
                section = "Dashboard"
                NSApp.activate(ignoringOtherApps: true)
            }
            .onReceive(NotificationCenter.default.publisher(for: .keydoSendPrompt)) { note in
                if let request = note.object as? PromptDispatchRequest { sendPrompt(request) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .ezmeOpenSite)) { note in
                if let url = note.userInfo?["url"] as? String {
                    openSite(url)
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
    }
}

/// A small menu in the browser header: where the browser opens (new window by default, this KeyDo window or the side panel).
struct BrowserOpensMenu: View {
    @AppStorage(BrowserOpenMode.key) private var opens = "window"
    @State private var showStartup = false

    var body: some View {
        Menu {
            Picker("Browser opens in", selection: $opens) {
                Text("New window").tag("window")
                Text("This KeyDo window").tag("here")
                Text("Side panel").tag("panel")
            }
            Divider()
            Button("On startup…") { showStartup = true }
        } label: {
            Image(systemName: "slider.horizontal.3").font(.system(size: 12, weight: .medium)).foregroundStyle(Butter.cocoa)
                .frame(width: 26, height: 26)
                .background(Butter.cocoa.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .popover(isPresented: $showStartup, arrowEdge: .bottom) { BrowserStartupSettings() }
        .help("Where the browser opens, and what it opens on startup")
    }
}
