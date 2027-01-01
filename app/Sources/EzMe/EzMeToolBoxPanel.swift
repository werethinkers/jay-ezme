// EzMeToolBoxPanel.swift
// The small tool window over any app. Control, Command and K opens it with the words or files that are selected.
// Type what you need, press Return, and the result goes where the cursor was. Escape goes back, and once more closes it.
import SwiftUI
import AppKit
import UniformTypeIdentifiers

@MainActor final class KDBoxPanel: ObservableObject {
    static let shared = KDBoxPanel()
    static let size = CGSize(width: 660, height: 600)

    @Published var query = "" { didSet { if query != oldValue { search() } } }
    @Published private(set) var rows: [KDBoxTool] = []
    @Published var selected = 0
    @Published private(set) var tool: KDBoxTool?
    @Published var values: [String: String] = [:] { didSet { if values != oldValue { changed() } } }
    @Published private(set) var input = KDBoxInput()
    @Published private(set) var answer = ""
    @Published private(set) var problem = ""
    @Published private(set) var busy = false
    @Published private(set) var on = false
    /// A question that has to be answered before the tool does anything.
    @Published private(set) var asking = false
    private var app: NSRunningApplication?
    private var keys: Any?
    private var away: NSObjectProtocol?
    private var turn = 0

    private lazy var window: PillWindow = {
        let made = PillWindow(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        made.contentView = KDStillView(NSHostingView(rootView: KDBoxPanelView(panel: self)))
        return made
    }()
    var view: NSView? { window.contentView }

    // MARK: Opening

    func toggle(_ input: KDBoxInput, app: NSRunningApplication?) { if on { close() } else { open(input, app: app) } }

    /// The list, with the search box ready.
    func open(_ input: KDBoxInput, app: NSRunningApplication?) {
        self.input = input
        self.app = app
        tool = nil; answer = ""; problem = ""; busy = false; asking = false
        query = ""
        search()
        show()
    }

    /// One tool, with its boxes.
    func open(_ tool: KDBoxTool, values: [String: String], input: KDBoxInput, app: NSRunningApplication?) {
        self.input = input
        self.app = app
        choose(tool, values)
        show()
    }

    private func show() {
        let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
        guard let room = screen?.visibleFrame else { return }
        window.setFrame(NSRect(x: room.midX - Self.size.width / 2, y: max(room.minY, room.maxY - Self.size.height - room.height * 0.1), width: Self.size.width, height: min(Self.size.height, room.height)), display: true)
        window.ignoresMouseEvents = false
        window.makeKeyAndOrderFront(nil)
        withAnimation(.easeOut(duration: 0.13)) { on = true }
        // A click anywhere else closes the list. A tool that was opened stays, because files are dragged to it.
        if away == nil, !KDShots.on {
            away = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { guard let self, self.on, self.tool == nil else { return }; self.close() }
            }
        }
        if keys == nil {
            keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                MainActor.assumeIsolated { () -> Bool in guard let self, self.on, self.window.isKeyWindow else { return false }; return self.pressed(event) } ? nil : event
            }
        }
    }

    func close() {
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
        turn += 1
        window.ignoresMouseEvents = true
        window.orderOut(nil)
        on = false
    }

    private func pressed(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 53:
            if asking { asking = false } else if tool != nil, !rows.isEmpty { tool = nil; answer = ""; problem = "" } else { close() }
            return true
        case 125 where tool == nil: selected = rows.isEmpty ? 0 : min(rows.count - 1, selected + 1); return true
        case 126 where tool == nil: selected = max(0, selected - 1); return true
        case 36, 76:
            // In a long text Return makes a new line, and Command with Return does it.
            // A question for ChatGPT or Claude goes with Return, as it does there. Shift with Return makes the new line.
            if let tool, tool.fields.count == 1, tool.fields[0].name == "Ask", !event.modifierFlags.contains(.shift) { go(); return true }
            if tool != nil, !event.modifierFlags.contains(.command), (window.firstResponder as? NSTextView)?.isFieldEditor == false { return false }
            if tool == nil { if rows.indices.contains(selected) { pick(rows[selected]) } } else { go() }
            return true
        default: return false
        }
    }

    // MARK: Finding

    private func search() {
        guard tool == nil || !on else { return }
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines), store = KDBoxStore.shared
        selected = 0
        if words.isEmpty {
            // Before anything is typed: a few that fit what is selected, the favourites and the last ones.
            var seen = Set<String>()
            rows = Array((store.favourites + fitting + store.usedLast).filter { seen.insert($0.id).inserted }.prefix(8))
            return
        }
        var found = KDToolBox.find(words, most: 30)
        if let heard = KDToolBox.meant(words), let tool = KDToolBox.tool(heard.id) { found.removeAll { $0.id == tool.id }; found.insert(tool, at: 0) }
        rows = found
    }

    private var fitting: [KDBoxTool] {
        let ids: [String]
        if let file = input.files.first {
            ids = KDBoxFiles.matches(file, "image") ? ["pic-cut-out", "pic-smaller", "pic-light", "pic-convert", "pic-text", "pic-pdf"] : KDBoxFiles.matches(file, "pdf") ? ["pdf-join", "pdf-small", "pdf-words", "pdf-pages", "pdf-pictures", "pdf-lock"]
                : KDBoxFiles.matches(file, "movie") ? ["film-small", "film-gif", "film-cut", "film-sound", "film-mp4"] : KDBoxFiles.matches(file, "folder") ? ["sort-folder", "doubles", "biggest", "zip"] : ["zip", "unzip", "rename", "file-kind"]
        } else {
            let text = input.text.trimmingCharacters(in: .whitespacesAndNewlines)
            ids = text.isEmpty ? ["screen-text", "shot", "two-windows", "open-apps", "password", "qr"] : text.hasPrefix("http") && !text.contains(" ") ? ["untrack", "qr", "plain-paste"] : ["spelling", "translate", "plain-paste", "case", "count", "read-aloud"]
        }
        return ids.compactMap { KDToolBox.tool($0) }
    }

    func pick(_ next: KDBoxTool) {
        var values: [String: String] = [:]
        if let heard = KDToolBox.meant(query), heard.id == next.id { values = heard.values }
        let given = KDBoxDo.fill(next, values, input), out = KDBoxStore.shared.out(next)
        // Everything is there and nothing has to be seen first: it is done at once.
        let ready = next.ask.isEmpty && out != "show" && !(KDBoxDo.needsFiles(next) && input.files.isEmpty) && next.fields.allSatisfy { field in field.kind == "files" || !(given[field.id] ?? "").isEmpty || !(KDBoxStore.shared.of(next).values?[field.id] ?? field.value).isEmpty } && next.fields.filter { $0.kind != "files" && $0.id != "text" }.isEmpty
        if ready { let app = self.app, input = self.input; close(); KDBoxDo.start(next.id, values: values, input: input, app: app); return }
        choose(next, given)
    }

    private func choose(_ next: KDBoxTool, _ given: [String: String]) {
        var all: [String: String] = [:]
        let kept = KDBoxStore.shared.of(next).values ?? [:]
        for field in next.fields where field.kind != "files" { all[field.id] = given[field.id] ?? kept[field.id] ?? field.value }
        answer = ""; problem = ""; busy = false; asking = false
        tool = next
        values = all
        changed()
    }

    func back() { if rows.isEmpty { search() }; tool = nil; answer = ""; problem = ""; asking = false }
    func use(_ files: [URL]) { input.files = files; problem = "" }

    // MARK: Doing

    /// Small sums show their answer while a person types.
    private func changed() {
        guard let tool, tool.kind == "js", tool.live else { return }
        let made = KDToolBox.run(tool.id, values)
        if let text = made["text"] as? String { answer = text; problem = "" } else { answer = ""; problem = (made["missing"] as? Bool ?? false) ? "" : made["error"] as? String ?? "" }
    }

    /// The word on the main button.
    var verb: String {
        guard let tool else { return "" }
        if asking { return "Yes, do it" }
        if tool.kind == "js" { return ["paste": app == nil ? "Copy" : "Paste", "speak": "Read it", "file": "Save"][KDBoxStore.shared.out(tool)] ?? "Copy" }
        if tool.kind == "ai" { return answer.isEmpty ? "Write it" : KDBoxStore.shared.out(tool) == "copy" || app == nil ? "Copy" : "Paste" }
        return tool.kind == "web" ? "Open" : "Do it"
    }

    func go() {
        guard let tool, !busy else { return }
        let store = KDBoxStore.shared, out = store.out(tool)
        if !tool.ask.isEmpty, !asking { asking = true; return }
        // The answer is there: this press puts it somewhere.
        if !answer.isEmpty, tool.kind == "js" && tool.live || tool.kind == "ai" || tool.kind == "mac" || tool.kind == "file" {
            let text = answer, app = self.app
            store.used(tool); close()
            KDBoxDo.deliver(tool, KDBoxDo.Made(text: text), out: out == "show" ? (tool.kind == "ai" && app != nil ? "paste" : "copy") : out, app: app)
            return
        }
        if KDBoxDo.needsFiles(tool), input.files.isEmpty { choose(files: tool); return }
        asking = false
        busy = true; problem = ""
        turn += 1
        let mine = turn, app = self.app, files = input.files, values = self.values
        // Things that move windows, take pictures of the screen or open another app must not have this window in front.
        let hides = tool.kind == "web" || tool.kind == "mac" && tool.out != "show"
        if hides { close() }
        Task { @MainActor in
            let made = await KDBoxDo.work(tool, values, files: files, app: app)
            if hides { if !made.missing { store.used(tool) }; KDBoxDo.deliver(tool, made, out: out, app: app); return }
            guard mine == turn, on, self.tool?.id == tool.id else { if made.problem == nil { KDBoxDo.deliver(tool, made, out: out, app: app) }; return }
            busy = false
            if let wrong = made.problem {
                if wrong == KDHands.problem { close(); KDBoxDo.deliver(tool, made, out: out, app: app) } else if wrong == "cannotWrite" { close(); KDAideRunner.shared.cannotWrite {} } else { problem = wrong }
                return
            }
            store.used(tool)
            if !made.files.isEmpty || made.text == nil { close(); KDBoxDo.deliver(tool, made, out: out, app: app); return }
            answer = made.text ?? ""
        }
    }

    func copy() { guard !answer.isEmpty else { return }; KDBoxDo.copy(answer); close(); PillCenter.shared.done("Copied") }

    /// The Mac's own window for choosing files.
    func choose(files tool: KDBoxTool) {
        let hint = tool.fields.first?.hint ?? "any", chooser = NSOpenPanel()
        chooser.canChooseDirectories = hint == "folder" || hint == "any"
        chooser.canChooseFiles = hint != "folder"
        chooser.allowsMultipleSelection = true
        chooser.prompt = "Use"
        chooser.message = KDBoxStore.shared.name(tool) + ": choose " + KDBoxFiles.wants(hint)
        if hint == "folder" { chooser.directoryURL = KDBoxFiles.downloads }
        chooser.level = NSWindow.Level(rawValue: window.level.rawValue + 1)
        NSApp.activate(ignoringOtherApps: true)
        guard chooser.runModal() == .OK else { window.makeKeyAndOrderFront(nil); return }
        use(chooser.urls)
        window.makeKeyAndOrderFront(nil)
    }

    /// The page of this tool, with everything that can be changed about it.
    func edit() {
        guard let tool else { return }
        close()
        KDLibrary.shared.show(tool.id)
    }

    /// For the page test.
    func preview(_ words: String, tool id: String = "", values: [String: String] = [:], text: String = "", blind: Bool = false) {
        input = KDBoxInput(text: text, selected: !text.isEmpty && !blind, blind: blind)
        app = nil
        if let one = KDToolBox.tool(id) { choose(one, KDBoxDo.fill(one, values, input)) } else { tool = nil; query = words; search() }
        show()
    }
}

// MARK: - Looks

struct KDBoxPanelView: View {
    @ObservedObject var panel: KDBoxPanel
    @ObservedObject private var store = KDBoxStore.shared

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if let tool = panel.tool { KDBoxForm(panel: panel, tool: tool).id(tool.id) } else { list }
            }
            .background(PillLook.panel)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 1))
            .shadow(color: .black.opacity(0.36), radius: 16, y: 7)
            .scaleEffect(panel.on ? 1 : 0.98, anchor: .top).opacity(panel.on ? 1 : 0)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
        .onDrop(of: [.fileURL], isTargeted: nil) { items in
            for item in items { _ = item.loadObject(ofClass: URL.self) { url, _ in if let url { DispatchQueue.main.async { MainActor.assumeIsolated { panel.use(panel.input.files.filter { $0 != url } + [url]) } } } } }
            return true
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            KDBoxSearch(text: $panel.query)
            if !KDBoxChip.line(panel.input).isEmpty { KDBoxChip(input: panel.input).padding(.horizontal, 20).padding(.bottom, 12) }
            if panel.input.blind {
                HStack(spacing: 12) {
                    Text("KeyDo cannot see what you select yet. It needs one permission.").font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(Butter.onCoral).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button { panel.close(); KDHands.turnOn() } label: { Text("Turn on").font(ZervaFonts.text(13.5, .bold)).foregroundStyle(PillLook.cream).padding(.horizontal, 13).frame(height: 30).background(PillLook.panel, in: RoundedRectangle(cornerRadius: 9, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.kdPress)
                }
                .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 8).background(PillLook.coral, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).padding(.horizontal, 16).padding(.bottom, 12)
            }
            Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
            if panel.rows.isEmpty {
                Text("No tool has that name. Try one word, such as \u{201C}pdf\u{201D} or \u{201C}window\u{201D}.").font(ZervaFonts.text(14)).foregroundStyle(PillLook.cream).padding(20)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(panel.rows.enumerated()), id: \.element.id) { index, tool in
                                KDBoxRow(tool: tool, chosen: index == panel.selected, run: { panel.pick(tool) }).id(tool.id)
                            }
                        }
                        .padding(8)
                    }
                    .scrollIndicators(.never)
                    .frame(height: min(392, CGFloat(panel.rows.count) * 46 + 14))
                    .onChange(of: panel.selected) { _, now in if panel.rows.indices.contains(now) { scroll.scrollTo(panel.rows[now].id) } }
                }
            }
        }
    }
}

private struct KDBoxSearch: View {
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .semibold)).foregroundStyle(PillLook.coral)
            TextField("What do you need?", text: $text, prompt: Text("What do you need?").foregroundColor(PillLook.quiet)).textFieldStyle(.plain).font(ZervaFonts.text(20, .medium)).foregroundStyle(PillLook.cream).focused($focused)
        }
        .padding(.horizontal, 20).frame(height: 62)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { focused = true } }
    }
}

/// What the tool will work on: the first words, or the files.
struct KDBoxChip: View {
    var input: KDBoxInput

    static func line(_ input: KDBoxInput) -> String {
        if !input.files.isEmpty { return input.files.count == 1 ? input.files[0].lastPathComponent : "\(input.files.count) files: " + input.files.prefix(3).map(\.lastPathComponent).joined(separator: ", ") }
        let words = input.text.split(whereSeparator: \.isWhitespace).prefix(16).joined(separator: " ")
        return words.isEmpty ? "" : (words.count > 84 ? words.prefix(84) + "\u{2026}" : words)
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: input.files.isEmpty ? "text.cursor" : "doc").font(.system(size: 11, weight: .semibold))
            Text(input.selected ? "Selected" : "Copied").font(ZervaFonts.text(12.5, .bold))
            Text(Self.line(input)).font(ZervaFonts.text(12.5)).lineLimit(1).truncationMode(.tail)
        }
        .foregroundStyle(PillLook.cream).padding(.horizontal, 11).frame(height: 28).background(Color.white.opacity(0.11), in: Capsule())
    }
}

private struct KDBoxRow: View {
    var tool: KDBoxTool
    var chosen: Bool
    var run: () -> Void
    @ObservedObject private var store = KDBoxStore.shared
    @State private var hovering = false

    var body: some View {
        Button(action: run) {
            HStack(spacing: 12) {
                if tool.site != nil { KDBoxIcon(tool: tool, size: 30) } else { Image(systemName: tool.symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(PillLook.coral).frame(width: 30, height: 30).background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous)) }
                Text(store.name(tool)).font(ZervaFonts.text(15, .semibold)).foregroundStyle(PillLook.cream).lineLimit(1)
                // An app's name alone does not say what a press does.
                if tool.site != nil { Text(tool.line).font(ZervaFonts.text(14)).foregroundStyle(PillLook.quiet).lineLimit(1) }
                Spacer(minLength: 8)
                if store.liked(tool) { Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(PillLook.quiet) }
                if chosen || store.of(tool).keys != nil { Text(store.of(tool).keys?.label ?? store.code(tool)).font(ZervaFonts.text(12, .medium)).foregroundStyle(PillLook.quiet).lineLimit(1) }
                if chosen { Image(systemName: "return").font(.system(size: 11, weight: .bold)).foregroundStyle(PillLook.coral) }
            }
            .padding(.horizontal, 10).frame(height: 44)
            .background(Color.white.opacity(chosen ? 0.14 : hovering ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
        .accessibilityLabel(store.name(tool))
    }
}

/// One tool: its boxes, its answer, and one main button.
struct KDBoxForm: View {
    @ObservedObject var panel: KDBoxPanel
    var tool: KDBoxTool
    @ObservedObject private var store = KDBoxStore.shared

    private var boxes: [KDBoxField] { tool.fields.filter { $0.kind != "files" } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Button { panel.back() } label: { Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold)).foregroundStyle(PillLook.cream).frame(width: 32, height: 32).background(Color.white.opacity(0.10), in: Circle()).contentShape(Circle()) }
                    .buttonStyle(.plain).help("All tools").accessibilityLabel("All tools")
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.name(tool)).font(ZervaFonts.text(19, .bold)).tracking(-0.4).foregroundStyle(PillLook.cream).lineLimit(1)
                    if !tool.line.isEmpty { Text(tool.line).font(ZervaFonts.text(13)).foregroundStyle(PillLook.quiet).lineLimit(1) }
                }
                Spacer(minLength: 8)
                Button { store.change(tool) { $0.liked = $0.liked == true ? nil : true } } label: { Image(systemName: store.liked(tool) ? "star.fill" : "star").font(.system(size: 14, weight: .semibold)).foregroundStyle(store.liked(tool) ? PillLook.coral : PillLook.cream).frame(width: 32, height: 32).contentShape(Rectangle()) }
                    .buttonStyle(.plain).help("Favourite").accessibilityLabel(store.liked(tool) ? "Remove from favourites" : "Add to favourites")
                Button { panel.close() } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(PillLook.cream).frame(width: 32, height: 32).contentShape(Rectangle()) }.buttonStyle(.plain).help("Close").accessibilityLabel("Close")
            }
            if KDBoxDo.needsFiles(tool) { files }
            if !boxes.isEmpty { KDBoxFields(fields: boxes, values: $panel.values, dark: true, first: tool.takesText && !(panel.values["text"] ?? "").isEmpty ? boxes.dropFirst().first?.id : boxes.first?.id) }
            if panel.asking { Text(tool.ask).font(ZervaFonts.text(15, .semibold)).foregroundStyle(PillLook.cream).fixedSize(horizontal: false, vertical: true) }
            if !panel.problem.isEmpty { Label(panel.problem, systemImage: "exclamationmark.circle.fill").font(ZervaFonts.text(14, .semibold)).foregroundStyle(PillLook.coral).fixedSize(horizontal: false, vertical: true) }
            if !panel.answer.isEmpty { answer }
            HStack(spacing: 10) {
                Button { panel.go() } label: {
                    HStack(spacing: 8) { if panel.busy { ProgressView().controlSize(.small).tint(Butter.onCoral) }; Text(panel.busy ? "Working" : panel.verb) }
                        .font(ZervaFonts.text(14.5, .bold)).foregroundStyle(Butter.onCoral).padding(.horizontal, 18).frame(height: 40).background(PillLook.coral, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(panel.busy)
                if panel.asking { quiet("No") { panel.back() } } else if !panel.answer.isEmpty, panel.verb != "Copy" { quiet("Copy") { panel.copy() } }
                Spacer(minLength: 8)
                Button { panel.edit() } label: { Image(systemName: "slider.horizontal.3").font(.system(size: 14, weight: .semibold)).foregroundStyle(PillLook.cream).frame(width: 40, height: 40).background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle()) }
                    .buttonStyle(.plain).help("Change this tool").accessibilityLabel("Change this tool")
            }
        }
        .padding(20)
    }

    private func quiet(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).font(ZervaFonts.text(14, .bold)).foregroundStyle(PillLook.cream).padding(.horizontal, 15).frame(height: 40).background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain)
    }

    private var files: some View {
        HStack(spacing: 10) {
            Image(systemName: panel.input.files.isEmpty ? "arrow.down.doc" : "doc.on.doc").font(.system(size: 16, weight: .semibold)).foregroundStyle(PillLook.coral)
            Text(panel.input.files.isEmpty ? "Drop " + KDBoxFiles.wants(tool.fields.first?.hint ?? "any") + " here" : KDBoxChip.line(panel.input)).font(ZervaFonts.text(14.5, .semibold)).foregroundStyle(PillLook.cream).lineLimit(1)
            Spacer(minLength: 8)
            quiet(panel.input.files.isEmpty ? "Choose" : "Change") { panel.choose(files: tool) }
        }
        .padding(.leading, 16).padding(.trailing, 10).frame(height: 60)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.30), style: StrokeStyle(lineWidth: 1, dash: panel.input.files.isEmpty ? [6, 5] : [])))
    }

    private var answer: some View {
        let words = panel.answer, short = words.count < 26 && !words.contains("\n")
        return ScrollView {
            Text(words).font(short ? ZervaFonts.display(34) : ZervaFonts.text(16, .medium)).tracking(short ? -1 : 0).lineSpacing(short ? 0 : 4).foregroundStyle(PillLook.cream).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(16)
        }
        .scrollIndicators(.never)
        .frame(height: short ? 74 : min(236, 34 + CGFloat(words.components(separatedBy: "\n").reduce(0) { $0 + max(1, Int((Double($1.count) / 62).rounded(.up))) }) * 23.5))
        .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityLabel("Result: " + words)
    }
}

// MARK: - Boxes to fill in, the same in the window, on the page and in a routine

struct KDBoxFields: View {
    var fields: [KDBoxField]
    @Binding var values: [String: String]
    var dark = false
    var first: String?
    @FocusState private var focus: String?

    private var ink: Color { dark ? PillLook.cream : Butter.cocoa }
    private var soft: Color { dark ? PillLook.quiet : Butter.inkMuted }
    private var ground: Color { dark ? Color.white.opacity(0.10) : Butter.surface }

    private func small(_ field: KDBoxField) -> Bool { ["number", "time", "colour"].contains(field.kind) || field.kind == "date" }
    /// Short boxes sit next to each other.
    private var lines: [[KDBoxField]] {
        var out: [[KDBoxField]] = []
        for field in fields { if small(field), let last = out.last, last.count < 3, last.allSatisfy(small) { out[out.count - 1].append(field) } else { out.append([field]) } }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .top, spacing: 12) { ForEach(line) { field in box(field) } }
            }
        }
        .onAppear { if let first { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { focus = first } } }
    }

    private func text(_ field: KDBoxField) -> Binding<String> { Binding(get: { values[field.id] ?? "" }, set: { values[field.id] = $0 }) }

    @ViewBuilder private func box(_ field: KDBoxField) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(field.name).font(ZervaFonts.text(12.5, .semibold)).foregroundStyle(soft)
            if let choices = field.choices, choices.count <= 6, choices.joined().count < 62 {
                HStack(spacing: 6) {
                    ForEach(choices, id: \.self) { choice in
                        let on = (values[field.id] ?? "") == choice
                        Button { values[field.id] = choice } label: {
                            Text(choice).font(ZervaFonts.text(13, .semibold)).lineLimit(1).foregroundStyle(on ? (dark ? PillLook.ink : Butter.chosenInk) : ink).padding(.horizontal, 12).frame(height: 32)
                                .background(on ? (dark ? PillLook.cream : Butter.chosen) : (dark ? Color.white.opacity(0.10) : Butter.tile), in: RoundedRectangle(cornerRadius: 9, style: .continuous)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            } else if let choices = field.choices {
                Menu { ForEach(choices, id: \.self) { choice in Button(choice) { values[field.id] = choice } } } label: {
                    HStack { Text(values[field.id] ?? "Pick one").lineLimit(1); Spacer(minLength: 6); Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)) }
                        .font(ZervaFonts.text(14.5, .medium)).foregroundStyle(ink).padding(.horizontal, 12).frame(height: 36).background(ground, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).overlay(edge(false)).contentShape(Rectangle())
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            } else if field.kind == "text" {
                TextEditor(text: text(field)).font(ZervaFonts.text(14.5)).foregroundStyle(ink).scrollContentBackground(.hidden).focused($focus, equals: field.id)
                    .padding(.horizontal, 7).padding(.vertical, 8).frame(height: 92).background(ground, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).overlay(edge(focus == field.id))
            } else {
                HStack(spacing: 8) {
                    if field.kind == "colour" { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Self.colour(values[field.id] ?? "")).frame(width: 20, height: 20).overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(ink.opacity(0.4), lineWidth: 1)) }
                    if KDBoxStore.secret(field) { SecureField("", text: text(field)).focused($focus, equals: field.id) } else { TextField("", text: text(field), prompt: Text(Self.example(field)).foregroundColor(soft)).focused($focus, equals: field.id) }
                }
                .textFieldStyle(.plain).font(ZervaFonts.text(14.5, .medium)).foregroundStyle(ink).padding(.horizontal, 12).frame(height: 36)
                .background(ground, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).overlay(edge(focus == field.id))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func edge(_ on: Bool) -> some View { RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(on ? (dark ? PillLook.coral : Butter.cocoa) : (dark ? Color.white.opacity(0.24) : Butter.cocoa.opacity(0.35)), lineWidth: on ? 1.5 : 1) }
    private static func example(_ field: KDBoxField) -> String { ["number": "0", "date": "5 March 2027", "time": "9:30", "colour": "#FF7A45", "app": "Safari"][field.kind] ?? "" }
    static func colour(_ words: String) -> Color {
        let raw = words.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard raw.count == 6, let value = UInt32(raw, radix: 16) else { return .clear }
        return Color(red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }
}
