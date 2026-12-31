// Send to Claude: hands a shortcut or a clipboard item, with your own instruction, to the Claude app.
// Text and the instruction are put in Claude's message box. Pictures and files cannot travel in a link,
// so they are placed on the clipboard and you press Command V in Claude to attach them.
// Nothing is sent by KeyDo itself: you read it in Claude and press send there. Claude then does the action
// (for example "send this to Zoho CRM") with the connectors you have set up in Claude.
import SwiftUI
import AppKit

enum ClaudeHandoff {
    private static let recentKey = "keydoClaudeInstructions"
    /// Longest message put into the link. Longer text goes along as an attached .txt file instead.
    private static let linkLimit = 3500

    static let ideas = ["Send this to Zoho CRM", "Add this to my calendar", "Summarise this", "Draft a reply to this", "Save this to Google Drive"]

    static var recent: [String] { UserDefaults.standard.stringArray(forKey: recentKey) ?? [] }

    static func remember(_ instruction: String) {
        let clean = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        var list = recent.filter { $0.caseInsensitiveCompare(clean) != .orderedSame }
        list.insert(clean, at: 0)
        UserDefaults.standard.set(Array(list.prefix(8)), forKey: recentKey)
    }

    /// True when the Claude app is installed (it handles claude:// links).
    static var appInstalled: Bool {
        guard let probe = URL(string: "claude://claude.ai/new") else { return false }
        return NSWorkspace.shared.urlForApplication(toOpen: probe) != nil
    }

    @MainActor static func send(instruction: String, text: String, filePaths: [String], image: NSImage?) -> String {
        let note = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        remember(note)

        var attachments: [URL] = filePaths.map { URL(fileURLWithPath: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
        var message = note
        if body.count <= linkLimit {
            if !body.isEmpty { message += (message.isEmpty ? "" : "\n\n") + body }
        } else {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("KeyDo-text-\(UUID().uuidString.prefix(6)).txt")
            if (try? body.write(to: file, atomically: true, encoding: .utf8)) != nil { attachments.append(file) }
            message += (message.isEmpty ? "" : "\n\n") + "The text is in the attached file."
        }

        var attachedCount = attachments.count
        let board = NSPasteboard.general
        if let image = image, attachments.isEmpty {
            board.clearContents(); board.writeObjects([image]); attachedCount = 1
        } else {
            var urls = attachments
            if let image = image, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
                let file = FileManager.default.temporaryDirectory.appendingPathComponent("KeyDo-picture-\(UUID().uuidString.prefix(6)).png")
                if (try? png.write(to: file)) != nil { urls.append(file) }
            }
            attachedCount = urls.count
            if !urls.isEmpty { board.clearContents(); board.writeObjects(urls as [NSURL]) }
        }
        if attachedCount > 0 { KeyDoClipboard.shared.ignoreCurrentPasteboard() }

        var parts = URLComponents()
        parts.queryItems = [URLQueryItem(name: "q", value: message)]
        let query = parts.percentEncodedQuery ?? ""
        let native = appInstalled
        let address = (native ? "claude://claude.ai/new?" : "https://claude.ai/new?") + query
        guard let url = URL(string: address) else { return "Could not open Claude." }
        NSWorkspace.shared.open(url)

        var line = native ? "Opened in the Claude app." : "The Claude app was not found, so claude.ai opened in your browser."
        if attachedCount > 0 { line += " Press \u{2318}V in Claude to attach \(attachedCount == 1 ? "the file" : "the \(attachedCount) files")." }
        line += " Check it and press send."
        return line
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
            Button { open.toggle() } label: { Label("Send to Claude", systemImage: "paperplane") }.buttonStyle(.kdBordered)
        } else {
            Button { open.toggle() } label: {
                Image(systemName: "paperplane.circle.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.burnt)
            }.buttonStyle(.kdPress)
        }
    }
    var body: some View {
        trigger
        .help("Send to Claude with an instruction")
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

    private var summary: String {
        var items: [String] = []
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { items.append("text") }
        if image != nil { items.append("a picture") }
        if !filePaths.isEmpty { items.append("\(filePaths.count) file\(filePaths.count == 1 ? "" : "s")") }
        return items.isEmpty ? "Nothing to send yet." : "Sending " + items.joined(separator: " and ") + " to Claude."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "paperplane.circle.fill").font(.system(size: 20)).foregroundStyle(Butter.burnt)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Send to Claude").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                    Text(summary).font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                }
            }
            Divider()
            Text("What should Claude do with it?").font(KeyDoType.small).foregroundStyle(Butter.cocoa)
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
                Text("Claude does the action with the connectors you set up in Claude.").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                Spacer(minLength: 6)
                Button { go() } label: {
                    Text("Send to Claude").font(KeyDoType.small.weight(.semibold)).foregroundStyle(Color(red: 0.1, green: 0.08, blue: 0.07))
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
