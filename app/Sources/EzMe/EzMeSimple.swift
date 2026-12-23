// EzMeSimple.swift
// The simple KeyDo: one calm window with Home, Shortcuts and Everything. It opens first.
// Nothing is removed: every tool is one click away under Everything, and the Home tab of the full window comes back here.
// Turn it off from the small arrow menu at the top right of the full window ("Simple home").
import SwiftUI
import AppKit

enum KeyDoSimple {
    static let key = "keydoSimpleLook"
    static let shortcuts = "keydo.shortcuts", everything = "keydo.everything"
    static var isOn: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
    /// The pages the simple window draws itself. Any other page opens in the full window.
    static func owns(_ section: String) -> Bool { section == "Dashboard" || section == shortcuts || section == everything }
    /// The test app can open on another page, for pictures.
    static var firstSection: String { keydoIslandDemo ? (ProcessInfo.processInfo.environment["KEYDO_SECTION"] ?? "Dashboard") : "Dashboard" }

    /// The shortcuts a person made: words they type. Apps on this Mac are found by the \ key too, but they would bury this list.
    static func own(_ clips: [Clip]) -> [Clip] { clips.filter { $0.appBundleIdentifier == nil && $0.appPath == nil && $0.isMathResult != true } }
    static func find(_ words: String, in clips: [Clip]) -> [Clip] {
        let q = words.trimmingCharacters(in: CharacterSet(charactersIn: "\\/ ")).lowercased()
        return q.isEmpty ? clips : clips.filter { $0.key.lowercased().contains(q) || $0.name.lowercased().contains(q) || $0.text.lowercased().contains(q) }
    }
    /// True when the person has their own shortcut with exactly this name. Their own words win over a tool with the same name.
    static func exact(_ raw: String, in clips: [Clip]) -> Bool {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines).drop(while: { $0 == "\\" || $0 == "/" }).lowercased()
        return !name.isEmpty && clips.contains { $0.key.lowercased() == "/" + name && !$0.text.isEmpty && $0.appBundleIdentifier == nil && $0.appPath == nil && $0.webURL == nil }
    }
    static func preview(_ clip: Clip) -> String {
        let line = clip.text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        if !line.isEmpty { return line }
        return clip.files.isEmpty ? clip.name : clip.files.count == 1 ? "1 file" : "\(clip.files.count) files"
    }
    static var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let part = hour < 5 ? "Good night" : hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening"
        let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? part : "\(part), \(first)"
    }
}

struct KeyDoSimpleView: View {
    @ObservedObject var db: DB
    @Binding var section: String
    var ready: Bool
    var used: Int
    var plan: String
    var icon: (String) -> String
    var turnOn: () -> Void
    var edit: (Clip) -> Void
    var remove: (Clip) -> Void
    var add: (Clip) -> Void
    var say: (String) -> Void
    @State private var search = ""

    var body: some View {
        HStack(spacing: 0) {
            rail
            ScrollView {
                VStack(alignment: .leading, spacing: 30) { page }
                    .frame(maxWidth: 780, alignment: .leading)
                    .padding(.horizontal, 44).padding(.top, 40).padding(.bottom, 60)
                    .frame(maxWidth: .infinity)
            }
            .id(section)
            .background(Butter.cream)
        }
        .foregroundStyle(Butter.cocoa)
    }

    @ViewBuilder private var page: some View {
        switch section {
        case KeyDoSimple.shortcuts: shortcutsPage
        case KeyDoSimple.everything: KeyDoEverything(icon: icon) { section = $0 }
        default: homePage
        }
    }

    // MARK: the side

    private var rail: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                if let image = keyDoIconImage() { Image(nsImage: image).resizable().scaledToFit().frame(width: 32, height: 32) }
                Text("KeyDo").font(ZervaFonts.display(21)).tracking(-0.6)
            }
            .padding(.horizontal, 10).padding(.top, 20).padding(.bottom, 20)
            railButton("Dashboard", "Home", "house")
            railButton(KeyDoSimple.shortcuts, "Shortcuts", "text.quote")
            railButton(KeyDoSimple.everything, "Everything", "square.grid.2x2")
            Spacer(minLength: 0)
            Text(plan).font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).padding(.horizontal, 12).padding(.bottom, 6)
            railButton("Settings", "Settings", "gearshape")
        }
        .padding(.horizontal, 14).padding(.bottom, 16)
        .frame(width: 212)
        .background(Butter.butter)
    }
    private func railButton(_ id: String, _ title: String, _ symbol: String) -> some View {
        Button { section = id } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 15, weight: .medium)).frame(width: 20)
                Text(title).font(ZervaFonts.text(15, .semibold))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(height: 42)
            .background(section == id ? Butter.surface : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).accessibilityAddTraits(section == id ? .isSelected : [])
    }

    // MARK: home

    private var mine: [Clip] { KeyDoSimple.own(db.availableClips) }

    @ViewBuilder private var homePage: some View {
        Text(KeyDoSimple.greeting).font(ZervaFonts.display(38)).tracking(-1.2)
        if !ready { switchCard }
        IslandLesson(example: mine.first(where: { $0.key == "/thanks" })?.key ?? mine.first?.key ?? "/today")
        SentenceAdder(existing: Set(db.clips.map { $0.key.lowercased() }), save: add)
        let list = mine
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your shortcuts").font(ZervaFonts.text(20, .bold)).tracking(-0.4)
                Spacer()
                if list.count > 5 {
                    Button("See all \(list.count)") { section = KeyDoSimple.shortcuts }.buttonStyle(.plain)
                        .font(ZervaFonts.text(15, .semibold)).foregroundStyle(Butter.burnt)
                }
            }
            rows(Array(list.prefix(5)))
            if list.isEmpty { Text("Nothing here yet. Finish the sentence above and your first one appears.").font(ZervaFonts.text(15)).foregroundStyle(Butter.inkMuted).padding(.vertical, 12) }
        }
    }

    /// Shown only while macOS has not let KeyDo see the \ key.
    private var switchCard: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("One switch left").font(ZervaFonts.text(18, .bold))
                Text("macOS has to let KeyDo see the \\ key. It takes a few seconds.").font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted)
            }
            Spacer(minLength: 0)
            Button("Turn it on", action: turnOn).buttonStyle(SimpleMain())
        }
        .padding(.leading, 24).padding(.trailing, 10).frame(minHeight: 76)
        .background(Butter.blush.opacity(0.55), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    // MARK: all shortcuts

    @ViewBuilder private var shortcutsPage: some View {
        let all = mine; let list = KeyDoSimple.find(search, in: all)
        VStack(alignment: .leading, spacing: 6) {
            Text("Shortcuts").font(ZervaFonts.display(38)).tracking(-1.2)
            Text(used > 0 ? "\(all.count) of them, used \(used) \(used == 1 ? "time" : "times")." : "\(all.count) of them, ready in every app.").font(ZervaFonts.text(16)).foregroundStyle(Butter.inkMuted)
        }
        SentenceAdder(existing: Set(db.clips.map { $0.key.lowercased() }), save: add)
        VStack(alignment: .leading, spacing: 8) {
            SimpleSearch(text: $search, hint: "Find a shortcut")
            rows(list)
            if list.isEmpty { Text("No shortcut has “\(search)” in it.").font(ZervaFonts.text(15)).foregroundStyle(Butter.inkMuted).padding(.vertical, 12) }
        }
    }

    private func rows(_ list: [Clip]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(list) { clip in
                ShortcutLine(clip: clip, first: clip.id == list.first?.id, edit: { edit(clip) }, remove: { remove(clip) }, copy: {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(clip.text, forType: .string); say("Copied")
                })
            }
        }
    }
}

// MARK: - The black card: what the \ key does, and a place to try it

struct IslandLesson: View {
    var example: String
    @State private var tried = ""
    var body: some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 11) {
                Text("One key, in every app").font(ZervaFonts.text(25, .bold)).tracking(-0.6).fixedSize().padding(.bottom, 4)
                line("\\", "a name, and it writes")
                line("hold \\", "talk, and it types")
                line("\\ 12*4", "does the sum")
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            ZStack(alignment: .bottomLeading) {
                TextEditor(text: $tried).font(ZervaFonts.text(16)).scrollContentBackground(.hidden).scrollIndicators(.never)
                    .padding(.horizontal, 12).padding(.top, 13).padding(.bottom, 34)
                    .accessibilityLabel("Try KeyDo here")
                Text("Type \(displayTrigger(example)), then Return").font(ZervaFonts.text(13)).foregroundStyle(Color(red: 0.29, green: 0.37, blue: 0.345))
                    .padding(.leading, 17).padding(.bottom, 12).allowsHitTesting(false)
            }
            .foregroundStyle(Color(red: 0.106, green: 0.227, blue: 0.208))
            .frame(minWidth: 200, maxWidth: 340).frame(height: 140)
            .background(Color(red: 1, green: 0.98, blue: 0.945), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .environment(\.colorScheme, .light)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 28).padding(.vertical, 26)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }
    private func line(_ keys: String, _ does: String) -> some View {
        HStack(spacing: 12) {
            Text(keys).font(ZervaFonts.text(14, .semibold)).padding(.horizontal, 11).frame(minWidth: 34, minHeight: 30)
                .background(Color(white: 0.17), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            Text(does).font(ZervaFonts.text(15)).foregroundStyle(.white.opacity(0.88)).fixedSize()
        }
    }
}

// MARK: - "When I type \addr write 221 Harbour Street"

/// Making a shortcut is finishing one sentence. The word can be left empty: KeyDo names it from the text.
struct SentenceAdder: View {
    var existing: Set<String>
    var save: (Clip) -> Void
    @State private var word = ""
    @State private var text = ""
    @FocusState private var at: Field?
    private enum Field { case word, text }

    private var suggested: String { String(EzMeWords.suggestedTrigger(for: String(text.prefix(80)), existing: existing).dropFirst()) }
    private var typed: String { word.trimmingCharacters(in: CharacterSet(charactersIn: "\\/ ")).replacingOccurrences(of: " ", with: "").lowercased() }
    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var name: String { typed.isEmpty ? (empty ? "" : suggested) : typed }
    private var taken: Bool { !typed.isEmpty && existing.contains("/" + typed) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                Text("When I type").foregroundStyle(Butter.inkMuted).fixedSize()
                HStack(spacing: 0) {
                    Text("\\").foregroundStyle(Butter.burnt)
                    TextField("", text: $word, prompt: Text(empty ? "addr" : suggested).foregroundColor(Butter.inkMuted.opacity(0.75)))
                        .textFieldStyle(.plain).foregroundStyle(Butter.burnt).frame(width: 96).focused($at, equals: .word).onSubmit { at = .text }
                        .accessibilityLabel("The short word")
                }
                .font(ZervaFonts.text(18, .bold))
                Text("write").foregroundStyle(Butter.inkMuted).fixedSize()
                TextField("", text: $text, prompt: Text("anything you type often").foregroundColor(Butter.inkMuted.opacity(0.75)))
                    .textFieldStyle(.plain).focused($at, equals: .text).onSubmit(keep).accessibilityLabel("What it writes")
                Button("Save", action: keep).buttonStyle(SimpleMain()).disabled(empty || taken).opacity(empty || taken ? 0.45 : 1)
            }
            .font(ZervaFonts.text(17, .medium))
            .padding(.leading, 24).padding(.trailing, 8).frame(height: 66)
            .background(Butter.surface, in: Capsule())
            .overlay(Capsule().stroke(at == nil ? Butter.honey : Butter.coral, lineWidth: at == nil ? 1.5 : 2.5))
            .animation(KDMotion.press, value: at)
            if taken { Text("\\\(typed) already writes something else. Pick another word.").font(ZervaFonts.text(14)).foregroundStyle(Butter.burnt).padding(.leading, 24) }
        }
    }
    private func keep() {
        guard !empty, !taken, !name.isEmpty else { return }
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        save(Clip(key: "/" + name, name: name.prefix(1).uppercased() + name.dropFirst(), text: body))
        word = ""; text = ""; at = .word
    }
}

// MARK: - Small parts

struct ShortcutLine: View {
    var clip: Clip
    var first: Bool
    var edit: () -> Void
    var remove: () -> Void
    var copy: () -> Void
    @State private var hover = false
    var body: some View {
        VStack(spacing: 0) {
            if !first { Rectangle().fill(Butter.honey).frame(height: 1) }
            HStack(spacing: 16) {
                Text(displayTrigger(clip.key)).font(.system(size: 15, weight: .semibold, design: .monospaced)).foregroundStyle(Butter.burnt)
                    .lineLimit(1).truncationMode(.tail).frame(width: 150, alignment: .leading)
                Text(KeyDoSimple.preview(clip)).font(ZervaFonts.text(15)).lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 52)
            .overlay(alignment: .trailing) {
                HStack(spacing: 2) {
                    if !clip.text.isEmpty { act("Copy", "doc.on.doc", copy) }
                    act("Change", "pencil", edit)
                    act("Delete", "trash", remove)
                }
                .padding(.leading, 34)
                .background(LinearGradient(stops: [.init(color: Butter.cream.opacity(0), location: 0), .init(color: Butter.cream, location: 0.22)], startPoint: .leading, endPoint: .trailing))
                .opacity(hover ? 1 : 0)
            }
        }
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(perform: edit)
        .help("Click to change it")
    }
    private func act(_ title: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: symbol).font(.system(size: 14, weight: .medium)).frame(width: 34, height: 34).contentShape(Rectangle()) }
            .buttonStyle(.kdPress).help(title).accessibilityLabel("\(title) \(displayTrigger(clip.key))")
    }
}

struct SimpleSearch: View {
    @Binding var text: String
    var hint: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.inkMuted)
            TextField(hint, text: $text).textFieldStyle(.plain).font(ZervaFonts.text(16))
            if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Butter.inkMuted) }.buttonStyle(.kdPress).help("Clear") }
        }
        .padding(.horizontal, 18).frame(height: 48)
        .background(Butter.butter.opacity(Butter.isDark ? 1 : 0.6), in: Capsule())
    }
}

/// The one strong button of the simple window.
struct SimpleMain: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.cream)
            .padding(.horizontal, 26).frame(height: 50).background(Butter.cocoa, in: Capsule()).contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1).animation(KDMotion.press, value: configuration.isPressed)
    }
}

// MARK: - Everything: every tool KeyDo has, in plain words

struct KeyDoEverything: View {
    var icon: (String) -> String
    var open: (String) -> Void
    @State private var search = ""

    private struct Shelf: Identifiable { var id: String { title }; var title: String; var items: [EzMeNavigation.Item] }
    private var shelves: [Shelf] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        let names = ["Home": "Start", "Create": "Make something", "Manage": "Your things", "Browse": "The web", "Setup": "Set up"]
        var seen = Set<String>(["Dashboard"])
        return ButterNav.areas.compactMap { area in
            let items = area.items.filter { item in
                guard seen.insert(item.id).inserted else { return false }
                return q.isEmpty || item.title.lowercased().contains(q) || item.hint.lowercased().contains(q)
            }
            return items.isEmpty ? nil : Shelf(title: names[area.title] ?? area.title, items: items)
        }
    }
    private let columns = [GridItem(.flexible(), spacing: 28, alignment: .top), GridItem(.flexible(), spacing: 28, alignment: .top)]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Everything").font(ZervaFonts.display(38)).tracking(-1.2)
            Text("All of KeyDo’s tools. You don’t need any of them to start.").font(ZervaFonts.text(16)).foregroundStyle(Butter.inkMuted)
        }
        SimpleSearch(text: $search, hint: "What do you want to do?")
        let found = shelves
        ForEach(found) { shelf in
            VStack(alignment: .leading, spacing: 8) {
                Text(shelf.title).font(ZervaFonts.text(20, .bold)).tracking(-0.4)
                LazyVGrid(columns: columns, alignment: .leading, spacing: 2) { ForEach(shelf.items) { tool($0) } }
            }
        }
        if found.isEmpty { Text("No tool matches “\(search)”.").font(ZervaFonts.text(15)).foregroundStyle(Butter.inkMuted) }
    }
    private func tool(_ item: EzMeNavigation.Item) -> some View {
        Button { open(item.id) } label: {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: icon(item.id)).font(.system(size: 16, weight: .medium)).foregroundStyle(Butter.burnt).frame(width: 24, height: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(ZervaFonts.text(15, .semibold))
                    Text(item.hint).font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 10).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress)
    }
}
