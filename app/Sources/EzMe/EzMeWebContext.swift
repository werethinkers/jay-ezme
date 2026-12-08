// Website details for the Prompt Builder and Clipboard: when a link is shared, KeyDo reads the page (title, description,
// headings, the main text) so the prompt knows what it is about. LinkedIn does not allow programs to read its pages, so
// KeyDo uses your own LinkedIn data export (Connections.csv, Profile.csv) and anything you paste.
import SwiftUI
import AppKit

struct WebDetails {
    var url: String
    var title = ""
    var site = ""
    var summary = ""
    var headings = [String]()
    var text = ""
    var note = ""

    /// A block that can be added to a prompt.
    var promptBlock: String {
        var lines = ["Details from \(url):"]
        if !title.isEmpty { lines.append("Title: " + title) }
        if !site.isEmpty { lines.append("Site: " + site) }
        if !summary.isEmpty { lines.append("About: " + summary) }
        if !headings.isEmpty { lines.append("Sections: " + headings.joined(separator: " | ")) }
        if !text.isEmpty { lines.append("Main text: " + text) }
        if !note.isEmpty { lines.append(note) }
        return lines.joined(separator: "\n")
    }
}

enum WebContext {
    static func firstLink(in text: String) -> String? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let ns = text as NSString
        for match in detector.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length)) {
            if let url = match.url, let scheme = url.scheme, scheme.hasPrefix("http") { return url.absoluteString }
        }
        return nil
    }

    static func isLinkedIn(_ link: String) -> Bool { (URL(string: link)?.host ?? "").lowercased().contains("linkedin.com") }

    static func fetch(_ link: String) async -> WebDetails {
        var details = WebDetails(url: link)
        if isLinkedIn(link) {
            if let person = await LinkedInBook.shared.lookup(link: link) {
                details.title = person.name
                details.summary = [person.position, person.company].filter { !$0.isEmpty }.joined(separator: " at ")
                details.note = "From your imported LinkedIn connections" + (person.connectedOn.isEmpty ? "." : ", connected " + person.connectedOn + ".")
            } else {
                details.note = "LinkedIn does not allow reading profiles. Paste the profile text into the prompt, or import your LinkedIn export in the Daily Brief page so KeyDo knows your connections."
            }
            return details
        }
        guard let url = URL(string: link) else { details.note = "That link could not be read."; return details }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode >= 400 { details.note = "The site answered with error \(http.statusCode), so only the link is known."; return details }
            let capped = data.prefix(1_500_000)
            let html = String(data: capped, encoding: .utf8) ?? String(decoding: capped, as: UTF8.self)
            return parse(html, link: link)
        } catch {
            details.note = "The site could not be reached from this Mac."
            return details
        }
    }

    private static func firstMatch(_ pattern: String, in html: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return "" }
        let ns = html as NSString
        guard let match = regex.firstMatch(in: html, options: [], range: NSRange(location: 0, length: ns.length)), match.numberOfRanges > 1 else { return "" }
        return clean(ns.substring(with: match.range(at: 1)))
    }

    private static func allMatches(_ pattern: String, in html: String, limit: Int) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return [] }
        let ns = html as NSString
        var found = [String]()
        for match in regex.matches(in: html, options: [], range: NSRange(location: 0, length: ns.length)) where match.numberOfRanges > 1 {
            let text = clean(ns.substring(with: match.range(at: 1)))
            if text.count > 2, !found.contains(text) { found.append(text) }
            if found.count >= limit { break }
        }
        return found
    }

    private static func clean(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        for (entity, plain) in [("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&#x27;", "'")] { text = text.replacingOccurrences(of: entity, with: plain) }
        return text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func meta(_ name: String, in html: String) -> String {
        let first = firstMatch("<meta[^>]+(?:name|property)=[\"']\(name)[\"'][^>]*content=[\"']([^\"']*)[\"']", in: html)
        if !first.isEmpty { return first }
        return firstMatch("<meta[^>]+content=[\"']([^\"']*)[\"'][^>]*(?:name|property)=[\"']\(name)[\"']", in: html)
    }

    private static func parse(_ html: String, link: String) -> WebDetails {
        var details = WebDetails(url: link)
        let ogTitle = meta("og:title", in: html)
        details.title = ogTitle.isEmpty ? firstMatch("<title[^>]*>(.*?)</title>", in: html) : ogTitle
        details.site = meta("og:site_name", in: html)
        let described = meta("description", in: html)
        details.summary = described.isEmpty ? meta("og:description", in: html) : described
        details.headings = allMatches("<h[12][^>]*>(.*?)</h[12]>", in: html, limit: 8)
        var body = html
        for tag in ["script", "style", "noscript", "svg", "nav", "footer", "header", "form"] {
            body = body.replacingOccurrences(of: "<\(tag)[^>]*>.*?</\(tag)>", with: " ", options: [.regularExpression, .caseInsensitive])
        }
        let paragraphs = allMatches("<(?:p|li)[^>]*>(.*?)</(?:p|li)>", in: body, limit: 40).filter { $0.count > 40 }
        var text = paragraphs.joined(separator: " ")
        if text.count < 200 { text = clean(body) }
        details.text = String(text.prefix(2500))
        if details.title.isEmpty, details.summary.isEmpty, details.text.isEmpty { details.note = "The page has no readable text (it may need you to sign in)." }
        return details
    }
}

// MARK: - LinkedIn export

struct LinkedInPerson: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var url: String = ""
    var email: String = ""
    var company: String = ""
    var position: String = ""
    var connectedOn: String = ""
}

struct LinkedInMine: Codable, Equatable {
    var name = ""
    var headline = ""
    var summary = ""
    var industry = ""
}

@MainActor final class LinkedInBook: ObservableObject {
    static let shared = LinkedInBook()
    @Published private(set) var people: [LinkedInPerson] = []
    @Published private(set) var mine = LinkedInMine()

    private var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("KeyDo/LinkedIn", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    init() {
        if let data = try? Data(contentsOf: folder.appendingPathComponent("connections.json")), let list = try? JSONDecoder().decode([LinkedInPerson].self, from: data) { people = list }
        if let data = try? Data(contentsOf: folder.appendingPathComponent("me.json")), let item = try? JSONDecoder().decode(LinkedInMine.self, from: data) { mine = item }
    }

    /// Read a LinkedIn export file: Connections.csv or Profile.csv. Returns a line about what was found.
    func importFile(_ url: URL) -> String {
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return "That file could not be read." }
        let rows = Self.parseCSV(raw)
        guard let headerIndex = rows.firstIndex(where: { $0.contains("First Name") }) else { return "This does not look like a LinkedIn export file (no First Name column)." }
        let header = rows[headerIndex]
        func value(_ row: [String], _ name: String) -> String {
            guard let index = header.firstIndex(of: name), index < row.count else { return "" }
            return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let body = rows.dropFirst(headerIndex + 1).filter { $0.count > 1 }
        if header.contains("Headline") {
            guard let row = body.first else { return "The profile file is empty." }
            mine = LinkedInMine(name: (value(row, "First Name") + " " + value(row, "Last Name")).trimmingCharacters(in: .whitespaces), headline: value(row, "Headline"), summary: value(row, "Summary"), industry: value(row, "Industry"))
            if let data = try? JSONEncoder().encode(mine) { try? data.write(to: folder.appendingPathComponent("me.json"), options: .atomic) }
            return "Your LinkedIn profile was read: " + (mine.headline.isEmpty ? mine.name : mine.headline)
        }
        var list = [LinkedInPerson]()
        for row in body {
            let name = (value(row, "First Name") + " " + value(row, "Last Name")).trimmingCharacters(in: .whitespaces)
            if name.isEmpty { continue }
            list.append(LinkedInPerson(name: name, url: value(row, "URL"), email: value(row, "Email Address"), company: value(row, "Company"), position: value(row, "Position"), connectedOn: value(row, "Connected On")))
        }
        people = list
        if let data = try? JSONEncoder().encode(list) { try? data.write(to: folder.appendingPathComponent("connections.json"), options: .atomic) }
        return "\(list.count) LinkedIn connections were imported."
    }

    func lookup(link: String) -> LinkedInPerson? {
        let wanted = Self.slug(link)
        if wanted.isEmpty { return nil }
        return people.first { Self.slug($0.url) == wanted }
    }

    func find(name: String) -> LinkedInPerson? {
        let wanted = name.lowercased().trimmingCharacters(in: .whitespaces)
        if wanted.count < 3 { return nil }
        return people.first { $0.name.lowercased() == wanted }
    }

    func forget() {
        people = []; mine = LinkedInMine()
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("connections.json"))
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("me.json"))
    }

    private static func slug(_ link: String) -> String {
        let text = link.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard let range = text.range(of: "/in/") else { return "" }
        return String(text[range.upperBound...]).components(separatedBy: CharacterSet(charactersIn: "/?#")).first ?? ""
    }

    /// A small CSV reader that understands quoted fields and line breaks inside quotes.
    static func parseCSV(_ text: String) -> [[String]] {
        var rows = [[String]](), row = [String](), field = "", quoted = false
        let chars = Array(text)
        var index = 0
        while index < chars.count {
            let c = chars[index]
            if quoted {
                if c == "\"" {
                    if index + 1 < chars.count, chars[index + 1] == "\"" { field.append("\""); index += 1 } else { quoted = false }
                } else { field.append(c) }
            } else if c == "\"" { quoted = true }
            else if c == "," { row.append(field); field = "" }
            else if c == "\n" || c == "\r\n" { row.append(field); field = ""; rows.append(row); row = [] }
            else if c == "\r" { }
            else { field.append(c) }
            index += 1
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }
}

// MARK: - "Add website details" chip in the Prompt Builder

struct WebDetailsChip: View {
    @Binding var text: String
    var onNotice: (String) -> Void
    @State private var busy = false

    var body: some View {
        if let link = WebContext.firstLink(in: text), !text.contains("Details from " + link) {
            Button { Task { await add(link) } } label: {
                HStack(spacing: 6) {
                    if busy { ProgressView().controlSize(.small) } else { Image(systemName: WebContext.isLinkedIn(link) ? "person.crop.rectangle" : "globe").font(.system(size: 13, weight: .semibold)) }
                    Text("Read website").font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(Butter.cocoa).padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(Color(wishHex: "#3B9BFF").opacity(0.28)))
                .overlay(Capsule().strokeBorder(Color(wishHex: "#3B9BFF").opacity(0.7), lineWidth: 1))
            }
            .buttonStyle(.plain).disabled(busy)
            .help(WebContext.isLinkedIn(link) ? "Add what KeyDo knows about this LinkedIn profile (from your export) to the prompt" : "Read this page and add its title, summary and main text to the prompt, so the AI knows what it is about")
        }
    }

    private func add(_ link: String) async {
        busy = true
        let details = await WebContext.fetch(link)
        let block = details.promptBlock
        text = text.trimmingCharacters(in: .whitespacesAndNewlines) + "\n\n" + block
        onNotice(details.note.isEmpty ? "Website details added to the prompt." : details.note)
        busy = false
    }
}
