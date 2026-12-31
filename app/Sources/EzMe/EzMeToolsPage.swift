// EzMeToolsPage.swift
// The Tools page. One box, three things to make shown as they really look, and four short lists.
// Tools that belong together share one line here and one row of choices on their own page, so nothing is lost and nothing is shown twice.
import SwiftUI
import AppKit

extension Notification.Name {
    /// Opens the tool whose name is the object.
    static let keydoOpenTool = Notification.Name("KeyDoOpenTool")
}

/// One line on the Tools page. It can hold a few tools.
struct KDToolRow: Identifiable {
    var id: String { title }
    let title: String
    let line: String
    let symbol: String
    let parts: [String]
    /// True when the parts are small things to pick from, not pages.
    var picks = false

    var tools: [KDTool] { parts.compactMap { name in KDCatalog.all.first { $0.id == name } } }
}

enum KDToolRows {
    static let columns: [(title: String, rows: [KDToolRow])] = [
        ("Write", [
            KDToolRow(title: "Shortcuts", line: "Your saved words and files", symbol: "text.alignleft", parts: ["Shortcuts", "Collections", "Live values", "Ready shortcuts", "Shortcut Builder"]),
            KDToolRow(title: "Prompts", line: "Clear prompts for any AI", symbol: "sparkle", parts: ["Prompt Builder"]),
            KDToolRow(title: "Fix my text", line: "Rewrite it, or write a reply", symbol: "pencil", parts: ["Rewrite", "Reply for me"], picks: true),
            KDToolRow(title: "Quick answers", line: "Sums, units, time anywhere", symbol: "equal", parts: ["Calculator", "Convert", "World time and dates"], picks: true),
            KDToolRow(title: "Voice", line: "Say it, or fill a form by talking", symbol: "mic", parts: ["Voice commands", "Fill a form", "Quick panel", "My words"], picks: true),
        ]),
        ("Make", [
            KDToolRow(title: "Pictures", line: "Draw, fix, crop", symbol: "photo", parts: ["Image Studio", "Image Edit", "Resize and Crop", "Logo on Background", "Font Creator"]),
            KDToolRow(title: "Brands and slides", line: "Your logo and colours, carousels", symbol: "seal", parts: ["Brands", "Carousel", "Photo Collage"], picks: true),
            KDToolRow(title: "Ads with Zerva", line: "Video ads, hooks, campaigns", symbol: "megaphone", parts: ["Ad with Zerva", "Hooks and captions", "Campaign", "Content calendar"], picks: true),
            KDToolRow(title: "Videos", line: "Moving words, cut, join", symbol: "film", parts: ["Video Editor", "Motion film"], picks: true),
            KDToolRow(title: "Letters and forms", line: "Offers, agreements, templates", symbol: "doc.richtext", parts: ["AppDesigner", "Templates"]),
            KDToolRow(title: "Small apps", line: "Make one, or run a ready one", symbol: "square.grid.2x2", parts: ["AppBuilder", "Ezyourlife apps"]),
        ]),
        ("Find", [
            KDToolRow(title: "Clipboard", line: "Everything you copied", symbol: "doc.on.clipboard", parts: ["Clipboard"]),
            KDToolRow(title: "Files", line: "By name, or by words inside", symbol: "folder", parts: ["Files", "Media"]),
            KDToolRow(title: "Apps and links", line: "Open anything", symbol: "link", parts: ["Apps and links", "Mac apps"]),
            KDToolRow(title: "Your screen", line: "Read it, circle it, copy from it", symbol: "eye", parts: ["Read my screen", "Circle to search", "Text from screen"], picks: true),
            KDToolRow(title: "Pick a colour", line: "Copies its code", symbol: "eyedropper", parts: ["Pick a colour"]),
        ]),
        ("Every day", [
            KDToolRow(title: "Timer", line: "And reminders", symbol: "timer", parts: ["Timer and reminders"]),
            KDToolRow(title: "File shelf", line: "Hold files on the island", symbol: "tray", parts: ["File shelf"]),
            KDToolRow(title: "Routines", line: "Tools that run by themselves", symbol: "arrow.triangle.2.circlepath", parts: ["Routines"]),
            KDToolRow(title: "Your day", line: "Brief, meetings, mail", symbol: "sunrise", parts: ["Talk to KeyDo", "Morning brief", "Meetings", "Mail", "Daily Brief"], picks: true),
            KDToolRow(title: "Accounts", line: "Gmail, WhatsApp, social, Zerva", symbol: "person.2", parts: ["Accounts"]),
            KDToolRow(title: "Add-ons and help", line: "Packs, links to other apps", symbol: "ellipsis", parts: ["Marketplace", "Connectors", "Cloud Share", "Ask KeyDo"], picks: true),
        ]),
    ]
    /// The first row of the page: what KeyDo makes, shown as it looks.
    static let makers: [KDToolRow] = [
        KDToolRow(title: "Cards", line: "One person, one picture", symbol: "birthday.cake", parts: ["Cards", "WishStudio"]),
        KDToolRow(title: "Poster", line: "Any subject, in a second", symbol: "photo.artframe", parts: ["Poster"]),
        KDToolRow(title: "Invoice", line: "A PDF you can paste", symbol: "doc.text", parts: ["Invoice"]),
        KDToolRow(title: "Browser", line: "The web, next to your tools", symbol: "globe", parts: ["Browser"]),
    ]
    static let all: [KDToolRow] = makers + columns.flatMap { $0.rows }

    /// The other tools on the same line, for the choices at the top of a tool's page.
    static func family(of tool: KDTool) -> [KDTool] {
        guard let row = all.first(where: { $0.parts.contains(tool.id) }), !row.picks, row.title != "Shortcuts" else { return [] }
        let tools = row.tools
        return tools.count > 1 ? tools : []
    }

    /// Tools for the words in the box, the closest name first. A small spelling mistake is fine.
    static func find(_ words: String) -> [KDTool] {
        let parts = KDMatch.split(words)
        guard !parts.isEmpty else { return [] }
        let exact = KDCatalog.find(words)
        let names = Set(exact.map { $0.id })
        let near = words.count < 3 ? [] : KDCatalog.all.filter { !names.contains($0.id) }
            .map { (tool: $0, score: KDMatch.score(parts, KDMatch.split($0.title))) }.filter { $0.score >= 0.62 }.sorted { $0.score > $1.score }.map { $0.tool }
        let family = all.filter { row in KDMatch.score(parts, KDMatch.split(row.title)) >= 0.8 }.flatMap { $0.tools }.filter { !names.contains($0.id) }
        var seen = Set<String>()
        return (exact + family + near).filter { seen.insert($0.id).inserted }
    }
}

/// Does what a tool does, wherever it is pressed. The small ones answer in place.
struct KDToolPress: ViewModifier {
    @Binding var tool: KDTool?
    var open: (KDToolTarget) -> Void
    @State private var how: String?
    @State private var showWords = false
    @State private var showTimer = false

    func body(content: Content) -> some View {
        content
            .onChange(of: tool?.id) { _, _ in
                guard let chosen = tool else { return }
                tool = nil
                KDLately.used(chosen)
                switch chosen.target {
                case .how(let text): how = text
                case .myWords: showWords = true
                case .timer: showTimer = true
                case .speak: KDTalk.shared.toggle()
                default: open(chosen.target)
                }
            }
            .popover(isPresented: Binding(get: { how != nil }, set: { if !$0 { how = nil } }), arrowEdge: .bottom) {
                Text(how ?? "").font(ZervaFonts.text(14)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true).frame(width: 270, alignment: .leading).padding(16)
            }
            .popover(isPresented: $showTimer, arrowEdge: .bottom) { KDTimerPicker { showTimer = false } }
            .sheet(isPresented: $showWords) { LifeWordsSheet(first: false, done: { showWords = false }) }
    }
}

// MARK: - The page

@MainActor struct KDToolsView: View {
    var open: (KDToolTarget) -> Void
    @State private var words = ""
    @FocusState private var finding: Bool
    @AppStorage(KDLately.key) private var lately = ""

    private var query: String { words.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            box
            if query.isEmpty {
                if KDLately.tools(lately).count > 1 { recent }
                HStack(spacing: 14) { ForEach(KDToolRows.makers) { row in KDMakerTile(row: row, open: open) } }
                KDLibraryStrip(open: open)
                HStack(alignment: .top, spacing: 22) {
                    ForEach(KDToolRows.columns, id: \.title) { column in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(column.title).font(ZervaFonts.display(24)).tracking(-0.9).foregroundStyle(Butter.cocoa).padding(.leading, 10).padding(.bottom, 8)
                            Rectangle().fill(Butter.cocoa).frame(height: 2).padding(.horizontal, 10).padding(.bottom, 8).accessibilityHidden(true)
                            ForEach(column.rows) { row in KDToolLine(row: row, open: open) }
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
            } else { results }
        }
        .frame(maxWidth: 1120, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    /// The tools used last, one press away.
    private var recent: some View {
        HStack(spacing: 8) {
            Text("Used last").font(ZervaFonts.text(13, .medium)).foregroundStyle(Butter.inkMuted).padding(.leading, 10)
            ForEach(KDLately.tools(lately)) { tool in KDLatelyChip(tool: tool, open: open) }
            Spacer(minLength: 0)
        }
        .padding(.vertical, -8)
    }

    private var box: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).foregroundStyle(Butter.inkMuted)
            TextField("Find a tool, or say what you need", text: $words).textFieldStyle(.plain).font(ZervaFonts.text(17, .medium)).foregroundStyle(Butter.cocoa)
                .focused($finding).onSubmit(submit)
            if !words.isEmpty {
                Button { words = "" } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Butter.inkMuted).frame(width: 26, height: 26).contentShape(Rectangle()) }
                    .buttonStyle(.kdPress).accessibilityLabel("Clear")
            }
            Button { finding = false; NSApp.keyWindow?.makeFirstResponder(nil); KDTalk.shared.toggle() } label: {
                Image(systemName: "mic").font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.cocoa).frame(width: 34, height: 34).contentShape(Rectangle())
            }
            .buttonStyle(.kdPress).help("Speak").accessibilityLabel("Speak")
        }
        .padding(.leading, 18).padding(.trailing, 9).frame(height: 54)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(finding ? Butter.cocoa : Butter.panelLine, lineWidth: finding ? 1.5 : 1))
        .contentShape(Rectangle()).onTapGesture { finding = true }
    }

    private func submit() {
        guard !query.isEmpty else { return }
        if let heard = KDToolBox.hear(query, strict: false), let tool = KDToolBox.tool(heard.id) { KDBoxPanel.shared.open(tool, values: heard.values, input: KDBoxInput.copied(), app: nil); return }
        if let first = KDToolRows.find(query).first { open(first.target) } else if let small = KDToolBox.find(query, most: 1).first { open(.box(small.id)) } else { open(.phrase(query)) }
    }

    private var results: some View {
        let tools = Array(KDToolRows.find(query).prefix(6)), small = KDToolBox.find(query, most: 14)
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(tools) { tool in KDToolLine(row: KDToolRow(title: tool.title, line: tool.line, symbol: tool.symbol, parts: [tool.id]), open: open) }
            if !tools.isEmpty, !small.isEmpty { Rectangle().fill(Butter.honey).frame(height: 1).padding(.horizontal, 10).padding(.vertical, 4) }
            ForEach(small) { tool in KDSmallToolLine(tool: tool, open: open) }
            if tools.isEmpty, small.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("No tool does that yet. Press Return to ask KeyDo, or make your own.").font(ZervaFonts.text(16)).foregroundStyle(Butter.cocoa)
                    Button("Make an app") { KDHandoff.shared.app = query; open(.builder("Home")) }.buttonStyle(.kdBordered)
                }
                .padding(.horizontal, 10)
            }
        }
        .frame(maxWidth: 560, alignment: .leading)
    }
}

/// Remembers the last five tools that were opened, on this Mac only.
enum KDLately {
    static let key = "keydoToolsLately"
    static func used(_ tool: KDTool) {
        var names = (UserDefaults.standard.string(forKey: key) ?? "").components(separatedBy: "|").filter { !$0.isEmpty && $0 != tool.id }
        names.insert(tool.id, at: 0)
        UserDefaults.standard.set(names.prefix(5).joined(separator: "|"), forKey: key)
    }
    static func tools(_ kept: String) -> [KDTool] { kept.components(separatedBy: "|").compactMap { name in KDCatalog.all.first { $0.id == name } } }
}

@MainActor struct KDLatelyChip: View {
    var tool: KDTool
    var open: (KDToolTarget) -> Void
    @State private var hovering = false
    @State private var pressed: KDTool?

    var body: some View {
        Button { pressed = tool } label: {
            HStack(spacing: 7) {
                Image(systemName: tool.symbol).font(.system(size: 12, weight: .medium))
                Text(tool.title).font(ZervaFonts.text(13, .semibold)).lineLimit(1)
            }
            .foregroundStyle(Butter.cocoa).padding(.horizontal, 12).frame(height: 32)
            .background(hovering ? Butter.surface : Color.clear, in: Capsule())
            .overlay(Capsule().stroke(hovering ? Butter.cocoa : Butter.panelLine, lineWidth: 1)).contentShape(Capsule())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }
        .modifier(KDToolPress(tool: $pressed, open: open))
    }
}

/// A plain line: an icon, a name and what it is for.
@MainActor struct KDToolLine: View {
    var row: KDToolRow
    var open: (KDToolTarget) -> Void
    @State private var hovering = false
    @State private var picking = false
    @State private var pressed: KDTool?

    var body: some View {
        Button { if row.picks { picking = true } else { pressed = row.tools.first } } label: {
            HStack(spacing: 12) {
                Image(systemName: row.symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(Butter.cocoa).frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.title).font(ZervaFonts.text(14.5, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                    Text(row.line).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                }
                Spacer(minLength: 0)
                if hovering, let code = row.tools.first(where: { $0.code.hasPrefix("\\") && $0.code.count > 2 })?.code { Text(code).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1) }
            }
            .padding(.horizontal, 10).frame(height: 50)
            .background(hovering ? Butter.surface : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }
        .popover(isPresented: $picking, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(row.tools) { tool in
                    KDPickLine(tool: tool) { picking = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { pressed = tool } }
                }
            }
            .padding(8).frame(width: 290)
        }
        .modifier(KDToolPress(tool: $pressed, open: open))
        .accessibilityLabel("\(row.title). \(row.line)")
    }
}

@MainActor private struct KDPickLine: View {
    var tool: KDTool
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: tool.symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(Butter.cocoa).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(tool.title).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                    Text(tool.line).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                }
                Spacer(minLength: 6)
                if !tool.code.isEmpty { Text(tool.code).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.inkMuted) }
            }
            .padding(.horizontal, 9).frame(height: 46)
            .background(hovering ? Butter.tile : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }
    }
}

// MARK: - What KeyDo makes

/// A wide tile with real work on it. A press opens the maker; the small word under the name works in any app.
@MainActor private struct KDMakerTile: View {
    var row: KDToolRow
    var open: (KDToolTarget) -> Void
    @State private var hovering = false
    @State private var pressed: KDTool?

    private var look: (ground: Color, pictures: [String], code: String, size: CGSize) {
        switch row.title {
        case "Cards": return (Color(red: 0.988, green: 0.467, blue: 0.302), ["pretzel", "calendar", "marker"], "\\hbd-Emma", CGSize(width: 104, height: 130))
        case "Poster": return (Color(red: 0.749, green: 0.878, blue: 0.925), ["poster-sale", "poster-summer", "poster-winter"], "\\poster-winter-sale", CGSize(width: 104, height: 130))
        case "Browser": return (Color(red: 0.757, green: 0.890, blue: 0.784), [], "\u{21E7}\u{2318}N", .zero)
        default: return (Color(red: 0.965, green: 0.761, blue: 0.110), ["invoice-side", "invoice-amount", "invoice-bold"], "\\invoice-Emma", CGSize(width: 98, height: 139))
        }
    }

    var body: some View {
        let look = look
        Button { pressed = row.tools.first } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    if look.pictures.isEmpty { KDBrowserPicture(open: hovering).offset(y: 24) }
                    ForEach(Array(look.pictures.enumerated()), id: \.offset) { item in
                        if let path = KDCard.folder?.appendingPathComponent("thumbs/\(item.element).jpg").path, let image = EzMeImageCache.load(contentsOfFile: path) {
                            let side = CGFloat(item.offset - 1)
                            Image(nsImage: image).resizable().scaledToFill().frame(width: look.size.width, height: look.size.height).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .shadow(color: .black.opacity(0.28), radius: 7, y: 4)
                                .rotationEffect(.degrees(Double(side) * (hovering ? 10 : 6))).offset(x: side * (hovering ? 72 : 62), y: abs(side) * 9 + 26)
                                .zIndex(side == 0 ? 1 : 0)
                        }
                    }
                }
                .frame(maxWidth: .infinity).frame(height: 158).clipped()
                HStack(alignment: .firstTextBaseline) {
                    Text(row.title).font(ZervaFonts.display(24)).tracking(-0.9)
                    Spacer(minLength: 8)
                    Text(look.code).font(ZervaFonts.text(13, .semibold)).lineLimit(1)
                }
                .foregroundStyle(Butter.onCoral).padding(.horizontal, 16).frame(height: 52)
                .background(look.ground)
            }
            .background(look.ground, in: RoundedRectangle(cornerRadius: 20, style: .continuous)).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(hovering ? Butter.cocoa : Color.clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }
        .animation(.spring(response: 0.32, dampingFraction: 0.72), value: hovering)
        .modifier(KDToolPress(tool: $pressed, open: open))
        .accessibilityLabel("\(row.title). \(row.line)")
    }
}

/// Two pages side by side in a small window, drawn, so no website's picture is used.
private struct KDBrowserPicture: View {
    var open: Bool
    private let ink = Butter.onCoral

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { _ in Circle().fill(Color.white.opacity(0.55)).frame(width: 6, height: 6) }
                RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.22)).frame(height: 13).padding(.leading, 6)
            }
            .padding(.horizontal, 10).frame(height: 26).background(ink)
            HStack(spacing: open ? 7 : 1) {
                page(Color(red: 0.988, green: 0.467, blue: 0.302), wide: true)
                page(Color(red: 0.110, green: 0.329, blue: 0.820), wide: false)
            }
            .padding(open ? 7 : 0).background(Color(red: 0.85, green: 0.87, blue: 0.89))
        }
        .frame(width: 206, height: 150).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous)).shadow(color: .black.opacity(0.28), radius: 7, y: 4)
    }

    private func page(_ colour: Color, wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Rectangle().fill(colour).frame(height: wide ? 46 : 28)
            ForEach(0..<(wide ? 3 : 5), id: \.self) { line in RoundedRectangle(cornerRadius: 2).fill(ink.opacity(0.75)).frame(width: [70, 58, 74, 46, 64][line], height: 5).padding(.leading, 9) }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Color.white)
    }
}

// MARK: - The way to the library

/// Two wide tiles: every small tool behind one key, and the ones that run by themselves.
@MainActor private struct KDLibraryStrip: View {
    var open: (KDToolTarget) -> Void
    @ObservedObject private var store = KDBoxStore.shared
    @State private var over = ""
    private let groups = ["Pictures", "PDF", "Windows", "Text", "Money", "Write better", "Dates and time", "Files", "This Mac", "Search the web", "Screen pictures", "Focus and breaks", "Code and data", "Ready pages"]

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 14) {
                    Text("\(store.tools.count) small tools. One key.").font(ZervaFonts.display(30)).tracking(-1.3).foregroundStyle(Color.white).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 6)
                    if let keys = KDBoxHotKeys.open { Text(keys.label).font(ZervaFonts.text(17, .bold)).foregroundStyle(Butter.onCoral).padding(.horizontal, 13).frame(height: 38).background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).help("Press this in any app") }
                }
                KDFlow(spacing: 7) {
                    ForEach(groups, id: \.self) { name in
                        Button { KDLibrary.shared.words = ""; KDLibrary.shared.making = nil; KDLibrary.shared.chosen = nil; KDLibrary.shared.group = name; open(.page(KDLibrary.page)) } label: {
                            Text(name).font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(over == name ? Butter.onCoral : Color.white).padding(.horizontal, 13).frame(height: 32).background(over == name ? Color.white : Color.white.opacity(0.14), in: Capsule()).contentShape(Capsule())
                        }
                        .buttonStyle(.kdPress).onHover { over = $0 ? name : "" }
                    }
                }
            }
            .padding(20).frame(maxWidth: .infinity, minHeight: 142, alignment: .topLeading)
            .background(Butter.deep, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Button { open(.page(KDLibrary.routines)) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Runs by itself").font(ZervaFonts.display(24)).tracking(-0.9)
                    Text("When a photo lands in Downloads, make it JPG.").font(ZervaFonts.text(14.5, .medium)).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Text("Routines").font(ZervaFonts.text(14, .bold)).underline()
                }
                .foregroundStyle(Butter.onCoral).padding(20).frame(width: 300, alignment: .leading).frame(minHeight: 142)
                .background(Color(red: 0.757, green: 0.890, blue: 0.784), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(over == "routines" ? Butter.cocoa : Color.clear, lineWidth: 2)).contentShape(Rectangle())
            }
            .buttonStyle(.kdPress).onHover { over = $0 ? "routines" : "" }
        }
    }
}

@MainActor private struct KDSmallToolLine: View {
    var tool: KDBoxTool
    var open: (KDToolTarget) -> Void
    @ObservedObject private var store = KDBoxStore.shared
    @State private var hovering = false

    var body: some View {
        Button { open(.box(tool.id)) } label: {
            HStack(spacing: 12) {
                Image(systemName: tool.symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(Butter.cocoa).frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.name(tool)).font(ZervaFonts.text(14.5, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                    Text(tool.line).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                }
                Spacer(minLength: 0)
                if hovering { Text(store.code(tool)).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1) }
            }
            .padding(.horizontal, 10).frame(height: 50).background(hovering ? Butter.surface : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }.accessibilityLabel("\(store.name(tool)). \(tool.line)")
    }
}
