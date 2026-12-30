// EzMeGmail.swift
// Gmail as it is on the web, for people who do not use Apple Mail. Signed in once in KeyDo's browser. The mail goes from Google to this Mac and nowhere else;
// an AI sees a mail only when an answer to it is asked for. Nothing is sent without a press on Approve.
import SwiftUI
import WebKit

struct KDWebMail: Codable, Equatable {
    var id: String
    var sender: String
    var address: String
    var subject: String
    var peek: String
    var when: String
    var unread: Bool
    var asBrief: BriefMail { BriefMail(id: id, sender: sender, address: address, subject: subject, date: Date(), unread: unread, flagged: false) }
}

@MainActor final class KDGmail {
    static let shared = KDGmail()
    static let site = "https://mail.google.com/mail/u/0/"
    private lazy var web: WKWebView = {
        let setup = WKWebViewConfiguration()
        setup.websiteDataStore = .default()
        let page = WKWebView(frame: NSRect(x: 0, y: 0, width: 1200, height: 800), configuration: setup)
        page.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.4 Safari/605.1.15"
        KDRestingWindow.keepAwake(page)
        return page
    }()
    private lazy var window: KDRestingWindow = {
        let made = KDRestingWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800), styleMask: [.borderless], backing: .buffered, defer: false)
        made.isReleasedWhenClosed = false
        made.contentView = web
        return made
    }()
    private var busy = false
    private(set) var last: [KDWebMail] = []

    private func ask(_ script: String, _ values: [String: Any] = [:]) async -> String {
        await withCheckedContinuation { (next: CheckedContinuation<String, Never>) in
            web.callAsyncJavaScript(script, arguments: values, in: nil, in: .defaultClient) { result in
                if case .success(let value) = result { next.resume(returning: (value as? String) ?? "") } else { next.resume(returning: "error") }
            }
        }
    }
    private func until(_ test: String, _ values: [String: Any] = [:], seconds: Double) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if web.url?.host == "accounts.google.com" { return false }
            if await ask("return (" + test + ") ? 'yes' : 'no';", values) == "yes" { return true }
            try? await Task.sleep(nanoseconds: 350_000_000)
        }
        return false
    }

    /// The newest mails of the inbox. Nil when nobody is signed in or Gmail changed its page.
    func inbox(_ count: Int = 20) async -> [KDWebMail]? {
        guard !busy, await KDAccount.has("gmail") else { return nil }
        busy = true
        window.rest()
        defer { busy = false; window.orderOut(nil) }
        guard let url = URL(string: Self.site + "#inbox") else { return nil }
        web.load(URLRequest(url: url))
        try? await Task.sleep(nanoseconds: 800_000_000)
        if await until("document.querySelector('tr.zA')", seconds: 22) {
            let found = await ask("""
            return JSON.stringify([...document.querySelectorAll('tr.zA')].slice(0, count).map(row => {
              const all = [...row.querySelectorAll('.yW span[email]')], from = all[all.length - 1], id = row.querySelector('[data-legacy-thread-id]');
              return { id: id ? id.getAttribute('data-legacy-thread-id') : '', sender: from ? (from.getAttribute('name') || from.innerText) : '', address: from ? from.getAttribute('email') : '',
                subject: (row.querySelector('.bog')?.innerText || '').slice(0, 200), peek: (row.querySelector('.y2')?.innerText || '').replace(/^[\\s-]+/, '').slice(0, 200), when: row.querySelector('td.xW span')?.innerText || '', unread: row.classList.contains('zE') };
            }).filter(x => x.sender));
            """, ["count": count])
            if let list = try? JSONDecoder().decode([KDWebMail].self, from: Data(found.utf8)), !list.isEmpty { last = list; return list }
        }
        // The page looks different: Gmail's own small list of unread mail is still there.
        if let list = await feed() { last = list; return list }
        return nil
    }

    /// Gmail's list of unread mail. Small and quick, no page is loaded.
    func feed() async -> [KDWebMail]? {
        guard let url = URL(string: Self.site + "feed/atom") else { return nil }
        let mine = await KDAccount.cookies().filter { one in
            let place = one.domain.hasPrefix(".") ? String(one.domain.dropFirst()) : one.domain
            return (url.host ?? "") == place || (url.host ?? "").hasSuffix("." + place)
        }
        guard !mine.isEmpty else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.httpShouldHandleCookies = false
        for (name, value) in HTTPCookie.requestHeaderFields(with: mine) { request.setValue(value, forHTTPHeaderField: name) }
        guard let (data, answer) = try? await URLSession.shared.data(for: request), (answer as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return KDFeed.read(data)
    }

    /// The words of the newest message in one mail.
    func words(_ mail: KDWebMail) async -> String? {
        guard !busy, await enter(mail) else { return nil }
        defer { leave() }
        let text = await ask("const all = document.querySelectorAll('.a3s'); return all.length ? all[all.length - 1].innerText.slice(0, 5000) : '';")
        return text.isEmpty || text == "error" ? nil : text
    }
    private func enter(_ mail: KDWebMail) async -> Bool {
        guard mail.id.range(of: "^[0-9a-f]{10,}$", options: .regularExpression) != nil, let url = URL(string: Self.site + "#inbox/" + mail.id) else { return false }
        busy = true
        window.rest()
        // Gmail keeps earlier mails hidden in its page, so every mail is opened in a fresh one.
        web.loadHTMLString("", baseURL: nil)
        try? await Task.sleep(nanoseconds: 300_000_000)
        web.load(URLRequest(url: url))
        try? await Task.sleep(nanoseconds: 900_000_000)
        if await until("document.querySelector('.a3s')", seconds: 22) { return true }
        leave()
        return false
    }
    private func leave() { busy = false; window.orderOut(nil) }

    /// Sends an approved answer inside the same mail. False means: nothing is known to have been sent.
    func reply(_ mail: KDWebMail, _ text: String) async -> Bool {
        guard !busy, await enter(mail) else { return false }
        defer { leave() }
        let put = await ask("""
        const from = [...document.querySelectorAll('span[email]')].some(x => x.getAttribute('email') === address); if (!from) return 'none';
        const go = document.querySelector('span.ams.bkH'); if (!go) return 'none'; go.click();
        for (let i = 0; i < 40; i++) { await new Promise(k => setTimeout(k, 150)); const box = document.querySelector('div[contenteditable="true"][role="textbox"]'); if (box) { box.focus(); document.execCommand('insertText', false, words); await new Promise(k => setTimeout(k, 500)); return box.innerText.trim() ? 'ready' : 'none'; } }
        return 'none';
        """, ["address": mail.address, "words": text])
        guard put == "ready" else { return false }
        guard await ask("const go = document.querySelector('div.T-I.aoO'); if (!go) return 'none'; go.click(); return 'pressed';") == "pressed" else { return false }
        let gone = await until("!document.querySelector('div.T-I.aoO')", seconds: 10)
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        return gone
    }
}

/// Reads Gmail's unread list.
final class KDFeed: NSObject, XMLParserDelegate {
    private var list: [KDWebMail] = [], now: KDWebMail?, text = "", inside = false
    static func read(_ data: Data) -> [KDWebMail]? {
        let reader = KDFeed(), parser = XMLParser(data: data)
        parser.delegate = reader
        return parser.parse() ? reader.list : nil
    }
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        if name == "entry" { now = KDWebMail(id: "", sender: "", address: "", subject: "", peek: "", when: "", unread: true) }
        if name == "author" { inside = true }
        if name == "link", now != nil, let link = attributes["href"], let hit = link.range(of: "message_id=[0-9a-f]+", options: .regularExpression) { now?.id = String(link[hit].dropFirst(11)) }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "title": now?.subject = words
        case "summary": now?.peek = words
        case "name" where inside: if now?.sender.isEmpty == true { now?.sender = words }
        case "email" where inside: if now?.address.isEmpty == true { now?.address = words }
        case "author": inside = false
        case "entry": if let now { list.append(now) }; now = nil
        default: break
        }
        text = ""
    }
}
