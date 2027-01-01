// EzMeBrowserCore.swift
// What makes websites work in KeyDo's browser the way they do in Safari or Chrome:
//   sign-in windows    a page that opens a small window gets a real one, beside it. Both stay awake, so the two can talk and the sign-in comes back.
//   questions          alert, confirm and prompt of a page, and the name and password window of older sites.
//   other apps         mailto, Zoom, Slack and the like open their app, after a yes.
//   history, downloads, tabs that were closed, and tabs that sleep.
import SwiftUI
import AppKit
import WebKit

// MARK: - Making a page

@MainActor enum KDWeb {
    /// Passkeys need a right that Apple gives only to some browsers. Without this, sites offer a passkey that can never work; with it they ask for the password.
    private static let noPasskey = WKUserScript(source: "try{Object.defineProperty(window,'PublicKeyCredential',{value:undefined,configurable:true});}catch(e){}", injectionTime: .atDocumentStart, forMainFrameOnly: false)

    /// One page that is ready before it is needed, so a new tab starts at once.
    private static var spare: WKWebView?
    private static var planned = false

    static func build(_ store: WKWebsiteDataStore) -> WKWebView {
        let setup = WKWebViewConfiguration()
        setup.websiteDataStore = store
        // Sites open their sign-in a moment after the click. `mayOpen` stops windows nobody asked for.
        setup.preferences.javaScriptCanOpenWindowsAutomatically = true
        setup.preferences.isElementFullscreenEnabled = true
        // A page in another tab slows down, but it is never frozen in the middle of something.
        setup.preferences.inactiveSchedulingPolicy = .throttle
        setup.applicationNameForUserAgent = EzMeBrowserSafety.engine
        setup.userContentController.addUserScript(noPasskey)
        let page = WKWebView(frame: NSRect(x: 0, y: 0, width: 1000, height: 700), configuration: setup)
        page.allowsBackForwardNavigationGestures = true
        page.allowsMagnification = true
        page.underPageBackgroundColor = NSColor(Butter.surface)
        EzMeBrowserSafety.withRules { [weak page] list in page?.configuration.userContentController.add(list) }
        return page
    }
    static func take(_ store: WKWebsiteDataStore) -> WKWebView {
        watch()
        guard store === WKWebsiteDataStore.default() else { return build(store) }
        let page = spare ?? build(store)
        spare = nil
        if !planned {
            planned = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { MainActor.assumeIsolated { planned = false; if spare == nil { let next = build(.default()); next.loadHTMLString("", baseURL: nil); spare = next } } }
        }
        return page
    }

    // MARK: Windows nobody asked for

    private(set) static var touched = Date.distantPast
    /// For the test: as if something was pressed.
    static func pressed() { touched = Date() }
    /// Only for the test: as if nobody had pressed anything for a while.
    static func untouched() { touched = .distantPast }
    private static var eyes: Any?
    private static func watch() {
        guard eyes == nil else { return }
        eyes = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .otherMouseDown, .keyDown]) { event in MainActor.assumeIsolated { touched = Date() }; return event }
    }
    /// Within some seconds of a press or a key. Sign-ins often ask their server first.
    static var mayOpen: Bool { Date().timeIntervalSince(touched) < 8 }

    // MARK: Other apps

    nonisolated private static let inside: Set<String> = ["http", "https", "about", "blob", "data", "file", "javascript", "ezme", "webkit-extension", "applewebdata"]
    /// True when the address belongs to another app. It is opened there after a yes, and never by itself.
    static func handOver(_ address: URL?, in page: WKWebView) -> Bool {
        guard let address, let kind = address.scheme?.lowercased(), !inside.contains(kind) else { return false }
        guard mayOpen, let app = NSWorkspace.shared.urlForApplication(toOpen: address) else { return true }
        let name = FileManager.default.displayName(atPath: app.path).replacingOccurrences(of: ".app", with: "")
        ask(page, "Open " + name + "?", (page.url?.host ?? "This page") + " wants to open it.", yes: "Open") { if $0 { NSWorkspace.shared.open(address) } }
        return true
    }

    // MARK: Questions from a page

    /// A sheet on the page's window, so nothing else stops. `done` is always called exactly once.
    static func ask(_ page: WKWebView, _ title: String, _ line: String, yes: String = "OK", no: String? = "Cancel", box: NSView? = nil, first: NSView? = nil, done: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = String(line.prefix(900))
        alert.addButton(withTitle: yes)
        if let no { alert.addButton(withTitle: no).keyEquivalent = "\u{1b}" }
        if let box { alert.accessoryView = box; alert.window.initialFirstResponder = first ?? box }
        if let window = page.window, window.isVisible, window.attachedSheet == nil {
            alert.beginSheetModal(for: window) { done($0 == .alertFirstButtonReturn) }
        } else { done(alert.runModal() == .alertFirstButtonReturn) }
    }
    private static var shown: [ObjectIdentifier: [Date]] = [:]
    /// A page that asks again and again is not listened to any more for a while.
    static func flooding(_ page: WKWebView) -> Bool {
        let id = ObjectIdentifier(page), now = Date(), last = (shown[id] ?? []).filter { now.timeIntervalSince($0) < 12 }
        shown[id] = last + [now]
        return last.count >= 4
    }
    static func says(_ frame: WKFrameInfo) -> String { (frame.securityOrigin.host.isEmpty ? "This page" : frame.securityOrigin.host) + " says" }

    static func tell(_ page: WKWebView, _ frame: WKFrameInfo, _ words: String, _ done: @escaping () -> Void) {
        if flooding(page) { done(); return }
        ask(page, says(frame), words, no: nil) { _ in done() }
    }
    static func confirm(_ page: WKWebView, _ frame: WKFrameInfo, _ words: String, _ done: @escaping (Bool) -> Void) {
        if flooding(page) { done(false); return }
        ask(page, says(frame), words, done: done)
    }
    static func prompt(_ page: WKWebView, _ frame: WKFrameInfo, _ words: String, _ text: String?, _ done: @escaping (String?) -> Void) {
        if flooding(page) { done(nil); return }
        let box = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        box.stringValue = text ?? ""
        ask(page, says(frame), words, box: box) { done($0 ? box.stringValue : nil) }
    }
    /// The window of older sites and routers that ask for a name and a password before they show anything. Both go to that site only and are not kept.
    static func signIn(_ page: WKWebView, _ challenge: URLAuthenticationChallenge, _ done: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let space = challenge.protectionSpace
        guard [NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest, NSURLAuthenticationMethodNTLM].contains(space.authenticationMethod), challenge.previousFailureCount < 4 else { done(.performDefaultHandling, nil); return }
        let name = NSTextField(frame: NSRect(x: 0, y: 32, width: 300, height: 24)), word = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24)), box = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 58))
        name.placeholderString = "Name"; word.placeholderString = "Password"
        name.nextKeyView = word
        box.addSubview(name); box.addSubview(word)
        let open = space.receivesCredentialSecurely ? "" : " This connection is not encrypted."
        ask(page, "Sign in to " + space.host, (challenge.previousFailureCount > 0 ? "The name or the password was not right. " : "") + "The website asks for a name and a password." + open, yes: "Sign in", box: box, first: name) { ok in
            if ok { done(.useCredential, URLCredential(user: name.stringValue, password: word.stringValue, persistence: .forSession)) } else { done(.cancelAuthenticationChallenge, nil) }
        }
    }
}

// MARK: - A sign-in window

/// The small window a page opens for "Continue with Google" and the like. It shows whose page it is, so nobody types a password into the wrong one.
@MainActor final class KDSignInWindow: NSObject, WKNavigationDelegate, WKUIDelegate, NSWindowDelegate, ObservableObject {
    private static var open: [KDSignInWindow] = []
    static var count: Int { open.count }
    @Published private(set) var host = ""
    @Published private(set) var safe = true
    let page: WKWebView
    private let window: NSWindow
    private weak var state: EzMeBrowserTabs?
    private weak var opener: WKWebView?
    private var eye: NSKeyValueObservation?

    static func make(_ setup: WKWebViewConfiguration, _ features: WKWindowFeatures, state: EzMeBrowserTabs, opener: WKWebView) -> WKWebView {
        let made = KDSignInWindow(setup, features, state, opener)
        open.append(made)
        return made.page
    }
    private init(_ setup: WKWebViewConfiguration, _ features: WKWindowFeatures, _ state: EzMeBrowserTabs, _ opener: WKWebView) {
        let room = (opener.window?.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1400, height: 900)
        let wide = min(max(CGFloat(features.width?.doubleValue ?? 520), 460), room.width * 0.9), high = min(max(CGFloat(features.height?.doubleValue ?? 680), 560), room.height * 0.9)
        page = WKWebView(frame: NSRect(x: 0, y: 0, width: wide, height: high), configuration: setup)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: wide, height: high + 34), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        self.state = state
        self.opener = opener
        super.init()
        page.navigationDelegate = self
        page.uiDelegate = self
        page.allowsBackForwardNavigationGestures = true
        window.title = "Loading"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(rootView: KDSignInFrame(model: self))
        if let from = opener.window?.frame { window.setFrameOrigin(NSPoint(x: min(max(from.midX - window.frame.width / 2, room.minX), room.maxX - window.frame.width), y: min(max(from.midY - window.frame.height / 2, room.minY), room.maxY - window.frame.height))) } else { window.center() }
        eye = page.observe(\.url, options: [.new]) { [weak self] view, _ in MainActor.assumeIsolated { self?.host = view.url?.host ?? ""; self?.safe = view.url?.scheme != "http" } }
        window.makeKeyAndOrderFront(nil)
    }
    func windowWillClose(_ notification: Notification) {
        eye = nil
        page.stopLoading()
        page.navigationDelegate = nil
        page.uiDelegate = nil
        // The page that asked comes forward again.
        let back = opener?.window
        DispatchQueue.main.async { MainActor.assumeIsolated { back?.makeKeyAndOrderFront(nil); Self.open.removeAll { $0 === self } } }
    }
    func webViewDidClose(_ webView: WKWebView) { window.close() }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { window.title = (webView.title ?? "").isEmpty ? host : webView.title ?? "" }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) { decisionHandler(KDWeb.handOver(navigationAction.request.url, in: webView) ? .cancel : .allow) }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let state, KDWeb.mayOpen else { return nil }
        return Self.make(configuration, windowFeatures, state: state, opener: webView)
    }
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) { KDWeb.tell(webView, frame, message, completionHandler) }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) { KDWeb.confirm(webView, frame, message, completionHandler) }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) { KDWeb.prompt(webView, frame, prompt, defaultText, completionHandler) }
    func webView(_ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) { KDWeb.signIn(webView, challenge, completionHandler) }
}

private struct KDSignInFrame: View {
    @ObservedObject var model: KDSignInWindow
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: model.safe ? "lock.fill" : "lock.open").font(.system(size: 11, weight: .semibold)).foregroundStyle(model.safe ? Butter.inkMuted : Butter.burnt)
                Text(model.host.isEmpty ? "Opening" : model.host).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.cocoa).lineLimit(1).truncationMode(.head)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).frame(height: 34).background(Butter.cream)
            KDPageHolder(page: model.page)
        }
    }
}
private struct KDPageHolder: NSViewRepresentable {
    let page: WKWebView
    func makeNSView(context: Context) -> WKWebView { page }
    func updateNSView(_ view: WKWebView, context: Context) {}
}

// MARK: - Where you have been

struct KDVisit: Codable, Identifiable, Equatable {
    var url: String
    var title: String
    var last: Date
    var count: Int
    var id: String { url }
}

/// Pages that were opened, on this Mac only. Private and incognito pages and sign-in pages are never written down.
@MainActor final class KDWebHistory: ObservableObject {
    static let shared = KDWebHistory()
    static let key = "keydoBrowserHistory"
    static var on: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
    @Published private(set) var visits: [KDVisit] = []
    private var at: [String: Int] = [:]
    private var saving: DispatchWorkItem?
    private static let file: URL = {
        let folder = (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory).appendingPathComponent("KeyDo", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("BrowserHistory.json")
    }()

    private init() {
        if let data = try? Data(contentsOf: Self.file), let list = try? JSONDecoder().decode([KDVisit].self, from: data) { visits = list }
        index()
    }
    private func index() { at = Dictionary(visits.enumerated().map { ($1.url, $0) }, uniquingKeysWith: { first, _ in first }) }

    nonisolated static func keeps(_ address: String) -> Bool {
        guard let url = URL(string: address), let host = url.host?.lowercased(), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), address.count < 1200 else { return false }
        let first = host.split(separator: ".").first.map(String.init) ?? ""
        if ["accounts", "login", "signin", "auth", "sso", "id", "oauth"].contains(first) { return false }
        let path = url.path.lowercased()
        return !["/oauth", "/login", "/signin", "/sign-in", "/sso", "/auth/", "/callback"].contains { path.contains($0) }
    }
    func note(_ address: String, _ title: String, now: Date = Date()) {
        guard Self.on, Self.keeps(address) else { return }
        let clean = address.components(separatedBy: "#")[0], name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let place = at[clean], visits.indices.contains(place), visits[place].url == clean {
            var one = visits[place]
            if now.timeIntervalSince(one.last) > 30 { one.count += 1 }
            one.last = now
            if !name.isEmpty { one.title = name }
            visits.remove(at: place)
            visits.insert(one, at: 0)
        } else { visits.insert(KDVisit(url: clean, title: name.isEmpty ? (SiteIconCache.host(clean) ?? clean) : name, last: now, count: 1), at: 0) }
        if visits.count > 2000 { visits.removeLast(visits.count - 2000) }
        index()
        save()
    }
    private func save() {
        saving?.cancel()
        let list = visits, work = DispatchWorkItem {
            guard let data = try? JSONEncoder().encode(list) else { return }
            try? data.write(to: Self.file, options: [.atomic])
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.file.path)
        }
        saving = work
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2, execute: work)
    }
    func remove(_ id: String) { visits.removeAll { $0.id == id }; index(); save() }
    func clear(since: Date?) { if let since { visits.removeAll { $0.last >= since } } else { visits = [] }; index(); save() }
}

// MARK: - What the address bar offers

struct KDPlace: Identifiable, Equatable {
    enum Kind: Equatable { case go, search, tab(String), saved, visit }
    var kind: Kind
    var title: String
    var line: String
    var url: String
    var id: String { switch kind { case .go: return "go"; case .search: return "search"; case .tab(let tab): return "tab-" + tab; case .saved: return "s-" + url; case .visit: return "v-" + url } }

    nonisolated static func plain(_ url: String) -> String {
        var text = url
        for lead in ["https://", "http://"] where text.hasPrefix(lead) { text = String(text.dropFirst(lead.count)) }
        if text.hasPrefix("www.") { text = String(text.dropFirst(4)) }
        return text.hasSuffix("/") ? String(text.dropLast()) : text
    }
    /// How well an address fits what was typed. Nil when it does not.
    nonisolated static func fit(_ typed: String, title: String, url: String) -> Double? {
        let want = typed.lowercased(), address = plain(url).lowercased(), name = title.lowercased()
        if address.hasPrefix(want) { return 5 }
        let parts = want.split(separator: " ").map(String.init)
        guard !parts.isEmpty, parts.allSatisfy({ name.contains($0) || address.contains($0) }) else { return nil }
        if name.hasPrefix(want) { return 4 }
        if name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(parts[0]) }) { return 3 }
        return address.contains(want) ? 2 : 1
    }

    @MainActor static func find(_ typed: String, tabs: [EzMeBrowserTab], here: String, saved: [EzMeSavedSite], visits: [KDVisit], now: Date = Date()) -> [KDPlace] {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        let target = KDAddress.target(text), site = !target.contains("google.com/search?q=")
        var found: [(KDPlace, Double)] = [], seen = Set<String>()
        for tab in tabs where tab.id != here && tab.url.hasPrefix("http") { if let score = fit(text, title: tab.title, url: tab.url), seen.insert(plain(tab.url)).inserted { found.append((KDPlace(kind: .tab(tab.id), title: tab.title, line: "Open tab", url: tab.url), score + 1.5)) } }
        for one in saved where one.url.hasPrefix("http") { if let score = fit(text, title: one.title, url: one.url), seen.insert(plain(one.url)).inserted { found.append((KDPlace(kind: .saved, title: one.title, line: plain(one.url), url: one.url), score + 1)) } }
        var best: (host: String, score: Double)?
        for one in visits {
            guard let score = fit(text, title: one.title, url: one.url) else { continue }
            let age: Double = now.timeIntervalSince(one.last) / 86400
            let often: Double = min(2, log2(Double(one.count) + 1) * 0.5), fresh: Double = age < 1 ? 0.6 : (age < 7 ? 0.3 : 0)
            let weight: Double = score + often + fresh
            if score >= 5, let host = SiteIconCache.host(one.url), weight > best?.score ?? 0 { best = (host, weight) }
            if seen.insert(plain(one.url)).inserted { found.append((KDPlace(kind: .visit, title: one.title, line: plain(one.url), url: one.url), weight)) }
        }
        var list: [KDPlace] = []
        // "you" goes to youtube.com once you have been there. The row is on top and marked, so it is no surprise.
        if !site, let best, !text.contains(" "), text.count > 1, best.host.hasPrefix(text.lowercased()) { list.append(KDPlace(kind: .go, title: best.host, line: "Go to this site", url: "https://" + best.host)) }
        list.append(site ? KDPlace(kind: .go, title: plain(target), line: "Go to this site", url: target) : KDPlace(kind: .search, title: text, line: "Search Google", url: target))
        let root = list[0].kind == .go ? plain(list[0].url) : ""
        list += found.sorted { $0.1 > $1.1 }.map { $0.0 }.filter { plain($0.url) != root }.prefix(6)
        return Array(list.prefix(8))
    }
}

// MARK: - Downloads

struct KDDownloadItem: Identifiable {
    let id = UUID()
    var name: String
    var file: URL?
    var host: String
    var progress: Progress?
    var problem = ""
    var done = false
}
@MainActor final class KDDownloads: ObservableObject {
    static let shared = KDDownloads()
    @Published private(set) var items: [KDDownloadItem] = []
    private var byLoad: [ObjectIdentifier: UUID] = [:]
    var busy: Bool { items.contains { !$0.done && $0.problem.isEmpty } }

    func began(_ load: WKDownload, _ name: String, _ host: String, _ file: URL) {
        let item = KDDownloadItem(name: name, file: file, host: host, progress: load.progress)
        byLoad[ObjectIdentifier(load)] = item.id
        items.insert(item, at: 0)
        if items.count > 30 { items.removeLast() }
    }
    private func change(_ load: WKDownload, _ edit: (inout KDDownloadItem) -> Void) { if let id = byLoad.removeValue(forKey: ObjectIdentifier(load)), let at = items.firstIndex(where: { $0.id == id }) { edit(&items[at]) } }
    func finished(_ load: WKDownload) { change(load) { $0.done = true } }
    func failed(_ load: WKDownload, _ why: String) { change(load) { $0.problem = why } }
    func clear() { items.removeAll { $0.done || !$0.problem.isEmpty } }
}

// MARK: - Tabs: close, bring back, move, sleep

extension EzMeBrowserTabs {
    struct Closed { var tab: EzMeBrowserTab; var index: Int; var group: String?; var kept: Any? }

    /// The tab to show when this one goes: the one that opened it, else its neighbour. Never the start page while there is another.
    func after(_ id: String) -> String? {
        if let opener = openers[id], tabs.contains(where: { $0.id == opener }) { return opener }
        guard let at = tabs.firstIndex(where: { $0.id == id }) else { return nil }
        let right = at + 1 < tabs.count ? tabs[at + 1].id : nil, left = at > 0 ? tabs[at - 1].id : nil
        if let right { return right }
        return left
    }
    func reopen() {
        guard let last = closed.popLast() else { return }
        tabs.insert(last.tab, at: min(max(1, last.index), tabs.count))
        if let group = last.group { tabGroups[last.tab.id] = group }
        if let kept = last.kept { slept[last.tab.id] = kept }
        select(last.tab.id)
    }
    func duplicate(_ id: String) {
        guard let at = tabs.firstIndex(where: { $0.id == id }) else { return }
        let copy = EzMeBrowserTab(title: tabs[at].title, url: tabs[at].url)
        if let kept = webViews[id]?.interactionState { slept[copy.id] = kept }
        tabs.insert(copy, at: at + 1)
        if let group = tabGroups[id] { tabGroups[copy.id] = group }
        select(copy.id)
    }
    func closeOthers(_ id: String) { for tab in tabs where tab.id != id && tab.id != Self.homeTabID { close(tab.id) }; select(id) }
    func move(_ id: String, before other: String) {
        guard id != other, id != Self.homeTabID, let from = tabs.firstIndex(where: { $0.id == id }), let to = tabs.firstIndex(where: { $0.id == other }) else { return }
        let tab = tabs.remove(at: from)
        tabs.insert(tab, at: other == Self.homeTabID ? 1 : to)
        // It joins the group it is dropped into.
        let group = tabGroups[other]
        if tabGroups[id] != group { tabGroups[id] = group }
    }
    /// The next or the one before, round and round.
    func step(_ by: Int) {
        let order = orderedGroups.flatMap { group in tabs.filter { (tabGroups[$0.id] ?? "") == group } }
        guard order.count > 1, let at = order.firstIndex(where: { $0.id == selectedID }) else { return }
        select(order[(at + by + order.count) % order.count].id)
    }
    func pick(_ number: Int) {
        let order = orderedGroups.flatMap { group in tabs.filter { (tabGroups[$0.id] ?? "") == group } }
        if number == 9 { if let last = order.last { select(last.id) } } else if order.indices.contains(number - 1) { select(order[number - 1].id) }
    }
    func isSaved(_ url: String) -> EzMeSavedSite? { saved.first { $0.id != Self.homeTabID && KDPlace.plain($0.url) == KDPlace.plain(url) } }

    // Sleep

    nonisolated private static let awake = ["whatsapp.com", "mail.google.com", "meet.google.com", "zoom.us", "teams.microsoft.com", "slack.com", "discord.com", "docs.google.com", "figma.com", "spotify.com", "music.youtube.com", "telegram.org"]
    /// More than a dozen pages in memory make a Mac slow. Pages nobody looked at for a while are put away, and come back where they were. Nothing with typed words or sound is touched.
    func tidyMemory(now: Date = Date()) {
        seen[selectedID] = now
        guard webViews.count > 12 else { return }
        let old = webViews.keys.filter { id in
            id != selectedID && id != secondaryID && now.timeIntervalSince(seen[id] ?? .distantPast) > 1200 && !openers.values.contains(id)
                && !Self.awake.contains { (webViews[id]?.url?.host ?? "").hasSuffix($0) }
        }.sorted { (seen[$0] ?? .distantPast) < (seen[$1] ?? .distantPast) }.prefix(webViews.count - 12)
        for id in old {
            guard let page = webViews[id], !page.isLoading else { continue }
            let busy = "(function(){var m=document.querySelectorAll('video,audio');for(var i=0;i<m.length;i++){if(!m[i].paused)return true}var f=document.querySelectorAll('textarea,input[type=text],input[type=email],input:not([type])');for(var j=0;j<f.length;j++){if(f[j].value!==f[j].defaultValue)return true}return !!document.querySelector('[contenteditable=\"true\"]')})()"
            page.evaluateJavaScript(busy) { [weak self] answer, problem in
                MainActor.assumeIsolated {
                    guard let self, problem == nil, answer as? Bool == false, id != self.selectedID, id != self.secondaryID, self.webViews[id] === page else { return }
                    self.slept[id] = page.interactionState
                    self.webViews[id] = nil
                    self.coordinators[id] = nil
                }
            }
        }
    }
}

// MARK: - Keys

/// Command T, W, L, F and the others, as in every browser. Only in a window that shows a KeyDo browser; the keyboard of other apps is never looked at here.
@MainActor final class KDBrowserKeys {
    static let shared = KDBrowserKeys()
    private final class Entry { weak var window: NSWindow?; weak var state: EzMeBrowserTabs?; var live = true; init(_ window: NSWindow, _ state: EzMeBrowserTabs) { self.window = window; self.state = state } }
    private var entries: [Entry] = []
    private var ears: Any?

    func join(_ window: NSWindow, _ state: EzMeBrowserTabs) {
        entries.removeAll { $0.window == nil || $0.state == nil }
        if let have = entries.first(where: { $0.window === window && $0.state === state }) { have.live = true } else { entries.append(Entry(window, state)) }
        guard ears == nil else { return }
        ears = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in MainActor.assumeIsolated { KDBrowserKeys.shared.press(event) ? nil : event } }
    }
    /// The browser left the screen (another page of KeyDo is shown).
    func leave(_ state: EzMeBrowserTabs) { for entry in entries where entry.state === state { entry.live = false } }

    nonisolated private static let ownKeys = ["docs.google.com", "figma.com", "notion.so", "notion.com", "github.dev", "vscode.dev", "office.com", "canva.com", "miro.com"]

    private func press(_ event: NSEvent) -> Bool {
        guard let window = event.window, window.attachedSheet == nil, let state = entries.first(where: { $0.window === window && $0.live })?.state else { return false }
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control]), key = (event.charactersIgnoringModifiers ?? "").lowercased()
        if flags == .control || flags == [.control, .shift], event.keyCode == 48 { state.step(flags.contains(.shift) ? -1 : 1); return true }
        if flags.isEmpty, event.keyCode == 53, state.finding { state.finding = false; return true }
        let page = state.webViews[state.selectedID], host = page?.url?.host ?? "", home = state.selectedID == EzMeBrowserTabs.homeTabID
        let own = Self.ownKeys.contains { host.hasSuffix($0) }
        if flags == [.command, .shift] {
            switch key {
            case "t": state.reopen()
            case "r": page?.reloadFromOrigin()
            case "l": state.railTurn += 1
            case "g": state.findTurn -= 1
            default: return false
            }
            return true
        }
        guard flags == .command else { return false }
        switch key {
        case "t": state.newTab(); state.addressTurn += 1
        case "w": if home { return false }; state.close(state.selectedID)
        case "l": state.addressTurn += 1
        case "r": page?.reload()
        case "[" where !own: page?.goBack()
        case "]" where !own: page?.goForward()
        case "f" where !own: if home { return false }; state.finding = true; state.findTurn += 0
        case "g" where state.finding: state.findTurn += 1
        case "d" where !own: if home { return false }; state.starTurn += 1
        case "y": state.historyTurn += 1
        case "=", "+": state.adjustZoom(0.1)
        case "-": state.adjustZoom(-0.1)
        case "0": state.resetZoom()
        case "p" where !own:
            guard let page, !home else { return false }
            let print = page.printOperation(with: NSPrintInfo.shared)
            print.view?.frame = page.bounds
            print.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        case "1", "2", "3", "4", "5", "6", "7", "8", "9": state.pick(Int(key) ?? 1)
        default: return false
        }
        return true
    }
}
