// Smart find for the browser: say what you are looking for in plain words, with limits ("an image edit model under 20 credits").
// Search the site: turns the request into searches limited to the site's domain. Ask this page: reads the page you are on and points
// to the items that match, and jumps to them. It uses your own AI key when there is one; without a key it still finds words on the page.
// The page text is sent to your AI model only when you press the button.
import SwiftUI
import WebKit

struct SiteHit: Identifiable {
    let id = UUID()
    var title: String
    var why: String
    var url: String
    var find: String
}

struct SmartLink: Identifiable {
    let id = UUID()
    var label: String
    var url: String
}

enum SmartFindEngine {
    static var hasKey: Bool {
        let profile = currentProfile
        return !(KeyStore.load(account: profile.keyAccount) ?? "").isEmpty
    }

    private static var currentProfile: CollectionAIModelProfile {
        let profiles = AIModelProfileStore.load()
        let selectedID = UserDefaults.standard.string(forKey: "ezmeSelectedAIModelProfile") ?? UserDefaults.standard.string(forKey: "ezmeCollectionSelectedProfile") ?? CollectionAIModelProfile.starter.id
        return profiles.first(where: { $0.id == selectedID }) ?? .starter
    }

    @MainActor static func ask(_ prompt: String, tokens: Int) async throws -> String {
        let profile = currentProfile
        let key = KeyStore.load(account: profile.keyAccount) ?? ""
        return try await SharedAIClient.generate(profile: profile, key: key, prompt: prompt, maxTokens: tokens)
    }

    /// The first JSON value in an AI answer, tolerating text or code fences around it.
    static func json(in text: String) -> Any? {
        let opens: [Character] = ["{", "["]
        guard let start = text.firstIndex(where: { opens.contains($0) }) else { return nil }
        let closer: Character = text[start] == "{" ? "}" : "]"
        guard let end = text.lastIndex(of: closer), end > start else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(text[start...end].utf8))
    }

    static func siteSearchURL(domain: String, phrase: String) -> String {
        let query = "site:" + domain + " " + phrase
        return "https://www.google.com/search?q=" + (query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query)
    }

    private static let stop: Set<String> = ["the", "and", "for", "with", "find", "show", "that", "this", "under", "below", "over", "above", "less", "than", "more", "from", "into", "which", "what", "where", "any", "all", "give", "get", "me", "a", "an", "of", "in", "on", "to", "is", "are", "i", "want"]

    /// Without an AI key: the lines of the page that contain the most words of the request.
    static func keywordHits(query: String, pageText: String) -> [SiteHit] {
        let words = query.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count > 2 && !stop.contains($0) }
        guard !words.isEmpty else { return [] }
        var scored: [(Int, String)] = []
        for line in pageText.components(separatedBy: .newlines) {
            let clean = line.trimmingCharacters(in: .whitespaces)
            if clean.count < 4 || clean.count > 200 { continue }
            let lowered = clean.lowercased()
            let score = words.filter { lowered.contains($0) }.count
            if score > 0 { scored.append((score, clean)) }
        }
        return scored.sorted { $0.0 > $1.0 }.prefix(8).map { SiteHit(title: $0.1, why: "Matches \($0.0) of your words", url: "", find: String($0.1.prefix(60))) }
    }
}

@MainActor
final class SmartFindModel: ObservableObject {
    let webView: WKWebView
    let domain: String
    let openTab: (String) -> Void
    @Published var query = ""
    /// Search the whole site, including its subdomains (example.com), or only the page's own host.
    @Published var wholeSite = true
    @Published var useAI = SmartFindEngine.hasKey
    @Published var hits: [SiteHit] = []
    @Published var links: [SmartLink] = []
    @Published var status = "Say what you are looking for. For example: an image edit model under 20 credits."
    @Published var busy = false

    init(webView: WKWebView, openTab: @escaping (String) -> Void) {
        self.webView = webView
        self.openTab = openTab
        var host = webView.url?.host ?? ""
        if host.hasPrefix("www.") { host = String(host.dropFirst(4)) }
        self.domain = host
    }

    /// The main domain of the host: docs.shop.example.com becomes example.com, news.bbc.co.uk becomes bbc.co.uk.
    var rootDomain: String {
        let parts = domain.split(separator: ".").map(String.init)
        guard parts.count > 2 else { return domain }
        let second: Set<String> = ["co", "com", "org", "net", "gov", "ac", "edu"]
        let keep = (parts[parts.count - 1].count == 2 && second.contains(parts[parts.count - 2])) ? 3 : 2
        return parts.suffix(keep).joined(separator: ".")
    }

    /// What the searches are limited to.
    var scope: String { wholeSite ? rootDomain : domain }

    // MARK: Search the site

    func searchSite() {
        let request = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !request.isEmpty, !domain.isEmpty else { status = "Open a website first, then ask."; return }
        hits = []; links = []
        guard useAI, SmartFindEngine.hasKey else {
            links = [SmartLink(label: request, url: SmartFindEngine.siteSearchURL(domain: scope, phrase: request)), SmartLink(label: "The site's own search", url: "https://" + domain + "/search?q=" + (request.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? request))]
            status = "Searches limited to \(scope)\(wholeSite && scope != domain ? " and its subdomains" : ""). Add an AI key for smarter searches that use your limits."
            return
        }
        busy = true; status = "Working out the best searches\u{2026}"
        Task {
            defer { busy = false }
            do {
                let prompt = "The person is browsing the website \(scope). They want: \"\(request)\".\nWrite up to 4 short web-search phrases that would find it on that site, using the words the site itself would use, and keep any limit they gave (price, credits, date, size) as words in at least one phrase. Reply with JSON only: {\"phrases\":[\"...\"],\"note\":\"one short sentence on how to check the limit on the page\"}"
                let answer = try await SmartFindEngine.ask(prompt, tokens: 400)
                guard let object = SmartFindEngine.json(in: answer) as? [String: Any], let phrases = object["phrases"] as? [String], !phrases.isEmpty else { status = "The AI did not return searches. Try again, or turn off Smart (AI)."; return }
                links = phrases.prefix(4).map { SmartLink(label: $0, url: SmartFindEngine.siteSearchURL(domain: scope, phrase: $0)) }
                links.append(SmartLink(label: "The site's own search", url: "https://" + domain + "/search?q=" + (request.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? request)))
                status = (object["note"] as? String) ?? "Open a search to see the results."
            } catch { status = "The AI could not answer: \(error.localizedDescription)" }
        }
    }

    // MARK: Ask this page

    private func readPage() async -> (text: String, links: [String]) {
        let script = "JSON.stringify({text:(document.body?document.body.innerText:'').slice(0,12000),links:Array.from(document.querySelectorAll('a[href]')).slice(0,200).map(a=>((a.innerText||a.title||'').trim().slice(0,80)+' | '+a.href)).filter(x=>x.length>12)})"
        let raw: Any? = await withCheckedContinuation { continuation in webView.evaluateJavaScript(script) { value, _ in continuation.resume(returning: value) } }
        guard let string = raw as? String, let object = (try? JSONSerialization.jsonObject(with: Data(string.utf8))) as? [String: Any] else { return ("", []) }
        return ((object["text"] as? String) ?? "", (object["links"] as? [String]) ?? [])
    }

    func askPage() {
        let request = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !request.isEmpty else { return }
        hits = []; links = []
        busy = true; status = "Reading the page\u{2026}"
        Task {
            defer { busy = false }
            let page = await readPage()
            if page.text.isEmpty { status = "KeyDo could not read this page. Wait for it to load and try again."; return }
            guard useAI, SmartFindEngine.hasKey else {
                hits = SmartFindEngine.keywordHits(query: request, pageText: page.text)
                status = hits.isEmpty ? "No line on this page has those words." : "Lines on this page with your words. Add an AI key to also use limits such as a price or credits."
                return
            }
            status = "Asking your AI model\u{2026}"
            do {
                let prompt = "A person is on the web page \(webView.url?.absoluteString ?? domain) and wants: \"\(request)\".\nFrom the page text and links below, find up to 8 items that match, and obey any limit they gave (price, credits, date, size): leave out items that break a limit, and say why each one fits. Reply with JSON only, an array: [{\"title\":\"...\",\"why\":\"...\",\"url\":\"one of the links below or empty\",\"find\":\"an exact short piece of text copied from the page, at most 60 characters, that locates the item\"}]. Reply [] if nothing matches.\n\nPAGE TEXT:\n\(page.text)\n\nLINKS:\n\(page.links.joined(separator: "\n"))"
                let answer = try await SmartFindEngine.ask(prompt, tokens: 1500)
                guard let array = SmartFindEngine.json(in: answer) as? [[String: Any]] else { status = "The AI did not return a list. Try again."; return }
                var found: [SiteHit] = []
                for entry in array.prefix(8) {
                    let title = (entry["title"] as? String) ?? ""
                    if title.isEmpty { continue }
                    found.append(SiteHit(title: title, why: (entry["why"] as? String) ?? "", url: (entry["url"] as? String) ?? "", find: (entry["find"] as? String) ?? ""))
                }
                hits = found
                status = hits.isEmpty ? "Nothing on this page matches. Try Search the site." : "\(hits.count) matches. Show on page jumps to the spot. Check any limit on the page itself: the AI can misread."
            } catch { status = "The AI could not answer: \(error.localizedDescription)" }
        }
    }

    func show(_ hit: SiteHit) {
        guard !hit.find.isEmpty, let data = try? JSONSerialization.data(withJSONObject: [hit.find]), let literal = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("(function(){var t=\(literal)[0];window.getSelection().removeAllRanges();return window.find(t,false,false,true,false,false,false);})()") { [weak self] value, _ in
            DispatchQueue.main.async { if (value as? Bool) == false { self?.status = "That text is not on the page any more." } }
        }
    }
}

@MainActor
enum BrowserSmartFind {
    private static var window: NSWindow?

    static func start(webView: WKWebView?, openTab: @escaping (String) -> Void) {
        guard let webView else { NSSound.beep(); return }
        window?.close()
        let model = SmartFindModel(webView: webView, openTab: openTab)
        let host = NSHostingController(rootView: SmartFindView(model: model, close: { window?.close(); window = nil }).keyDoThemed())
        let panel = NSWindow(contentViewController: host)
        panel.title = "Smart find"
        panel.styleMask = [.titled, .closable, .resizable]
        panel.setContentSize(NSSize(width: 560, height: 560))
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.center()
        window = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }
}

struct SmartFindView: View {
    @ObservedObject var model: SmartFindModel
    var close: () -> Void

    private func hitRow(_ hit: SiteHit) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(hit.title).font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
                if !hit.why.isEmpty { Text(hit.why).font(KeyDoType.small).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 6)
            if !hit.find.isEmpty { Button("Show on page") { model.show(hit) }.buttonStyle(.bordered) }
            if !hit.url.isEmpty { Button("Open") { model.openTab(hit.url) }.buttonStyle(.borderedProminent).tint(Butter.coral) }
        }
        .padding(10).background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Smart find").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
            Text(model.domain.isEmpty ? "Open a website first." : "On " + model.domain).font(KeyDoType.small).foregroundStyle(Butter.inkMuted)
            if !model.domain.isEmpty {
                Toggle(model.rootDomain == model.domain ? "Include subdomains of \(model.rootDomain)" : "Whole site and all subdomains (\(model.rootDomain))", isOn: $model.wholeSite)
                    .toggleStyle(.kdSwitch).controlSize(.small).font(KeyDoType.small).foregroundStyle(Butter.cocoa)
                    .help("On: search example.com and every subdomain such as docs.example.com. Off: only this page's own host.")
            }
            TextField("What are you looking for? Add limits like price or credits", text: $model.query)
                .textFieldStyle(.plain).font(KeyDoType.body).foregroundStyle(Butter.cocoa)
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.cocoa.opacity(0.2)))
                .onSubmit { model.searchSite() }
            HStack(spacing: 8) {
                Button { model.searchSite() } label: { Label("Search the site", systemImage: "magnifyingglass") }
                    .buttonStyle(.borderedProminent).tint(Butter.coral).disabled(model.busy || model.query.trimmingCharacters(in: .whitespaces).isEmpty)
                Button { model.askPage() } label: { Label("Ask this page", systemImage: "doc.text.magnifyingglass") }
                    .buttonStyle(.bordered).disabled(model.busy || model.query.trimmingCharacters(in: .whitespaces).isEmpty)
                Toggle("Smart (AI)", isOn: $model.useAI).toggleStyle(.kdSwitch).controlSize(.small).disabled(!SmartFindEngine.hasKey)
                    .help(SmartFindEngine.hasKey ? "Uses your own AI key" : "Add an AI key in API configuration to turn this on")
                Spacer()
                if model.busy { ProgressView().controlSize(.small) }
            }
            Text(model.status).font(KeyDoType.small).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(model.links) { link in
                        Button { model.openTab(link.url) } label: {
                            HStack { Image(systemName: "arrow.up.right.square"); Text(link.label).lineLimit(2).multilineTextAlignment(.leading); Spacer() }
                                .font(KeyDoType.body).foregroundStyle(Butter.cocoa).padding(10)
                                .background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }.buttonStyle(.kdPress)
                    }
                    ForEach(model.hits) { hitRow($0) }
                }
            }
            HStack { Text("The page text goes to your AI model only when you press a button with Smart (AI) on.").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted); Spacer(); Button("Close") { close() } }
        }
        .padding(16).background(Butter.cream)
        .environment(\.colorScheme, Butter.scheme)
    }
}
