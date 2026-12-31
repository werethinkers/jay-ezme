// EzMeToolShelf.swift
// The hundred tools on the Tools page: ten groups of ten, a picture and a name on each tile, and nothing else to read.
// A press uses the tool. The three dots, or a right click, change it.
import SwiftUI
import AppKit

@MainActor struct KDToolShelf: View {
    @ObservedObject private var library = KDLibrary.shared
    @ObservedObject private var store = KDBoxStore.shared
    @State private var keying = false

    static let start = "Best", yours = "Yours"
    /// One of every kind, for the first look. A star puts a tool in front of these.
    static let first = ["pic-cut-out", "screen-text", "translate", "pdf-join", "sort-folder", "spelling", "pdf-small", "two-windows", "film-gif", "qr"]

    private static let coral = Color(red: 0.988, green: 0.467, blue: 0.302), sky = Color(red: 0.749, green: 0.878, blue: 0.925), sun = Color(red: 0.965, green: 0.761, blue: 0.110), mint = Color(red: 0.757, green: 0.890, blue: 0.784), rose = Color(red: 0.973, green: 0.769, blue: 0.788)
    static func colour(_ group: String) -> Color {
        ["Pictures": coral, "PDF": sun, "Files": sky, "Video": rose, "Screen": mint, "Windows": sky, "Mac": sun, "Text": mint, "Create": coral, "Work": rose][group] ?? mint
    }

    static func groups(_ tools: [KDBoxTool]) -> [String] {
        var seen = Set<String>()
        return [start] + tools.filter { !$0.own }.map(\.group).filter { seen.insert($0).inserted } + [yours]
    }
    private var shown: [KDBoxTool] {
        switch library.group {
        case Self.start:
            let liked = store.favourites
            return liked + (liked.count < 10 ? Self.first.compactMap { id in liked.contains { $0.id == id } ? nil : store.tools.first { $0.id == id } }.prefix(10 - liked.count) : [])
        case Self.yours: return store.tools.filter(\.own)
        default: return store.tools.filter { $0.group == library.group && !$0.own }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 10) {
                Text("100 tools").font(ZervaFonts.display(30)).tracking(-1.3).foregroundStyle(Butter.cocoa)
                Button { keying = true } label: {
                    Text(KDBoxHotKeys.open?.label ?? "Set a key").font(ZervaFonts.text(14, .bold)).foregroundStyle(Butter.cocoa).padding(.horizontal, 11).frame(height: 32)
                        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Butter.cocoa.opacity(0.35), lineWidth: 1)).contentShape(Rectangle())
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
                Button("Routines") { NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": KDLibrary.routines]) }.buttonStyle(.kdBordered)
            }
            KDFlow(spacing: 6) { ForEach(Self.groups(store.tools), id: \.self) { name in KDChoice(title: name, active: library.group == name) { library.group = name } } }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 120), spacing: 12), count: 5), spacing: 12) {
                ForEach(shown) { tool in KDShelfTile(tool: tool) }
                if library.group == Self.yours { make }
            }
        }
        .sheet(isPresented: Binding(get: { library.making != nil || library.chosen != nil }, set: { if !$0 { library.making = nil; library.chosen = nil } })) {
            VStack(spacing: 0) {
                HStack { Spacer(); Button { library.making = nil; library.chosen = nil } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Butter.cocoa).frame(width: 34, height: 34).contentShape(Rectangle()) }.buttonStyle(.kdPress).keyboardShortcut(.cancelAction).accessibilityLabel("Close") }.padding([.top, .trailing], 10)
                if let made = library.making { KDBoxMaker(draft: made).id(made.id) } else if let id = library.chosen, let tool = store.tools.first(where: { $0.id == id }) { KDBoxDetail(tool: tool).id(id) } else { Spacer() }
            }
            .frame(width: 440, height: 560).background(Butter.butter)
        }
    }

    private var make: some View {
        Button { library.making = KDBoxOwn(name: "", kind: "chain") } label: {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: "plus").font(.system(size: 18, weight: .bold)).foregroundStyle(Butter.cocoa).frame(width: 42, height: 42)
                Spacer(minLength: 8)
                Text("Make your own").font(ZervaFonts.text(15, .bold)).foregroundStyle(Butter.cocoa)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).frame(height: 116)
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Butter.cocoa.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
    }

    /// A press on a tile: done at once when nothing is missing, or the small window with its boxes.
    static func use(_ tool: KDBoxTool) {
        let input = KDBoxInput.copied()
        if tool.fields.isEmpty, tool.ask.isEmpty, KDBoxStore.shared.out(tool) != "show" { KDBoxDo.start(tool.id, values: [:], input: input, app: nil) } else { KDBoxPanel.shared.open(tool, values: KDBoxDo.fill(tool, [:], input), input: input, app: nil) }
    }
}

@MainActor struct KDShelfTile: View {
    var tool: KDBoxTool
    @ObservedObject private var store = KDBoxStore.shared
    @State private var hovering = false

    var body: some View {
        Button { KDToolShelf.use(tool) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: tool.symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(Butter.onCoral).frame(width: 42, height: 42)
                    .background(KDToolShelf.colour(tool.group), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Spacer(minLength: 8)
                Text(store.name(tool)).font(ZervaFonts.text(15, .bold)).tracking(-0.2).foregroundStyle(Butter.cocoa).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).frame(height: 116)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(hovering ? Butter.cocoa : Color.clear, lineWidth: 2)).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 0) {
                if hovering || store.liked(tool) { small(store.liked(tool) ? "star.fill" : "star", store.liked(tool) ? "Remove the star" : "Star") { store.change(tool) { $0.liked = $0.liked == true ? nil : true } } }
                if hovering { small("ellipsis", "Change") { KDLibrary.shared.chosen = tool.id } }
            }
            .padding(8)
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
