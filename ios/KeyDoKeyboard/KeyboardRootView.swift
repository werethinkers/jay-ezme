import SwiftUI

struct KeyboardRootView: View {
    @ObservedObject var model: KeyboardModel

    var body: some View {
        ZStack(alignment: .top) {
            Brand.cream
            VStack(spacing: 0) {
                TopBar(model: model)
                switch model.mode {
                case .type: TypePanel(model: model)
                case .shortcuts: ShortcutsPanel(model: model)
                case .features: FeaturesPanel(model: model)
                }
                Spacer(minLength: 0)
            }
            if let notice = model.notice {
                Text(notice)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Brand.charcoal)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Brand.coral)
                    .cornerRadius(10)
                    .padding(.top, 44)
            }
        }
        .preferredColorScheme(.light)
    }
}

// MARK: - Top bar

private struct TopBar: View {
    @ObservedObject var model: KeyboardModel

    var body: some View {
        HStack(spacing: 6) {
            modeButton("Type", "keyboard", .type)
            modeButton("Shortcuts", "bolt.fill", .shortcuts)
            modeButton("Features", "square.grid.2x2.fill", .features)
            Spacer()
            Button(action: model.nextKeyboard) {
                Image(systemName: "globe")
                    .font(.system(size: 18))
                    .foregroundColor(Brand.charcoal)
                    .frame(width: 40, height: 34)
            }
            .buttonStyle(KDPressStyle(scale: 0.9, haptic: false))
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private func modeButton(_ title: String, _ symbol: String, _ mode: KeyboardModel.Mode) -> some View {
        Button {
            model.mode = mode
        } label: {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 12))
                Text(title).font(.system(size: 13, weight: .semibold))
            }
            .foregroundColor(Brand.charcoal)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(model.mode == mode ? Brand.coral : Brand.keyAlt)
            .cornerRadius(8)
        }
        .buttonStyle(KDPressStyle(scale: 0.9, haptic: false))
    }
}

// MARK: - Typing

private enum Layout {
    static let letters = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
    static let symbols = ["1234567890", "-/:;()$&@\"", ".,?!'#%+="]
}

private struct TypePanel: View {
    @ObservedObject var model: KeyboardModel

    var body: some View {
        VStack(spacing: 6) {
            SuggestionStrip(model: model)
            let rows = model.symbols ? Layout.symbols : Layout.letters
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                HStack(spacing: 5) {
                    if index == 2 && !model.symbols {
                        KeyCap(fill: Brand.keyAlt, action: { model.shifted.toggle() }) {
                            Image(systemName: model.shifted ? "shift.fill" : "shift")
                        }
                        .frame(width: 44)
                    }
                    ForEach(Array(row.enumerated()), id: \.offset) { _, character in
                        let shown = model.shifted && !model.symbols ? String(character).uppercased() : String(character)
                        KeyCap(action: { model.type(shown) }) {
                            Text(shown).font(.system(size: 21))
                        }
                    }
                    if index == 2 {
                        DeleteKey(action: { model.backspace() })
                            .frame(width: 44)
                    }
                }
                .padding(.horizontal, index == 1 && !model.symbols ? 16 : 0)
            }
            HStack(spacing: 5) {
                KeyCap(fill: Brand.keyAlt, action: { model.symbols.toggle() }) {
                    Text(model.symbols ? "ABC" : "123").font(.system(size: 15, weight: .medium))
                }
                .frame(width: 52)
                KeyCap(action: { model.space() }) {
                    Text("space").font(.system(size: 15))
                }
                KeyCap(fill: Brand.coral, action: { model.newline() }) {
                    Image(systemName: "return")
                }
                .frame(width: 80)
            }
        }
        .padding(.horizontal, 4)
    }
}

private struct SuggestionStrip: View {
    @ObservedObject var model: KeyboardModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if model.suggestions.isEmpty {
                    Text(model.shortcuts.isEmpty ? "Add shortcuts in the KeyDo app" : "Type a shortcut, like \(model.shortcuts[0].key)")
                        .font(.system(size: 13))
                        .foregroundColor(Brand.muted)
                        .padding(.horizontal, 6)
                } else {
                    ForEach(model.suggestions) { shortcut in
                        Button {
                            model.expand(shortcut)
                        } label: {
                            Text("\(shortcut.key)  \(shortcut.text.replacingOccurrences(of: "\n", with: " "))")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(Brand.charcoal)
                                .lineLimit(1)
                                .padding(.horizontal, 10)
                                .frame(height: 28)
                                .background(Brand.key)
                                .cornerRadius(8)
                        }
                        .buttonStyle(KDPressStyle(scale: 0.9, haptic: false))
                    }
                }
            }
            .padding(.horizontal, 4)
        }
        .frame(height: 30)
    }
}

private struct KeyCap<Content: View>: View {
    var fill: Color = Brand.key
    let action: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        Button(action: action) {
            content()
                .foregroundColor(Brand.charcoal)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(fill)
                .cornerRadius(6)
                .shadow(color: Color.black.opacity(0.25), radius: 0, x: 0, y: 1)
        }
        .buttonStyle(KDPressStyle(scale: 0.9, haptic: false))
    }
}

/// Backspace that keeps deleting while it is held down.
private struct DeleteKey: View {
    let action: () -> Void
    @State private var held = false
    @State private var timer: Timer?

    var body: some View {
        Image(systemName: "delete.left")
            .foregroundColor(Brand.charcoal)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(Brand.keyAlt)
            .cornerRadius(6)
            .shadow(color: Color.black.opacity(0.25), radius: 0, x: 0, y: 1)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !held else { return }
                        held = true
                        action()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                            guard held else { return }
                            timer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { _ in action() }
                        }
                    }
                    .onEnded { _ in
                        held = false
                        timer?.invalidate()
                        timer = nil
                    }
            )
    }
}

// MARK: - Shortcuts

private struct ShortcutsPanel: View {
    @ObservedObject var model: KeyboardModel

    var body: some View {
        if model.shortcuts.isEmpty {
            EmptyNote("No shortcuts yet. Add them in the KeyDo app and they appear here.")
        } else {
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(model.shortcuts) { shortcut in
                        Button {
                            model.expand(shortcut)
                        } label: {
                            HStack(spacing: 10) {
                                Text(shortcut.key)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(Brand.charcoal)
                                    .padding(.horizontal, 8)
                                    .frame(minWidth: 44, minHeight: 26)
                                    .background(Brand.coral)
                                    .cornerRadius(6)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(shortcut.name)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(Brand.charcoal)
                                    Text(shortcut.text.replacingOccurrences(of: "\n", with: " "))
                                        .font(.system(size: 12))
                                        .foregroundColor(Brand.muted)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(8)
                            .background(Brand.key)
                            .cornerRadius(8)
                        }
                        .buttonStyle(KDPressStyle(scale: 0.9, haptic: false))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 4)
            }
        }
    }
}

// MARK: - Features

private struct FeaturesPanel: View {
    @ObservedObject var model: KeyboardModel
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        if model.features.isEmpty {
            EmptyNote("No features are available yet. In Settings, open Keyboards, then KeyDo, and turn on Allow Full Access.")
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(FeatureCategory.allCases, id: \.self) { category in
                        let group = model.features.filter { $0.category == category }
                        if !group.isEmpty {
                            Text(category.rawValue)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(Brand.muted)
                            LazyVGrid(columns: columns, spacing: 8) {
                                ForEach(group, id: \.id) { feature in
                                    FeatureTile(feature: feature) { model.run(feature) }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 4)
            }
        }
    }
}

private struct FeatureTile: View {
    let feature: any KeyDoFeature
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: feature.symbol).font(.system(size: 20))
                Text(feature.title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundColor(Brand.charcoal)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(Brand.key)
            .cornerRadius(10)
        }
        .buttonStyle(KDPressStyle(scale: 0.9, haptic: false))
    }
}

private struct EmptyNote: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundColor(Brand.charcoal)
            .multilineTextAlignment(.center)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
