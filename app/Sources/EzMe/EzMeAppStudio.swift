// EzMeAppStudio.swift
// App Studio: make a small app in three steps and call it three ways.
//   1. Keyboard command:  \hbd-Noah-3  is the app word, then any name, then the design number (1 to 4).
//   2. Voice command:     "Happy birthday Noah, design three".
//   3. Result design:     words, font, colours, a logo, a watermark and a sign-off. The result is made on this Mac.
// "Where it works" can limit an app to the shortcuts of one category. The cards are the ones from Card designs.
import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum AppStudioScope {
    /// Whether the typed name is a shortcut in the category (by its key or its name).
    static func allows(_ typed: String, category: String, clips: [Clip]) -> Bool {
        let wanted = typed.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/\\")).lowercased()
        guard !wanted.isEmpty else { return false }
        return clips.contains { clip in
            guard clip.allGroups.contains(where: { $0.caseInsensitiveCompare(category) == .orderedSame }) else { return false }
            return clip.key.trimmingCharacters(in: CharacterSet(charactersIn: "/\\")).lowercased() == wanted || clip.name.lowercased() == wanted
        }
    }

    private static let numberWords: [String: String] = ["one": "1", "two": "2", "three": "3", "four": "4", "first": "1", "second": "2", "third": "3", "fourth": "4"]

    /// "Noah, design three" becomes ("Noah", "3"). Without a design the number is empty.
    static func splitDesign(_ spoken: String) -> (name: String, design: String) {
        let words = spoken.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard words.count >= 2, let last = words.last?.trimmingCharacters(in: CharacterSet(charactersIn: ".,!?")).lowercased() else { return (spoken, "") }
        let number = numberWords[last] ?? (Int(last) != nil ? last : "")
        guard !number.isEmpty else { return (spoken, "") }
        var rest = Array(words.dropLast())
        if let marker = rest.last?.lowercased(), ["design", "template", "style", "number", "card", "look"].contains(marker) { rest.removeLast() }
        else if words.count > 2 { return (spoken, "") }
        let name = rest.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
        return name.isEmpty ? (spoken, "") : (name, number)
    }
}

extension CardTemplateStore {
    /// The AppBuilder app that belongs to a card.
    static func appName(for template: CardTemplate) -> String {
        if template.id == "birthday" { return "Birthday Card (HBD)" }
        if template.id == "anniversary" { return "Work Anniversary Card (HWA)" }
        return UserDefaults.standard.string(forKey: "keydoCardAppName." + template.id) ?? (template.name + " Card")
    }

    /// Saves each app's spoken phrase where the voice router reads it.
    static func applyVoicePhrases() {
        for template in load() {
            let phrase = (template.voice ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !phrase.isEmpty { BuilderPhrases.save([phrase], for: appName(for: template)) }
        }
    }
}

struct AppStudioView: View {
    var onClose: (() -> Void)? = nil
    @ObservedObject private var store = CardTemplateStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var selected = "birthday"
    @State private var previewName = "Noah"
    @State private var design = 1
    @State private var tab = "Message"
    @State private var preview: NSImage?
    @State private var thumbs: [Int: NSImage] = [:]
    @State private var showVoiceList = false
    @State private var showClashAlert = false
    @State private var renumbered: [String] = []
    @AppStorage(KeyDoVoiceHotkey.enabledKey) private var fnSpace = true

    private static let tabs = ["Message", "Font", "Colours", "Add logo", "Watermark", "Sign-off"]
    private static let palettes: [(String, String, String)] = [("Lavender", "703D94", "F0E1F5"), ("Forest", "2A5E4F", "E4F1E8"), ("Coral", "B5532A", "FBE9D9"), ("Ocean", "1F5F8B", "E1EFF8"), ("Rose", "A23B5A", "FBE4EA"), ("Gold", "7A5A12", "FBF1D4"), ("Night", "F2E9FF", "2B2250")]

    private var index: Int? { store.templates.firstIndex { $0.id == selected } }
    private var categories: [String] { UserDefaults.standard.stringArray(forKey: "ezmeShortcutCollections") ?? [] }

    private func bind(_ path: WritableKeyPath<CardTemplate, String>) -> Binding<String> {
        Binding(get: { index.map { store.templates[$0][keyPath: path] } ?? "" }, set: { value in if let i = index { store.templates[i][keyPath: path] = value } })
    }

    private func bindOptional(_ path: WritableKeyPath<CardTemplate, String?>) -> Binding<String> {
        Binding(get: { index.flatMap { store.templates[$0][keyPath: path] } ?? "" }, set: { value in if let i = index { store.templates[i][keyPath: path] = value } })
    }

    private func colorBinding(_ path: WritableKeyPath<CardTemplate, String>) -> Binding<Color> {
        Binding(get: { Color(nsColor: NSColor(cardHex: index.map { store.templates[$0][keyPath: path] } ?? "703D94")) },
                set: { value in if let i = index { store.templates[i][keyPath: path] = NSColor(value).cardHex } })
    }

    private var renderKey: String {
        let data = (try? JSONEncoder().encode(index.map { store.templates[$0] })) ?? Data()
        return String(decoding: data, as: UTF8.self) + "|\(design)|\(previewName)"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("App Studio").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
                Text("Pick a keyboard command, a voice command and a design.").font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted)
                Spacer()
                Button { showVoiceList = true } label: { Label("Voice commands", systemImage: "list.bullet") }.buttonStyle(.kdBordered)
                Button("Done") { finish() }.buttonStyle(.kdProminent).tint(Butter.coral)
            }
            .padding(16)
            Divider()
            HStack(alignment: .top, spacing: 0) {
                list.frame(width: 230)
                Divider()
                ScrollView { form.padding(18) }.frame(maxWidth: .infinity)
                Divider()
                previewPane.frame(width: 320)
            }
        }
        .frame(width: 1100, height: 760)
        .background(Butter.butter)
        .environment(\.colorScheme, .light)
        .onDisappear { finish(close: false) }
        .task(id: renderKey) { await render() }
        .sheet(isPresented: $showVoiceList) { VoiceCommandListView() }
        .alert("Two apps answer the same words", isPresented: $showClashAlert) {
            Button("Show the list") { showVoiceList = true }
            Button("Close anyway", role: .cancel) { dismiss(); onClose?() }
        } message: { Text("Change one phrase of each pair so the right app runs. The list shows them in red.") }
    }

    private func finish(close: Bool = true) {
        renumbered = AppStudioNames.fixClashes()
        CardTemplateStore.ensureApps()
        CardTemplateStore.applyVoicePhrases()
        if close {
            if AppStudioVoice.clashes().isEmpty { dismiss(); onClose?() } else { showClashAlert = true }
        }
    }

    private func render() async {
        try? await Task.sleep(nanoseconds: 250_000_000)
        guard !Task.isCancelled else { return }
        let kind = CelebrationCard.Kind(id: selected)
        let from = CelebrationCard.senderFirstName()
        let name = previewName, chosen = design
        // Drawn off the main thread: five full-size cards took long enough to make typing in the form stutter.
        let main = await Task.detached(priority: .userInitiated) { CelebrationCard.pngData(kind: kind, name: name, sender: from, photo: nil, design: chosen) }.value
        guard !Task.isCancelled else { return }
        if let main { preview = NSImage(data: main) }
        let looks = await Task.detached(priority: .utility) { () -> [Int: Data] in
            var made: [Int: Data] = [:]
            for number in 1...CelebrationCard.designs.count {
                if let data = CelebrationCard.pngData(kind: kind, name: name, sender: from, photo: nil, design: number) { made[number] = data }
            }
            return made
        }.value
        guard !Task.isCancelled else { return }
        thumbs = looks.compactMapValues { NSImage(data: $0) }
    }

    // MARK: List

    private var list: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(store.templates) { card in
                        Button { selected = card.id } label: {
                            HStack(spacing: 10) {
                                Circle().fill(Color(nsColor: NSColor(cardHex: card.paperHex))).overlay(Circle().stroke(Color(nsColor: NSColor(cardHex: card.accentHex)), lineWidth: 2)).frame(width: 22, height: 22)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(card.name).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                                    Text("\\\(card.prefix)-Name").font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10).frame(height: 44)
                            .background(selected == card.id ? Butter.coral.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
            }
            Divider()
            HStack(spacing: 8) {
                Button { selected = store.add() } label: { Label("New app", systemImage: "plus") }.buttonStyle(.kdProminent).tint(Butter.coral)
                Button { if let copy = store.duplicate(selected) { selected = copy } } label: { Image(systemName: "plus.square.on.square") }.buttonStyle(.kdBordered).help("Duplicate this app")
            }
            .padding(10)
        }
    }

    // MARK: Form

    @ViewBuilder private var form: some View {
        if let i = index {
            let card = store.templates[i]
            VStack(alignment: .leading, spacing: 16) {
                section("Keyboard command", "keyboard") { keyboardSection(card) }
                section("Voice command", "mic") { voiceSection(card) }
                section("Where it works", "folder") { scopeSection(card, i) }
                section("Result design", "photo") { designSection(card, i) }
                HStack(spacing: 10) {
                    if card.builtIn {
                        Button { store.reset(card.id) } label: { Label("Reset to the original", systemImage: "arrow.counterclockwise") }.buttonStyle(.kdBordered)
                    } else {
                        Button(role: .destructive) {
                            let id = card.id
                            selected = "birthday"
                            store.delete(id)
                        } label: { Label("Delete this app", systemImage: "trash") }.buttonStyle(.kdBordered)
                    }
                    Spacer()
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, _ symbol: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: symbol).font(ZervaFonts.text(15, .bold)).foregroundStyle(Butter.cocoa)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Butter.honey, lineWidth: 1))
    }

    private func keyboardSection(_ card: CardTemplate) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\\\(card.prefix)-\(previewName.isEmpty ? "Name" : previewName)-\(design)")
                .font(.system(size: 22, weight: .semibold, design: .monospaced)).foregroundStyle(Butter.cocoa)
                .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(Butter.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.coral, lineWidth: 1.5))
            HStack(alignment: .top, spacing: 12) {
                field("App name", bind(\.name))
                if card.builtIn {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("App shortcut").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                        Text(card.prefix).font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted).frame(height: 34, alignment: .leading)
                    }
                    .frame(width: 120, alignment: .leading)
                } else {
                    field("App shortcut", wordBinding(card)).frame(width: 140)
                }
                field("Recipient name", $previewName).frame(width: 150)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Template").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                    Picker("", selection: $design) { ForEach(1...CelebrationCard.designs.count, id: \.self) { Text("\($0)").tag($0) } }
                        .labelsHidden().frame(width: 70, height: 34)
                }
            }
            wordWarning(card)
            Text("Pattern: \\\(card.prefix)-{Name}-{Template}-{Format}. Template (1 to 4) and format (png, jpg or pdf) are optional: the card is a PNG, design 1.")
                .font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
        }
    }

    /// The shortcut word: letters and digits only, and never one another app already has.
    private func wordBinding(_ card: CardTemplate) -> Binding<String> {
        Binding(get: { card.prefix }, set: { value in
            if let i = index { store.templates[i].prefix = value.lowercased().filter { $0.isLetter || $0.isNumber } }
        })
    }

    private func wordWarning(_ card: CardTemplate) -> some View {
        let owner = AppStudioNames.owner(of: card.prefix, excluding: card.id)
        return Group {
            if let owner {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color(red: 0.80, green: 0.20, blue: 0.15))
                    Text("\u{201C}\(card.prefix)\u{201D} is already used by \(owner).").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Color(red: 0.70, green: 0.15, blue: 0.12))
                    Button("Use \(AppStudioNames.uniquePrefix(card.prefix, excluding: card.id))") {
                        if let i = index { store.templates[i].prefix = AppStudioNames.uniquePrefix(card.prefix, excluding: card.id) }
                    }
                    .buttonStyle(.kdBordered)
                }
            } else if !renumbered.isEmpty {
                Text("Renumbered to keep every word unique: \(renumbered.joined(separator: ", ")).").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
            }
        }
    }

    private func voiceSection(_ card: CardTemplate) -> some View {
        let app = CardTemplateStore.appName(for: card)
        let phrase = (card.voice ?? "").isEmpty ? (BuilderPhrases.phrases(for: app).first ?? "make \(card.name.lowercased()) for") : card.voice ?? ""
        return VStack(alignment: .leading, spacing: 10) {
            Text("\u{201C}\(phrase.prefix(1).uppercased() + phrase.dropFirst()) \(previewName.isEmpty ? "Noah" : previewName), design three\u{201D}")
                .font(ZervaFonts.text(17)).foregroundStyle(Butter.cocoa)
                .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                .background(Butter.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.honey, lineWidth: 1))
            field("When you say", Binding(get: { phrase }, set: { value in if let i = index { store.templates[i].voice = value } }))
            let others = AppStudioVoice.otherApps(using: phrase, excluding: app)
            if !others.isEmpty {
                Label("Also used by \(others.joined(separator: ", ")). Change this phrase, or the other one in Voice commands.", systemImage: "exclamationmark.triangle.fill")
                    .font(ZervaFonts.text(12, .semibold)).foregroundStyle(Color(red: 0.70, green: 0.15, blue: 0.12))
            }
            Toggle("Fn + Space opens the quick panel and listens, in any app", isOn: $fnSpace).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.cocoa).tint(Butter.coral)
            HStack(spacing: 8) {
                Text("Then say").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
                chip("a name"); chip("design one to four (optional)")
            }
        }
    }

    private func scopeSection(_ card: CardTemplate, _ i: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("Works with").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                Picker("", selection: Binding(get: { card.scope ?? "" }, set: { store.templates[i].scope = $0.isEmpty ? nil : $0 })) {
                    Text("Any name").tag("")
                    ForEach(categories, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden().frame(width: 220)
                Spacer()
            }
            Text((card.scope ?? "").isEmpty
                 ? "Any name can be typed or spoken."
                 : "Only shortcuts from \u{201C}\(card.scope ?? "")\u{201D} are accepted. Any other name is turned down, and a picture on the shortcut is used on the card.")
                .font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func designSection(_ card: CardTemplate, _ i: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                ForEach(1...CelebrationCard.designs.count, id: \.self) { number in
                    Button { design = number } label: {
                        ZStack(alignment: .topLeading) {
                            if let image = thumbs[number] {
                                Image(nsImage: image).resizable().scaledToFit().frame(height: 118).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            } else {
                                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Butter.cream).frame(width: 94, height: 118)
                            }
                            Text("\(number)").font(ZervaFonts.text(12, .bold)).foregroundStyle(design == number ? Color(white: 0.1) : Butter.cocoa)
                                .frame(width: 22, height: 22).background(design == number ? Butter.coral : Butter.cream, in: Circle())
                                .overlay(Circle().stroke(Butter.honey, lineWidth: 1)).offset(x: -6, y: -6)
                        }
                        .padding(3)
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(design == number ? Butter.coral : Color.clear, lineWidth: 2.5))
                    }
                    .buttonStyle(.plain).help(CelebrationCard.designs[number - 1].name)
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 6)
            HStack(spacing: 0) {
                ForEach(Self.tabs, id: \.self) { name in
                    Button { tab = name } label: {
                        Text(name).font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(tab == name ? Color(white: 0.1) : Butter.cocoa)
                            .frame(maxWidth: .infinity, minHeight: 30)
                            .background(tab == name ? Butter.coral : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3).background(Butter.cream, in: Capsule()).overlay(Capsule().stroke(Butter.honey, lineWidth: 1))
            tabContent(card, i)
        }
    }

    @ViewBuilder private func tabContent(_ card: CardTemplate, _ i: Int) -> some View {
        switch tab {
        case "Message": messageTab(card, i)
        case "Font": fontTab(card, i)
        case "Colours": coloursTab(card, i)
        case "Add logo": logoTab(card, i)
        case "Watermark": watermarkTab(card, i)
        default: signOffTab(card, i)
        }
    }

    private func messageTab(_ card: CardTemplate, _ i: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            field("Top line", bind(\.eyebrow))
            HStack(spacing: 12) { field("Title, line 1", bind(\.line1)); field("Title, line 2 (optional)", bind(\.line2)) }
            VStack(alignment: .leading, spacing: 4) {
                Text("Message").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                TextEditor(text: bind(\.message)).font(ZervaFonts.text(14)).foregroundStyle(Butter.cocoa).scrollContentBackground(.hidden)
                    .padding(6).frame(height: 76).background(Butter.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.honey, lineWidth: 1))
            }
            HStack(spacing: 8) {
                Text("Picture on top").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                ForEach(CardTemplateStore.arts, id: \.0) { art in
                    Button { store.templates[i].art = art.0 } label: {
                        Text(art.1).font(ZervaFonts.text(12, .semibold)).foregroundStyle(card.art == art.0 ? Color(white: 0.1) : Butter.cocoa)
                            .padding(.horizontal, 10).frame(height: 28)
                            .background(card.art == art.0 ? Butter.coral : Butter.cream, in: Capsule()).overlay(Capsule().stroke(Butter.honey, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func fontTab(_ card: CardTemplate, _ i: Int) -> some View {
        HStack(spacing: 10) {
            ForEach(CelebrationCard.fonts, id: \.id) { family in
                let on = (card.font ?? "serif") == family.id
                Button { store.templates[i].font = family.id } label: {
                    Text(family.name).font(Font.custom(family.bold, size: 17)).foregroundStyle(on ? Color(white: 0.1) : Butter.cocoa)
                        .frame(width: 130, height: 42)
                        .background(on ? Butter.coral : Butter.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.honey, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    private func coloursTab(_ card: CardTemplate, _ i: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ForEach(Self.palettes, id: \.0) { palette in
                    Button { store.templates[i].accentHex = palette.1; store.templates[i].paperHex = palette.2 } label: {
                        Circle().fill(Color(nsColor: NSColor(cardHex: palette.2))).overlay(Circle().stroke(Color(nsColor: NSColor(cardHex: palette.1)), lineWidth: 3)).frame(width: 30, height: 30)
                    }
                    .buttonStyle(.plain).help(palette.0)
                }
                Divider().frame(height: 24)
                ColorPicker("Text and lines", selection: colorBinding(\.accentHex)).font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa)
                ColorPicker("Paper", selection: colorBinding(\.paperHex)).font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa)
            }
            Text("These colours are design 1. Designs 2, 3 and 4 have their own colours.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
        }
    }

    private func logoTab(_ card: CardTemplate, _ i: Int) -> some View {
        HStack(spacing: 12) {
            if let path = card.logoPath, !path.isEmpty, let image = NSImage(contentsOfFile: path) {
                Image(nsImage: image).resizable().scaledToFit().frame(width: 70, height: 50).padding(6)
                    .background(Butter.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.honey, lineWidth: 1))
                Button { store.templates[i].logoPath = nil } label: { Label("Remove", systemImage: "xmark") }.buttonStyle(.kdBordered)
            }
            Button { chooseLogo(i) } label: { Label((card.logoPath ?? "").isEmpty ? "Choose a logo" : "Change logo", systemImage: "photo.badge.plus") }.buttonStyle(.kdBordered)
            Text("It sits in the bottom right corner of the card.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
            Spacer()
        }
    }

    private func watermarkTab(_ card: CardTemplate, _ i: Int) -> some View {
        HStack(alignment: .bottom, spacing: 14) {
            field("Watermark text", bindOptional(\.watermark))
            VStack(alignment: .leading, spacing: 4) {
                Text("Opacity \(Int((card.watermarkOpacity ?? 0.2) * 100))%").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                Slider(value: Binding(get: { card.watermarkOpacity ?? 0.2 }, set: { store.templates[i].watermarkOpacity = $0 }), in: 0.05...0.5)
                    .tint(Butter.coral).frame(width: 190, height: 34)
            }
        }
    }

    private func signOffTab(_ card: CardTemplate, _ i: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            field("From", bindOptional(\.signOff))
            Text("Leave it empty to use your first name.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
        }
    }

    private func chooseLogo(_ i: Int) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let source = panel.url else { return }
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("KeyDoDev/CardLogos", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent(String(UUID().uuidString.prefix(6)) + "-" + source.lastPathComponent)
        do { try FileManager.default.copyItem(at: source, to: target); store.templates[i].logoPath = target.path } catch { store.templates[i].logoPath = source.path }
    }

    // MARK: Pieces

    private func chip(_ text: String) -> some View {
        Text(text).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa).padding(.horizontal, 10).frame(height: 26)
            .background(Butter.coral.opacity(0.14), in: Capsule())
    }

    private func field(_ title: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
            TextField("", text: text).textFieldStyle(.plain).font(ZervaFonts.text(14)).foregroundStyle(Butter.cocoa)
                .padding(.horizontal, 10).frame(height: 34)
                .background(Butter.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.honey, lineWidth: 1))
        }
    }

    private var previewPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Live result", systemImage: "eye").font(ZervaFonts.text(15, .bold)).foregroundStyle(Butter.cocoa)
            if let preview {
                Image(nsImage: preview).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
            } else {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Butter.cream).aspectRatio(0.8, contentMode: .fit)
            }
            Text("Design \(design) \u{00B7} \(CelebrationCard.designs[max(0, min(design, CelebrationCard.designs.count) - 1)].name)").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
            Spacer(minLength: 0)
        }
        .padding(16)
    }
}
