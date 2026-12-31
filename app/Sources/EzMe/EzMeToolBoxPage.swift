// EzMeToolBoxPage.swift
// Changing a tool, the same way for every one: its name, its short word and its keys, and under More what you say, its usual values,
// where the result goes and when it runs by itself. Below that, making a tool of your own.
import SwiftUI
import AppKit

@MainActor final class KDLibrary: ObservableObject {
    static let shared = KDLibrary()
    static let page = KDPlaces.tools, routines = "Routines"
    @Published var group = KDToolShelf.start
    @Published var chosen: String?
    @Published var making: KDBoxOwn?

    /// Opens the page of one tool, from anywhere.
    func show(_ id: String) {
        guard let tool = KDToolBox.tool(id) else { return }
        making = nil; group = tool.own ? KDToolShelf.yours : tool.group; chosen = id
        KDMainWindow.show()
        NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": Self.page])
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
    @State private var more = false

    private var usual: [KDBoxField] { tool.fields.filter { $0.kind != "text" && $0.kind != "files" && !KDBoxStore.secret($0) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: tool.symbol).font(.system(size: 19, weight: .semibold)).foregroundStyle(Butter.cocoa).frame(width: 44, height: 44).background(Butter.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.name(tool)).font(ZervaFonts.text(19, .bold)).tracking(-0.4).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
                        if !tool.line.isEmpty { Text(tool.line).font(ZervaFonts.text(13.5)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true) }
                    }
                    Spacer(minLength: 4)
                    Button { store.change(tool) { $0.liked = $0.liked == true ? nil : true } } label: { Image(systemName: store.liked(tool) ? "star.fill" : "star").font(.system(size: 15, weight: .semibold)).foregroundStyle(store.liked(tool) ? Butter.burnt : Butter.cocoa).frame(width: 32, height: 32).contentShape(Rectangle()) }.buttonStyle(.kdPress).help("Favourite").accessibilityLabel(store.liked(tool) ? "Remove from favourites" : "Add to favourites")
                }
                if tool.own, let made = store.own.first(where: { $0.id == tool.id }) { HStack(spacing: 8) { Button("Change what it does") { KDLibrary.shared.making = made }.buttonStyle(.kdBordered); Button("Remove") { KDLibrary.shared.chosen = nil; store.remove(made) }.buttonStyle(.kdBordered) } }
                part("Name") { field(tool.name, $name) { save { $0.name = clean(name, tool.name) } } }
                part("Short word") { HStack(spacing: 6) { Text("\\").font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.cocoa); field(tool.id, $code) { saveCode() } } }
                part("Keys") {
                    KDBoxKeyBox(keys: store.of(tool).keys) { keys in store.change(tool) { $0.keys = keys }; note = keys.map { KDBoxHotKeys.refused.contains($0.label) ? "Another app already uses " + $0.label + ". Try others." : "" } ?? "" }
                }
                Button { more.toggle() } label: { HStack(spacing: 7) { Text("More").font(ZervaFonts.text(14, .bold)); Image(systemName: more ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .bold)) }.foregroundStyle(Butter.cocoa).frame(height: 30).contentShape(Rectangle()) }.buttonStyle(.kdPress)
                if more {
                    part("Say", tool.say.isEmpty ? "" : "Also works: \u{201C}" + KDBoxDetail.spoken(tool.say[0], tool) + "\u{201D}") { field("Your own words for it", $say) { save { $0.say = clean(say, "") } } }
                    if !usual.isEmpty { part("Usual values") { KDBoxFields(fields: usual, values: $values).onChange(of: values) { _, now in save { mine in mine.values = Dictionary(uniqueKeysWithValues: usual.compactMap { box in let value = now[box.id] ?? ""; return value == box.value || value.isEmpty ? nil : (box.id, value) }) } } } }
                    if tool.out != "none", tool.out != "file" {
                        part("The result goes") { KDFlow(spacing: 6) { ForEach(KDBoxDo.places, id: \.id) { place in KDChoice(title: place.name, active: store.out(tool) == place.id) { store.change(tool) { $0.out = place.id == tool.out ? nil : place.id } } } } }
                    }
                    part("By itself") {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(routines.all.filter { $0.steps.contains { $0.tool == tool.id } }) { one in Text(one.sentence).font(ZervaFonts.text(13.5, .medium)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true) }
                            Button("Add a routine") { KDLibrary.shared.chosen = nil; routines.draft(with: tool); NotificationCenter.default.post(name: .keydoOpenSection, object: nil, userInfo: ["section": KDLibrary.routines]) }.buttonStyle(.kdBordered)
                        }
                    }
                }
                if !note.isEmpty { Text(note).font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(Butter.burnt).fixedSize(horizontal: false, vertical: true) }
                if !store.of(tool).isEmpty { Button("Back to how it was") { let liked = store.of(tool).liked; store.change(tool) { $0 = KDBoxMine(); $0.liked = liked }; read(); note = "" }.buttonStyle(.kdBordered) }
            }
            .padding(.horizontal, 24).padding(.bottom, 24)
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
        ("chain", "Tools in a row", "Each one works on what the one before made", ""),
        ("web", "Open a website", "Put {words} where the words you select should go", "https://www.example.com/search?q={words}"),
        ("words", "Type a text", "{words} is what you selected, {date} is today", "Hello {words}, thank you for your order of {date}."),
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
            }
            .padding(.horizontal, 24).padding(.bottom, 24)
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
        KDLibrary.shared.group = KDToolShelf.yours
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
                    ForEach(KDToolBox.find(words, most: 6, every: true)) { tool in
                        Button { let step = KDBoxStep(tool: tool.id); steps.append(step); words = ""; if tool.fields.contains(where: { $0.kind != "files" && $0.kind != "text" && $0.value.isEmpty }) || ["tell", "phrase"].contains(tool.id) { open = step.id } } label: {
                            HStack(spacing: 10) { Image(systemName: tool.symbol).font(.system(size: 13, weight: .medium)).frame(width: 20); Text(store.name(tool)).font(ZervaFonts.text(14, .semibold)); Spacer(minLength: 0) }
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
