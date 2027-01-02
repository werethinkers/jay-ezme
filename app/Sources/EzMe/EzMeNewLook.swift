// EzMeNewLook.swift
// The KeyDo window: a dock with four places (Today, Shortcuts, Tools, Settings), the Today page and the Tools page.
// This file only draws. Every page it opens is the same page as before, reached by the same section name.
import SwiftUI
import AppKit

// MARK: - The mark

/// The KeyDo mark, drawn as shapes so it is sharp at any size: a key with a K on it, and the leg of the K is the \ key.
@MainActor struct KDMark: View {
    var size: CGFloat = 32
    /// True on the charcoal dock and other dark surfaces: a white key with a charcoal K.
    var onDark = false

    var body: some View {
        Canvas { context, canvas in
            let unit = canvas.width / 96
            let top: Color = onDark ? .white : Color(red: 0.114, green: 0.125, blue: 0.133)
            let edge: Color = onDark ? Color(red: 0.682, green: 0.714, blue: 0.737) : .black
            let letter: Color = onDark ? Color(red: 0.114, green: 0.125, blue: 0.133) : .white
            func key(_ y: CGFloat) -> Path {
                Path(roundedRect: CGRect(x: 4 * unit, y: y * unit, width: 88 * unit, height: 84 * unit), cornerRadius: 24 * unit, style: .continuous)
            }
            func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> Path {
                var path = Path()
                path.move(to: CGPoint(x: x1 * unit, y: y1 * unit))
                path.addLine(to: CGPoint(x: x2 * unit, y: y2 * unit))
                return path
            }
            let stroke = StrokeStyle(lineWidth: 12 * unit, lineCap: .round)
            context.fill(key(10), with: .color(edge))
            context.fill(key(2), with: .color(top))
            context.stroke(line(62, 23, 43, 41), with: .color(letter), style: stroke)
            context.stroke(line(47, 47, 64, 65), with: .color(top), style: StrokeStyle(lineWidth: 20 * unit, lineCap: .round))
            context.stroke(line(33, 23, 33, 65), with: .color(letter), style: stroke)
            context.stroke(line(48, 48, 64, 65), with: .color(Butter.coral), style: stroke)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("KeyDo")
    }
}

/// A small key cap with a letter or a short name on it.
@MainActor struct KDKeyCap: View {
    var label: String
    var size: CGFloat = 26

    var body: some View {
        Text(label)
            .font(ZervaFonts.text(size * 0.46, .bold))
            .foregroundStyle(Butter.cocoa)
            .padding(.horizontal, size * 0.26)
            .frame(minWidth: size, minHeight: size)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous).stroke(Butter.honey, lineWidth: 1))
    }
}

extension Butter {
    static let dockChosen = pair(0xFFFFFF, 0x363C44)
    static let dockInk = pair(0x1D2022, 0xFFFFFF)
    static let dockLine = pair(0x1D2022, 0x2C3137)
    static let panelLine = pair(0xC3CACF, 0x3A4047)
}

// MARK: - The four places

/// Which of the four places a page belongs to, and the pages that sit side by side in Shortcuts and Settings.
enum KDPlaces {
    static let tools = "KeyDo Tools"
    static let prompt = "Prompt Builder"
    static let cards = "Cards"

    struct Place: Identifiable {
        let id: String
        let title: String
    }
    struct SubTab: Identifiable {
        let id: String
        let title: String
    }

    static let all: [Place] = [
        Place(id: "Dashboard", title: "Today"),
        Place(id: "My shortcuts", title: "Shortcuts"),
        Place(id: tools, title: "Tools"),
        Place(id: "Browser", title: "Browser"),
        Place(id: "Settings", title: "Settings"),
    ]

    static let shortcutTabs: [SubTab] = [
        SubTab(id: "My shortcuts", title: "All shortcuts"),
        SubTab(id: "Collections", title: "Collections"),
        SubTab(id: "Live & dynamic", title: "Live values"),
        SubTab(id: "Shortcut ideas", title: "Ready shortcuts"),
        SubTab(id: "Collection Builder", title: "Shortcut Builder"),
    ]

    static let settingsTabs: [SubTab] = [
        SubTab(id: "Settings", title: "Account and look"),
        SubTab(id: "API configuration", title: "AI keys"),
        SubTab(id: "KeyDo credits", title: "Credits"),
        SubTab(id: "Ezyourlife credits", title: "Ezyourlife coins"),
        SubTab(id: "Ask KeyDo", title: "Ask KeyDo"),
        SubTab(id: "Learn", title: "Learn"),
        SubTab(id: "User guide", title: "Guide"),
    ]

    static func place(for section: String) -> String {
        if section == "Dashboard" { return "Dashboard" }
        if section == "Browser" { return "Browser" }
        if shortcutTabs.contains(where: { $0.id == section }) { return "My shortcuts" }
        if settingsTabs.contains(where: { $0.id == section }) { return "Settings" }
        return tools
    }

    /// The name of a tool page, shown beside the way back to Tools.
    static func toolTitle(_ section: String) -> String {
        switch section {
        case prompt: return "Prompt Builder"
        case "Sound & media": return "Media"
        case "Ez Studio": return "Pictures and video"
        case "Desktop apps": return "Mac apps"
        default: return section
        }
    }
}

/// The charcoal dock that hangs from the top of the window.
@MainActor struct KDDock: View {
    var section: String
    var open: (String) -> Void
    @Namespace private var glide
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let current = KDPlaces.place(for: section)
        HStack(spacing: 2) {
            HStack(spacing: 9) {
                KDMark(size: 28, onDark: true)
                Text("KeyDo").font(ZervaFonts.display(18)).tracking(-0.6).foregroundStyle(.white)
            }
            .padding(.trailing, 14)
            .accessibilityElement(children: .combine)
            ForEach(KDPlaces.all) { place in
                KDDockItem(title: place.title, active: place.id == current, glide: glide) { open(place.id) }
            }
        }
        .padding(.leading, 16).padding(.trailing, 9).padding(.vertical, 9)
        .background(Butter.deep, in: UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20, style: .continuous))
        .overlay(UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20, style: .continuous).stroke(Butter.dockLine, lineWidth: 1).padding(.top, -2))
        .clipped()
        .animation(reduceMotion ? nil : KDMotion.glide, value: current)
    }
}

@MainActor private struct KDDockItem: View {
    var title: String
    var active: Bool
    var glide: Namespace.ID
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(ZervaFonts.text(14, active ? .semibold : .medium))
                .foregroundStyle(active ? Butter.dockInk : Color.white.opacity(hovering ? 1 : 0.86))
                .padding(.horizontal, 16).frame(height: 34)
                .background {
                    if active {
                        RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Butter.dockChosen)
                            .matchedGeometryEffect(id: "kdDock", in: glide)
                    } else if hovering {
                        RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.14))
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// The quiet row under the dock: pages that belong together in Shortcuts and Settings, or the way back to Tools.
@MainActor struct KDSubTabs: View {
    var section: String
    /// The picture or video tool that is open, when one is.
    var detail = ""
    var open: (String) -> Void
    /// The app that is open inside AppBuilder ("Home" is the list of apps).
    @AppStorage("ezmeAIBuilderApp") private var builder = "Home"

    private var tabs: [KDPlaces.SubTab] {
        switch KDPlaces.place(for: section) {
        case "My shortcuts": return KDPlaces.shortcutTabs
        default: return []
        }
    }

    var body: some View {
        if !tabs.isEmpty {
            HStack(spacing: 4) {
                ForEach(tabs) { tab in
                    KDSubTabItem(title: tab.title, active: tab.id == section) { open(tab.id) }
                }
            }
            .padding(.top, 6).padding(.bottom, 10)
        } else if KDPlaces.place(for: section) == "Settings" && section != "Settings" {
            back("Settings", to: "Settings", title: KDPlaces.settingsTabs.first { $0.id == section }?.title ?? section)
        } else if KDPlaces.place(for: section) == KDPlaces.tools && section != KDPlaces.tools && section != "Browser" {
            if section == "AppBuilder" && builder != "Home" && KDCatalog.tool(builder: builder) == nil {
                // One of the person's own apps: the way back is their list.
                KDToolHeader(back: "Your apps", title: KDAppName.short(builderDisplayName(builder)), tool: nil) { builder = "Home" }
            } else {
                back("All tools", to: KDPlaces.tools, title: detail.isEmpty ? KDPlaces.toolTitle(section) : detail)
            }
        }
    }

    private func back(_ label: String, to place: String, title: String) -> some View {
        let tool = section == "AppBuilder" ? KDCatalog.tool(builder: builder) : KDCatalog.tool(on: section, named: title)
        return KDToolHeader(back: label, title: tool?.title ?? title, tool: tool) { open(place) }
    }
}

/// The line at the top of every tool: the way back, what it is, what to type to get it anywhere, and a pin.
@MainActor struct KDToolHeader: View {
    var back: String
    var title: String
    var tool: KDTool?
    var goBack: () -> Void
    @ObservedObject private var pins = KDPins.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 12) {
            Button(action: goBack) {
                Image(systemName: "chevron.left").font(.system(size: 14, weight: .bold)).foregroundStyle(Butter.cocoa)
                    .frame(width: 38, height: 38).background(Butter.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous)).contentShape(Rectangle())
            }
            .buttonStyle(.kdPress).help(back).accessibilityLabel(back)
            if let tool { KDToolIcon(symbol: tool.symbol, job: KDCatalog.job(of: tool), size: 38) }
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(ZervaFonts.text(19, .bold)).tracking(-0.4).foregroundStyle(Butter.cocoa).lineLimit(1)
                if let tool { Text(tool.line).font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).lineLimit(1) }
            }
            Spacer(minLength: 8)
            if let tool {
                if !tool.code.isEmpty { KDKeyCap(label: tool.code, size: 26).help("Type this in any app") }
                Button { pins.toggle(tool.id) } label: {
                    Image(systemName: pins.has(tool.id) ? "pin.fill" : "pin").font(.system(size: 13, weight: .semibold)).foregroundStyle(pins.has(tool.id) ? Butter.burnt : Butter.inkMuted)
                        .frame(width: 34, height: 34).contentShape(Rectangle())
                }
                .buttonStyle(.kdPress).help(pins.has(tool.id) ? "Remove from favourites" : "Add to favourites").accessibilityLabel(pins.has(tool.id) ? "Unpin" : "Pin")
            }
        }
        .padding(.horizontal, 28).padding(.top, 4).padding(.bottom, family.isEmpty ? 12 : 8)
        if !family.isEmpty {
            // Tools of one kind, side by side.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(family) { item in
                        KDSubTabItem(title: item.title, active: item.id == tool?.id) { NotificationCenter.default.post(name: .keydoOpenTool, object: item.title) }
                    }
                }
                .padding(.horizontal, 28)
            }
            .padding(.bottom, 12)
        }
        }
    }
    private var family: [KDTool] { tool.map { KDToolRows.family(of: $0) } ?? [] }
}

/// The tools a person keeps at the top.
@MainActor final class KDPins: ObservableObject {
    static let shared = KDPins()
    static let key = "keydoPinnedTools"
    @Published private(set) var names: [String]

    private init() { names = UserDefaults.standard.stringArray(forKey: KDPins.key) ?? [] }
    func has(_ name: String) -> Bool { names.contains(name) }
    func toggle(_ name: String) {
        if let index = names.firstIndex(of: name) { names.remove(at: index) } else { names.append(name) }
        UserDefaults.standard.set(names, forKey: KDPins.key)
    }
}

/// A tool's icon on a quiet tile. One colour for all of them: coral stays for the main button.
@MainActor struct KDToolIcon: View {
    var symbol: String
    var job: String
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(KDJobColor.ink(job))
            .frame(width: size, height: size)
            .background(KDJobColor.wash(job), in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
    }
}

/// Every tool icon has the same quiet colours.
enum KDJobColor {
    static func ink(_ job: String) -> Color { Butter.cocoa }
    static func wash(_ job: String) -> Color { Butter.tile }
}

@MainActor private struct KDSubTabItem: View {
    var title: String
    var active: Bool
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(ZervaFonts.text(13, .semibold)).lineLimit(1)
                .foregroundStyle(active ? Butter.chosenInk : Butter.cocoa)
                .padding(.horizontal, 13).frame(height: 30)
                .background(active ? Butter.chosen : (hovering ? Butter.surface : Color.clear), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

// MARK: - Every tool, by the job it does

enum KDToolTarget {
    /// A page of the KeyDo window.
    case page(String)
    /// One of the built-in apps inside AppBuilder.
    case builder(String)
    /// One of the picture and video tools.
    case studio(String)
    /// Starts listening for a voice command.
    case speak
    /// The names and things KeyDo should know.
    case myWords
    /// Works in any app, not on a page: says how.
    case how(String)
    /// Does something at once, as if it had been said.
    case phrase(String)
    /// Puts an example in the box on Today.
    case ask(String)
    /// Opens the small timer card.
    case timer
    /// A website, opened in KeyDo's own browser.
    case site(String)
    /// A tool of the library, in its small window.
    case box(String)
}

struct KDTool: Identifiable {
    var id: String { title }
    let title: String
    let line: String
    let symbol: String
    /// What to type or press in any app, when the tool has that today.
    var code: String = ""
    /// Other words people use for it, for the search.
    var also: String = ""
    let target: KDToolTarget
}

struct KDJob: Identifiable {
    var id: String { title }
    let title: String
    let symbol: String
    let tools: [KDTool]
}

enum KDCatalog {
    /// Tools that need KeyDo's account server are left out of a copy that has none, so nothing here leads to a dead end.
    private static let needsServer: Set<String> = ["Cloud Share"]
    static let jobs: [KDJob] = everyJob.map { job in KDJob(title: job.title, symbol: job.symbol, tools: job.tools.filter { KeyDoServer.isSet || !needsServer.contains($0.title) }) }
    private static let everyJob: [KDJob] = [
        KDJob(title: "Type", symbol: "text.alignleft", tools: [
            KDTool(title: "Shortcuts", line: "Your saved words and files", symbol: "text.alignleft", also: "snippet text phrase", target: .page("My shortcuts")),
            KDTool(title: "Reply for me", line: "In the tone you want", symbol: "arrowshape.turn.up.left", code: "\\reply", also: "answer message email", target: .how("Copy a message, then type \\reply-friendly in any app. Other tones work too, such as \\reply-formal.")),
            KDTool(title: "Rewrite", line: "Improve copied text", symbol: "pencil", code: "\\paste", also: "grammar rephrase tone", target: .how("Copy some text, then type \\paste in any app to rewrite it before it lands.")),
            KDTool(title: "Live values", line: "Date, time and weather", symbol: "clock", also: "today date currency", target: .page("Live & dynamic")),
            KDTool(title: "Calculator", line: "Answers as you type", symbol: "plus.forwardslash.minus", code: "\\12*4", also: "sum maths calculate", target: .how("Type \\ and a sum in any app, such as \\12*4, then press Space.")),
            KDTool(title: "Convert", line: "Units, sizes, weights", symbol: "arrow.left.arrow.right", also: "km miles kg pounds celsius litres feet currency unit measure", target: .ask("12 km in miles")),
            KDTool(title: "World time and dates", line: "The time in London, days to go", symbol: "globe", also: "clock timezone zone days until calendar", target: .ask("time in London")),
            KDTool(title: "Ready shortcuts", line: "Replies, notes and prompts to add", symbol: "square.text.square", also: "ideas examples starter templates", target: .page("Shortcut ideas")),
        ]),
        KDJob(title: "Speak", symbol: "mic", tools: [
            KDTool(title: "Voice commands", line: "Say it, KeyDo does it", symbol: "waveform", code: "\\\\", also: "talk speak open listen", target: .speak),
            KDTool(title: "Fill a form", line: "Answer each box out loud", symbol: "list.bullet.rectangle", also: "voice dictate form", target: .how("Open any KeyDo form and press Fill by voice. KeyDo asks for each box and types your answer.")),
            KDTool(title: "Timer and reminders", line: "Counts down on the island", symbol: "timer", also: "alarm remind countdown pomodoro clock", target: .timer),
            KDTool(title: "Quick panel", line: "Listen and search", symbol: "rectangle.bottomthird.inset.filled", code: "fn Space", also: "popup mic", target: .how("Press fn and Space in any app. One small panel opens with your shortcuts, apps and templates, and it listens.")),
            KDTool(title: "My words", line: "Names it should know", symbol: "textformat.abc", also: "names dictionary spelling", target: .myWords),
        ]),
        KDJob(title: "Create", symbol: "sparkle", tools: [
            KDTool(title: "Prompt Builder", line: "Clear prompts for any AI", symbol: "sparkle", code: "\\p", also: "chatgpt claude gemini grok ai", target: .page(KDPlaces.prompt)),
            KDTool(title: "Cards", line: "Birthdays, thanks, holidays", symbol: "birthday.cake", code: "\\hbd-Name", also: "birthday diwali anniversary card wish greeting holi eid christmas wedding thank congratulations", target: .page(KDPlaces.cards)),
            KDTool(title: "Poster", line: "Ready in a second", symbol: "photo.artframe", code: "\\poster-summer", also: "flyer sale event sign notice", target: .phrase("make a poster")),
            KDTool(title: "Brands", line: "Your logo and colours, from your website", symbol: "seal", also: "brand logo website colours kit company", target: .page("Brands")),
            KDTool(title: "Ideas board", line: "Pictures you like, in one place", symbol: "photo.on.rectangle.angled", also: "pinterest inspiration mood board pin save picture style", target: .page(KDBoard.page)),
            KDTool(title: "Carousel", line: "Up to seven slides from one sentence", symbol: "rectangle.stack", also: "instagram linkedin slides post swipe", target: .ask("make a carousel about ")),
            KDTool(title: "Ad with Zerva", line: "A video ad from one sentence", symbol: "video", also: "zerva ugc commercial advert video ai", target: .ask("make an ad for ")),
            KDTool(title: "Hooks and captions", line: "First lines that stop a thumb", symbol: "text.quote", also: "zerva hook caption reels shorts tiktok instagram", target: .ask("give me hooks for ")),
            KDTool(title: "Campaign", line: "A two-week plan for your ads", symbol: "megaphone", also: "zerva marketing campaign plan ads", target: .ask("make a campaign for ")),
            KDTool(title: "Content calendar", line: "Thirty days of posts", symbol: "calendar.badge.plus", also: "zerva content social posts month plan", target: .ask("make a content calendar for ")),
            KDTool(title: "Motion film", line: "Moving words about anything", symbol: "play.rectangle", also: "motion graphics video animation reel zerva", target: .ask("make a motion graphics video about ")),
            KDTool(title: "Invoice", line: "A PDF you can paste", symbol: "doc.text", code: "\\invoice-Name", also: "bill payment gst tax receipt", target: .phrase("make an invoice")),
            KDTool(title: "AppDesigner", line: "Bills, agreements and forms", symbol: "doc.richtext", also: "invoice document pdf quotation letter", target: .page("AppDesigner")),
            KDTool(title: "Image Studio", line: "Draw pictures with AI", symbol: "photo", code: "\\img", also: "picture draw generate", target: .studio("Image Studio")),
            KDTool(title: "Video Editor", line: "Cut, join, add music", symbol: "film", also: "clip trim movie", target: .studio("Video Editor")),
            KDTool(title: "AppBuilder", line: "Make your own small tool", symbol: "square.grid.2x2", also: "app custom", target: .builder("Home")),
            KDTool(title: "Image Edit", line: "Fix or change a picture", symbol: "wand.and.stars", also: "photo retouch", target: .studio("ChatGPT Image Edit")),
            KDTool(title: "Resize and Crop", line: "Any size, any shape", symbol: "crop", also: "whatsapp instagram", target: .studio("Media Resizer")),
            KDTool(title: "Photo Collage", line: "Many photos, one picture", symbol: "square.grid.3x3", also: "grid photos", target: .studio("Photo Collage")),
            KDTool(title: "Logo on Background", line: "Put your logo on a scene", symbol: "photo.on.rectangle", also: "brand", target: .studio("Logo on Background")),
            KDTool(title: "Font Creator", line: "Letters of your own", symbol: "textformat", also: "alphabet", target: .studio("Font Creator")),
            KDTool(title: "Templates", line: "Start from a ready design", symbol: "rectangle.3.group", also: "template designer", target: .builder("Template Designer")),
            KDTool(title: "Shortcut Builder", line: "Make a whole set with AI", symbol: "square.stack.3d.up", also: "collection builder", target: .page("Collection Builder")),
            KDTool(title: "WishStudio", line: "Greetings as web pages, and gifts", symbol: "gift", also: "infographic web page gift box", target: .page("WishStudio")),
            KDTool(title: "Ezyourlife apps", line: "Small helpers, ready to run", symbol: "sparkles", also: "merlin", target: .page("Ezyourlife apps")),
        ]),
        KDJob(title: "Find", symbol: "magnifyingglass", tools: [
            KDTool(title: "Clipboard", line: "Everything you copied", symbol: "doc.on.clipboard", code: "\u{2303}\u{2318}C", also: "copy paste history", target: .page("Clipboard")),
            KDTool(title: "Read my screen", line: "Says what is happening, and what to do next", symbol: "eye", also: "explain summary what is on screen look see", target: .phrase("read my screen")),
            KDTool(title: "Circle to search", line: "Draw around anything to ask about it", symbol: "lasso", also: "search lens translate explain copy picture circle", target: .phrase("circle to search")),
            KDTool(title: "Text from screen", line: "Copy words out of anything", symbol: "text.viewfinder", also: "ocr read picture scan screenshot", target: .phrase("copy text from screen")),
            KDTool(title: "Pick a colour", line: "Copies its code", symbol: "eyedropper", also: "color picker hex palette", target: .phrase("pick a colour")),
            KDTool(title: "Files", line: "By name or words inside", symbol: "folder", also: "finder documents recent photos face", target: .page("My Files")),
            KDTool(title: "Browser", line: "Tabs, split view, side panel", symbol: "globe", also: "web internet safari chrome website search google", target: .page("Browser")),
            KDTool(title: "Apps and links", line: "Open anything you saved", symbol: "link", also: "website bookmark", target: .page("Apps & links")),
            KDTool(title: "Mac apps", line: "All the apps on this Mac", symbol: "macwindow", also: "desktop launch", target: .page("Desktop apps")),
            KDTool(title: "All tools", line: "Your apps and KeyDo, with one key", symbol: "square.grid.3x3", code: "\u{2303}\u{2318}K", also: "all tools utilities more list convert pdf window", target: .page(KDLibrary.page)),
            KDTool(title: "Ask KeyDo", line: "Which tool does what", symbol: "questionmark.bubble", also: "help", target: .page("Ask KeyDo")),
        ]),
        KDJob(title: "Organise", symbol: "tray.full", tools: [
            KDTool(title: "CRM", line: "People, companies, deals and meetings", symbol: "person.text.rectangle", also: "sampark kundkund customers leads", target: .site("https://kundkund.com/crm/")),
            KDTool(title: "Routines", line: "Tools that run by themselves", symbol: "arrow.triangle.2.circlepath", also: "automation automate schedule every day when trigger by itself", target: .page(KDLibrary.routines)),
            KDTool(title: "Collections", line: "Group what belongs together", symbol: "square.stack.3d.up", also: "folder customers products", target: .page("Collections")),
            KDTool(title: "Media", line: "Pictures, video and sound", symbol: "photo.on.rectangle.angled", also: "audio images", target: .page("Sound & media")),
            KDTool(title: "File shelf", line: "Drop files on the island", symbol: "tray", also: "drag hold airdrop", target: .how("Drag files to the island and let go. They wait there until you drag them out, copy them or send them with AirDrop. KeyDo never moves the files.")),
            KDTool(title: "Accounts", line: "Gmail, WhatsApp, Instagram, Zerva and more", symbol: "person.2", also: "connect sign in social link google whatsapp facebook linkedin permissions", target: .page("Accounts")),
            KDTool(title: "Talk to KeyDo", line: "It asks, you answer", symbol: "bubble.left.and.bubble.right", also: "assistant voice conversation siri help", target: .phrase("let's talk")),
            KDTool(title: "Morning brief", line: "Your day in one look", symbol: "sunrise", also: "today plan meetings mail daily", target: .phrase("brief me")),
            KDTool(title: "Meetings", line: "Today, with links to join", symbol: "calendar", also: "calendar schedule agenda zoom", target: .phrase("my meetings today")),
            KDTool(title: "Mail", line: "Your last mails in one look", symbol: "envelope", also: "inbox email summary reply", target: .phrase("read my last mails")),
            KDTool(title: "Daily Brief", line: "Mail, calls and chats", symbol: "sun.max", also: "today whatsapp", target: .page("Daily Brief")),
        ]),
        KDJob(title: "Share", symbol: "square.and.arrow.up", tools: [
            KDTool(title: "Cloud Share", line: "Send files to your other Mac", symbol: "icloud.and.arrow.up", also: "sync upload", target: .page("Cloud Share")),
            KDTool(title: "Marketplace", line: "Packs and templates", symbol: "storefront", also: "buy sell packs", target: .page("Marketplace")),
            KDTool(title: "Connectors", line: "Bring in other apps", symbol: "puzzlepiece.extension", also: "google zoho import", target: .page("Connectors")),
        ]),
    ]

    static let all: [KDTool] = jobs.flatMap { $0.tools }
    private static let jobNames: [String: String] = Dictionary(jobs.flatMap { job in job.tools.map { ($0.id, job.title) } }, uniquingKeysWith: { first, _ in first })

    static func job(of tool: KDTool) -> String { jobNames[tool.id] ?? "Type" }

    /// The tool that is an app inside AppBuilder.
    static func tool(builder name: String) -> KDTool? {
        all.first { if case .builder(let id) = $0.target { return id == name }; return false }
    }

    /// The tool a page belongs to, for the line at the top of it.
    static func tool(on section: String, named title: String) -> KDTool? {
        if let named = all.first(where: { $0.title == title }) { return named }
        return all.first { tool in
            switch tool.target {
            case .page(let id): return id == section
            case .studio(let name): return section == "Ez Studio" && name == title
            default: return false
            }
        }
    }

    static func find(_ words: String) -> [KDTool] {
        let parts = split(words)
        guard !parts.isEmpty else { return [] }
        return all.filter { matches($0, parts) }
    }

    static func matches(_ tool: KDTool, _ parts: [String]) -> Bool {
        let names = split(tool.title + " " + tool.line + " " + tool.also)
        return parts.allSatisfy { part in names.contains(where: { $0.hasPrefix(part) }) }
    }

    static func split(_ words: String) -> [String] {
        words.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }
}

// MARK: - One tool tile

@MainActor struct KDToolTile: View {
    var tool: KDTool
    /// On Today tiles sit on a white panel. On Tools they are white themselves.
    var plain = false
    var open: (KDToolTarget) -> Void
    @State private var hovering = false
    @State private var showHow = false
    @State private var showWords = false
    @State private var showTimer = false

    private var how: String {
        if case .how(let text) = tool.target { return text }
        return ""
    }

    var body: some View {
        Button(action: press) {
            HStack(spacing: 12) {
                KDToolIcon(symbol: tool.symbol, job: KDCatalog.job(of: tool), size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(tool.title).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                    Text(tool.line).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                }
                Spacer(minLength: 6)
                if !tool.code.isEmpty {
                    ViewThatFits(in: .horizontal) {
                        Text(tool.code).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.inkMuted).lineLimit(1).fixedSize()
                        Color.clear.frame(width: 0, height: 0)
                    }
                    .frame(maxWidth: 86, alignment: .trailing).layoutPriority(-1)
                }
            }
            .padding(.leading, 9).padding(.trailing, 12)
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .background(plain ? Butter.surface : (hovering ? Butter.honey : Butter.tile), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(plain && hovering ? Butter.cocoa.opacity(0.45) : Color.clear, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
        .contextMenu { Button(KDPins.shared.has(tool.id) ? "Remove from favourites" : "Add to favourites") { KDPins.shared.toggle(tool.id) } }
        .onHover { hovering = $0 }
        .help(tool.line)
        .popover(isPresented: $showHow, arrowEdge: .bottom) {
            Text(how).font(ZervaFonts.text(14)).foregroundStyle(Butter.cocoa)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 270, alignment: .leading).padding(16)
                .background(Butter.surface)
        }
        .popover(isPresented: $showTimer, arrowEdge: .bottom) { KDTimerPicker { showTimer = false } }
        .sheet(isPresented: $showWords) { LifeWordsSheet(first: false, done: { showWords = false }) }
    }

    private func press() {
        switch tool.target {
        case .how: showHow = true
        case .myWords: showWords = true
        case .timer: showTimer = true
        case .speak: KDTalk.shared.toggle()
        default: open(tool.target)
        }
    }
}

// MARK: - Today

@MainActor struct KDTodayView: View {
    @ObservedObject var db: DB
    var open: (KDToolTarget) -> Void
    /// Runs what was typed as a command, the same way a spoken one runs.
    var run: (String) -> Void
    var edit: (Clip) -> Void
    var newShortcut: (String) -> Void
    @ObservedObject private var clipboard = KeyDoClipboard.shared
    @ObservedObject private var sent = KDTodayWords.shared
    @ObservedObject private var day = KDDay.shared
    @ObservedObject private var pins = KDPins.shared
    @State private var words = ""
    @State private var hint = 0
    @State private var offer: KDOffer?
    /// The question that was answered today.
    @AppStorage("keydoAskedToday") private var asked = ""
    @FocusState private var typing: Bool
    /// Each visit shows one more thing the box can do.
    private let hints = ["Type it or say it", "What do I have tomorrow", "Make a carousel about better coffee at home", "What can you do for me today", "Make a poster for the summer sale and send it to Emma", "Tell Emma on WhatsApp that I am on my way", "Make an image of a red bicycle", "Read my last five mails", "Birthday card for Emma", "Remind me in 20 minutes to call home", "18 percent of 2400", "12 km in miles", "Time in London", "Copy text from screen"]

    private var query: String { words.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(spacing: 14) {
                scene
                if query.isEmpty { KDMakeRow(run: run) } else { panel }
            }
            if query.isEmpty { favourites }
            HStack(alignment: .top, spacing: 22) {
                shortcuts.frame(maxWidth: .infinity, alignment: .topLeading)
                copied.frame(width: 320)
            }
        }
        .frame(maxWidth: 1120, alignment: .leading)
        .frame(maxWidth: .infinity)
        .onAppear { takeWords(); day.refresh() }
        .onChange(of: sent.words) { _, _ in takeWords() }
    }

    /// The day in one picture: who you are, one box for everything, and one thing KeyDo would do for you now.
    private var scene: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text(KDHello.opening(Date(), name: KDMe.name)).font(ZervaFonts.display(56)).tracking(-2.4).lineLimit(1).minimumScaleFactor(0.55)
                TimelineView(.everyMinute) { now in Text(now.date.formatted(date: .omitted, time: .shortened) + "   \u{00B7}   " + today).font(ZervaFonts.text(16, .semibold)).monospacedDigit().lineLimit(1) }
            }
            .foregroundStyle(Color.white).multilineTextAlignment(.center).shadow(color: .black.opacity(0.28), radius: 7, y: 1)
            box
            HStack(spacing: 8) {
                quick("Brief me", "sunrise", "brief me")
                quick("Read my screen", "eye", "read my screen")
                quick("Circle to search", "lasso", "circle to search")
                quick("My messages", "bubble.left", "read my whatsapp messages")
                quick("My mail", "envelope", "read my last mails")
            }
            if let offer { question(offer) }
            if !day.focus.isEmpty { goal }
        }
        .padding(.horizontal, 28).padding(.top, 40).padding(.bottom, 28).frame(maxWidth: .infinity)
        .background(KDBrowserSky())
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .task { if let next = KDAssistant.shared.adOffer(), next.id != asked { offer = next } }
    }

    private var box: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkle").font(.system(size: 18, weight: .semibold)).foregroundStyle(Butter.onCoral)
            // White in both looks, so its letters are always the dark ones, the hint included.
            ZStack(alignment: .leading) {
                if words.isEmpty { Text(hints[hint % hints.count]).font(ZervaFonts.text(18, .medium)).foregroundStyle(Color(red: 0.32, green: 0.34, blue: 0.37)).lineLimit(1).allowsHitTesting(false).accessibilityHidden(true) }
                TextField("", text: $words).textFieldStyle(.plain).font(ZervaFonts.text(18, .medium)).foregroundStyle(Color(red: 0.09, green: 0.10, blue: 0.11)).focused($typing).onSubmit(submit).accessibilityLabel("Say or type what you need")
            }
            .environment(\.colorScheme, .light)
            if !query.isEmpty {
                Button { words = "" } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Butter.onCoral).frame(width: 30, height: 30).contentShape(Rectangle()) }
                    .buttonStyle(.kdPress).help("Clear").accessibilityLabel("Clear")
            }
            // With words in the box the button does them. Empty, it listens.
            Button { if query.isEmpty { typing = false; NSApp.keyWindow?.makeFirstResponder(nil); KDTalk.shared.toggle() } else { submit() } } label: {
                Label(query.isEmpty ? "Speak" : "Do it", systemImage: query.isEmpty ? "mic.fill" : "arrow.right").font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.onCoral).padding(.horizontal, 20).frame(height: 46).background(Butter.coral, in: Capsule()).contentShape(Capsule())
            }
            .buttonStyle(.kdPress)
        }
        .padding(.leading, 22).padding(.trailing, 8).frame(height: 62).frame(maxWidth: 660)
        .background(Color.white, in: Capsule()).shadow(color: .black.opacity(0.24), radius: 24, y: 11)
        .contentShape(Capsule()).onTapGesture { typing = true }
    }

    private func quick(_ title: String, _ symbol: String, _ command: String) -> some View {
        Button { run(command) } label: {
            Label(title, systemImage: symbol).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Color.white).lineLimit(1).padding(.horizontal, 14).frame(height: 38)
                .background(Color(red: 0.05, green: 0.13, blue: 0.24).opacity(0.72), in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(.kdPress)
    }

    /// Today's one thing: tick it off, or take it away when it was heard wrong.
    private var goal: some View {
        HStack(spacing: 10) {
            Button { day.setFocus(""); PillCenter.shared.done("Done for today") } label: { Image(systemName: "circle").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.white).frame(width: 30, height: 34).contentShape(Rectangle()) }.buttonStyle(.kdPress).help("Done").accessibilityLabel("Done: " + day.focus)
            Text(day.focus).font(ZervaFonts.text(15, .semibold)).foregroundStyle(Color.white).lineLimit(1)
            Button { day.setFocus("") } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.white).frame(width: 30, height: 34).contentShape(Rectangle()) }.buttonStyle(.kdPress).help("Remove").accessibilityLabel("Remove today\u{2019}s one thing")
        }
        .padding(.horizontal, 8).background(Color(red: 0.05, green: 0.13, blue: 0.24).opacity(0.72), in: Capsule())
    }

    /// One question with a yes. "Not now" brings nothing else today.
    private func question(_ offer: KDOffer) -> some View {
        HStack(spacing: 14) {
            Text(offer.ask).font(ZervaFonts.text(17, .bold)).foregroundStyle(Butter.onCoral).lineLimit(2)
            Spacer(minLength: 10)
            Button("Not now") { withAnimation(.easeOut(duration: 0.18)) { asked = offer.id; self.offer = nil } }.buttonStyle(.plain).font(ZervaFonts.text(15, .semibold)).foregroundStyle(Butter.onCoral).padding(.horizontal, 10).frame(height: 40).contentShape(Rectangle())
            Button { asked = offer.id; self.offer = nil; offer.run() } label: { Text("Yes, " + offer.button.prefix(1).lowercased() + offer.button.dropFirst()).font(ZervaFonts.text(15, .bold)).foregroundStyle(Color.white).padding(.horizontal, 18).frame(height: 42).background(Butter.onCoral, in: Capsule()).contentShape(Capsule()) }
                .buttonStyle(.kdPress)
        }
        .padding(.leading, 22).padding(.trailing, 9).frame(minHeight: 58).frame(maxWidth: 660)
        .background(Color(red: 0.965, green: 0.761, blue: 0.110), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .transition(.scale(scale: 0.96).combined(with: .opacity))
    }

    private var today: String {
        let next = day.today.first { !$0.allDay && $0.end > Date() }
        return [Date().formatted(.dateTime.weekday(.wide).day().month(.wide)), next.map { "Next: " + $0.title + " at " + KDFacts.clock($0.start) } ?? ""].filter { !$0.isEmpty }.joined(separator: "   \u{00B7}   ")
    }

    private func takeWords() {
        if words.isEmpty, sent.words.isEmpty { hint = (UserDefaults.standard.integer(forKey: "keydoHint") + 1) % hints.count; UserDefaults.standard.set(hint, forKey: "keydoHint") }
        guard !sent.words.isEmpty else { return }
        words = sent.words
        sent.words = ""
        typing = true
    }

    /// Pinned tools, one press away. The keys that work everywhere stand under them.
    private var favourites: some View {
        VStack(alignment: .leading, spacing: 16) {
            KDOnePress()
            // Only what was pinned by hand.
            if UserDefaults.standard.stringArray(forKey: KDPins.key) != nil, !pins.names.isEmpty {
                HStack(spacing: 8) {
                    ForEach(pins.names.compactMap { name in KDCatalog.all.first { $0.id == name } }.prefix(6)) { tool in KDLatelyChip(tool: tool, open: open) }
                    Spacer(minLength: 0)
                }
            }
            waysIn
        }
    }

    /// What fits the words in the box.
    private var panel: some View {
        found.background(Butter.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Butter.panelLine, lineWidth: 1))
    }

    /// Tools and shortcuts that match what is being typed. Return takes the first one.
    private var found: some View {
        let tools = Array(KDToolRows.find(query).prefix(4))
        let clips = matching
        let ready = answer
        return VStack(alignment: .leading, spacing: 6) {
            if let ready { ready }
            if !tools.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 6)], spacing: 6) {
                    ForEach(tools) { tool in KDToolTile(tool: tool, open: open) }
                }
            }
            ForEach(clips) { clip in KDClipRow(clip: clip, edit: edit) }
            if tools.isEmpty && clips.isEmpty && ready == nil {
                HStack(spacing: 10) {
                    Text("Press Return to ask KeyDo, or keep it as a shortcut.").font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted)
                    Spacer(minLength: 8)
                    Button("New shortcut") { newShortcut(query) }.buttonStyle(.kdBordered)
                }
                .padding(.horizontal, 8).frame(minHeight: 58)
            }
        }
        .padding(9)
    }

    /// A card or a sum that KeyDo already understood while you type.
    private var answer: KDReadyRow? {
        if let card = KDAsk.card(query) {
            return KDReadyRow(symbol: "birthday.cake", title: card.occasionTitle + " card" + (card.name.isEmpty ? "" : " for " + card.name), line: "Press Return to see it", action: submit)
        }
        if let sum = KDAsk.sum(query) {
            return KDReadyRow(symbol: "equal", title: sum, line: "Press Return to copy it", action: submit)
        }
        if let made = KDHandyRunner.preview(query) { return KDReadyRow(symbol: made.symbol, title: made.title, line: made.line, action: submit) }
        return nil
    }

    private var matching: [Clip] {
        let q = query.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "\\/"))
        guard !q.isEmpty else { return [] }
        return Array(db.clips.lazy.filter { KDTodayView.isOwn($0) && ($0.key.lowercased().contains(q) || $0.name.lowercased().contains(q)) }.prefix(5))
    }

    /// Words and files a person saved. Apps and websites are shortcuts too, but they would bury this list.
    nonisolated static func isOwn(_ clip: Clip) -> Bool {
        clip.appBundleIdentifier == nil && clip.appPath == nil && clip.webURL == nil && clip.isMathResult != true && (!clip.text.isEmpty || !clip.files.isEmpty)
    }

    private func submit() {
        guard !query.isEmpty else { return }
        let command = query
        words = ""
        run(command)
    }

    // More than one way in.
    private var waysIn: some View {
        HStack(spacing: 22) {
            way(["\\"], "Popup in any app")
            way(["Hold", "\\"], "Talk")
            way(["Hold", "fn"], "Talk")
            way(["\u{2303}\u{2318}C"], "Clipboard")
            way(["\u{2303}\u{2318}E"], "Circle to search")
            Spacer(minLength: 0)
        }
    }

    private func way(_ keys: [String], _ title: String) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(keys.enumerated()), id: \.offset) { item in KDKeyCap(label: item.element, size: 24) }
            Text(title).font(ZervaFonts.text(13, .medium)).foregroundStyle(Butter.inkMuted).lineLimit(1).padding(.leading, 3)
        }
        .accessibilityElement(children: .combine)
    }

    private var shortcuts: some View {
        // Favourites first, then words, then pictures and files.
        let own = db.clips.lazy.filter { KDTodayView.isOwn($0) }
        let best = Array(own.filter { $0.favorite == true }.prefix(5))
        let written = Array(own.filter { $0.favorite != true && !$0.text.isEmpty }.prefix(5 - best.count))
        let rows = best + written + Array(own.filter { $0.favorite != true && $0.text.isEmpty }.prefix(5 - best.count - written.count))
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Use it again").font(ZervaFonts.text(20, .bold)).tracking(-0.5).foregroundStyle(Butter.cocoa)
                Spacer()
                Button("New shortcut") { newShortcut("") }.buttonStyle(.kdBordered)
            }
            VStack(spacing: 6) {
                ForEach(rows) { clip in KDClipRow(clip: clip, edit: edit) }
                if rows.isEmpty {
                    Text("Save something you type often and it stays here, one press away.")
                        .font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted)
                        .frame(maxWidth: .infinity, minHeight: 80).background(Butter.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }

    private var copied: some View {
        let items = Array(clipboard.openEntries.prefix(5))
        return VStack(alignment: .leading, spacing: 10) {
            Text("Just copied").font(ZervaFonts.text(20, .bold)).tracking(-0.5).foregroundStyle(Butter.cocoa).frame(height: 32)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(items) { item in KDCopiedRow(item: item) }
                if items.isEmpty {
                    Text(clipboard.paused ? "Clipboard history is paused." : "Copy anything in any app and it shows up here.")
                        .font(ZervaFonts.text(14)).foregroundStyle(Color.white.opacity(0.86))
                        .fixedSize(horizontal: false, vertical: true).padding(12)
                }
                Button { open(.page("Clipboard")) } label: {
                    HStack { Text("Open clipboard"); Spacer(); Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)) }
                        .font(ZervaFonts.text(14, .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 12).frame(height: 40).contentShape(Rectangle())
                }
                .buttonStyle(.kdPress)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(Butter.deep, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}

@MainActor private struct KDReadyRow: View {
    var symbol: String
    var title: String
    var line: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(Butter.onCoral)
                    .frame(width: 42, height: 42).background(Butter.coral, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(ZervaFonts.text(17, .bold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                    Text(line).font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted)
                }
                Spacer()
            }
            .padding(9).background(Butter.tile, in: RoundedRectangle(cornerRadius: 13, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
    }
}

/// One saved shortcut: press Copy to use it, or the row to change it.
@MainActor private struct KDClipRow: View {
    var clip: Clip
    var edit: (Clip) -> Void
    @State private var hovering = false

    private var word: String { "\\" + String(clip.key.drop(while: { $0 == "/" || $0 == "\\" })) }
    private var line: String {
        let text = clip.text.split(whereSeparator: \.isNewline).joined(separator: " ")
        if !text.isEmpty { return text }
        return clip.files.count == 1 ? "1 file" : "\(clip.files.count) files"
    }

    var body: some View {
        HStack(spacing: 12) {
            Button { edit(clip) } label: {
                HStack(spacing: 12) {
                    Image(systemName: clip.files.isEmpty ? "text.alignleft" : "photo")
                        .font(.system(size: 15, weight: .medium)).foregroundStyle(Butter.cocoa)
                        .frame(width: 40, height: 40).background(Butter.tile, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(clip.name.isEmpty ? word : clip.name).font(ZervaFonts.text(14.5, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                        Text(line).font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Text(word).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.kdPress).help("Change this shortcut")
            if !clip.text.isEmpty {
                Button("Copy") {
                    let text = LiveValues.expand(clip.text)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }
                .buttonStyle(.kdBordered)
            }
        }
        .padding(.leading, 10).padding(.trailing, 12).frame(minHeight: 60)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(hovering ? Butter.cocoa.opacity(0.5) : Butter.honey, lineWidth: 1))
        .onHover { hovering = $0 }
    }
}

/// One copied item on the dark panel. Press it to copy it again.
@MainActor private struct KDCopiedRow: View {
    var item: ClipboardEntry
    @State private var hovering = false
    @State private var done = false

    private var title: String {
        if !item.title.isEmpty { return item.title }
        if item.isImage { return "Picture" }
        return KDSecrets.shown(item.text.split(whereSeparator: \.isNewline).joined(separator: " "))
    }

    var body: some View {
        Button {
            KeyDoClipboard.shared.copy(item)
            done = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { done = false }
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(ZervaFonts.text(14, .medium)).foregroundStyle(.white).lineLimit(1)
                    if !item.app.isEmpty { Text(item.app).font(ZervaFonts.text(12)).foregroundStyle(Color.white.opacity(0.72)).lineLimit(1) }
                }
                Spacer(minLength: 6)
                Image(systemName: done ? "checkmark" : "doc.on.doc").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(done ? Butter.coral : Color.white.opacity(hovering ? 1 : 0.72))
            }
            .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(hovering ? Color.white.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
        .onHover { hovering = $0 }
        .help("Copy again")
    }
}

// MARK: - Tools


// MARK: - Things to make, shown as they look

/// Six things KeyDo makes. Each tile shows the real thing, not a sign for it.
@MainActor struct KDMakeRow: View {
    var run: (String) -> Void
    private let things: [(name: String, words: String, art: [String], ground: UInt32)] = [
        ("Poster", "make a poster for the winter sale", ["poster-sale", "poster-summer"], 0xBFE0EC),
        ("Card", "make a birthday card", ["marker", "calendar"], 0xFC774D),
        ("Ad", "make an ad", ["poster-winter"], 0x1E2B4A),
        ("Carousel", "", ["poster-summer", "poster-sale", "poster-winter"], 0xF6C21C),
        ("Picture", "", ["sky"], 0xF3C9CF),
        ("Invoice", "make an invoice", ["invoice-side", "invoice-bold"], 0xC1E3C8),
    ]

    var body: some View {
        HStack(spacing: 12) {
            ForEach(things, id: \.name) { one in
                KDMakeTile(name: one.name, art: one.art, ground: one.ground) {
                    // These two need to know what about, so the box is filled in and waits.
                    if one.words.isEmpty { KDTodayWords.shared.words = one.name == "Carousel" ? "make a carousel about " : "make a picture of " } else { run(one.words) }
                }
            }
        }
    }
}

@MainActor private struct KDMakeTile: View {
    var name: String
    var art: [String]
    var ground: UInt32
    var action: () -> Void
    @State private var over = false
    @Environment(\.accessibilityReduceMotion) private var still

    private var dark: Bool { ground == 0x1E2B4A }
    private var paint: Color { Color(red: Double((ground >> 16) & 255) / 255, green: Double((ground >> 8) & 255) / 255, blue: Double(ground & 255) / 255) }
    private func picture(_ part: String) -> NSImage? {
        guard let folder = KDCard.folder else { return nil }
        return EzMeImageCache.load(contentsOfFile: folder.appendingPathComponent(part == "sky" ? "sky/day.jpg" : "thumbs/" + part + ".jpg").path)
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack { ForEach(Array(art.enumerated()), id: \.offset) { item in if let image = picture(item.element) { piece(image, item.offset) } } }
                    .frame(maxWidth: .infinity).frame(height: 112).clipped()
                Text(name).font(ZervaFonts.display(21)).tracking(-0.7).foregroundStyle(dark ? Color.white : Butter.onCoral).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 14).frame(height: 44)
            }
            .frame(maxWidth: .infinity).background(paint).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(over ? Butter.cocoa : Color.clear, lineWidth: 2)).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { inside in withAnimation(KDMotion.press) { over = inside } }
        .accessibilityLabel("Make: " + name)
    }

    @ViewBuilder private func piece(_ image: NSImage, _ index: Int) -> some View {
        let lift = over && !still
        switch name {
        case "Ad":
            // A film: wide, with a play sign.
            sheet(image, 118, 78).overlay(Image(systemName: "play.fill").font(.system(size: 17, weight: .bold)).foregroundStyle(Butter.onCoral).frame(width: 42, height: 42).background(Butter.coral, in: Circle()).scaleEffect(lift ? 1.14 : 1)).offset(y: 14)
        case "Picture": sheet(image, 116, 80).rotationEffect(.degrees(lift ? 3 : -4)).offset(y: 14)
        case "Carousel": sheet(image, 66, 82).offset(x: CGFloat(index - 1) * (lift ? 76 : 71), y: 16)
        default: sheet(image, 84, name == "Invoice" ? 118 : 104).rotationEffect(.degrees((index == 0 ? -7 : 6) * (lift ? 1.5 : 1))).offset(x: index == 0 ? -26 : 27, y: index == 0 ? 32 : 26)
        }
    }
    private func sheet(_ image: NSImage, _ width: CGFloat, _ height: CGFloat) -> some View {
        Image(nsImage: image).resizable().scaledToFill().frame(width: width, height: height, alignment: .top).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous)).shadow(color: .black.opacity(0.26), radius: 6, y: 3)
    }
}
