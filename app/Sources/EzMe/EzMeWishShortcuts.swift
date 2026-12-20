// EzMeWishShortcuts.swift
// Wish Studio, Design: the "Shortcuts SubCategory" layer. A box that takes its text from one subcategory (collection)
// of shortcuts. The person making a card types or picks a shortcut (SS1, SS2 ...) and the box shows that shortcut's full
// expanded text, made smaller as needed to fit the box. The box holds {{wish:Subcategory/$name}}, the same token the
// App Designer uses, so cards made from the backslash popup read it the same way.
import SwiftUI

struct WishShortcutGroup: Identifiable {
    let category: String
    let names: [String]
    var id: String { category }
}

@MainActor enum WishShortcutLayer {
    /// The subcategory a layer draws from, or nil when the layer is not a shortcuts layer.
    static func subcategory(of slot: TemplateSlot) -> String? {
        guard slot.kind == .text || slot.kind == .image, let content = slot.content, content.lowercased().hasPrefix("{{wish:") else { return nil }
        return WishPick.parse(content.trimmingCharacters(in: CharacterSet(charactersIn: "{} ")))?.collection
    }

    static func token(_ sub: String, key: String) -> String { WishPick.token(collection: sub, variable: TemplateFill.normal(key)) }

    /// The shortcut key as the person types it: "ss1", not "\ss1".
    static func typedKey(_ clip: Clip) -> String { clip.key.replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "/", with: "") }

    /// Subcategories that hold shortcuts, text or pictures and videos, grouped by category.
    static func textGroups() -> [WishShortcutGroup] {
        AppDesignContext.shared.collectionTree.compactMap { group in
            let names = group.names.filter { !WishPick.clips(in: $0).isEmpty }
            return names.isEmpty ? nil : WishShortcutGroup(category: group.category, names: names)
        }
    }
}

/// How many shortcuts a subcategory holds, and the same added up for a category: the small numbers shown in every picker.
@MainActor enum CollectionCounts {
    static func shortcuts(in name: String) -> Int { WishPick.clips(in: name).count }
    static func note(forSub name: String) -> String { "\(shortcuts(in: name))" }
    static func note(forCategory category: String, in tree: [CollectionGroup]) -> String {
        "\(tree.first { $0.category == category }?.names.reduce(0) { $0 + shortcuts(in: $1) } ?? 0)"
    }
    static let all = "All categories"
    /// Every subcategory of every category, for the "All categories" search.
    static func everyName(_ tree: [CollectionGroup]) -> [String] {
        tree.flatMap { $0.names }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
    static func category(of name: String, in tree: [CollectionGroup]) -> String? { tree.first { $0.names.contains(name) }?.category }
}

/// The "Shortcuts SubCategory" choice: a button that opens a list of categories on the left and the subcategories of the chosen
/// category on the right, each with its shortcut count. Press a subcategory to use it.
struct WishShortcutsMenu<Label: View>: View {
    var onPick: (String) -> Void
    @ViewBuilder var label: () -> Label
    @State private var open = false
    @State private var category = ""

    var body: some View {
        Button { open = true } label: { label() }
            .buttonStyle(.kdPress)
            .popover(isPresented: $open, arrowEdge: .bottom) { Group { chooser }.environment(\.colorScheme, .light) }
    }

    private var chooser: some View {
        let groups = WishShortcutLayer.textGroups()
        let current = groups.first { $0.category == category } ?? groups.first
        return VStack(alignment: .leading, spacing: 0) {
            Text("Shortcuts SubCategory").font(ZervaFonts.text(13, .semibold)).padding(12)
            Divider()
            if groups.isEmpty {
                Text("No shortcut collections yet. Make some in My shortcuts first.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).padding(14)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("CATEGORY").font(ZervaFonts.text(10, .semibold)).foregroundStyle(Butter.inkMuted).padding(.horizontal, 12).padding(.vertical, 8)
                        ScrollView {
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(groups) { group in
                                    Button { category = group.category } label: {
                                        HStack {
                                            Text(group.category).lineLimit(1)
                                            Spacer()
                                            Text(CollectionCounts.note(forCategory: group.category, in: AppDesignContext.shared.collectionTree)).font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted)
                                        }
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .background(RoundedRectangle(cornerRadius: 6).fill(group.category == current?.category ? Color.accentColor.opacity(0.18) : Color.clear))
                                        .contentShape(Rectangle())
                                    }.buttonStyle(.kdPress)
                                }
                            }.padding(.horizontal, 6)
                        }
                    }
                    .frame(width: 190)
                    Divider()
                    VStack(alignment: .leading, spacing: 0) {
                        Text("SUBCATEGORY").font(ZervaFonts.text(10, .semibold)).foregroundStyle(Butter.inkMuted).padding(.horizontal, 12).padding(.vertical, 8)
                        ScrollView {
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(current?.names ?? [], id: \.self) { name in
                                    Button { onPick(name); open = false } label: {
                                        HStack {
                                            if MediaFinder.isMediaCollection(name) { Image(systemName: "photo").font(.system(size: 10)).foregroundStyle(Butter.inkMuted) }
                                            Text(name).lineLimit(1)
                                            Spacer()
                                            Text(CollectionCounts.note(forSub: name)).font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted)
                                        }
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .contentShape(Rectangle())
                                    }.buttonStyle(.kdPress)
                                }
                            }.padding(.horizontal, 6)
                        }
                    }
                    .frame(width: 230)
                }
                .frame(height: 300)
            }
        }
        .frame(width: 420)
        .padding(.bottom, 6)
        .onAppear { if category.isEmpty { category = groups.first?.category ?? "" } }
    }
}

/// The "Fill in" row for a shortcuts layer: type SS1 (or a number or a few words), or open the list.
struct WishShortcutRow: View {
    let title: String
    let collection: String
    @Binding var text: String
    @State private var open = false

    private var chosen: Clip? { WishPick.findStrict(text, in: collection) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                TextField("Shortcut from \(collection), like " + (WishPick.clips(in: collection).first.map { WishShortcutLayer.typedKey($0) } ?? "ss1"), text: $text)
                    .textFieldStyle(.roundedBorder).accessibilityLabel(title)
                    .onSubmit { if chosen == nil, let best = PickerRank.clips(text, in: collection, limit: 1).first { text = WishShortcutLayer.typedKey(best) } }
                Button { open = true } label: { Label("Choose", systemImage: "list.bullet.rectangle") }
                    .buttonStyle(.kdBordered).controlSize(.small)
                    .popover(isPresented: $open, arrowEdge: .bottom) { Group {
                        WishListView(collection: collection) { clip in text = WishShortcutLayer.typedKey(clip); open = false }.frame(width: 380, height: 420)
                    }.environment(\.colorScheme, .light) }
            }
            if let chosen {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Butter.leaf)
                    Text(chosen.text.isEmpty ? (chosen.files.first.map { URL(fileURLWithPath: $0).lastPathComponent } ?? chosen.name) : chosen.text).font(ZervaFonts.text(12)).lineLimit(4).foregroundStyle(WishSimpleTheme.ink)
                }
                .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Butter.leaf.opacity(0.08)))
            } else if !text.trimmingCharacters(in: .whitespaces).isEmpty {
                let near = PickerRank.clips(text, in: collection, limit: 4)
                if near.isEmpty {
                    Text("No shortcut in \(collection) is near \u{201C}\(text)\u{201D}. Press Choose to look.").font(ZervaFonts.text(12)).foregroundStyle(Butter.burnt)
                } else {
                    ForEach(near, id: \.id) { clip in
                        Button { text = WishShortcutLayer.typedKey(clip) } label: {
                            HStack(spacing: 6) {
                                Text(WishShortcutLayer.typedKey(clip)).font(ZervaFonts.text(12, .bold)).foregroundStyle(WishSimpleTheme.accent)
                                Text(clip.text.replacingOccurrences(of: "\n", with: " ")).font(ZervaFonts.text(12)).lineLimit(1).foregroundStyle(WishSimpleTheme.muted)
                                Spacer()
                            }
                        }.buttonStyle(.kdPress)
                    }
                }
            }
        }
    }
}
