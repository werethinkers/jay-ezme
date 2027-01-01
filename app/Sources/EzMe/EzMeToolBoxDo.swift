// EzMeToolBoxDo.swift
// Runs a tool of the library and puts the result where it belongs: at the cursor, on the clipboard, in a small window or in a file.
// The rules every tool keeps: a file is never changed, a new one is put next to it; a mail or a post is only prepared;
// anything that cannot be taken back asks first, in a routine too.
import SwiftUI
import AppKit

@MainActor enum KDBoxDo {
    struct Made {
        var text: String?
        var files: [URL] = []
        var image: NSImage?
        /// A few words that say what was done.
        var note = ""
        var problem: String?
        /// Only a box is still empty.
        var missing = false
        /// The island or another window already says it.
        var quiet = false
    }

    /// The places a result can go. The same list for every tool.
    static let places: [(id: String, name: String)] = [("paste", "Where my cursor is"), ("copy", "Copied"), ("show", "In a small window"), ("speak", "Read aloud"), ("file", "In a text file")]

    // MARK: Starting

    /// From a key, a short word, a sentence or the page. Opens the small window only when something is still missing or has to be seen.
    static func start(_ id: String, values: [String: String], input: KDBoxInput, app: NSRunningApplication?) {
        guard let tool = KDToolBox.tool(id) else { return }
        let given = fill(tool, values, input)
        let out = KDBoxStore.shared.out(tool)
        if !tool.ask.isEmpty || out == "show" && tool.kind != "ai" && !(tool.kind == "mac" && tool.fields.isEmpty) || tool.takesFiles && input.files.isEmpty && needsFiles(tool) { KDBoxPanel.shared.open(tool, values: given, input: input, app: app); return }
        KDBoxStore.shared.used(tool)
        if tool.kind == "ai" || tool.kind == "file" { PillCenter.shared.say(KDBoxStore.shared.name(tool) + "\u{2026}") }
        Task { @MainActor in
            let made = await work(tool, given, files: input.files, app: app)
            if made.missing { KDBoxPanel.shared.open(tool, values: given, input: input, app: app); return }
            deliver(tool, made, out: out, app: app)
        }
    }

    /// Over another app a tool for text only starts when there is something fresh to work on.
    static func hasWork(_ id: String, _ values: [String: String], in app: NSRunningApplication?) -> Bool {
        guard let tool = KDToolBox.tool(id) else { return false }
        if needsFiles(tool) { return app?.bundleIdentifier == "com.apple.finder" || !KDBoxInput.copied().files.isEmpty }
        guard tool.takesText, (values["text"] ?? "").isEmpty else { return true }
        return ClipboardAge.seconds <= 180 && !(NSPasteboard.general.string(forType: .string) ?? "").isEmpty
    }

    static func needsFiles(_ tool: KDBoxTool) -> Bool { tool.takesFiles && tool.fields.first?.hint != "none" }

    /// Puts the selected or copied words into the first box that wants them. What is opened on a website gets selected words only: something that was
    /// copied before, maybe a password, must never travel to a search or a chat without being seen. A copied link may stand in a box for links.
    static func fill(_ tool: KDBoxTool, _ values: [String: String], _ input: KDBoxInput) -> [String: String] {
        var all = values
        let words = input.text.trimmingCharacters(in: .newlines)
        guard !words.isEmpty else { return all }
        let sends = tool.kind == "web" && !input.selected
        if !sends, let first = tool.fields.first(where: { $0.kind == "text" || $0.id == "text" }), (all[first.id] ?? "").isEmpty, KDBoxStore.shared.of(tool).values?[first.id] == nil { all[first.id] = words } else if let link = tool.fields.first(where: { $0.id == "link" || $0.id == "site" }), (all[link.id] ?? "").isEmpty, words.count < 500, words.contains("."), !words.contains(" "), !words.contains("\n") { all[link.id] = words }
        return all
    }

    // MARK: Working

    /// WhatsApp, Spotify and Zoom open in their own app when it is on this Mac, instead of a page that asks for it first.
    static func nearest(_ url: URL, has: (String) -> Bool = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }) -> URL {
        let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        switch url.host ?? "" {
        case "wa.me" where has("net.whatsapp.WhatsApp"):
            var next = URLComponents(string: "whatsapp://send")
            next?.queryItems = [URLQueryItem(name: "phone", value: url.lastPathComponent)] + (parts?.queryItems ?? [])
            return next?.url ?? url
        case "open.spotify.com" where url.path.hasPrefix("/search/") && has("com.spotify.client"):
            return URL(string: "spotify:search:" + (url.lastPathComponent.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")) ?? url
        default: return url
        }
    }

    static func work(_ tool: KDBoxTool, _ values: [String: String], files: [URL], app: NSRunningApplication?, deep: Int = 0) async -> Made {
        let answer = KDToolBox.run(tool.id, values)
        if let error = answer["error"] as? String { return Made(problem: error, missing: answer["missing"] as? Bool ?? false) }
        guard let act = answer["act"] as? String else { return Made(text: answer["text"] as? String ?? "") }
        switch act {
        case "web":
            guard let address = answer["url"] as? String, let url = URL(string: address) else { return Made(problem: "That address does not work") }
            return NSWorkspace.shared.open(nearest(url)) ? Made(note: "Opened") : Made(problem: "No app on this Mac opens that")
        case "links":
            let links = (answer["urls"] as? [String] ?? []).compactMap { URL(string: $0) }
            for link in links { NSWorkspace.shared.open(link) }
            return Made(note: links.count == 1 ? "Opened" : "\(links.count) links opened")
        case "ai":
            guard KDWriter.able else { return Made(problem: "cannotWrite") }
            do {
                let text = try await KDWriter.write(answer["prompt"] as? String ?? "", maxTokens: 1800).replacingOccurrences(of: "**", with: "")
                return Made(text: unwrap(text))
            } catch { return Made(problem: String(error.localizedDescription.prefix(160))) }
        case "mac": return await KDBoxMac.run(answer, app: app)
        case "file":
            do { return try await KDBoxFiles.run(answer, files) } catch { return Made(problem: String(error.localizedDescription.prefix(200))) }
        case "chain":
            guard deep < 3, let raw = answer["steps"], let data = try? JSONSerialization.data(withJSONObject: raw), let steps = try? JSONDecoder().decode([KDBoxStep].self, from: data) else { return Made(problem: "This tool has no steps yet") }
            return await chain(steps, text: values["text"] ?? "", files: files, app: app, deep: deep + 1)
        default: return Made(problem: "This tool needs a newer KeyDo")
        }
    }

    /// Some models put the finished text in quotes. The person did not ask for those.
    private static func unwrap(_ text: String) -> String {
        var words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if words.hasPrefix("\"\"\""), words.hasSuffix("\"\"\""), words.count > 6 { words = String(words.dropFirst(3).dropLast(3)).trimmingCharacters(in: .whitespacesAndNewlines) }
        return words
    }

    /// Tools one after another. What one makes is what the next one works on.
    static func chain(_ steps: [KDBoxStep], text: String, files: [URL], app: NSRunningApplication?, deep: Int = 0) async -> Made {
        var words = text, papers = files, last = Made(problem: "There are no steps yet")
        for step in steps {
            guard let tool = KDToolBox.tool(step.tool) else { return Made(problem: "One of the tools is not here any more") }
            if !tool.ask.isEmpty, !(await agree(tool)) { return Made(problem: "Stopped, because you said no") }
            var values = step.values.filter { !$0.value.isEmpty }
            if let box = tool.fields.first(where: { $0.kind == "text" }), values[box.id] == nil, !words.isEmpty { values[box.id] = words }
            last = await work(tool, values, files: papers, app: app, deep: deep)
            if let problem = last.problem { return Made(problem: KDBoxStore.shared.name(tool) + ": " + (problem == "cannotWrite" ? "needs an AI key, see Settings, AI" : problem)) }
            if let made = last.text { words = made }
            if !last.files.isEmpty { papers = last.files }
        }
        return last
    }

    /// Asks before something that cannot be taken back.
    static func agree(_ tool: KDBoxTool) async -> Bool {
        await withCheckedContinuation { (next: CheckedContinuation<Bool, Never>) in
            var answered = false
            func say(_ yes: Bool) { guard !answered else { return }; answered = true; next.resume(returning: yes) }
            KDSheet.shared.show(KDBoxStore.shared.name(tool), text: tool.ask, buttons: [KDSheetButton(title: "Yes, do it", main: true, run: { say(true) }), KDSheetButton(title: "No", run: { say(false) })])
            Task { @MainActor in
                for _ in 0..<240 { try? await Task.sleep(nanoseconds: 500_000_000); if answered { return }; if !KDSheet.shared.on { break } }
                try? await Task.sleep(nanoseconds: 300_000_000)
                say(false)
            }
        }
    }

    // MARK: Putting it somewhere

    static func deliver(_ tool: KDBoxTool, _ made: Made, out: String, app: NSRunningApplication?) {
        let pill = PillCenter.shared
        if let problem = made.problem {
            if problem == "cannotWrite" { KDAideRunner.shared.cannotWrite {} } else if problem == KDHands.problem { KDHands.ask("KeyDo may not press keys on this Mac yet") } else { pill.say(problem) }
            return
        }
        if !made.files.isEmpty { filed(made); return }
        guard let text = made.text else { if !made.quiet { pill.done(made.note.isEmpty ? "Done" : made.note) }; return }
        switch out {
        case "show": KDSheet.shared.show(KDBoxStore.shared.name(tool), text: text, image: made.image, buttons: [KDSheetButton(title: "Copy", main: true, run: { copy(text); pill.done("Copied") }), KDSheetButton(title: "Paste", run: { paste(text, app) }), KDSheetButton(title: "Read it to me", stays: true, run: { KDSheet.shared.say(text) })])
        case "speak": Task { await KDVoiceOut.shared.say(text) }
        case "file":
            if let file = try? KDBoxFiles.save(text, named: KDBoxStore.shared.name(tool)) { filed(Made(files: [file])) } else { pill.say("The file could not be saved") }
        case "paste": paste(text, app)
        default: copy(text); pill.done("Copied")
        }
    }

    /// A tool and its values in one text, for the list at the cursor.
    static func pack(_ id: String, _ values: [String: String]) -> String { id + "\n" + ((try? JSONEncoder().encode(values)).map { String(decoding: $0, as: UTF8.self) } ?? "{}") }
    static func start(packed text: String, app: NSRunningApplication?) {
        let parts = text.split(separator: "\n", maxSplits: 1).map(String.init)
        guard let id = parts.first else { return }
        start(id, values: parts.count > 1 ? (try? JSONDecoder().decode([String: String].self, from: Data(parts[1].utf8))) ?? [:] : [:], input: KDBoxInput.copied(), app: app)
    }

    static func paste(_ text: String, _ app: NSRunningApplication?) {
        copy(text)
        guard let app, app.bundleIdentifier != Bundle.main.bundleIdentifier else { PillCenter.shared.done("Copied"); return }
        guard AXIsProcessTrusted() else { KDHands.ask("Copied. KeyDo may not paste yet"); return }
        KDKeys.paste(into: app) { PillCenter.shared.offer("Done", "Undo", stay: 4) { KDKeys.undo(in: app) } }
    }

    static func filed(_ made: Made) {
        let files = made.files
        let name = files.count == 1 ? files[0].lastPathComponent : "\(files.count) files"
        PillCenter.shared.offer(made.note.isEmpty ? name : made.note, "Show", stay: 6) { NSWorkspace.shared.activateFileViewerSelecting(files) }
    }

    static func copy(_ words: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(words, forType: .string) }
}

/// Runs one of the Mac's own command line programs, away from the main thread and with a limit.
enum KDShell {
    static func run(_ path: String, _ arguments: [String], in folder: URL? = nil, limit: Double = 60) async -> (code: Int32, out: String) {
        await withCheckedContinuation { (next: CheckedContinuation<(code: Int32, out: String), Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process(), pipe = Pipe()
                process.executableURL = URL(fileURLWithPath: path)
                process.arguments = arguments
                if let folder { process.currentDirectoryURL = folder }
                process.standardOutput = pipe
                process.standardError = pipe
                process.standardInput = FileHandle.nullDevice
                do { try process.run() } catch { next.resume(returning: (-1, error.localizedDescription)); return }
                let stop = DispatchWorkItem { if process.isRunning { process.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + limit, execute: stop)
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                stop.cancel()
                next.resume(returning: (process.terminationStatus, String(data: data, encoding: .utf8) ?? ""))
            }
        }
    }
}
