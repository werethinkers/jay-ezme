import SwiftUI

/// The keyboard is the Mac popup: a dark panel with the best matches as rows (like the small list that opens under the
/// cursor), over the keys. The tools grid opens in the same panel. Colours and type are the Mac popup's (PillLook).
struct KeyboardRootView: View {
    @ObservedObject var model: KeyboardModel

    var body: some View {
        ZStack(alignment: .top) {
            PillLook.floor
            VStack(spacing: 6) {
                switch model.mode {
                case .type:
                    PopupPanel(model: model).frame(height: 152)
                    KeysPanel(model: model)
                case .tools:
                    ToolsPanel(model: model)
                }
            }
            .padding(.horizontal, 5).padding(.top, 6).padding(.bottom, 4)
            if let notice = model.notice {
                Text(notice)
                    .font(ZervaFonts.text(14, .semibold))
                    .foregroundColor(PillLook.ink)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(PillLook.coral))
                    .padding(.top, 48)
                    .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - The popup

private struct PopupPanel: View {
    @ObservedObject var model: KeyboardModel

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.groups.count > 1 { chips }
            if model.results.isEmpty { hint } else { list }
        }
        .background(PillLook.panel)
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 1))
    }

    private var header: some View {
        HStack(spacing: 7) {
            Image(systemName: "sparkle.magnifyingglass").font(.system(size: 12, weight: .semibold)).foregroundColor(PillLook.coral)
            Text(model.query.isEmpty ? "Type a name" : model.query + "|")
                .font(ZervaFonts.text(14, .medium))
                .foregroundColor(model.query.isEmpty ? PillLook.quiet : PillLook.cream)
                .lineLimit(1).truncationMode(.head)
            Spacer(minLength: 0)
            IconButton(symbol: "square.grid.2x2.fill", label: "Tools") { model.mode = .tools }
            IconButton(symbol: "globe", label: "Next keyboard") { model.nextKeyboard() }
        }
        .padding(.leading, 12).padding(.trailing, 4).frame(height: 36)
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                MiniChip(title: "All", chosen: model.group == nil) { model.group = nil; model.refresh() }
                ForEach(model.groups, id: \.self) { name in
                    MiniChip(title: name, chosen: model.group == name) { model.group = name; model.refresh() }
                }
            }
            .padding(.horizontal, 8)
        }
        .frame(height: 28)
    }

    private var hint: some View {
        HStack(spacing: 0) {
            Text(emptyText).foregroundColor(PillLook.cream)
            Text(model.shortcuts.isEmpty ? "" : ", or tap the grid for tools").foregroundColor(PillLook.quiet)
            Spacer(minLength: 0)
        }
        .font(ZervaFonts.text(13, .medium)).lineLimit(2).padding(.horizontal, 13).padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var emptyText: String {
        if model.shortcuts.isEmpty { return "No shortcuts yet. Add some in the KeyDo app" }
        if model.query.isEmpty { return "Nothing in this group" }
        return "Nothing called \u{201C}\(model.query)\u{201D}"
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.results) { shortcut in
                    MiniRow(shortcut: shortcut) { model.expand(shortcut) }
                }
            }
            .padding(4)
        }
    }
}

private struct IconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(PillLook.cream)
                .frame(width: 38, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(KDPressStyle(scale: 0.85, haptic: false))
        .accessibilityLabel(label)
    }
}

private struct MiniChip: View {
    let title: String
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(ZervaFonts.text(12.5, .semibold))
                .foregroundColor(chosen ? PillLook.ink : PillLook.cream)
                .padding(.horizontal, 10).frame(height: 24)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(chosen ? PillLook.coral : Color.white.opacity(0.10)))
        }
        .buttonStyle(KDPressStyle(scale: 0.92, haptic: false))
    }
}

/// One row, like the Mac's small list: a little mark, the name, the start of the text.
private struct MiniRow: View {
    let shortcut: Shortcut
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Text(String(shortcut.key.prefix(2)).lowercased())
                    .font(ZervaFonts.text(11, .bold))
                    .foregroundColor(PillLook.coral)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.10)))
                (Text(shortcut.name).font(ZervaFonts.text(14, .semibold)).foregroundColor(PillLook.cream)
                    + Text(shortcut.text.isEmpty ? "" : "  " + shortcut.text.replacingOccurrences(of: "\n", with: " "))
                        .font(ZervaFonts.text(13)).foregroundColor(PillLook.quiet))
                    .lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 4)
                Text(shortcut.key).font(ZervaFonts.text(11.5, .bold)).foregroundColor(PillLook.quiet).lineLimit(1)
            }
            .padding(.leading, 6).padding(.trailing, 9).frame(height: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityLabel("\(shortcut.name). \(shortcut.text)")
    }
}

private struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(configuration.isPressed ? 0.16 : 0)))
    }
}

// MARK: - Tools

private struct ToolsPanel: View {
    @ObservedObject var model: KeyboardModel
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "square.grid.2x2.fill").font(.system(size: 12, weight: .semibold)).foregroundColor(PillLook.coral)
                Text("KeyDo tools").font(ZervaFonts.text(14, .semibold)).foregroundColor(PillLook.cream)
                Spacer(minLength: 0)
                Button { model.mode = .type } label: {
                    Text("Keys")
                        .font(ZervaFonts.text(13, .bold)).foregroundColor(PillLook.ink)
                        .padding(.horizontal, 14).frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(PillLook.coral))
                }
                .buttonStyle(KDPressStyle(scale: 0.92, haptic: false))
                IconButton(symbol: "globe", label: "Next keyboard") { model.nextKeyboard() }
            }
            .padding(.leading, 12).padding(.trailing, 4).frame(height: 40)

            if model.features.isEmpty {
                Text("No tools are ready yet. In Settings, open Keyboards, then KeyDo, and turn on Allow Full Access.")
                    .font(ZervaFonts.text(14, .medium)).foregroundColor(PillLook.cream)
                    .multilineTextAlignment(.center).padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(FeatureCategory.allCases, id: \.self) { category in
                            let group = model.features.filter { $0.category == category }
                            if !group.isEmpty {
                                Text(category.rawValue.uppercased())
                                    .font(ZervaFonts.text(11, .bold)).tracking(0.6).foregroundColor(PillLook.quiet)
                                LazyVGrid(columns: columns, spacing: 8) {
                                    ForEach(group, id: \.id) { feature in
                                        ToolTile(feature: feature) { model.run(feature) }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 12).padding(.bottom, 12)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PillLook.panel)
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 1))
    }
}

private struct ToolTile: View {
    let feature: any KeyDoFeature
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: feature.symbol).font(.system(size: 20, weight: .semibold)).foregroundColor(PillLook.coral)
                Text(feature.title)
                    .font(ZervaFonts.text(11.5, .semibold)).foregroundColor(PillLook.cream)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.08)))
        }
        .buttonStyle(KDPressStyle(scale: 0.9, haptic: false))
    }
}

// MARK: - Keys

private enum Layout {
    static let letters = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
    static let symbols = ["1234567890", "-/:;()$&@\"", ".,?!'#%+="]
}

private struct KeysPanel: View {
    @ObservedObject var model: KeyboardModel

    var body: some View {
        VStack(spacing: 5) {
            let rows = model.symbols ? Layout.symbols : Layout.letters
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                HStack(spacing: 5) {
                    if index == 2 && !model.symbols {
                        KeyCap(fill: model.shifted ? Color.white : Color.white.opacity(0.07), text: model.shifted ? PillLook.ink : PillLook.cream,
                               action: { model.shifted.toggle() }) {
                            Image(systemName: model.shifted ? "shift.fill" : "shift")
                        }
                        .frame(width: 44)
                    }
                    ForEach(Array(row.enumerated()), id: \.offset) { _, character in
                        let shown = model.shifted && !model.symbols ? String(character).uppercased() : String(character)
                        KeyCap(action: { model.type(shown) }) {
                            Text(shown).font(ZervaFonts.text(21, .medium))
                        }
                    }
                    if index == 2 {
                        DeleteKey(action: { model.backspace() }).frame(width: 44)
                    }
                }
                .padding(.horizontal, index == 1 && !model.symbols ? 15 : 0)
            }
            HStack(spacing: 5) {
                KeyCap(fill: Color.white.opacity(0.07), action: { model.symbols.toggle() }) {
                    Text(model.symbols ? "ABC" : "123").font(ZervaFonts.text(15, .semibold))
                }
                .frame(width: 52)
                KeyCap(action: { model.space() }) {
                    Text("space").font(ZervaFonts.text(15, .medium))
                }
                KeyCap(fill: PillLook.coral, text: PillLook.ink, action: { model.newline() }) {
                    Image(systemName: "return")
                }
                .frame(width: 80)
            }
        }
    }
}

private struct KeyCap<Content: View>: View {
    var fill: Color = Color.white.opacity(0.13)
    var text: Color = PillLook.cream
    let action: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        Button(action: action) {
            content()
                .foregroundColor(text)
                .frame(maxWidth: .infinity, minHeight: 37)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(fill))
        }
        .buttonStyle(KDPressStyle(scale: 0.9, haptic: false))
    }
}

/// Backspace that keeps deleting while it is held down.
private struct DeleteKey: View {
    let action: () -> Void
    @GestureState private var held = false
    @State private var repeating: Task<Void, Never>?

    var body: some View {
        Image(systemName: "delete.left")
            .foregroundColor(PillLook.cream)
            .frame(maxWidth: .infinity, minHeight: 37)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.07)))
            .scaleEffect(held ? 0.9 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.5), value: held)
            .gesture(DragGesture(minimumDistance: 0).updating($held) { _, state, _ in state = true })
            // iOS resets `held` when the finger leaves and also when it takes the touch away, so deleting always stops.
            .onChange(of: held) { _, down in
                repeating?.cancel()
                repeating = nil
                guard down else { return }
                action()
                repeating = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    while !Task.isCancelled { action(); try? await Task.sleep(nanoseconds: 70_000_000) }
                }
            }
            .onDisappear { repeating?.cancel() }
            .accessibilityLabel("Delete")
    }
}
