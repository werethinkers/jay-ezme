import SwiftUI
import AppKit

extension Notification.Name {
    static let miniJMoveSelection = Notification.Name("MiniJMoveSelection")
    static let miniJRunSelected = Notification.Name("MiniJRunSelected")
    static let miniJPhraseMode = Notification.Name("MiniJPhraseMode")
}

/// One thing the popup search can show: a shortcut, an AppBuilder card, a website, an Ezyourlife app or a Mac app.
struct SpotlightEntry: Identifiable {
    let id: String
    let group: String
    let title: String
    let hint: String
    let detail: String
    let badge: String
    let symbol: String
    var iconPath: String? = nil
    var keyLabel: String? = nil
    var clip: Clip? = nil
    var score: Int = 0
    let run: () -> Void
}

/// Spotlight-style results: grouped accordions on the left, a preview of the highlighted result on the right.
/// Arrow keys move, Return runs, and the mouse works the same way.
struct SpotlightResults: View {
    @ObservedObject var search: PickerSearch
    let entries: [SpotlightEntry]
    var onEdit: (Clip) -> Void
    var onCopyKey: (Clip) -> Void
    var onManage: () -> Void
    var loadMore: () -> Void

    @State private var selected: String?
    @State private var closed: Set<String> = []
    @State private var lastKeyMove = Date.distantPast

    private static let groups: [(title: String, icon: String)] = [
        ("Best matches", "star.fill"),
        ("Shortcuts", "text.cursor"),
        ("AppBuilder cards", "wand.and.stars"),
        ("Websites", "globe"),
        ("Ezyourlife apps", "sparkles"),
        ("Mac apps", "app.dashed"),
        ("Ask Merlin", "sparkles"),
    ]

    private var visibleGroups: [(title: String, icon: String)] {
        Self.groups.filter { g in entries.contains(where: { $0.group == g.title }) || (g.title == "Shortcuts" && (search.isLoading || !search.isExhausted)) }
    }
    /// Apps run something when chosen, so they carry a small App tag.
    static func isApp(_ entry: SpotlightEntry) -> Bool { ["AppBuilder cards", "Ezyourlife apps", "Mac apps"].contains(entry.group) }
    private func items(_ group: String) -> [SpotlightEntry] {
        if group == "Best matches" { return entries.filter { $0.group == group } }
        // A result that is already under Best matches is not repeated below.
        return entries.filter { entry in entry.group == group && !entries.contains(where: { $0.id == "rec-" + entry.id }) }
    }
    private var navigable: [SpotlightEntry] { Self.groups.flatMap { g in closed.contains(g.title) ? [] : items(g.title) } }
    private var current: SpotlightEntry? { navigable.first(where: { $0.id == selected }) ?? navigable.first }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    list
                    if geo.size.width >= 540, let entry = current { preview(entry) }
                }
            }
            footer
        }
        .background(Butter.surface)
        .onAppear { search.hasSpotlight = true }
        .onDisappear { search.hasSpotlight = false }
        .onReceive(NotificationCenter.default.publisher(for: .miniJRunSelected)) { _ in current?.run() }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(visibleGroups, id: \.title) { g in group(g) }
                    if visibleGroups.isEmpty {
                        Text("Nothing found yet. Try other words, or describe what you want.")
                            .font(ZervaFonts.text(13, .medium)).foregroundStyle(Butter.cocoa.opacity(0.7))
                            .frame(maxWidth: .infinity).padding(.vertical, 28)
                    }
                }
                .padding(8)
            }
            .scrollIndicators(.visible)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onReceive(NotificationCenter.default.publisher(for: .miniJMoveSelection)) { note in
                let delta = note.userInfo?["delta"] as? Int ?? 0
                let list = navigable
                guard !list.isEmpty else { return }
                let index = list.firstIndex(where: { $0.id == current?.id }) ?? 0
                let target = index + delta
                // One step rolls over from the last result to the first and back; a page stops at the end.
                let landed = abs(delta) == 1 ? (target + list.count) % list.count : min(list.count - 1, max(0, target))
                let next = list[landed]
                lastKeyMove = Date()
                selected = next.id
                withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(next.id, anchor: .center) }
            }
        }
    }

    @ViewBuilder
    private func group(_ g: (title: String, icon: String)) -> some View {
        let rows = items(g.title)
        let isClosed = closed.contains(g.title)
        VStack(alignment: .leading, spacing: 2) {
            Button {
                withAnimation(.easeOut(duration: 0.12)) {
                    if isClosed { closed.remove(g.title) } else { closed.insert(g.title) }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .rotationEffect(.degrees(isClosed ? 0 : 90))
                    Text(g.title).font(ZervaFonts.text(12.5, .semibold))
                    Spacer()
                    Text("\(rows.count)").font(ZervaFonts.text(12.5, .medium))
                }
                .foregroundStyle(Butter.inkMuted)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.kdPress)
            if !isClosed {
                ForEach(rows) { entry in row(entry) }
                if g.title == "Shortcuts" {
                    if search.isLoading { ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(8) }
                    if !search.isLoading && !search.isExhausted {
                        Color.clear.frame(height: 3).id("more-\(search.results.count)").onAppear { loadMore() }
                    }
                }
            }
        }
    }

    private func tile(_ entry: SpotlightEntry, size: CGFloat, dark: Bool = false) -> some View {
        Group {
            if let path = entry.iconPath, let image = EzMeImageCache.load(contentsOfFile: path) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: entry.symbol).font(.system(size: size * 0.42, weight: .medium)).foregroundStyle(dark ? Butter.chosenInk : Butter.cocoa)
            }
        }
        .frame(width: size, height: size)
        .background(dark ? Butter.chosen : Butter.tile)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
    }

    private func row(_ entry: SpotlightEntry) -> some View {
        let isCurrent = entry.id == current?.id
        return HStack(spacing: 6) {
            Button { entry.run() } label: {
                HStack(spacing: 12) {
                    tile(entry, size: 38, dark: isCurrent)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text(entry.title).font(ZervaFonts.text(14.5, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                            if Self.isApp(entry) { Text("App").font(ZervaFonts.text(11, .semibold)).foregroundStyle(Butter.inkMuted).padding(.horizontal, 6).padding(.vertical, 1).background(Butter.honey, in: RoundedRectangle(cornerRadius: 5, style: .continuous)) }
                        }
                        if !entry.hint.isEmpty {
                            Text(entry.hint).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 6)
                    if let key = entry.keyLabel {
                        Text(key).font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.kdPress)
            if isCurrent, let clip = entry.clip {
                Button { onCopyKey(clip) } label: {
                    Image(systemName: "doc.on.doc").font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.cocoa)
                        .frame(width: 30, height: 30).background(Butter.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.kdPress)
                .help("Copy shortcode")
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
        .background(isCurrent ? Butter.tile : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .id(entry.id)
        .onHover { inside in
            if inside && Date().timeIntervalSince(lastKeyMove) > 0.4 { selected = entry.id }
        }
    }

    private func preview(_ entry: SpotlightEntry) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(entry.title).font(ZervaFonts.text(17, .bold)).tracking(-0.3).foregroundStyle(Butter.cocoa).lineLimit(2)
            Text(entry.detail).font(ZervaFonts.text(14)).lineSpacing(3).foregroundStyle(Butter.cocoa).lineLimit(9)
                .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                .background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).padding(.top, 12)
            Spacer(minLength: 8)
            HStack {
                Text(entry.badge.capitalized).font(ZervaFonts.text(12, .medium)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                Spacer(minLength: 8)
                if let key = entry.keyLabel {
                    Text(key).font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1).truncationMode(.middle)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Button(entry.clip == nil ? "Open" : "Paste") { entry.run() }
                        .buttonStyle(.kdProminent)
                    if let clip = entry.clip {
                        Button("Edit") { onEdit(clip) }.buttonStyle(.kdBordered)
                    }
                }
                if let clip = entry.clip {
                    Button { onCopyKey(clip) } label: { Label("Copy shortcode", systemImage: "doc.on.doc") }
                        .buttonStyle(.kdBordered).controlSize(.small)
                }
            }
            .padding(.top, 10)
        }
        .padding(16)
        .frame(width: 270)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Butter.butter)
    }

    private var footer: some View {
        // Three layouts, widest first: the first one that fits the width is used, so text never overlaps.
        ViewThatFits(in: .horizontal) {
            footerRow(keys: ["\u{2191}\u{2193} to move", "\u{21B5} to run", "esc to close"], tip: search.phraseMode ? nil : "\\ + space = plain words", showManage: true)
            footerRow(keys: ["\u{2191}\u{2193} move", "\u{21B5} run", "esc close"], tip: nil, showManage: true)
            footerRow(keys: [], tip: nil, showManage: true)
        }
        .font(ZervaFonts.text(12.5))
        .foregroundStyle(Butter.inkMuted)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Butter.surface)
        .overlay(alignment: .top) { Rectangle().fill(Butter.honey).frame(height: 1) }
    }

    private func footerRow(keys: [String], tip: String?, showManage: Bool) -> some View {
        HStack(spacing: 14) {
            ForEach(keys, id: \.self) { Text($0).lineLimit(1).fixedSize() }
            if let tip = tip { Text(tip).lineLimit(1).fixedSize() }
            Spacer(minLength: 12)
            Text(search.isLoading ? "\(entries.count) results \u{00B7} searching\u{2026}" : "\(entries.count) results").lineLimit(1).fixedSize()
            if showManage {
                Button("Manage all", action: onManage).buttonStyle(.kdPress).foregroundStyle(Butter.cocoa).fontWeight(.semibold).lineLimit(1).fixedSize()
            }
        }
    }
}
