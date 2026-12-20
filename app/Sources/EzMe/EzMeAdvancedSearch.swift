// Advanced search for the browser: type what you want, KeyDo searches only the website you are on (optionally its subdomains
// too) and lists the matching pages with their own links, so you can open the exact page. Results come from public search
// pages (DuckDuckGo, then Bing); only your query and the domain are sent, never the page you are viewing.
import SwiftUI
import WebKit

struct AdvancedHit: Identifiable, Hashable {
    let id = UUID()
    var title: String
    var url: String
    var snippet: String
    var why = ""
    var score = 0
    var host: String { URL(string: url)?.host ?? "" }
    var path: String { guard let u = URL(string: url) else { return url }; let p = u.path + (u.query.map { "?" + $0 } ?? ""); return p.isEmpty ? "/" : p }
}

enum AdvancedSearchEngine {
    private static func decode(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (a, b) in [("&amp;", "&"), ("&quot;", "\""), ("&#x27;", "'"), ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " ")] { t = t.replacingOccurrences(of: a, with: b) }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func matches(_ pattern: String, in text: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in (0..<m.numberOfRanges).map { i in m.range(at: i).location == NSNotFound ? "" : ns.substring(with: m.range(at: i)) } }
    }

    private static func fetch(_ urlString: String) async -> String? {
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func encode(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s }

    /// DuckDuckGo's plain page: result links are wrapped in a redirect whose `uddg` value is the real address.
    private static func duck(_ q: String) async -> [AdvancedHit] {
        guard let page = await fetch("https://html.duckduckgo.com/html/?q=" + encode(q)) else { return [] }
        let links = matches("<a[^>]*class=\"result__a\"[^>]*href=\"([^\"]+)\"[^>]*>(.*?)</a>", in: page)
        let snippets = matches("<a[^>]*class=\"result__snippet\"[^>]*>(.*?)</a>", in: page).map { decode($0[1]) }
        var out: [AdvancedHit] = []
        for (i, m) in links.enumerated() {
            var href = m[1].replacingOccurrences(of: "&amp;", with: "&")
            if href.hasPrefix("//") { href = "https:" + href }
            if let comps = URLComponents(string: href), let real = comps.queryItems?.first(where: { $0.name == "uddg" })?.value { href = real }
            guard href.hasPrefix("http") else { continue }
            out.append(AdvancedHit(title: decode(m[2]), url: href, snippet: i < snippets.count ? snippets[i] : ""))
        }
        return out
    }

    private static func bing(_ q: String) async -> [AdvancedHit] {
        guard let page = await fetch("https://www.bing.com/search?count=30&q=" + encode(q)) else { return [] }
        var out: [AdvancedHit] = []
        for block in matches("<li class=\"b_algo\"[^>]*>(.*?)</li>", in: page) {
            guard let a = matches("<h2[^>]*><a[^>]*href=\"([^\"]+)\"[^>]*>(.*?)</a>", in: block[1]).first else { continue }
            let snippet = matches("<p[^>]*>(.*?)</p>", in: block[1]).first.map { decode($0[1]) } ?? ""
            let href = a[1].replacingOccurrences(of: "&amp;", with: "&")
            if href.hasPrefix("http") { out.append(AdvancedHit(title: decode(a[2]), url: href, snippet: snippet)) }
        }
        return out
    }

    /// Search `domain` (and its subdomains when it is a root domain) for the phrase. Only pages whose host belongs to the domain are kept.
    static func search(domain: String, phrase: String, exact: Bool, fileType: String, pathContains: String) async -> (hits: [AdvancedHit], source: String) {
        var q = "site:" + domain + " " + (exact ? "\"" + phrase + "\"" : phrase)
        if !fileType.isEmpty { q += " filetype:" + fileType }
        if !pathContains.isEmpty { q += " inurl:" + pathContains }
        var found = await duck(q); var source = "DuckDuckGo"
        if found.isEmpty { found = await bing(q); source = "Bing" }
        var seen = Set<String>(); var kept: [AdvancedHit] = []
        for hit in found {
            guard let host = URL(string: hit.url)?.host?.lowercased() else { continue }
            guard host == domain || host.hasSuffix("." + domain) else { continue }
            let key = hit.url.split(separator: "#").first.map(String.init) ?? hit.url
            if seen.insert(key).inserted { kept.append(hit) }
        }
        return (kept, source)
    }
}

@MainActor
final class AdvancedSearchModel: ObservableObject {
    let domain: String
    let rootDomain: String
    let openTab: (String) -> Void
    @Published var query = ""
    @Published var wholeSite = true
    @Published var exact = false
    @Published var fileType = ""
    @Published var pathContains = ""
    @Published var hits: [AdvancedHit] = []
    @Published var busy = false
    @Published var status = "Type what you are looking for. Results are pages of this website only."
    @Published var hostFilter = ""
    /// Deep: reads the website itself (sitemap, pages, links) instead of one search page.
    @Published var deep = true
    @Published var useAI = SmartFindEngine.hasKey
    @Published var answer = ""

    init(webView: WKWebView, openTab: @escaping (String) -> Void) {
        self.openTab = openTab
        var host = (webView.url?.host ?? "").lowercased()
        if host.hasPrefix("www.") { host = String(host.dropFirst(4)) }
        domain = host
        let parts = host.split(separator: ".").map(String.init)
        let second: Set<String> = ["co", "com", "org", "net", "gov", "ac", "edu"]
        if parts.count > 2 { let keep = (parts[parts.count - 1].count == 2 && second.contains(parts[parts.count - 2])) ? 3 : 2; rootDomain = parts.suffix(keep).joined(separator: ".") } else { rootDomain = host }
    }

    var scope: String { wholeSite ? rootDomain : domain }
    var hosts: [String] { Array(Set(hits.map { $0.host })).sorted() }
    var shown: [AdvancedHit] { hostFilter.isEmpty ? hits : hits.filter { $0.host == hostFilter } }

    func run() {
        let phrase = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !phrase.isEmpty, !scope.isEmpty else { status = "Open a website first, then search."; return }
        busy = true; hits = []; hostFilter = ""; answer = ""; status = "Searching \(scope)\u{2026}"
        if deep {
            let scopeDeep = scope, wantAI = useAI
            Task {
                let out = await DeepSearch.run(scope: scopeDeep, request: phrase, useAI: wantAI, progress: { [weak self] text in self?.status = text })
                hits = out.hits; answer = out.answer; busy = false
                status = out.hits.isEmpty ? "Read \(out.pagesRead) pages of \(scopeDeep) and found nothing that matches. Try other words, or turn on subdomains." : "Read \(out.pagesRead) pages of \(scopeDeep); \(out.hits.count) match" + (out.hits.count == 1 ? "." : "es.") + (wantAI && SmartFindEngine.hasKey ? "" : " Add an AI key to have each page judged against your limits.")
            }
            return
        }
        let scopeNow = scope, ft = fileType.trimmingCharacters(in: .whitespaces).lowercased(), pc = pathContains.trimmingCharacters(in: .whitespaces), ex = exact
        Task {
            let result = await AdvancedSearchEngine.search(domain: scopeNow, phrase: phrase, exact: ex, fileType: ft, pathContains: pc)
            hits = result.hits; busy = false
            status = result.hits.isEmpty ? "No pages found on \(scopeNow). Try fewer words, turn off exact phrase, or include subdomains." : "\(result.hits.count) pages on \(scopeNow) (via \(result.source))."
        }
    }

    func copy(_ url: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(url, forType: .string) }
}

@MainActor
enum BrowserAdvancedSearch {
    private static var window: NSWindow?

    static func start(webView: WKWebView?, openTab: @escaping (String) -> Void) {
        guard let webView else { NSSound.beep(); return }
        window?.close()
        let model = AdvancedSearchModel(webView: webView, openTab: openTab)
        let host = NSHostingController(rootView: AdvancedSearchView(model: model, close: { window?.close(); window = nil }).keyDoThemed())
        let panel = NSWindow(contentViewController: host)
        panel.title = "Advanced search"
        panel.styleMask = [.titled, .closable, .resizable]
        panel.setContentSize(NSSize(width: 620, height: 640))
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.center()
        window = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }
}

struct AdvancedSearchView: View {
    @ObservedObject var model: AdvancedSearchModel
    var close: () -> Void

    private func field(_ placeholder: String, _ text: Binding<String>) -> some View {
        TextField(placeholder, text: text).textFieldStyle(.plain).font(KeyDoType.body).foregroundStyle(Butter.cocoa)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Butter.cocoa.opacity(0.2)))
    }

    private func row(_ hit: AdvancedHit) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(hit.title.isEmpty ? hit.url : hit.title).font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa).lineLimit(2)
            if !hit.why.isEmpty { Text(hit.why).font(KeyDoType.small).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true) }
            Text(hit.url).font(KeyDoType.small).foregroundStyle(Butter.coralInk).lineLimit(2).textSelection(.enabled)
            if !hit.snippet.isEmpty { Text(hit.snippet).font(KeyDoType.small).foregroundStyle(Butter.inkMuted).lineLimit(3) }
            HStack(spacing: 8) {
                Button("Open in new tab") { model.openTab(hit.url) }.buttonStyle(.borderedProminent).tint(Butter.coral).controlSize(.small)
                Button("Copy link") { model.copy(hit.url) }.buttonStyle(.bordered).controlSize(.small)
            }.padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(10)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Advanced search").font(KeyDoType.title).foregroundStyle(Butter.cocoa)
            Text(model.domain.isEmpty ? "Open a website first." : "Searching only " + model.scope).font(KeyDoType.small).foregroundStyle(Butter.inkMuted)
            if !model.domain.isEmpty && model.rootDomain != model.domain {
                Toggle("Whole site and all subdomains (\(model.rootDomain))", isOn: $model.wholeSite).toggleStyle(.kdSwitch).controlSize(.small).font(KeyDoType.small).foregroundStyle(Butter.cocoa)
            }
            field("What are you looking for?", $model.query).onSubmit { model.run() }
            HStack(spacing: 14) {
                Toggle("Deep search (reads the site's pages)", isOn: $model.deep).toggleStyle(.kdSwitch).controlSize(.small).font(KeyDoType.small).foregroundStyle(Butter.cocoa)
                    .help("Reads the sitemap and the pages themselves and follows links, in three rounds. Slower, much more thorough.")
                Toggle("AI judges the pages", isOn: $model.useAI).toggleStyle(.kdSwitch).controlSize(.small).font(KeyDoType.small).foregroundStyle(Butter.cocoa)
                    .disabled(!SmartFindEngine.hasKey || !model.deep).help(SmartFindEngine.hasKey ? "Uses your own AI key; short excerpts of the best pages are sent to it" : "Add an AI key in API configuration to turn this on")
                Spacer()
            }
            HStack(spacing: 8) {
                field("Link contains (e.g. blog)", $model.pathContains).frame(maxWidth: 200)
                field("File type (e.g. pdf)", $model.fileType).frame(maxWidth: 150)
                Toggle("Exact phrase", isOn: $model.exact).toggleStyle(.kdSwitch).controlSize(.small).font(KeyDoType.small).foregroundStyle(Butter.cocoa)
                Spacer()
            }
            HStack(spacing: 8) {
                Button { model.run() } label: { Label("Search", systemImage: "magnifyingglass") }
                    .buttonStyle(.borderedProminent).tint(Butter.coral).disabled(model.busy || model.query.trimmingCharacters(in: .whitespaces).isEmpty)
                if model.busy { ProgressView().controlSize(.small) }
                Spacer()
                if model.hosts.count > 1 {
                    Picker("Section", selection: $model.hostFilter) {
                        Text("All sections").tag("")
                        ForEach(model.hosts, id: \.self) { Text($0).tag($0) }
                    }.labelsHidden().frame(maxWidth: 220)
                }
            }
            Text(model.status).font(KeyDoType.small).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
            if !model.answer.isEmpty { Text(model.answer).font(KeyDoType.body).foregroundStyle(Butter.cocoa).padding(10).frame(maxWidth: .infinity, alignment: .leading).background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous)) }
            ScrollView { VStack(spacing: 8) { ForEach(model.shown) { row($0) } } }
            HStack { Text("Quick search sends only your words and the domain to a search engine. Deep search reads the site directly; only short excerpts go to your AI, when on.").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted); Spacer(); Button("Close") { close() } }
        }
        .padding(16).background(Butter.cream)
        .environment(\.colorScheme, Butter.scheme)
    }
}
