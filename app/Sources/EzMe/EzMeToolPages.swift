// EzMeToolPages.swift
// The first screen of the tools that make things. One job on the left, the result on the right, and nothing said twice:
// the name of the tool is already in the line above the page.
import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - AppBuilder

/// One app a person made or added, in the list on AppBuilder's first page.
@MainActor struct KDAppTile: View {
    var title: String
    var line: String
    var word: String
    var symbol: String
    var picture: String
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Group {
                    if !picture.isEmpty, let image = EzMeImageCache.load(contentsOfFile: picture) {
                        Image(nsImage: image).resizable().scaledToFill().frame(width: 46, height: 46).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else { KDToolIcon(symbol: symbol, job: "Create", size: 46) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(ZervaFonts.text(14.5, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                    Text(line).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                    Text(word).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.burnt).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(11).frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(hovering ? Butter.cocoa.opacity(0.45) : Color.clear, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }.help(line)
    }
}

// MARK: - Image Studio

/// A look that can be added to a picture with one press.
enum KDPictureLook: String, CaseIterable, Identifiable {
    case photo = "Photo", drawing = "Pencil", paint = "Watercolour", three = "3D", poster = "Flat poster", film = "Film still"
    var id: String { rawValue }
    var words: String {
        switch self {
        case .photo: return "Natural photograph, soft daylight, shallow depth of field."
        case .drawing: return "Fine pencil drawing on white paper, light shading."
        case .paint: return "Loose watercolour on textured paper, soft edges."
        case .three: return "Clean 3D render, rounded shapes, soft studio light."
        case .poster: return "Flat graphic poster, three or four bold colours, simple shapes."
        case .film: return "Wide cinematic frame, dramatic light, rich colour."
        }
    }
}

enum KDPictureShape: String, CaseIterable, Identifiable {
    case square = "Square", tall = "Tall", wide = "Wide"
    var id: String { rawValue }
    var ratio: String { self == .square ? "1:1" : self == .tall ? "9:16" : "16:9" }
}

/// Opens an AI site in the browser with the words already filled in, for people without an API key.
@MainActor enum KDAskSite {
    static func draw(_ words: String) {
        var parts = URLComponents(string: "https://chatgpt.com/")
        parts?.queryItems = [URLQueryItem(name: "q", value: "Create an image: " + words)]
        // The words are also on the clipboard, in case the site does not take them from the address.
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(words, forType: .string)
        if let url = parts?.url { NSWorkspace.shared.open(url) }
    }
}

/// The page around Image Studio: words on the left, the picture on the right.
@MainActor struct KDPicturePage: View {
    @Binding var words: String
    @Binding var editing: Bool
    @Binding var key: String
    @Binding var model: String
    @Binding var references: [String]
    @Binding var look: KDPictureLook?
    @Binding var shape: KDPictureShape
    @Binding var word: String
    @Binding var name: String
    var picture: String?
    var busy: Bool
    var polishing: Bool
    var message: String
    var addPictures: () -> Void
    var polish: () -> Void
    var make: () -> Void
    var keep: () -> Void
    @State private var spokenBefore = ""
    @State private var showKey = false
    @State private var kept = false
    @FocusState private var typing: Bool

    private var empty: Bool { words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var fullWords: String { words.trimmingCharacters(in: .whitespacesAndNewlines) + (look.map { " " + $0.words } ?? "") }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            controls.frame(width: 360)
            result
        }
        .frame(maxWidth: 1180, minHeight: 540, alignment: .topLeading)
        .frame(maxWidth: .infinity)
        .onChange(of: picture) { _, _ in kept = false }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 6) {
                KDChoice(title: "New picture", active: !editing, wide: true) { editing = false }
                KDChoice(title: "Change a picture", active: editing, wide: true) { editing = true }
            }
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $words).scrollContentBackground(.hidden).font(ZervaFonts.text(15)).foregroundStyle(Butter.cocoa).focused($typing).frame(height: 116)
                    if words.isEmpty {
                        Text(editing ? "What should change? For example: make the sky orange" : "What should it show? For example: a brass lamp on a blue windowsill at dusk")
                            .font(ZervaFonts.text(15)).foregroundStyle(Butter.inkMuted).padding(.leading, 5).padding(.trailing, 8).allowsHitTesting(false)
                    }
                }
                .kdTextBox()
                HStack(spacing: 8) {
                    VoiceDictationButton(onTranscript: { spoken in words = join(spoken) }, onPartial: { spoken in words = join(spoken) }, onStart: { spokenBefore = words })
                    if !key.isEmpty {
                        Button(polishing ? "Improving" : "Improve my words", action: polish).buttonStyle(.kdBordered).disabled(polishing || empty)
                    }
                    Spacer(minLength: 0)
                }
            }
            titled("Look") {
                KDFlow(spacing: 6) { ForEach(KDPictureLook.allCases) { item in KDChoice(title: item.rawValue, active: look == item) { look = look == item ? nil : item } } }
            }
            titled("Shape") {
                HStack(spacing: 6) { ForEach(KDPictureShape.allCases) { item in KDChoice(title: item.rawValue, active: shape == item, wide: true) { shape = item } } }
            }
            titled(editing ? "Picture to change" : "Pictures to follow (optional)") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(references, id: \.self) { path in
                            if let image = EzMeImageCache.load(contentsOfFile: path) {
                                Image(nsImage: image).resizable().scaledToFill().frame(width: 58, height: 58).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(alignment: .topTrailing) {
                                        Button { references.removeAll { $0 == path } } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 16)).foregroundStyle(Color.white, Color.black.opacity(0.7)) }
                                            .buttonStyle(.kdPress).padding(3).accessibilityLabel("Remove this picture")
                                    }
                            }
                        }
                        if references.count < 10 {
                            Button(action: addPictures) {
                                Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).foregroundStyle(Butter.cocoa).frame(width: 58, height: 58)
                                    .background(Butter.tile, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).contentShape(Rectangle())
                            }
                            .buttonStyle(.kdPress).help("Add pictures from this Mac").accessibilityLabel("Add pictures")
                        }
                    }
                }
            }
            if key.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Button { KDAskSite.draw(fullWords) } label: { Text("Draw it in ChatGPT").frame(maxWidth: .infinity) }
                        .buttonStyle(.kdProminent).controlSize(.large).disabled(empty)
                    Text("Opens ChatGPT with your words filled in. To draw here instead, add an OpenAI key.").font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Button { typing = false; make() } label: { Text(busy ? "Drawing" : (editing ? "Change the picture" : "Draw it")).frame(maxWidth: .infinity) }
                    .buttonStyle(.kdProminent).controlSize(.large).disabled(busy || empty || (editing && references.isEmpty)).keyboardShortcut(.return, modifiers: .command)
            }
            DisclosureGroup(isExpanded: $showKey) {
                VStack(alignment: .leading, spacing: 8) {
                    SecureField("OpenAI key", text: $key).textFieldStyle(.kdField)
                    Picker("Model", selection: $model) { Text("GPT Image 2").tag("gpt-image-2"); Text("GPT Image 2.5 Flare").tag("gpt-image-2.5-flare") }
                    Text("The key stays in this Mac\u{2019}s Keychain. Your words and pictures go to OpenAI, which charges your account.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 8)
            } label: { Text("Key and model").font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.inkMuted) }
        }
        .padding(18)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var result: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Butter.surface)
                if let picture, let image = EzMeImageCache.load(contentsOfFile: picture) {
                    Image(nsImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).padding(16)
                        .onDrag { NSItemProvider(contentsOf: URL(fileURLWithPath: picture)) ?? NSItemProvider() }
                } else if !busy {
                    VStack(spacing: 12) {
                        KDToolIcon(symbol: "photo", job: "Create", size: 64)
                        Text("Your picture appears here").font(ZervaFonts.text(16, .semibold)).foregroundStyle(Butter.cocoa)
                    }
                }
                if busy {
                    VStack(spacing: 12) { ProgressView().controlSize(.large); Text("This can take a minute").font(ZervaFonts.text(14, .medium)).foregroundStyle(Butter.cocoa) }
                        .padding(26).background(Butter.cream, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 430)
            if let picture {
                HStack(spacing: 8) {
                    TextField("Word", text: $word).textFieldStyle(.kdField).frame(width: 130)
                    TextField("Name", text: $name).textFieldStyle(.kdField)
                    Button(kept ? "Kept" : "Keep as shortcut") { keep(); kept = true }.buttonStyle(.kdProminent).disabled(kept || word.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button("Copy") { copy(picture) }.buttonStyle(.kdBordered)
                    Button("Save") { save(picture) }.buttonStyle(.kdBordered)
                }
            }
            if !message.isEmpty { Text(message).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(Butter.cocoa).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .frame(maxWidth: .infinity)
    }

    private func titled<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(Butter.cocoa)
            content()
        }
    }
    private func join(_ spoken: String) -> String { spokenBefore.isEmpty ? spoken : spokenBefore + " " + spoken }

    private func copy(_ path: String) {
        guard let image = NSImage(contentsOfFile: path) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
    }
    private func save(_ path: String) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = (name.isEmpty ? "Picture" : name) + ".png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.copyItem(at: URL(fileURLWithPath: path), to: url)
    }
}

// MARK: - Mac apps

/// App icons are read from disk once, away from the screen, so a long list opens at once.
@MainActor final class KDAppIcons: ObservableObject {
    static let shared = KDAppIcons()
    private var icons: [String: NSImage] = [:]
    private var asked = Set<String>()

    func icon(_ path: String) -> NSImage? {
        if let ready = icons[path] { return ready }
        guard asked.insert(path).inserted else { return nil }
        Task { @MainActor in
            let image = await Task.detached(priority: .userInitiated) { () -> NSImage in
                let full = NSWorkspace.shared.icon(forFile: path)
                full.size = NSSize(width: 64, height: 64)
                return full
            }.value
            icons[path] = image
            objectWillChange.send()
        }
        return nil
    }
}

@MainActor struct KDMacAppsView: View {
    @ObservedObject var catalog: DesktopAppCatalog
    var open: (DesktopApp) -> Void
    var refresh: () -> Void
    @ObservedObject private var icons = KDAppIcons.shared
    @State private var words = ""

    private var shown: [DesktopApp] {
        let q = words.trimmingCharacters(in: .whitespaces)
        return catalog.apps.filter { q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        let apps = shown
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                KDSearchField(prompt: "Find an app", text: $words).frame(maxWidth: 360)
                Text("\(apps.count) apps").font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted)
                Spacer(minLength: 8)
                Button(catalog.isScanning ? "Looking" : "Look again", action: refresh).disabled(catalog.isScanning)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 8)], spacing: 8) {
                ForEach(apps) { app in KDMacAppTile(app: app, icon: icons.icon(app.path)) { open(app) } }
            }
            if apps.isEmpty && !catalog.isScanning { Text("No app matches that.").font(ZervaFonts.text(15)).foregroundStyle(Butter.cocoa) }
        }
        .frame(maxWidth: 1120, alignment: .leading).frame(maxWidth: .infinity)
    }
}

@MainActor private struct KDMacAppTile: View {
    var app: DesktopApp
    var icon: NSImage?
    var action: () -> Void
    @State private var hovering = false

    private var word: String {
        let stem = app.name.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return "\\" + String((stem.isEmpty ? "app" : stem).prefix(15)) + ".app"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Group {
                    if let icon { Image(nsImage: icon).resizable().interpolation(.high).scaledToFit() }
                    else { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Butter.tile).padding(3) }
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                    Text(word).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(9).frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(hovering ? Butter.cocoa.opacity(0.45) : Color.clear, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }.help("Open " + app.name)
    }
}

// MARK: - Names and icons of the ready-made apps

enum KDAppName {
    /// "Birthday Card (HBD)" -> "Birthday Card".
    static func short(_ name: String) -> String {
        guard let cut = name.range(of: " (", options: .backwards), name.hasSuffix(")") else { return name }
        return String(name[..<cut.lowerBound])
    }
    /// The description without the name at the start of it.
    static func line(_ text: String, of name: String) -> String {
        var line = text
        for lead in [name + " \u{00B7} ", short(name) + " \u{00B7} "] where line.hasPrefix(lead) { line = String(line.dropFirst(lead.count)) }
        return line.isEmpty ? "Fills in a form and keeps the result" : line
    }
    /// An icon that says what the app makes. Names it does not know get the plain one, never a random picture.
    static func symbol(_ name: String) -> String {
        let value = name.lowercased()
        let known: [(String, String)] = [
            ("birthday", "birthday.cake"), ("hbd", "birthday.cake"), ("anniversary", "heart"), ("wedding", "heart"), ("congrat", "party.popper"), ("thank", "hand.thumbsup"), ("diwali", "flame"), ("holi", "paintpalette"),
            ("christmas", "snowflake"), ("eid", "moon.stars"), ("new year", "sparkles"), ("get well", "cross.case"), ("invite", "envelope.open"), ("invoice", "doc.text"), ("bill", "doc.text"), ("receipt", "scroll"),
            ("quot", "doc.richtext"), ("proposal", "doc.richtext"), ("offer", "signature"), ("letter", "envelope"), ("agreement", "signature"), ("reply", "arrowshape.turn.up.left"), ("meeting", "person.2"),
            ("follow", "arrow.turn.up.right"), ("travel", "airplane"), ("trip", "airplane"), ("photo", "photo"), ("image", "photo"), ("video", "film"), ("recipe", "fork.knife"), ("report", "chart.bar"), ("post", "text.bubble"),
            ("vcard", "person.crop.rectangle"), ("contact", "person.crop.rectangle"), ("resume", "person.text.rectangle"), ("product", "shippingbox"), ("order", "shippingbox"), ("appointment", "calendar"), ("card", "gift"), ("greeting", "gift"), ("wish", "gift"),
        ]
        return known.first { value.contains($0.0) }?.1 ?? "square.grid.2x2"
    }
}

// MARK: - AppBuilder's first page, sorted by job

/// Sorts the apps into a few short lists. Greeting cards have a page of their own, so they are left out unless somebody searches.
struct KDAppShelf: Identifiable {
    var id: String { title }
    let title: String
    let apps: [String]

    static func sort(_ apps: [String], mine: Set<String>, everything: Bool) -> [KDAppShelf] {
        let cards = Set((WishOccasions.all.map { $0.presetName } + celebrationPresets.map { $0.name }).map { $0.lowercased() })
        // The apps KeyDo starts with are marked as the person's own, so that they can be changed and deleted.
        let starters: Set<String> = ["rewrite", "social caption", "product launch creative", "event invite", "meeting follow-up", "customer reply", "payment reminder", "job offer letter", "jain festival greeting", "travel itinerary", "hbd", "wish", "bill"]
        let own = Set(mine.map { $0.lowercased() }).subtracting(starters)
        let jobs: [(String, [String])] = [
            ("Money", ["invoice", "bill", "quot", "receipt", "purchase", "payment", "price"]),
            ("Letters and papers", ["letter", "agreement", "proposal", "report", "offer", "contract"]),
            ("Messages and posts", ["reply", "follow", "caption", "launch", "invite", "rewrite", "greeting", "wish", "hbd"]),
        ]
        var lists: [String: [String]] = [:]
        for app in apps {
            let name = app.lowercased()
            if !everything, cards.contains(name) { continue }
            let title = own.contains(name) ? "Made by you" : jobs.first { $0.1.contains { name.contains($0) } }?.0 ?? "Everything else"
            lists[title, default: []].append(app)
        }
        return (["Made by you"] + jobs.map { $0.0 } + ["Everything else"]).compactMap { title in lists[title].map { KDAppShelf(title: title, apps: $0) } }
    }
}

struct KDAppShelfView<Tile: View>: View {
    var title: String
    var apps: [String]
    @ViewBuilder var tile: (String) -> Tile

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(ZervaFonts.text(18, .bold)).tracking(-0.4).foregroundStyle(Butter.cocoa).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 262), spacing: 10)], spacing: 10) { ForEach(apps, id: \.self) { app in tile(app) } }
        }
        .padding(.top, 6)
    }
}
