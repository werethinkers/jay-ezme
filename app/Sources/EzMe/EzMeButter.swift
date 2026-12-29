import SwiftUI
import AppKit

/// The KeyDo look: charcoal, white and mist, with coral for the one main button. The names (butter, cocoa ...) are older than the colours.
enum Butter {
    /// The whole app follows one look switch: light (the default) or dark. See brand/BRAND.md.
    static let darkKey = "keydoDarkLook"
    static var isDark: Bool { UserDefaults.standard.bool(forKey: darkKey) }
    /// A colour that follows the look of the place it is drawn in. It is resolved when it is drawn, so switching the look never leaves
    /// old text behind, and a part that is always dark (the island, the clipboard popup) is readable by itself.
    static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        func make(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        let day = make(light), night = make(dark)
        return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? night : day })
    }
    /// The page.
    static let butter = pair(0xE9EDEF, 0x17191D)
    /// Bars, sheets and side lists.
    static let cream = pair(0xF6F8F9, 0x1D2024)
    /// Text and icons.
    static let cocoa = pair(0x1D2022, 0xEDEFF1)
    static let coral = pair(0xFC774D, 0xFF835C)
    /// Hairlines and borders.
    static let honey = pair(0xD5DADE, 0x363B42)
    static let dustyBlue = pair(0xDCE6EB, 0x24333D)
    static let sage = pair(0xDCEAE4, 0x22352D)
    static let blush = pair(0xFFD9CB, 0x47312A)
    /// Cards, fields and sheets that used plain white.
    static let surface = pair(0xFFFFFF, 0x23272C)
    static var scheme: ColorScheme { isDark ? .dark : .light }
    /// Text and icons on coral, in both looks. White on coral is too pale to read.
    static let onCoral = Color(red: 0.114, green: 0.125, blue: 0.133)
    /// The chosen item in a list, tab or menu, and the text on it. In the dark look it is a lighter grey, so nothing glares.
    static let chosen = pair(0x1D2022, 0x454C55)
    static let chosenInk = Color.white
    /// Quiet tiles that sit on a white (or dark) panel.
    static let tile = pair(0xE9EDEF, 0x2E3339)
    /// Status and tag colours in the same family (they replace the bright system blue, green, purple and pink).
    static let leaf = pair(0x2F7A5C, 0x74C7A2)
    static let teal = pair(0x1F6F78, 0x74C5CE)
    static let plum = pair(0x6A5AAE, 0xB0A4EC)
    static let rose = pair(0xB84A67, 0xF293AB)
    /// Charcoal for the top bar and dark panels.
    static let deep = pair(0x1D2022, 0x0E1012)
    /// Dark coral for small accents and links on light surfaces (5:1 on white).
    static let burnt = pair(0xBC3F17, 0xFFB79E)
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

/// The top of the KeyDo window. The dock itself is `KDDock` in EzMeNewLook.swift.
struct ButterTopBar: View {
    @Binding var section: String
    var onOpen: (String) -> Void
    /// The guideline line under the dock shows only while live guidelines are on (question mark menu).
    @AppStorage(KeyDoTour.liveKey) private var liveGuidelines = false
    var studioTool = ""
    @ObservedObject private var history = KeyDoNavHistory.shared
    @ObservedObject private var updater = EzMeUpdater.shared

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

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                KDDragArea()
                HStack(spacing: 6) {
                    KeyDoBackForward(history: history, section: $section)
                    Spacer(minLength: 0)
                    if updater.updateAvailable { ButterUpdateButton() }
                    KeyDoMicButton()
                    ButterThemeToggle()
                    ButterTourButton(section: $section)
                }
                .padding(.leading, 90).padding(.trailing, 16).frame(height: KDWindowChrome.barHeight)
                KDDock(section: section, open: onOpen)
            }
            .frame(height: 62, alignment: .top)
            KDSubTabs(section: section, detail: section == "Ez Studio" ? studioTool : "", open: onOpen)
            if liveGuidelines, let item = ButterNav.item(for: section) {
                Text(item.hint + "  " + KeyDoTour.guideline(for: section))
                    .font(ZervaFonts.text(13, .medium)).foregroundStyle(Butter.cocoa)
                    .frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.vertical, 8)
                    .background(Butter.tile)
            }
        }
        .background(Butter.butter)
        .onAppear { history.visited(section) }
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
            Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .semibold)).foregroundStyle(Butter.inkMuted)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(ZervaFonts.text(15, .medium))
                .foregroundStyle(Butter.cocoa)
                .focused($focused)
                .onSubmit(onSubmit)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Butter.inkMuted).frame(width: 22, height: 22).contentShape(Rectangle()) }
                    .buttonStyle(.kdPress).accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, verticalPadding)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(focused ? Butter.cocoa : Butter.panelLine, lineWidth: focused ? 1.5 : 1))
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
                            .foregroundStyle(Butter.cocoa)
                            .frame(width: 32, height: 32)
                            .background(Butter.tile, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(ZervaFonts.text(15, .bold)).foregroundStyle(Butter.cocoa)
                        if let subtitle = subtitle {
                            Text(subtitle).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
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
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
            .foregroundStyle(updater.updateAvailable ? Butter.onCoral : Butter.cocoa)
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
                    Text(subtitle).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).lineLimit(2).multilineTextAlignment(.leading)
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
            Picker("Open links in", selection: $opens) {
                Text("New window").tag("window")
                Text("This KeyDo window").tag("here")
                Text("Side panel").tag("panel")
                Text("My usual browser").tag("mine")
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
