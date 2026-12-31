// Send to an AI site (Claude by default): hands a shortcut, a clipboard item or a collection record, with your own instruction,
// to Claude, ChatGPT or any site in Prompt Builder's list. It goes through the same sender as Prompt Builder: the site opens in
// KeyDo's side panel, the words are typed, every picture and file is attached and send is pressed.
import SwiftUI
import AppKit

enum ClaudeHandoff {
    private static let recentKey = "keydoClaudeInstructions"
    static let ideas = ["Send this to Zoho CRM", "Add this to my calendar", "Summarise this", "Draft a reply to this", "Save this to Google Drive"]

    static var recent: [String] { UserDefaults.standard.stringArray(forKey: recentKey) ?? [] }

    static func remember(_ instruction: String) {
        let clean = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        var list = recent.filter { $0.caseInsensitiveCompare(clean) != .orderedSame }
        list.insert(clean, at: 0)
        UserDefaults.standard.set(Array(list.prefix(8)), forKey: recentKey)
    }

    private static let targetKey = "keydoSendTarget"
    static var targetName: String {
        get { UserDefaults.standard.string(forKey: targetKey) ?? "Claude" }
        set { UserDefaults.standard.set(newValue, forKey: targetKey) }
    }
    /// The sites the person sends to (the same list as Prompt Builder).
    static func targets() -> [PromptTarget] {
        let all = PromptTargets.load()
        let shown = all.filter { !$0.url.isEmpty }
        return shown.isEmpty ? PromptTargets.defaults : shown
    }

    /// Sends the instruction, the text and every picture or file to the site in KeyDo's side panel, the same way Prompt Builder does:
    /// it types the words, attaches the media and presses send.
    @MainActor static func send(instruction: String, text: String, filePaths: [String], image: NSImage?) -> String {
        let note = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        remember(note)

        var paths: [String] = filePaths.filter { FileManager.default.fileExists(atPath: $0) }
        var message = note
        if !body.isEmpty { message += (message.isEmpty ? "" : "\n\n") + body }
        if let image = image, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("KeyDo-picture-\(UUID().uuidString.prefix(6)).png")
            if (try? png.write(to: file)) != nil { paths.append(file.path) }
        }
        guard !message.isEmpty || !paths.isEmpty else { return "There is nothing to send yet. Write an instruction first." }

        let list = targets()
        let target = list.first { $0.name == targetName } ?? list.first { $0.name == "Claude" } ?? list[0]
        NotificationCenter.default.post(name: .keydoSendPrompt, object: PromptDispatchRequest(target: target, prompt: message, files: paths))
        let media = paths.isEmpty ? "" : " with \(paths.count) attached file\(paths.count == 1 ? "" : "s")"
        return "Opening \(target.name) in the side panel and sending\(media)\u{2026}"
    }
}

/// A small button for a shortcut row or a clipboard row. Opens a box to write what Claude should do.
struct ClaudeSendButton: View {
    var text: String = ""
    var filePaths: [String] = []
    var image: NSImage? = nil
    /// True for the big pages: a bordered button with words. False for a small icon in a row.
    var labelled = false
    @State private var open = false
    @ViewBuilder private var trigger: some View {
        if labelled {
            Button { open.toggle() } label: { Label("Send to AI", systemImage: "paperplane") }.buttonStyle(.kdBordered)
        } else {
            Button { open.toggle() } label: {
                Image(systemName: "paperplane.circle.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.burnt)
            }.buttonStyle(.kdPress)
        }
    }
    var body: some View {
        trigger
        .help("Send this, with an instruction, to Claude, ChatGPT or another AI site in the side panel")
        .popover(isPresented: $open, arrowEdge: .bottom) {
            ClaudeSendPanel(text: text, filePaths: filePaths, image: image, close: { open = false })
        }
    }
}

struct ClaudeSendPanel: View {
    let text: String
    let filePaths: [String]
    let image: NSImage?
    var close: () -> Void
    @State private var instruction = ""
    @State private var result = ""
    @State private var site = ClaudeHandoff.targetName

    private var summary: String {
        var items: [String] = []
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { items.append("text") }
        if image != nil { items.append("a picture") }
        if !filePaths.isEmpty { items.append("\(filePaths.count) file\(filePaths.count == 1 ? "" : "s")") }
        return items.isEmpty ? "Nothing to send yet." : "Sending " + items.joined(separator: " and ") + "."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "paperplane.circle.fill").font(.system(size: 20)).foregroundStyle(Butter.burnt)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Send to an AI site").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                    Text(summary).font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                }
            }
            Divider()
            HStack(spacing: 6) {
                Text("Send to").font(KeyDoType.small).foregroundStyle(Butter.cocoa)
                Picker("", selection: $site) {
                    ForEach(ClaudeHandoff.targets(), id: \.name) { Text($0.name).tag($0.name) }
                }.labelsHidden().fixedSize().onChange(of: site) { _ in ClaudeHandoff.targetName = site }
                Spacer()
            }
            Text("What should it do with this?").font(KeyDoType.small).foregroundStyle(Butter.cocoa)
            TextField("For example: send this to Zoho CRM as a new lead", text: $instruction, axis: .vertical)
                .lineLimit(2...4).textFieldStyle(.plain).font(KeyDoType.body).foregroundStyle(Butter.cocoa)
                .padding(8).background(Butter.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Butter.cocoa.opacity(0.2), lineWidth: 1))
                .onSubmit { go() }
            let chips: [String] = Array((ClaudeHandoff.recent + ClaudeHandoff.ideas.filter { idea in !ClaudeHandoff.recent.contains(idea) }).prefix(6))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(chips, id: \.self) { chip in
                        Button { instruction = chip } label: {
                            Text(chip).font(KeyDoType.small).foregroundStyle(Butter.cocoa).lineLimit(1)
                                .padding(.horizontal, 9).padding(.vertical, 4).background(Capsule().fill(Butter.coral.opacity(0.25)))
                        }.buttonStyle(.kdPress)
                    }
                }
            }
            HStack {
                Text("Opens in the side panel and sends it, like Prompt Builder.").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                Spacer(minLength: 6)
                Button { go() } label: {
                    Text("Send to \(site)").font(KeyDoType.small.weight(.semibold)).foregroundStyle(Color(red: 0.1, green: 0.08, blue: 0.07))
                        .padding(.horizontal, 12).padding(.vertical, 6).background(Capsule().fill(Butter.coral))
                }.buttonStyle(.kdPress)
            }
            if !result.isEmpty { Text(result).font(KeyDoType.small).foregroundStyle(Butter.burnt).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(14).frame(width: 360)
        .background(Butter.cream)
    }

    private func go() {
        result = ClaudeHandoff.send(instruction: instruction, text: text, filePaths: filePaths, image: image)
    }
}
