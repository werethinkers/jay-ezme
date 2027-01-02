// EzMeToolShelf.swift
// The Tools page: forty best ones first, twenty big apps and twenty that do the work here, and every other one a press away in its group.
// A tile has a picture, a name and two or three words. A press uses the tool; the three dots, or a right click, change it.
// What only makes sense by voice has no tile. Typing or saying what you need finds everything.
import SwiftUI
import AppKit

@MainActor struct KDToolShelf: View {
    @ObservedObject private var library = KDLibrary.shared
    @ObservedObject private var store = KDBoxStore.shared
    @State private var keying = false
    @State private var group = ""

    static let apps = "Apps", here = "KeyDo"
    private static let coral = Color(red: 0.988, green: 0.467, blue: 0.302), sky = Color(red: 0.749, green: 0.878, blue: 0.925), sun = Color(red: 0.965, green: 0.761, blue: 0.110), mint = Color(red: 0.757, green: 0.890, blue: 0.780), rose = Color(red: 0.965, green: 0.776, blue: 0.800)
    static func colour(_ group: String) -> Color {
        ["Pictures": coral, "PDF": sun, "Files": sky, "Video": rose, "Screen": mint, "Windows": sky, "Mac": sun, "Text": mint, "Create": coral, "Work": rose][group] ?? mint
    }
    static func place(_ name: String, _ tools: [KDBoxTool]) -> [KDBoxTool] { tools.filter { $0.place == name }.sorted { ($0.rank ?? 0) < ($1.rank ?? 0) } }
    /// What a person made, and what got a star and has no tile of its own here.
    private var groups: [String] { var seen: [String] = []; for tool in store.tools where !tool.own && tool.deep != true && !seen.contains(tool.group) { seen.append(tool.group) }; return seen }
    private var yours: [KDBoxTool] { store.tools.filter(\.own) + store.favourites.filter { !$0.own && $0.place == nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                Text("\(store.tools.filter { !$0.own && $0.deep != true }.count) tools").font(ZervaFonts.display(30)).tracking(-1.3).foregroundStyle(Butter.cocoa)
                Button { keying = true } label: {
                    Text(KDBoxHotKeys.open?.label ?? "Set a key").font(ZervaFonts.text(14, .bold)).foregroundStyle(Butter.cocoa).padding(.horizontal, 11).frame(height: 32)
                        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Butter.cocoa.opacity(0.35), lineWidth: 1))
                }
                .buttonStyle(.kdPress).help("Opens the tools in any app")
                .popover(isPresented: $keying, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Opens the tools in any app").font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa)
                        KDBoxKeyBox(keys: KDBoxHotKeys.open) { KDBoxHotKeys.setOpen($0); store.objectWillChange.send() }
                    }
                    .padding(16)
                }
                Spacer(minLength: 8)
                Button("Make your own") { library.making = KDBoxOwn(name: "", kind: "chain") }.buttonStyle(.kdBordered)
                Button("Routines") { NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": KDLibrary.routines]) }.buttonStyle(.kdBordered)
            }
            KDFlow(spacing: 6) {
                KDChoice(title: "Best", active: group.isEmpty) { group = "" }
                ForEach(groups, id: \.self) { name in KDChoice(title: name, active: group == name) { group = name } }
            }
            Text("And \(store.tools.filter { $0.deep == true }.count) small ones without a tile. Type or say what you need and KeyDo finds them.").font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted)
            if group.isEmpty {
                if !yours.isEmpty { part("Yours", yours) }
                part("Your apps, one press", Self.place(Self.apps, store.tools))
                part("Done right here", Self.place(Self.here, store.tools))
            } else { part(group, store.tools.filter { $0.group == group && !$0.own && $0.deep != true }) }
        }
        .sheet(isPresented: Binding(get: { library.making != nil || library.chosen != nil }, set: { if !$0 { library.making = nil; library.chosen = nil } })) {
            VStack(spacing: 0) {
                HStack { Spacer(); Button { library.making = nil; library.chosen = nil } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Butter.cocoa).frame(width: 34, height: 34).contentShape(Rectangle()) }.buttonStyle(.kdPress).keyboardShortcut(.cancelAction).accessibilityLabel("Close") }.padding(.horizontal, 10).padding(.top, 8)
                if let made = library.making { KDBoxMaker(draft: made).id(made.id) } else if let id = library.chosen, let tool = store.tools.first(where: { $0.id == id }) { KDBoxDetail(tool: tool).id(id) } else { Spacer() }
            }
            .frame(width: 440, height: 560).background(Butter.butter)
        }
    }

    private func part(_ title: String, _ tools: [KDBoxTool]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.cocoa)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 150), spacing: 10), count: 4), spacing: 10) { ForEach(tools) { tool in KDShelfTile(tool: tool) } }
        }
        .padding(.top, 4)
    }

    /// A press on a tile: done at once when nothing is missing, or the small window with its boxes.
    static func use(_ tool: KDBoxTool) {
        let input = KDBoxInput.copied()
        if tool.fields.isEmpty, tool.ask.isEmpty, KDBoxStore.shared.out(tool) != "show" { KDBoxDo.start(tool.id, values: [:], input: input, app: nil) } else { KDBoxPanel.shared.open(tool, values: KDBoxDo.fill(tool, [:], input), input: input, app: nil) }
    }
}

/// The app's own icon, or KeyDo's sign on a colour.
@MainActor struct KDBoxIcon: View {
    var tool: KDBoxTool
    var size: CGFloat = 40
    var body: some View {
        if let site = tool.site {
            WebsiteIcon(url: site, title: tool.name, size: size * 0.66).frame(width: size, height: size).background(Color.white, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).stroke(Color.black.opacity(0.08), lineWidth: 1))
        } else {
            Image(systemName: tool.symbol).font(.system(size: size * 0.43, weight: .semibold)).foregroundStyle(Butter.onCoral).frame(width: size, height: size)
                .background(KDToolShelf.colour(tool.group), in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
        }
    }
}

@MainActor struct KDShelfTile: View {
    var tool: KDBoxTool
    @ObservedObject private var store = KDBoxStore.shared
    @State private var hovering = false

    var body: some View {
        Button { KDToolShelf.use(tool) } label: {
            HStack(spacing: 12) {
                KDBoxIcon(tool: tool)
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.name(tool)).font(ZervaFonts.text(15, .bold)).tracking(-0.2).foregroundStyle(Butter.cocoa).lineLimit(1)
                    if !tool.line.isEmpty { Text(tool.line).font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).lineLimit(1) }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(height: 66)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(hovering ? Butter.cocoa : Color.clear, lineWidth: 2)).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 0) {
                if hovering || store.liked(tool) { small(store.liked(tool) ? "star.fill" : "star", store.liked(tool) ? "Remove the star" : "Star") { store.change(tool) { $0.liked = $0.liked == true ? nil : true } } }
                if hovering { small("ellipsis", "Change") { KDLibrary.shared.chosen = tool.id } }
            }
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous)).padding(4)
        }
        .onHover { hovering = $0 }
        .help(tool.line)
        .contextMenu {
            Button(store.liked(tool) ? "Remove the star" : "Star") { store.change(tool) { $0.liked = $0.liked == true ? nil : true } }
            Button("Change\u{2026}") { KDLibrary.shared.chosen = tool.id }
            Button("Run by itself\u{2026}") { KDRoutines.shared.draft(with: tool); NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": KDLibrary.routines]) }
        }
        .accessibilityLabel(store.name(tool))
    }

    private func small(_ symbol: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(symbol == "star.fill" ? Butter.burnt : Butter.cocoa).frame(width: 28, height: 28).contentShape(Rectangle()) }.buttonStyle(.kdPress).help(name).accessibilityLabel(name)
    }
}

/// Ten of them on Today, like a dock: the ones with a star first, then a good start.
@MainActor struct KDOnePress: View {
    @ObservedObject private var store = KDBoxStore.shared
    private static let start = ["new-whatsapp", "new-gmail", "new-event", "new-meet", "chatgpt", "pic-cut-out", "screen-text", "translate", "pdf-join", "screen-film"]
    private var tools: [KDBoxTool] {
        var list = Array(store.favourites.prefix(10))
        for id in Self.start where list.count < 10 && !list.contains(where: { $0.id == id }) { if let tool = store.tools.first(where: { $0.id == id }) { list.append(tool) } }
        return list
    }
    var body: some View {
        HStack(alignment: .top, spacing: 6) { ForEach(tools) { tool in KDDockTile(tool: tool, name: store.name(tool)) } }
    }
}

@MainActor private struct KDDockTile: View {
    var tool: KDBoxTool
    var name: String
    @ObservedObject private var store = KDBoxStore.shared
    @State private var over = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Button { KDToolShelf.use(tool) } label: {
            VStack(spacing: 7) {
                KDBoxIcon(tool: tool, size: 50).offset(y: over && !still ? -3 : 0).shadow(color: .black.opacity(over ? 0.18 : 0.06), radius: over ? 9 : 4, y: over ? 6 : 2)
                Text(name).font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).help(tool.line)
        .onHover { inside in withAnimation(KDMotion.press) { over = inside } }
        .contextMenu {
            Button(store.liked(tool) ? "Remove the star" : "Star") { store.change(tool) { $0.liked = $0.liked == true ? nil : true } }
            Button("Change\u{2026}") { NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": KDPlaces.tools]); KDLibrary.shared.chosen = tool.id }
        }
        .accessibilityLabel(name + ". " + tool.line)
    }
}
