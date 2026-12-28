// EzMeCardStudio.swift
// Editable greeting cards. The HBD and HWA cards used to be fixed. Now every card (the two originals and four new ones) is a
// design you can change: the words, the colours and the picture on top. "New card" adds your own, and each card becomes a
// shortcut app you can call by typing, by voice ("hbd Liam") or from the Home page, for example  thanks-Sofia.
import SwiftUI
import AppKit

struct CardTemplate: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var prefix: String
    var eyebrow: String
    var line1: String
    var line2: String
    var message: String
    var accentHex: String
    var paperHex: String
    var art: String
    var builtIn: Bool = false
    // App Studio additions. All optional, so cards saved by earlier versions still load.
    var voice: String?
    var font: String?
    var logoPath: String?
    var watermark: String?
    var watermarkOpacity: Double?
    var signOff: String?
    var scope: String?
}

extension NSColor {
    /// "703D94" or "#703D94".
    convenience init(cardHex: String) {
        let clean = cardHex.trimmingCharacters(in: CharacterSet(charactersIn: "# ")).prefix(6)
        let value = UInt32(clean, radix: 16) ?? 0x703D94
        self.init(srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: 1)
    }

    var cardHex: String {
        let c = usingColorSpace(.sRGB) ?? self
        return String(format: "%02X%02X%02X", Int(round(c.redComponent * 255)), Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
    }
}

final class CardTemplateStore: ObservableObject {
    static let shared = CardTemplateStore()
    static let key = "keydoCardTemplatesJSON"
    static let arts = [("cake", "Cake"), ("trophy", "Trophy"), ("star", "Star"), ("heart", "Heart"), ("gift", "Gift"), ("none", "None")]

    @Published var templates: [CardTemplate] { didSet { Self.save(templates) } }

    init() { templates = Self.load() }

    static let defaults: [CardTemplate] = [
        CardTemplate(id: "birthday", name: "Birthday Card", prefix: "hbd", eyebrow: "TODAY IS ALL ABOUT YOU", line1: "Happy", line2: "Birthday",
                     message: "May your day be filled with little joys, big dreams, and all the magic you bring to the world.", accentHex: "703D94", paperHex: "F0E1F5", art: "cake", builtIn: true),
        CardTemplate(id: "anniversary", name: "Work Anniversary Card", prefix: "hwa", eyebrow: "THANK YOU FOR BEING PART OF THE TEAM", line1: "Happy Work", line2: "Anniversary",
                     message: "Thank you for your dedication, your ideas and your energy. Here is to many more years of great work together.", accentHex: "703D94", paperHex: "F0E1F5", art: "trophy", builtIn: true),
        CardTemplate(id: "thanks", name: "Thank You", prefix: "thanks", eyebrow: "WITH GRATITUDE", line1: "Thank", line2: "You",
                     message: "Thank you for your kindness and support. It meant more than words can say.", accentHex: "2A5E4F", paperHex: "E4F1E8", art: "heart", builtIn: true),
        CardTemplate(id: "congrats", name: "Congratulations", prefix: "congrats", eyebrow: "WELL DONE", line1: "Congratulations", line2: "",
                     message: "Your hard work has paid off. So proud of what you have achieved.", accentHex: "B5532A", paperHex: "FBE9D9", art: "star", builtIn: true),
        CardTemplate(id: "welcome", name: "Welcome", prefix: "welcome", eyebrow: "SO GLAD YOU ARE HERE", line1: "Welcome", line2: "Aboard",
                     message: "We are excited to have you with us. Wishing you a great start.", accentHex: "1F5F8B", paperHex: "E1EFF8", art: "gift", builtIn: true),
        CardTemplate(id: "getwell", name: "Get Well Soon", prefix: "getwell", eyebrow: "THINKING OF YOU", line1: "Get Well", line2: "Soon",
                     message: "Rest well and take your time. Sending you warm wishes for a quick recovery.", accentHex: "A23B5A", paperHex: "FBE4EA", art: "heart", builtIn: true),
    ]

    static func load() -> [CardTemplate] {
        var result: [CardTemplate] = []
        if let text = UserDefaults.standard.string(forKey: key), let data = try? JSONDecoder().decode([CardTemplate].self, from: Data(text.utf8)) { result = data }
        for template in defaults where !result.contains(where: { $0.id == template.id }) { result.append(template) }
        return result
    }

    static func save(_ templates: [CardTemplate]) {
        guard let data = try? JSONEncoder().encode(templates) else { return }
        UserDefaults.standard.set(String(decoding: data, as: UTF8.self), forKey: key)
    }

    /// The design a card app uses right now (read each time, so edits apply to the very next card).
    static func current(_ id: String) -> CardTemplate {
        load().first { $0.id == id } ?? defaults.first { $0.id == id } ?? defaults[0]
    }

    func reset(_ id: String) {
        guard let original = Self.defaults.first(where: { $0.id == id }), let index = templates.firstIndex(where: { $0.id == id }) else { return }
        templates[index] = original
    }

    @discardableResult func add() -> String {
        var number = 1
        while AppStudioNames.owner(of: "mycard\(number)", excluding: "") != nil { number += 1 }
        var card = Self.defaults[0]
        card.id = "c-" + String(UUID().uuidString.prefix(6)).lowercased()
        card.name = "My Card \(number)"
        card.prefix = "mycard\(number)"
        card.eyebrow = "JUST FOR YOU"
        card.line1 = "Hello"
        card.line2 = "Friend"
        card.message = "Write your own message here."
        card.art = "star"
        card.builtIn = false
        templates.append(card)
        return card.id
    }

    func duplicate(_ id: String) -> String? {
        guard var card = templates.first(where: { $0.id == id }) else { return nil }
        let base = card.prefix
        card.prefix = AppStudioNames.uniquePrefix(base, excluding: "")
        card.id = "c-" + String(UUID().uuidString.prefix(6)).lowercased()
        card.name = AppStudioNames.uniqueCardName(card.name + " copy")
        card.builtIn = false
        templates.append(card)
        return card.id
    }

    func delete(_ id: String) {
        guard let card = templates.first(where: { $0.id == id }), !card.builtIn else { return }
        if let name = UserDefaults.standard.string(forKey: "keydoCardAppName." + id) { AppDeletion.deleteBuilderApp(name) }
        templates.removeAll { $0.id == id }
    }

    /// Makes sure every card except the two originals (installed by the celebration apps) is an AppBuilder app with its own shortcut word.
    @discardableResult static func ensureApps() -> [String] {
        let defaults = UserDefaults.standard
        var installed = (try? JSONDecoder().decode([String].self, from: Data((defaults.string(forKey: "ezmeCustomBuilderAppsJSON") ?? "[]").utf8))) ?? []
        var any = false
        for template in load() where template.id != "birthday" && template.id != "anniversary" {
            let nameKey = "keydoCardAppName." + template.id
            let appName = defaults.string(forKey: nameKey) ?? AppStudioNames.uniqueAppName(template.name + " Card")
            defaults.set(appName, forKey: nameKey)
            if AppDeletion.isDeleted(appName) { continue }
            let word = template.prefix.lowercased().filter { $0.isLetter || $0.isNumber }
            guard !word.isEmpty else { continue }
            let details = "Made on this Mac with no AI key. Type \(word)-Name, or \(word)- and a media shortcut to use its picture. Change the words and colours in WishStudio, Card designs."
            let preset = AppBuilderPreset(name: appName, prefix: word, prompt: template.line1 + " " + template.line2 + " card.", variables: "Name", sourceCollections: "",
                                          outputCollections: "Cards", template: "Modern", details: details, format: "Image", engine: "card-t:" + template.id)
            if !installed.contains(where: { $0.caseInsensitiveCompare(appName) == .orderedSame }) { installed.append(appName) }
            CelebrationApps.write(preset)
            any = true
        }
        defaults.set(String(decoding: (try? JSONEncoder().encode(installed)) ?? Data("[]".utf8), as: UTF8.self), forKey: "ezmeCustomBuilderAppsJSON")
        return any ? ["Cards"] : []
    }
}

// MARK: Editor

struct CardStudioView: View {
    @ObservedObject private var store = CardTemplateStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var selected = "birthday"
    @State private var previewName = "Emma"
    @AppStorage(CardQuickPickSettings.skipKey) private var pasteRightAway = false
    @State private var previewImage: NSImage?

    /// What the preview depends on. The preview is drawn again only when this changes, and off the main thread.
    private struct PreviewKey: Equatable { var card: CardTemplate?; var name: String; var selected: String }
    private var previewKey: PreviewKey { PreviewKey(card: index.map { store.templates[$0] }, name: previewName, selected: selected) }

    private static let palettes: [(String, String, String)] = [("Lavender", "703D94", "F0E1F5"), ("Forest", "2A5E4F", "E4F1E8"), ("Coral", "B5532A", "FBE9D9"), ("Ocean", "1F5F8B", "E1EFF8"), ("Rose", "A23B5A", "FBE4EA"), ("Gold", "7A5A12", "FBF1D4"), ("Night", "F2E9FF", "2B2250")]

    private var index: Int? { store.templates.firstIndex { $0.id == selected } }

    private func bind(_ path: WritableKeyPath<CardTemplate, String>) -> Binding<String> {
        Binding(get: { index.map { store.templates[$0][keyPath: path] } ?? "" }, set: { value in if let i = index { store.templates[i][keyPath: path] = value } })
    }

    private func colorBinding(_ path: WritableKeyPath<CardTemplate, String>) -> Binding<Color> {
        Binding(get: { Color(nsColor: NSColor(cardHex: index.map { store.templates[$0][keyPath: path] } ?? "703D94")) },
                set: { value in if let i = index { store.templates[i][keyPath: path] = NSColor(value).cardHex } })
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Card designs").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
                Text("Change the words and colours of any card, or make your own.").font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted)
                Spacer()
                Toggle(isOn: Binding(get: { !pasteRightAway }, set: { pasteRightAway = !$0 })) {
                    Text("Show the card picker when I type a card").font(ZervaFonts.text(12.5, .medium)).foregroundStyle(Butter.cocoa)
                }
                .toggleStyle(.switch).controlSize(.small)
                .help("On: typing hbd-Name in any app opens a small panel to change the look, font, picture and message before it pastes. Off: the card pastes right away.")
                Button("Done") { CardTemplateStore.ensureApps(); dismiss() }.buttonStyle(.kdProminent).tint(Butter.coral)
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
        .frame(width: 1060, height: 700)
        .background(Butter.butter)
        .environment(\.colorScheme, .light)
        .onDisappear { CardTemplateStore.ensureApps() }
    }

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
                                    Text("\(card.prefix)-Name").font(ZervaFonts.text(11)).foregroundStyle(Butter.inkMuted).lineLimit(1)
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
                Button { selected = store.add() } label: { Label("New card", systemImage: "plus") }.buttonStyle(.kdProminent).tint(Butter.coral)
                Button { if let copy = store.duplicate(selected) { selected = copy } } label: { Image(systemName: "plus.square.on.square") }.buttonStyle(.kdBordered).help("Duplicate this card")
            }
            .padding(10)
        }
    }

    @ViewBuilder private var form: some View {
        if let i = index {
            let card = store.templates[i]
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    field("Card name", bind(\.name))
                    if card.builtIn {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Shortcut word").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                            Text(card.prefix).font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted).frame(height: 28)
                        }
                        .frame(width: 130, alignment: .leading)
                    } else {
                        field("Shortcut word", bind(\.prefix)).frame(width: 150)
                    }
                }
                field("Top line", bind(\.eyebrow))
                HStack {
                    field("Title, line 1", bind(\.line1))
                    field("Title, line 2 (optional)", bind(\.line2))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Message").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                    TextEditor(text: bind(\.message)).font(ZervaFonts.text(14)).foregroundStyle(Butter.cocoa).scrollContentBackground(.hidden)
                        .padding(6).frame(height: 84).background(Butter.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.honey, lineWidth: 1))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Picture on top (a photo shortcut replaces it)").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                    HStack(spacing: 8) {
                        ForEach(CardTemplateStore.arts, id: \.0) { art in
                            Button { store.templates[i].art = art.0 } label: {
                                Text(art.1).font(ZervaFonts.text(12.5, .semibold))
                                    .foregroundStyle(card.art == art.0 ? Color(white: 0.1) : Butter.cocoa)
                                    .padding(.horizontal, 12).frame(height: 30)
                                    .background(card.art == art.0 ? Butter.coral : Butter.cream, in: Capsule())
                                    .overlay(Capsule().stroke(Butter.honey, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Colours").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                    HStack(spacing: 10) {
                        ForEach(Self.palettes, id: \.0) { palette in
                            Button { store.templates[i].accentHex = palette.1; store.templates[i].paperHex = palette.2 } label: {
                                Circle().fill(Color(nsColor: NSColor(cardHex: palette.2)))
                                    .overlay(Circle().stroke(Color(nsColor: NSColor(cardHex: palette.1)), lineWidth: 3))
                                    .frame(width: 30, height: 30)
                            }
                            .buttonStyle(.plain).help(palette.0)
                        }
                        Divider().frame(height: 24)
                        ColorPicker("Text and lines", selection: colorBinding(\.accentHex)).font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa)
                        ColorPicker("Paper", selection: colorBinding(\.paperHex)).font(ZervaFonts.text(12)).foregroundStyle(Butter.cocoa)
                    }
                }
                HStack(spacing: 10) {
                    if card.builtIn {
                        Button { store.reset(card.id) } label: { Label("Reset to the original", systemImage: "arrow.counterclockwise") }.buttonStyle(.kdBordered)
                    } else {
                        Button(role: .destructive) {
                            let id = card.id
                            selected = "birthday"
                            store.delete(id)
                        } label: { Label("Delete this card", systemImage: "trash") }.buttonStyle(.kdBordered)
                    }
                    Spacer()
                }
                Text("Use it: type \(card.prefix)-Name in the shortcut popup, say \u{201C}\(card.prefix) Name\u{201D}, or use it from the Home page. Edits apply to the next card you make.")
                    .font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
            }
        }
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
        VStack(spacing: 12) {
            if let image = previewImage {
                Image(nsImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
            } else {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Butter.cream).aspectRatio(1080.0 / 1350.0, contentMode: .fit)
                    .overlay(ProgressView().controlSize(.small))
            }
            HStack(spacing: 8) {
                Text("Preview name").font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa)
                TextField("", text: $previewName).textFieldStyle(.plain).font(ZervaFonts.text(13)).foregroundStyle(Butter.cocoa)
                    .padding(.horizontal, 8).frame(height: 28)
                    .background(Butter.cream, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Butter.honey, lineWidth: 1))
            }
        }
        .padding(16)
        .task(id: previewKey) {
            // The card used to be drawn inside the view on every redraw, so each letter typed in the form redrew it.
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard !Task.isCancelled else { return }
            let kind = CelebrationCard.Kind(id: selected), name = previewName, from = CelebrationCard.senderFirstName()
            let data = await Task.detached(priority: .userInitiated) { CelebrationCard.pngData(kind: kind, name: name, sender: from, photo: nil) }.value
            guard !Task.isCancelled else { return }
            if let data, let image = NSImage(data: data) { previewImage = image }
        }
    }
}
