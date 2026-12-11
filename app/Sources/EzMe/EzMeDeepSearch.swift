// Deep search for the browser's Advanced search: instead of trusting one search engine page, KeyDo reads the website itself.
// It turns the request into search terms (with your AI key, including synonyms), collects the site's pages from its sitemap,
// the search engines and the links on the pages it reads, then reads the most promising pages in three rounds, following
// links that look relevant. Pages are scored on their title, headings, address and text. With an AI key each top page is
// judged against the request, limits included (price, credits, date), and a short answer is written.
// Pages are fetched straight from the website to this Mac. Only the short excerpts of the best pages go to your AI model.
import SwiftUI

struct DeepPage {
    var url: String
    var title: String
    var heads: String
    var text: String
    var links: [(String, String)]
    var score: Int
}

enum DeepWork {
    static let skipExtensions: Set<String> = ["jpg", "jpeg", "png", "gif", "webp", "svg", "ico", "css", "js", "zip", "mp4", "mp3", "woff", "woff2", "ttf", "pdf", "xml", "json", "gz", "mov", "avi"]
    static let stop: Set<String> = ["the", "and", "for", "with", "find", "show", "that", "this", "under", "below", "over", "above", "less", "than", "more", "from", "into", "which", "what", "where", "any", "all", "give", "get", "me", "a", "an", "of", "in", "on", "to", "is", "are", "i", "want", "need", "looking", "best", "good"]
    static let hubWords = ["search", "products", "pricing", "price", "models", "catalog", "shop", "store", "blog", "docs", "all", "category", "collections", "explore", "browse", "tools"]

    static func words(_ text: String) -> [String] {
        text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count > 2 && !stop.contains($0) }
    }

    static func regex(_ pattern: String, _ text: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { i in m.range(at: i).location == NSNotFound ? "" : ns.substring(with: m.range(at: i)) }
        }
    }

    static func decode(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        for (a, b) in [("&amp;", "&"), ("&quot;", "\""), ("&#x27;", "'"), ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " ")] { t = t.replacingOccurrences(of: a, with: b) }
        return t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func get(_ urlString: String) async -> String? {
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,application/xml,text/plain", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request), let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
        let type = (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
        if !type.isEmpty && !type.contains("html") && !type.contains("xml") && !type.contains("text") { return nil }
        return String(decoding: data.prefix(700_000), as: UTF8.self)
    }

    /// Addresses listed in a site's sitemaps (robots.txt first, then the usual places), following sitemap indexes.
    static func sitemapURLs(host: String) async -> [String] {
        var queue: [String] = []
        if let robots = await get("https://" + host + "/robots.txt") {
            for line in robots.components(separatedBy: .newlines) where line.lowercased().hasPrefix("sitemap:") {
                queue.append(line.dropFirst(8).trimmingCharacters(in: .whitespaces))
            }
        }
        for guess in ["https://" + host + "/sitemap.xml", "https://www." + host + "/sitemap.xml", "https://" + host + "/sitemap_index.xml"] where !queue.contains(guess) { queue.append(guess) }
        var pages: [String] = []; var read = 0; var done = Set<String>()
        while !queue.isEmpty && read < 8 && pages.count < 4000 {
            let next = queue.removeFirst()
            if !done.insert(next).inserted { continue }
            guard let xml = await get(next) else { continue }
            read += 1
            for m in regex("<loc>\\s*(.*?)\\s*</loc>", xml) {
                let loc = m[1].replacingOccurrences(of: "&amp;", with: "&")
                if loc.lowercased().hasSuffix(".xml") || loc.lowercased().contains("sitemap") { if queue.count < 12 { queue.append(loc) } } else { pages.append(loc) }
            }
        }
        return pages
    }

    static func clean(_ url: String) -> String? {
        guard var c = URLComponents(string: url), let host = c.host, !host.isEmpty else { return nil }
        c.fragment = nil
        let ext = (c.path as NSString).pathExtension.lowercased()
        if skipExtensions.contains(ext) { return nil }
        return c.string
    }

    static func score(_ terms: [String], title: String, heads: String, url: String, text: String) -> Int {
        let t = title.lowercased(), h = heads.lowercased(), u = url.lowercased(), b = text.lowercased()
        var s = 0; var present = 0
        for w in terms {
            var hit = false
            if t.contains(w) { s += 6; hit = true }
            if h.contains(w) { s += 3; hit = true }
            if u.contains(w) { s += 3; hit = true }
            let c = b.components(separatedBy: w).count - 1
            if c > 0 { s += min(c, 5); hit = true }
            if hit { present += 1 }
        }
        if !terms.isEmpty && present == terms.count { s += 8 }
        return s
    }

    static func load(_ urlString: String, terms: [String]) async -> DeepPage? {
        guard let html = await get(urlString), html.contains("<") else { return nil }
        let title = regex("<title[^>]*>(.*?)</title>", html).first.map { decode($0[1]) } ?? ""
        var headParts = regex("<h[1-3][^>]*>(.*?)</h[1-3]>", html).map { decode($0[1]) }.filter { !$0.isEmpty }
        if let meta = regex("<meta[^>]+name=[\"']description[\"'][^>]+content=[\"']([^\"']*)", html).first { headParts.insert(decode(meta[1]), at: 0) }
        let heads = String(headParts.joined(separator: " | ").prefix(500))
        var body = html
        for tag in ["script", "style", "noscript", "svg", "head"] { body = body.replacingOccurrences(of: "<\(tag)[^>]*>.*?</\(tag)>", with: " ", options: [.regularExpression, .caseInsensitive]) }
        let text = String(decode(body).prefix(20000))
        var links: [(String, String)] = []
        if let base = URL(string: urlString) {
            for m in regex("<a\\s[^>]*href=[\"']([^\"'#][^\"']*)[\"'][^>]*>(.*?)</a>", html).prefix(300) {
                if let abs = URL(string: m[1], relativeTo: base)?.absoluteURL, abs.scheme?.hasPrefix("http") == true, let c = clean(abs.absoluteString) { links.append((c, String(decode(m[2]).prefix(80)))) }
            }
        }
        return DeepPage(url: urlString, title: title, heads: heads, text: text, links: links, score: score(terms, title: title, heads: heads, url: urlString, text: text))
    }

    static func excerpt(_ text: String, terms: [String]) -> String {
        let lower = text.lowercased(); let chars = Array(text)
        for w in terms {
            if let r = lower.range(of: w) {
                let i = lower.distance(from: lower.startIndex, to: r.lowerBound)
                let s = min(max(0, i - 140), chars.count); let e = min(chars.count, max(s, i + 260))
                return (s > 0 ? "\u{2026}" : "") + String(chars[s..<e]) + "\u{2026}"
            }
        }
        return String(text.prefix(260))
    }
}

@MainActor
enum DeepSearch {
    struct Outcome { var hits: [AdvancedHit]; var answer: String; var pagesRead: Int }

    static func run(scope: String, request: String, useAI: Bool, progress: @escaping (String) -> Void) async -> Outcome {
        let ai = useAI && SmartFindEngine.hasKey
        var terms = DeepWork.words(request)
        var phrases: [String] = [request]
        if ai {
            progress("Working out what to look for\u{2026}")
            let prompt = "The person is searching the website \(scope) for: \"\(request)\".\nReply with JSON only: {\"terms\":[up to 12 single lowercase words that pages about this would contain, including synonyms, without numbers or limits],\"phrases\":[up to 3 short web-search phrases]}"
            if let answer = try? await SmartFindEngine.ask(prompt, tokens: 400), let object = SmartFindEngine.json(in: answer) as? [String: Any] {
                if let t = object["terms"] as? [String] { terms = Array(Set(terms + t.map { $0.lowercased() }.filter { $0.count > 2 })) }
                if let p = object["phrases"] as? [String] { phrases += p.prefix(3) }
            }
        }
        guard !terms.isEmpty else { return Outcome(hits: [], answer: "Add a few more words to search for.", pagesRead: 0) }
        let termsNow = terms
        var frontier: [String: Int] = [:]
        var seen = Set<String>()
        func add(_ url: String, _ priority: Int) { if let c = DeepWork.clean(url) { frontier[c] = max(frontier[c] ?? -1, priority) } }

        progress("Reading the site's sitemap\u{2026}")
        for u in await DeepWork.sitemapURLs(host: scope) {
            guard let host = URL(string: u)?.host?.lowercased(), host == scope || host.hasSuffix("." + scope) else { continue }
            add(u, DeepWork.score(termsNow, title: "", heads: "", url: u, text: "") * 2)
        }
        progress("Asking search engines for pages of \(scope)\u{2026}")
        for phrase in phrases.prefix(4) {
            for hit in await AdvancedSearchEngine.search(domain: scope, phrase: phrase, exact: false, fileType: "", pathContains: "").hits { add(hit.url, 60) }
        }
        add("https://" + scope + "/", 5)
        add("https://www." + scope + "/", 5)

        var pages: [DeepPage] = []
        for round in 1...3 {
            let batch = frontier.filter { !seen.contains($0.key) }.sorted { $0.value > $1.value }.prefix(round == 1 ? 24 : 14).map { $0.key }
            if batch.isEmpty { break }
            progress("Reading \(batch.count) pages, round \(round) of 3 (\(pages.count) read so far)\u{2026}")
            for u in batch { seen.insert(u) }
            let fetched: [DeepPage] = await withTaskGroup(of: DeepPage?.self) { group in
                var out: [DeepPage] = []; var index = 0; var running = 0
                while index < batch.count || running > 0 {
                    while running < 6 && index < batch.count { let u = batch[index]; index += 1; running += 1; group.addTask { await DeepWork.load(u, terms: termsNow) } }
                    if let next = await group.next() { running -= 1; if let p = next { out.append(p) } } else { break }
                }
                return out
            }
            for page in fetched {
                pages.append(page)
                for (link, anchor) in page.links {
                    guard let host = URL(string: link)?.host?.lowercased(), host == scope || host.hasSuffix("." + scope), !seen.contains(link) else { continue }
                    let lowered = (anchor + " " + link).lowercased()
                    var priority = DeepWork.score(termsNow, title: anchor, heads: "", url: link, text: "") * 2
                    if DeepWork.hubWords.contains(where: { lowered.contains($0) }) { priority += 1 }
                    add(link, priority + (page.score > 0 ? 1 : 0))
                }
            }
        }
        let ranked = pages.filter { $0.score > 0 }.sorted { $0.score > $1.score }.prefix(14)
        if ranked.isEmpty { return Outcome(hits: [], answer: "", pagesRead: pages.count) }
        var hits = ranked.map { page -> AdvancedHit in
            var hit = AdvancedHit(title: page.title.isEmpty ? page.url : page.title, url: page.url, snippet: DeepWork.excerpt(page.text, terms: termsNow))
            hit.score = page.score
            return hit
        }
        guard ai else { return Outcome(hits: hits, answer: "", pagesRead: pages.count) }

        progress("Judging the best pages against your request\u{2026}")
        var list = ""
        for (i, hit) in hits.enumerated() { list += "[\(i)] \(hit.title) | \(hit.url) | \(String(((ranked[ranked.index(ranked.startIndex, offsetBy: i)]).heads + " \u{2026} " + hit.snippet).prefix(900)))\n" }
        let prompt = "The person is searching the website \(scope) for: \"\(request)\". Judge each page below against the request, including any limits they gave (price, credits, date, size). Only say yes when the page text shows it; say maybe when it is likely but a limit cannot be verified from the text.\n\(list)\nReply with JSON only: {\"answer\":\"2 or 3 plain sentences saying what was found and what could not be verified\",\"results\":[{\"i\":0,\"fit\":\"yes|maybe|no\",\"why\":\"one short sentence\"}]}"
        var answer = ""
        if let reply = try? await SmartFindEngine.ask(prompt, tokens: 1200), let object = SmartFindEngine.json(in: reply) as? [String: Any] {
            answer = (object["answer"] as? String) ?? ""
            if let results = object["results"] as? [[String: Any]] {
                var ordered: [AdvancedHit] = []
                for tier in ["yes", "maybe"] {
                    for r in results where (r["fit"] as? String)?.lowercased() == tier {
                        if let i = r["i"] as? Int, i >= 0, i < hits.count { var h = hits[i]; h.why = ((tier == "yes" ? "Matches: " : "Possible: ") + ((r["why"] as? String) ?? "")); ordered.append(h) }
                    }
                }
                if !ordered.isEmpty { hits = ordered } else { answer = answer.isEmpty ? "None of the pages read clearly matched. They are listed as the closest." : answer }
            }
        }
        return Outcome(hits: hits, answer: answer, pagesRead: pages.count)
    }
}
