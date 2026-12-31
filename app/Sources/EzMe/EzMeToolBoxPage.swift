// EzMeToolBoxPage.swift
// "All tools": the groups on the left, the tools in the middle, and on the right the one that was chosen.
// Every tool can be changed in the same way: its name, its short word, what you say, its own keys, its usual values,
// where the result goes, and when it runs by itself. Below that, the person's own tools.
import SwiftUI
import AppKit

@MainActor final class KDLibrary: ObservableObject {
    static let shared = KDLibrary()
    static let page = "Tool library", routines = "Routines"
    @Published var group = "Favourites"
    @Published var chosen: String?
    @Published var words = ""
    @Published var making: KDBoxOwn?

    /// Opens the page of one tool, from anywhere.
    func show(_ id: String) {
        guard let tool = KDToolBox.tool(id) else { return }
        words = ""; making = nil; group = tool.group; chosen = id
        KDMainWindow.show()
        NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": Self.page])
    }
}

@MainActor struct KDLibraryView: View {
    @ObservedObject private var library = KDLibrary.shared
    @ObservedObject private var store = KDBoxStore.shared
    @FocusState private var finding: Bool

    /// In the order of the library, with the person's own first.
    private var groups: [(name: String, symbol: String, count: Int)] {
        var order: [String] = [], count: [String: Int] = [:], symbol: [String: String] = [:]
        for tool in store.tools { if count[tool.group] == nil { order.append(tool.group); symbol[tool.group] = tool.symbol }; count[tool.group, default: 0] += 1 }
        return order.map { ($0, Self.icons[$0] ?? symbol[$0] ?? "square", count[$0] ?? 0) }
    }
    static let icons = ["Text": "textformat", "Lists and tables": "tablecells", "Code and data": "curlybraces", "Money": "banknote", "Numbers": "percent", "Units": "ruler", "Dates and time": "calendar", "Make": "wand.and.stars", "Ready pages": "doc.text",
        "Search the web": "magnifyingglass", "Check a website": "globe", "Start new": "plus.square", "Windows": "rectangle.split.2x1", "This Mac": "laptopcomputer", "Screen pictures": "camera.viewfinder", "Folders": "folder", "Mac settings": "gearshape",
        "Focus and breaks": "timer", "Pictures": "photo", "PDF": "doc.richtext", "Video and sound": "film", "Files": "doc.on.doc", "Write better": "pencil.line", "Mail and messages": "envelope", "Work with AI": "sparkles", "Learn and live": "leaf"]
    /// Good ones to begin with, one from each corner of the day.
    static let starters = ["fix", "pic-smaller", "pic-cut-out", "pdf-join", "sort-folder", "two-windows", "translate", "meeting-time", "password", "my-day"]
    private var begin: [KDBoxTool] {
        guard library.group == "Favourites", library.words.trimmingCharacters(in: .whitespaces).isEmpty, shown.count < 6 else { return [] }
        return Self.starters.compactMap { id in shown.contains { $0.id == id } ? nil : store.tools.first { $0.id == id } }
    }
    private var shown: [KDBoxTool] {
        if !library.words.trimmingCharacters(in: .whitespaces).isEmpty { return KDToolBox.find(library.words, most: 80) }
        if library.group == "Favourites" { let liked = store.favourites; return liked + store.usedLast.filter { one in !liked.contains { $0.id == one.id } } }
        return store.tools.filter { $0.group == library.group }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            side.frame(width: 236)
            Rectangle().fill(Butter.honey).frame(width: 1)
            middle.frame(maxWidth: .infinity)
            Rectangle().fill(Butter.honey).frame(width: 1)
            right.frame(width: 364)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: Groups

    private var side: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 1) {
                KDBoxGroupLine(name: "Favourites", symbol: "star", count: store.favourites.count, active: library.group == "Favourites" && library.words.isEmpty) { pick("Favourites") }
                Button { library.making = KDBoxOwn(name: "", kind: "ai"); library.chosen = nil } label: {
                    HStack(spacing: 10) { Image(systemName: "plus").font(.system(size: 12, weight: .bold)).frame(width: 20); Text("Make your own").font(ZervaFonts.text(14, .semibold)); Spacer(minLength: 0) }
                        .foregroundStyle(Butter.cocoa).padding(.horizontal, 10).frame(height: 36).contentShape(Rectangle())
                }
                .buttonStyle(.kdPress).padding(.bottom, 10)
                ForEach(groups, id: \.name) { group in KDBoxGroupLine(name: group.name, symbol: group.symbol, count: group.count, active: library.group == group.name && library.words.isEmpty) { pick(group.name) } }
            }
            .padding(.horizontal, 10).padding(.vertical, 14)
        }
        .scrollIndicators(.never)
    }

    private func pick(_ name: String) { library.words = ""; library.group = name; library.making = nil; library.chosen = nil }

    // MARK: Tools

    private var middle: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.inkMuted)
                TextField("Find one of \(store.tools.count) tools", text: $library.words).onChange(of: library.words) { _, now in if !now.isEmpty { library.making = nil; library.chosen = KDToolBox.find(now, most: 1).first?.id } }.textFieldStyle(.plain).font(ZervaFonts.text(16, .medium)).foregroundStyle(Butter.cocoa).focused($finding)
                if !library.words.isEmpty { Button { library.words = "" } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Butter.inkMuted).frame(width: 26, height: 26).contentShape(Rectangle()) }.buttonStyle(.kdPress).accessibilityLabel("Clear") }
            }
            .padding(.leading, 16).padding(.trailing, 8).frame(height: 48).background(Butter.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(finding ? Butter.cocoa : Butter.panelLine, lineWidth: finding ? 1.5 : 1))
            .contentShape(Rectangle()).onTapGesture { finding = true }
            .padding(16)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    if shown.isEmpty, begin.isEmpty { empty }
                    ForEach(shown) { tool in
                        KDBoxLine(tool: tool, active: library.chosen == tool.id) { library.making = nil; library.chosen = tool.id }
                    }
                    if !begin.isEmpty {
                        Text("Good ones to start with").font(ZervaFonts.text(15, .bold)).foregroundStyle(Butter.cocoa).padding(.horizontal, 10).padding(.top, shown.isEmpty ? 2 : 20).padding(.bottom, 6)
                        ForEach(begin) { tool in KDBoxLine(tool: tool, active: library.chosen == tool.id) { library.making = nil; library.chosen = tool.id } }
                    }
                }
                .padding(.horizontal, 12).padding(.bottom, 24)
            }
            .id(library.group + (library.words.isEmpty ? "" : "?"))
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 12) {
            if library.words.isEmpty {
                Text("Your favourites come here").font(ZervaFonts.text(17, .bold)).foregroundStyle(Butter.cocoa)
                Text("Pick a group on the left, or type what you need. In any other app, press " + (KDBoxHotKeys.open?.label ?? "\\") + " and type there.").font(ZervaFonts.text(14.5)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("No tool does that yet").font(ZervaFonts.text(17, .bold)).foregroundStyle(Butter.cocoa)
                Button("Make it") { library.making = KDBoxOwn(name: library.words, kind: "ai"); library.chosen = nil }.buttonStyle(.kdBordered)
            }
        }
        .padding(12)
    }

    // MARK: One tool

    @ViewBuilder private var right: some View {
        if let made = library.making { KDBoxMaker(draft: made).id(made.id) } else if let id = library.chosen, let tool = store.tools.first(where: { $0.id == id }) { KDBoxDetail(tool: tool).id(id) } else {
            VStack(alignment: .leading, spacing: 14) {
                Text("One key, every tool").font(ZervaFonts.display(26)).tracking(-1).foregroundStyle(Butter.cocoa)
                Text("Select some words or a file in any app, then press these keys. Type what you need and press Return.").font(ZervaFonts.text(14.5)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
                KDBoxKeyBox(keys: KDBoxHotKeys.open) { KDBoxHotKeys.setOpen($0) }
                Text("Every tool can have its own name, short word, keys and usual values. Choose one to change it.").font(ZervaFonts.text(14.5)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                Button("See what runs by itself") { NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": KDLibrary.routines]) }.buttonStyle(.kdBordered)
                Spacer(minLength: 0)
            }
            .padding(22).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct KDBoxGroupLine: View {
    var name: String, symbol: String, count: Int, active: Bool
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 13, weight: .medium)).frame(width: 20)
                Text(name).font(ZervaFonts.text(14, active ? .bold : .medium)).lineLimit(1)
                Spacer(minLength: 4)
                if count > 0 { Text("\(count)").font(ZervaFonts.text(12.5)).foregroundStyle(active ? Butter.chosenInk : Butter.inkMuted).monospacedDigit() }
            }
            .foregroundStyle(active ? Butter.chosenInk : Butter.cocoa).padding(.horizontal, 10).frame(height: 34)
            .background(active ? Butter.chosen : hovering ? Butter.surface : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }.accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct KDBoxLine: View {
    var tool: KDBoxTool
    var active: Bool
    var action: () -> Void
    @ObservedObject private var store = KDBoxStore.shared
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: tool.symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(Butter.cocoa).frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.name(tool)).font(ZervaFonts.text(14.5, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                    Text(tool.line).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).lineLimit(1)
                }
                Spacer(minLength: 6)
                if let keys = store.of(tool).keys { Text(keys.label).font(ZervaFonts.text(12, .semibold)).foregroundStyle(Butter.cocoa) }
                if store.liked(tool) { Image(systemName: "star.fill").font(.system(size: 11)).foregroundStyle(Butter.burnt) }
            }
            .padding(.horizontal, 10).frame(height: 48)
            .background(active ? Butter.surface : hovering ? Butter.surface.opacity(0.6) : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(active ? Butter.cocoa : Color.clear, lineWidth: 1.5)).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }.accessibilityLabel("\(store.name(tool)). \(tool.line)")
    }
}

// MARK: - The same options for every tool

@MainActor struct KDBoxDetail: View {
    var tool: KDBoxTool
    @ObservedObject private var store = KDBoxStore.shared
    @ObservedObject private var routines = KDRoutines.shared
    @State private var name = ""
    @State private var code = ""
    @State private var say = ""
    @State private var values: [String: String] = [:]
    @State private var note = ""

    private var usual: [KDBoxField] { tool.fields.filter { $0.kind != "text" && $0.kind != "files" && !KDBoxStore.secret($0) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: tool.symbol).font(.system(size: 19, weight: .semibold)).foregroundStyle(Butter.cocoa).frame(width: 44, height: 44).background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.name(tool)).font(ZervaFonts.text(19, .bold)).tracking(-0.4).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
                        Text(tool.line).font(ZervaFonts.text(13.5)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Button { store.change(tool) { $0.liked = $0.liked == true ? nil : true } } label: { Image(systemName: store.liked(tool) ? "star.fill" : "star").font(.system(size: 15, weight: .semibold)).foregroundStyle(store.liked(tool) ? Butter.burnt : Butter.cocoa).frame(width: 32, height: 32).contentShape(Rectangle()) }.buttonStyle(.kdPress).help("Favourite").accessibilityLabel(store.liked(tool) ? "Remove from favourites" : "Add to favourites")
                }
                HStack(spacing: 8) {
                    Button("Use it now") { KDBoxPanel.shared.open(tool, values: [:], input: KDBoxInput.copied(), app: nil) }.buttonStyle(.kdProminent)
                    if tool.own, let made = store.own.first(where: { $0.id == tool.id }) { Button("Change") { KDLibrary.shared.making = made }.buttonStyle(.kdBordered); Button("Remove") { KDLibrary.shared.chosen = nil; store.remove(made) }.buttonStyle(.kdBordered) }
                }
                if tool.kind == "ai" { hint("Writes with your AI key, Apple\u{2019}s model on this Mac or your Gemini page.") }
                if !tool.ask.isEmpty { hint("Asks every time before it does anything.") }
                if tool.takesFiles { hint(tool.group == "Files" ? "Works on the files you select in Finder. Nothing is ever deleted." : "Works on the files you select in Finder. The original stays as it is.") }

                part("Name") { field(tool.name, $name) { save { $0.name = clean(name, tool.name) } } }
                part("Short word", "Type it in any app, then press Return") {
                    HStack(spacing: 6) { Text("\\").font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.cocoa); field(tool.id, $code) { saveCode() } }
                }
                part("Say", tool.say.isEmpty ? "" : "Also works: " + tool.say.prefix(2).map { "\u{201C}" + KDBoxDetail.spoken($0, tool) + "\u{201D}" }.joined(separator: ", ")) { field("Your own words for it", $say) { save { $0.say = clean(say, "") } } }
                part("Keys", "Work in every app, on what you selected") {
                    KDBoxKeyBox(keys: store.of(tool).keys) { keys in store.change(tool) { $0.keys = keys }; note = keys.map { KDBoxHotKeys.refused.contains($0.label) ? "Another app already uses " + $0.label + ". Try others." : "" } ?? "" }
                }
                if !usual.isEmpty { part("Usual values", "Filled in for you each time") { KDBoxFields(fields: usual, values: $values).onChange(of: values) { _, now in save { mine in mine.values = Dictionary(uniqueKeysWithValues: usual.compactMap { box in let value = now[box.id] ?? ""; return value == box.value || value.isEmpty ? nil : (box.id, value) }) } } } }
                if tool.out != "none", tool.out != "file" {
                    part("The result goes") {
                        KDFlow(spacing: 6) { ForEach(KDBoxDo.places, id: \.id) { place in KDChoice(title: place.name, active: store.out(tool) == place.id) { store.change(tool) { $0.out = place.id == tool.out ? nil : place.id } } } }
                    }
                }
                part("By itself", "At a time, or when something happens") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(routines.all.filter { $0.steps.contains { $0.tool == tool.id } }) { one in Text(one.sentence).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true) }
                        Button("Add a routine") { routines.draft(with: tool); NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": KDLibrary.routines]) }.buttonStyle(.kdBordered)
                    }
                }
                if !note.isEmpty { Text(note).font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(Butter.burnt).fixedSize(horizontal: false, vertical: true) }
                if !store.of(tool).isEmpty { Button("Back to how it was") { let liked = store.of(tool).liked; store.change(tool) { $0 = KDBoxMine(); $0.liked = liked }; read(); note = "" }.buttonStyle(.kdBordered) }
            }
            .padding(22)
        }
        .scrollIndicators(.never)
        .onAppear(perform: read)
    }

    private func read() {
        let mine = store.of(tool)
        name = mine.name ?? ""; code = mine.code ?? ""; say = mine.say ?? ""
        values = Dictionary(uniqueKeysWithValues: usual.map { ($0.id, mine.values?[$0.id] ?? $0.value) })
    }
    private func clean(_ words: String, _ usual: String) -> String? { let text = words.trimmingCharacters(in: .whitespacesAndNewlines); return text.isEmpty || text == usual ? nil : text }
    private func save(_ edit: (inout KDBoxMine) -> Void) { store.change(tool, edit) }
    private func saveCode() {
        let word = code.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " \\/")).replacingOccurrences(of: " ", with: "-")
        code = word
        if let other = store.taken(word, by: tool), !word.isEmpty { note = "\\" + word + " already belongs to \u{201C}" + other + "\u{201D}."; return }
        note = ""
        save { $0.code = clean(word, tool.id) }
    }

    /// "tip on {bill}" as somebody would say it.
    static func spoken(_ line: String, _ tool: KDBoxTool) -> String {
        var text = line.replacingOccurrences(of: "\\([^()|]*\\)", with: "", options: .regularExpression).replacingOccurrences(of: "\\(([^()|]*)\\|[^()]*\\)", with: "$1", options: .regularExpression)
        for field in tool.fields { text = text.replacingOccurrences(of: "{" + field.id + "}", with: field.value.isEmpty ? (field.kind == "number" ? "20" : "\u{2026}") : field.value) }
        return text.replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespaces)
    }

    private func hint(_ words: String) -> some View { Text(words).font(ZervaFonts.text(13.5)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true) }
    private func part<Content: View>(_ title: String, _ line: String = "", @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(ZervaFonts.text(14, .bold)).foregroundStyle(Butter.cocoa)
            content()
            if !line.isEmpty { Text(line).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func field(_ prompt: String, _ text: Binding<String>, _ done: @escaping () -> Void) -> some View { KDBoxEntry(prompt: prompt, text: text, done: done) }
}

/// Saves when Return is pressed and when the person goes somewhere else.
struct KDBoxEntry: View {
    var prompt: String
    @Binding var text: String
    var done: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        TextField(prompt, text: $text, prompt: Text(prompt).foregroundColor(Butter.inkMuted)).textFieldStyle(.plain).font(ZervaFonts.text(14.5, .medium)).foregroundStyle(Butter.cocoa).focused($focused)
            .padding(.horizontal, 12).frame(height: 36).background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(focused ? Butter.cocoa : Butter.cocoa.opacity(0.35), lineWidth: focused ? 1.5 : 1))
            .onSubmit(done).onChange(of: focused) { _, now in if !now { done() } }
    }
}

/// Press it, then press the keys.
@MainActor struct KDBoxKeyBox: View {
    var keys: KDBoxKeys?
    var set: (KDBoxKeys?) -> Void
    @State private var listening = false
    @State private var watch: Any?
    @State private var wrong = false

    var body: some View {
        HStack(spacing: 8) {
            Button { listening ? stop() : start() } label: {
                Text(listening ? (wrong ? "Add \u{2303} or \u{2325} to it" : "Press the keys now") : keys?.label ?? "Choose keys").font(ZervaFonts.text(14.5, .bold)).foregroundStyle(listening ? Butter.onCoral : Butter.cocoa)
                    .padding(.horizontal, 14).frame(height: 36).background(listening ? Butter.coral : Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(listening ? Color.clear : Butter.cocoa.opacity(0.35), lineWidth: 1)).contentShape(Rectangle())
            }
            .buttonStyle(.kdPress)
            if keys != nil, !listening { Button { set(nil) } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Butter.cocoa).frame(width: 30, height: 30).contentShape(Rectangle()) }.buttonStyle(.kdPress).help("Remove").accessibilityLabel("Remove the keys") }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        listening = true; wrong = false
        watch = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated {
                if event.keyCode == 53 { stop(); return }
                guard let made = KDBoxHotKeys.read(event) else { wrong = true; return }
                stop(); set(made)
            }
            return nil
        }
    }
    private func stop() { if let watch { NSEvent.removeMonitor(watch) }; watch = nil; listening = false }
}

// MARK: - Making one

@MainActor struct KDBoxMaker: View {
    @State var draft: KDBoxOwn
    @ObservedObject private var store = KDBoxStore.shared
    @State private var shortcuts: [String] = []
    @State private var problem = ""

    private let kinds: [(id: String, name: String, line: String, example: String)] = [
        ("ai", "Ask AI", "What it should do with the words you select. {words} is where they go", "Rewrite this as a short answer to a guest of my hotel"),
        ("web", "Open a website", "Put {words} where the words you select should go", "https://www.example.com/search?q={words}"),
        ("words", "Type a text", "{words} is what you selected, {date} is today", "Hello {words}, thank you for your order of {date}."),
        ("chain", "Tools in a row", "Each one works on what the one before made", ""),
        ("shortcut", "Apple Shortcut", "One of yours from the Shortcuts app", ""),
    ]
    private var kind: (id: String, name: String, line: String, example: String) { kinds.first { $0.id == draft.kind } ?? kinds[0] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(store.own.contains { $0.id == draft.id } ? "Change your tool" : "Your own tool").font(ZervaFonts.display(26)).tracking(-1).foregroundStyle(Butter.cocoa)
                KDFlow(spacing: 6) { ForEach(kinds, id: \.id) { one in KDChoice(title: one.name, active: draft.kind == one.id) { draft.kind = one.id; problem = "" } } }
                VStack(alignment: .leading, spacing: 7) { Text("Name").font(ZervaFonts.text(14, .bold)).foregroundStyle(Butter.cocoa); KDBoxEntry(prompt: "Hotel answer", text: $draft.name) {} }
                VStack(alignment: .leading, spacing: 7) {
                    Text(draft.kind == "chain" ? "Steps" : draft.kind == "shortcut" ? "Shortcut" : draft.kind == "web" ? "Address" : "What it does").font(ZervaFonts.text(14, .bold)).foregroundStyle(Butter.cocoa)
                    switch draft.kind {
                    case "chain": KDStepList(steps: Binding(get: { draft.steps ?? [] }, set: { draft.steps = $0 }))
                    case "shortcut":
                        if shortcuts.isEmpty { KDBoxEntry(prompt: "Its exact name", text: $draft.body) {} } else {
                            Menu { ForEach(shortcuts, id: \.self) { name in Button(name) { draft.body = name; if draft.name.isEmpty { draft.name = name } } } } label: { HStack { Text(draft.body.isEmpty ? "Pick one of \(shortcuts.count)" : draft.body); Spacer(); Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)) }.font(ZervaFonts.text(14.5, .medium)).foregroundStyle(Butter.cocoa).padding(.horizontal, 12).frame(height: 36).background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.cocoa.opacity(0.35), lineWidth: 1)) }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                        }
                    default: KDField(prompt: kind.example, text: $draft.body, lines: draft.kind == "web" ? 2 : 5)
                    }
                    Text(kind.line).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
                }
                if !problem.isEmpty { Text(problem).font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(Butter.burnt).fixedSize(horizontal: false, vertical: true) }
                HStack(spacing: 8) { Button("Save", action: save).buttonStyle(.kdProminent); Button("Cancel") { KDLibrary.shared.making = nil }.buttonStyle(.kdBordered) }
                Text("After saving you can give it keys, a short word and a time, like every other tool.").font(ZervaFonts.text(13.5)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
            }
            .padding(22)
        }
        .scrollIndicators(.never)
        .onChange(of: draft.kind) { _, now in if now == "shortcut", shortcuts.isEmpty { Task { shortcuts = (await KDShell.run("/usr/bin/shortcuts", ["list"], limit: 20)).out.components(separatedBy: "\n").filter { !$0.isEmpty }.sorted() } } }
    }

    private func save() {
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.body = draft.body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draft.name.isEmpty else { problem = "Give it a name"; return }
        if store.tools.contains(where: { $0.id != draft.id && store.name($0).lowercased() == draft.name.lowercased() }) { problem = "Another tool has that name already"; return }
        if draft.kind == "chain" { guard !(draft.steps ?? []).isEmpty else { problem = "Add a step first"; return } } else { guard !draft.body.isEmpty else { problem = "Say what it should do"; return } }
        if draft.kind == "web" {
            if !draft.body.contains("://") { draft.body = "https://" + draft.body }
            guard URL(string: draft.body.replacingOccurrences(of: "{words}", with: "x"))?.host != nil else { problem = "That is not a web address"; return }
        }
        draft.symbol = ["ai": "sparkles", "web": "globe", "words": "text.alignleft", "chain": "arrow.right.circle", "shortcut": "square.stack.3d.up"][draft.kind] ?? "star"
        draft.line = draft.kind == "chain" ? (draft.steps ?? []).compactMap { KDToolBox.tool($0.tool).map { store.name($0) } }.joined(separator: ", then ") : String(draft.body.prefix(60))
        store.keep(draft)
        KDLibrary.shared.making = nil
        KDLibrary.shared.group = "Yours"
        KDLibrary.shared.chosen = draft.id
    }
}

/// Steps one under another, with their boxes. Used by own tools and by routines.
@MainActor struct KDStepList: View {
    @Binding var steps: [KDBoxStep]
    @ObservedObject private var store = KDBoxStore.shared
    @State private var words = ""
    @State private var open: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                if let tool = KDToolBox.tool(step.tool) {
                    let boxes = tool.fields.filter { $0.kind != "files" }
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            Text("\(index + 1)").font(ZervaFonts.text(13, .bold)).foregroundStyle(Butter.cocoa).frame(width: 18)
                            Image(systemName: tool.symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(Butter.cocoa).frame(width: 20)
                            Text(store.name(tool)).font(ZervaFonts.text(14, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1)
                            Spacer(minLength: 4)
                            if index > 0 { small("arrow.up", "Move up") { steps.swapAt(index, index - 1) } }
                            if !boxes.isEmpty { small(open == step.id ? "chevron.up" : "slider.horizontal.3", "Values") { open = open == step.id ? nil : step.id } }
                            small("xmark", "Remove") { steps.removeAll { $0.id == step.id } }
                        }
                        if open == step.id, !boxes.isEmpty {
                            KDBoxFields(fields: boxes, values: Binding(get: { Dictionary(uniqueKeysWithValues: boxes.map { ($0.id, step.values[$0.id] ?? store.of(tool).values?[$0.id] ?? $0.value) }) }, set: { now in if let at = steps.firstIndex(where: { $0.id == step.id }) { steps[at].values = now.filter { !$0.value.isEmpty } } }))
                            if tool.takesText { Text("Leave the text empty to use what the step before made.").font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted) }
                        }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8).background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            KDField(prompt: steps.isEmpty ? "Find a tool to add" : "Then\u{2026} find the next one", text: $words)
            if !words.trimmingCharacters(in: .whitespaces).isEmpty {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(KDToolBox.find(words, most: 6)) { tool in
                        Button { let step = KDBoxStep(tool: tool.id); steps.append(step); words = ""; if tool.fields.contains(where: { $0.kind != "files" && $0.kind != "text" && $0.value.isEmpty }) || ["tell", "phrase"].contains(tool.id) { open = step.id } } label: {
                            HStack(spacing: 10) { Image(systemName: tool.symbol).font(.system(size: 13, weight: .medium)).frame(width: 20); Text(store.name(tool)).font(ZervaFonts.text(14, .semibold)); Text(tool.line).font(ZervaFonts.text(12.5)).foregroundStyle(Butter.inkMuted).lineLimit(1); Spacer(minLength: 0) }
                                .foregroundStyle(Butter.cocoa).padding(.horizontal, 10).frame(height: 36).contentShape(Rectangle())
                        }
                        .buttonStyle(.kdPress)
                    }
                }
            }
        }
    }

    private func small(_ symbol: String, _ name: String, _ action: @escaping () -> Void) -> some View { Button(action: action) { Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(Butter.cocoa).frame(width: 26, height: 26).contentShape(Rectangle()) }.buttonStyle(.kdPress).help(name).accessibilityLabel(name) }
}
