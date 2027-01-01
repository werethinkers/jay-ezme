// What you can say while the KeyDo browser is on screen: open a website, search, research, save information,
// save a shortcut, analyse the page, go back, reload. Anything else you say there is left alone, so talking about
// cards or anything else no longer opens websites by accident.
import SwiftUI
import AppKit
import WebKit

enum BrowserCommands {
    static let help = "In the browser say: open youtube, search red shoes, research solar panels, analyse this page, save this page, save the selection, go back."

    /// Words that mean a part of KeyDo itself. "open cards" opens Cards, not a website called cards.
    private static let keyDoPlaces: Set<String> = ["cards", "card", "wish", "wishstudio", "wish studio", "clipboard", "shortcuts", "shortcut", "collections", "collection",
        "tools", "today", "settings", "dashboard", "popup", "prompt builder", "video", "video editor", "marketplace", "market", "media", "keydo", "my files", "files", "ezmail", "reply"]

    private static let sites: [String: String] = [
        "google": "https://www.google.com", "gmail": "https://mail.google.com", "youtube": "https://www.youtube.com", "whatsapp": "https://web.whatsapp.com",
        "linkedin": "https://www.linkedin.com", "facebook": "https://www.facebook.com", "instagram": "https://www.instagram.com", "chatgpt": "https://chatgpt.com",
        "claude": "https://claude.ai", "gemini": "https://gemini.google.com", "github": "https://github.com", "amazon": "https://www.amazon.in", "flipkart": "https://www.flipkart.com",
        "crm": "https://kundkund.com/crm/", "my crm": "https://kundkund.com/crm/", "sampark": "https://kundkund.com/crm/", "zoho": "https://www.zoho.com", "drive": "https://drive.google.com", "google drive": "https://drive.google.com", "docs": "https://docs.google.com", "maps": "https://maps.google.com",
        "calendar": "https://calendar.google.com", "twitter": "https://x.com", "x": "https://x.com", "wikipedia": "https://www.wikipedia.org", "news": "https://news.google.com"]

    private static let fillers: Set<String> = ["please", "now", "keydo", "hey", "ok", "okay", "and", "then"]

    /// True when the phrase starts like a browser command, so the normal handling must leave it alone.
    static func isBrowserPhrase(_ words: [String]) -> Bool { parse(words) != nil }

    /// True for phrases the browser should simply ignore (ordinary talk). False for KeyDo's own commands, which carry on as before.
    static func shouldIgnore(_ words: [String]) -> Bool {
        let list = clean(words)
        guard let first = list.first else { return true }
        if ["organize", "organise", "open", "go", "close", "stop", "start", "show", "hide", "press", "click", "type", "scroll", "next", "previous", "pause", "resume", "switch"].contains(first) { return false }
        var at = 0
        while at < words.count { if VoiceGrammar.match(words, at: at) != nil { return false }; at += 1 }
        return true
    }

    private enum Command {
        case open(String), search(String), research(String), analyse(String), savePage, saveSelection, back, forward, reload, help
    }

    private static func clean(_ words: [String]) -> [String] {
        var list = words.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) }.filter { !$0.isEmpty }
        while let first = list.first, fillers.contains(first) { list.removeFirst() }
        return list
    }

    private static func parse(_ words: [String]) -> Command? {
        let list = clean(words)
        guard let first = list.first else { return nil }
        let rest = Array(list.dropFirst())
        let tail = rest.drop { ["for", "about", "on", "up", "the", "a", "an"].contains($0) }.joined(separator: " ")
        let all = list.joined(separator: " ")
        switch first {
        case "search", "google", "find":
            return tail.isEmpty ? nil : .search(tail)
        case "look":
            if rest.first == "up", !tail.isEmpty { return .search(tail) }
            return nil
        case "research":
            return tail.isEmpty ? nil : .research(tail)
        case "analyse", "analyze", "summarise", "summarize", "explain", "review":
            let what = rest.contains("page") || rest.contains("this") || rest.isEmpty ? "page" : tail
            return .analyse(what == "page" ? "" : what)
        case "open", "go", "visit", "launch":
            var target = rest
            if first == "go", target.first == "to" { target.removeFirst() }
            else if first == "go", target.first == "back" { return .back }
            else if first == "go", target.first == "forward" { return .forward }
            else if first == "go" { return nil }
            while let head = target.first, ["the", "website", "site", "page"].contains(head) { target.removeFirst() }
            let name = target.joined(separator: " ")
            if name.isEmpty || keyDoPlaces.contains(name) { return nil }
            return .open(name)
        case "save", "bookmark", "keep", "store", "remember":
            if all.contains("select") || all.contains("highlight") || all.contains("text") || all.contains("information") || all.contains("info") { return .saveSelection }
            return .savePage
        case "make", "create", "add":
            if all.contains("shortcut") { return all.contains("select") ? .saveSelection : .savePage }
            return nil
        case "back": return .back
        case "forward": return .forward
        case "reload", "refresh": return .reload
        case "help": return .help
        case "what":
            return all.contains("can i say") || all.contains("can you do") ? .help : nil
        default: return nil
        }
    }

    // MARK: Running

    @MainActor static func handle(_ words: [String]) async -> Bool {
        guard let command = parse(words) else { return false }
        let voice = KeyDoVoice.shared
        let web = BrowserVoice.visibleWebViews().first
        switch command {
        case .help:
            voice.note(help)
        case .open(let name):
            let url = address(for: name)
            post(url); voice.note("Opening \(name)")
        case .search(let query):
            post(searchURL(query)); voice.note("Searching for \(query)")
        case .research(let topic):
            post(searchURL(topic))
            send("Research \"\(topic)\" properly. Give a short summary, the key facts and figures, different points of view, and the sources you used with links.")
            voice.note("Researching \(topic)")
        case .analyse(let subject):
            guard let web else { voice.note("Open a page first, then say analyse this page."); return true }
            let info = await pageInfo(web, withText: true)
            let what = subject.isEmpty ? "this page" : subject
            send("Analyse \(what) for me.\n\nPage: \(info.title)\n\(info.url)\n\nGive the main points, anything important or unusual, and what I should do next.\n\nText of the page:\n\(info.text)")
            voice.note("Analysing the page")
        case .savePage:
            guard let web else { voice.note("Open a page first."); return true }
            let info = await pageInfo(web, withText: false)
            var entry = ClipboardEntry(text: "\(info.title)\n\(info.url)"); entry.title = info.title
            if let key = KeyDoClipboard.shared.addShortcut(entry) { voice.note("Saved this page as shortcut \(key)") } else { voice.note("Could not save the page") }
        case .saveSelection:
            guard let web else { voice.note("Open a page first."); return true }
            let info = await pageInfo(web, withText: false)
            let picked = info.selection.trimmingCharacters(in: .whitespacesAndNewlines)
            if picked.isEmpty { voice.note("Select some text on the page first, then say save the selection"); return true }
            var entry = ClipboardEntry(text: "\(picked)\n\nSource: \(info.title)\n\(info.url)"); entry.title = String(picked.prefix(40))
            if let key = KeyDoClipboard.shared.addShortcut(entry) { voice.note("Saved the selection as shortcut \(key)") } else { voice.note("Could not save the selection") }
        case .back: web?.goBack(); voice.note("Back")
        case .forward: web?.goForward(); voice.note("Forward")
        case .reload: web?.reload(); voice.note("Reloading")
        }
        return true
    }

    private static func post(_ address: String) {
        NotificationCenter.default.post(name: .ezmeOpenSite, object: nil, userInfo: ["url": address])
    }

    private static func encoded(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? text }
    private static func searchURL(_ query: String) -> String { "https://www.google.com/search?q=" + encoded(query) }

    private static func address(for name: String) -> String {
        let lower = name.lowercased()
        if let known = sites[lower] { return known }
        let joined = lower.replacingOccurrences(of: " dot ", with: ".").replacingOccurrences(of: " ", with: "")
        if joined.contains(".") { return "https://" + joined }
        return "https://www.\(joined).com"
    }

    @MainActor private static func send(_ prompt: String) {
        let list = ClaudeHandoff.targets()
        let target = list.first { $0.name == ClaudeHandoff.targetName } ?? list[0]
        NotificationCenter.default.post(name: .keydoSendPrompt, object: PromptDispatchRequest(target: target, prompt: prompt, files: []))
    }

    private struct PageInfo { var title = ""; var url = ""; var selection = ""; var text = "" }

    @MainActor private static func pageInfo(_ web: WKWebView, withText: Bool) async -> PageInfo {
        var info = PageInfo()
        info.title = web.title ?? ""
        info.url = web.url?.absoluteString ?? ""
        let script = "JSON.stringify({s:(window.getSelection()||'').toString().slice(0,6000),t:\(withText ? "(document.body?document.body.innerText:'').slice(0,9000)" : "''")})"
        let raw: Any? = await withCheckedContinuation { continuation in
            web.evaluateJavaScript(script) { value, _ in continuation.resume(returning: value) }
        }
        if let text = raw as? String, let data = text.data(using: .utf8), let object = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
            info.selection = object["s"] ?? ""
            info.text = object["t"] ?? ""
        }
        return info
    }
}
