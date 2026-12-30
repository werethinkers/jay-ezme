// EzMeAccounts.swift
// The accounts KeyDo can work with. The person signs in once, on the site's own page in KeyDo's browser. KeyDo never sees a password:
// it only looks whether the site left its "signed in" cookie. Zerva and Ezyourlife are joined with their own keys, kept in the Keychain.
import SwiftUI
import AppKit
import WebKit
import Contacts
import Speech
import AVFoundation

struct KDAccount: Identifiable {
    let id: String
    let name: String
    let line: String
    let sign: String
    let host: String
    /// The cookie a site leaves only for somebody who is signed in.
    let cookie: String

    static let all: [KDAccount] = [
        KDAccount(id: "gmail", name: "Gmail", line: "Read, sum up and answer mail", sign: "https://mail.google.com", host: "google.com", cookie: "SID"),
        KDAccount(id: "instagram", name: "Instagram", line: "Posts are opened ready", sign: "https://www.instagram.com", host: "instagram.com", cookie: "sessionid"),
        KDAccount(id: "linkedin", name: "LinkedIn", line: "Posts are opened ready", sign: "https://www.linkedin.com/login", host: "linkedin.com", cookie: "li_at"),
        KDAccount(id: "x", name: "X", line: "Posts are opened ready", sign: "https://x.com/login", host: "x.com", cookie: "auth_token"),
        KDAccount(id: "facebook", name: "Facebook", line: "Posts are opened ready", sign: "https://www.facebook.com", host: "facebook.com", cookie: "c_user"),
        KDAccount(id: "threads", name: "Threads", line: "Posts are opened ready", sign: "https://www.threads.net/login", host: "threads.net", cookie: "sessionid"),
        KDAccount(id: "tiktok", name: "TikTok", line: "Opens with your film ready", sign: "https://www.tiktok.com/login", host: "tiktok.com", cookie: "sessionid"),
        KDAccount(id: "youtube", name: "YouTube", line: "Uses the same sign-in as Gmail", sign: "https://www.youtube.com", host: "youtube.com", cookie: "SID"),
    ]

    /// Right after KeyDo opened, macOS has not loaded the browser's sign-ins yet and says there are none. An empty page wakes it up.
    @MainActor private static var waker: WKWebView?
    @MainActor static func cookies() async -> [HTTPCookie] {
        let jar = WKWebsiteDataStore.default().httpCookieStore
        if waker == nil { waker = WKWebView(frame: .zero); waker?.loadHTMLString("", baseURL: nil) }
        var found = await jar.allCookies()
        for _ in 0..<6 where found.isEmpty {
            try? await Task.sleep(nanoseconds: 300_000_000)
            found = await jar.allCookies()
        }
        return found
    }
    func signed(_ found: [HTTPCookie], now: Date = Date()) -> Bool {
        found.contains { item in item.name == cookie && !item.value.isEmpty && (item.expiresDate ?? .distantFuture) > now && (item.domain == host || item.domain.hasSuffix("." + host)) }
    }
    @MainActor static func has(_ id: String) async -> Bool {
        guard let one = all.first(where: { $0.id == id }) else { return false }
        return one.signed(await cookies())
    }
    /// Opens a page in KeyDo's own browser, where these accounts are signed in.
    @MainActor static func open(_ address: String) {
        KDMainWindow.show()
        NotificationCenter.default.post(name: .ezmeOpenSite, object: nil, userInfo: ["url": address])
    }
}

/// What macOS lets KeyDo do. Only the person can switch these on, in System Settings.
struct KDRight: Identifiable {
    let id: String
    let name: String
    let line: String
    let pane: String
    let on: () -> Bool

    static let all: [KDRight] = [
        KDRight(id: "keys", name: "Accessibility", line: "Type and paste in any app", pane: "Privacy_Accessibility", on: { AXIsProcessTrusted() }),
        KDRight(id: "mic", name: "Microphone", line: "Hear you", pane: "Privacy_Microphone", on: { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }),
        KDRight(id: "speech", name: "Speech recognition", line: "Turn your voice into words", pane: "Privacy_SpeechRecognition", on: { SFSpeechRecognizer.authorizationStatus() == .authorized }),
        KDRight(id: "calendar", name: "Calendar", line: "Meetings and reminders before them", pane: "Privacy_Calendars", on: { MainActor.assumeIsolated { KDDay.shared.allowed } }),
        KDRight(id: "people", name: "Contacts", line: "Find Papa\u{2019}s number", pane: "Privacy_Contacts", on: { CNContactStore.authorizationStatus(for: .contacts) == .authorized }),
        KDRight(id: "files", name: "Full Disk Access", line: "Apple Mail and your files", pane: "Privacy_AllFiles", on: { FileManager.default.isReadableFile(atPath: NSHomeDirectory() + "/Library/Mail") && (try? FileManager.default.contentsOfDirectory(atPath: NSHomeDirectory() + "/Library/Mail")) != nil }),
        KDRight(id: "screen", name: "Screen recording", line: "Copy text out of a picture", pane: "Privacy_ScreenCapture", on: { CGPreflightScreenCaptureAccess() }),
    ]
    func open() { if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + pane) { NSWorkspace.shared.open(url) } }
}

@MainActor struct KDAccountsView: View {
    @ObservedObject private var ezy = Ezyourlife.shared
    @State private var signed = Set<String>()
    @State private var rights = Set<String>()
    @State private var zerva = KDZerva.key != nil
    @State private var typed = ""
    @State private var note = ""
    @AppStorage(KDWhatsApp.linkedKey) private var linked = false
    @State private var chatNote = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            group("Your own apps") {
                line("Zerva", zerva ? (note.isEmpty ? "Say: make an ad for my coffee shop" : note) : "In Zerva: Settings, API, New key. Paste it here once.", on: zerva) {
                    if zerva { Button("Remove") { KDZerva.forget(); zerva = false; note = "" }.buttonStyle(.kdBordered) } else if let ready = KDSecrets.waiting, ready.0.account == KDZerva.account {
                        Button("Use the key you copied") { KDSecrets.waiting = nil; KDSecrets.use(ready.0, ready.1); DispatchQueue.main.asyncAfter(deadline: .now() + 3) { Task { await look() } } }.buttonStyle(.kdProminent)
                    } else {
                        HStack(spacing: 8) {
                            SecureField("zrv_live_", text: $typed).textFieldStyle(.kdField).frame(width: 170).onSubmit(join)
                            Button(typed.isEmpty ? "Get a key" : "Connect") { if typed.isEmpty { NSWorkspace.shared.open(KDZerva.keysPage) } else { join() } }.buttonStyle(.kdBordered)
                        }
                    }
                }
                line("Ezyourlife", ezy.isConnected ? "Say: use Ezyourlife to write a quotation" : ezy.status.isEmpty ? "Every app from ezyourlife.com, by voice" : ezy.status, on: ezy.isConnected) {
                    if ezy.isConnected { Button("Disconnect") { ezy.disconnect() }.buttonStyle(.kdBordered) } else { Button("Connect") { ezy.connect() }.buttonStyle(.kdBordered) }
                }
            }
            group("Messages and social") {
                line("WhatsApp", chatNote.isEmpty ? "Send, read, answer and call. Linked with your phone." : chatNote, on: linked) {
                    HStack(spacing: 8) {
                        if linked { Button("Check") { chatNote = "Checking, nothing is sent"; Task { @MainActor in chatNote = "Check: " + (await KDWhatsApp.shared.rehearse(picture: KDCard.folder.flatMap { NSImage(contentsOf: $0.appendingPathComponent("thumbs/poster-winter.jpg"))?.kdPNG })) } }.buttonStyle(.kdBordered) }
                        if linked { Button("Send me a test") { PillCenter.shared.say("Sending you a test"); Task { @MainActor in PillCenter.shared.say(await KDWhatsApp.shared.testMyself() == .sent ? "Sent. Look in your chat with yourself" : "It did not go out. Link WhatsApp again") } }.buttonStyle(.kdBordered) }
                        Button(linked ? "Open" : "Link") { KDWhatsApp.shared.showLink() }.buttonStyle(.kdBordered)
                    }
                }
                ForEach(KDAccount.all) { one in
                    line(one.name, one.line, on: signed.contains(one.id)) { Button(signed.contains(one.id) ? "Open" : "Sign in") { KDAccount.open(one.sign) }.buttonStyle(.kdBordered) }
                }
            }
            group("What KeyDo may do on this Mac") {
                ForEach(KDRight.all) { one in line(one.name, one.line, on: rights.contains(one.id)) { if rights.contains(one.id) { EmptyView() } else { Button("Allow") { one.open() }.buttonStyle(.kdBordered) } } }
            }
            Text("You sign in on the site\u{2019}s own page. KeyDo never sees your passwords. Mail, messages and posts go out only after you approve them.").font(ZervaFonts.text(14)).foregroundStyle(Butter.inkMuted)
        }
        .frame(maxWidth: 860, alignment: .leading).frame(maxWidth: .infinity)
        .task { await look(); await KeyStore.settle(); await look(); if !linked { await KDWhatsApp.shared.look(); await look() } }
        .onReceive(NotificationCenter.default.publisher(for: .keydoKeysReady)) { _ in Task { await look() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await look() } }
    }

    private func look() async {
        let found = await KDAccount.cookies()
        signed = Set(KDAccount.all.filter { $0.signed(found) }.map { $0.id })
        rights = Set(KDRight.all.filter { $0.on() }.map { $0.id })
        zerva = KDZerva.key != nil
    }
    private func join() {
        let key = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        note = ""
        Task { @MainActor in
            do { let me = try await KDZerva.join(key); zerva = true; typed = ""; note = "\(me.credits) credits. Say: make an ad for my coffee shop" } catch { typed = ""; PillCenter.shared.say(String(error.localizedDescription.prefix(120))) }
        }
    }
    private func group<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(ZervaFonts.text(18, .bold)).foregroundStyle(Butter.cocoa).padding(.bottom, 10)
            VStack(spacing: 0) { rows() }.padding(.horizontal, 18).padding(.vertical, 6).background(Butter.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
    private func line<Control: View>(_ name: String, _ words: String, on: Bool, plain: Bool = false, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(ZervaFonts.text(15.5, .semibold)).foregroundStyle(Butter.cocoa)
                Text(words).font(ZervaFonts.text(13.5)).foregroundStyle(Butter.inkMuted).lineLimit(2)
            }
            Spacer(minLength: 10)
            if on { Text("Connected").font(ZervaFonts.text(13, .bold)).foregroundStyle(Butter.cocoa).padding(.horizontal, 10).frame(height: 26).background(Butter.sage, in: Capsule()) }
            control()
        }
        .padding(.vertical, 11)
    }
}

// MARK: - Zerva

/// Zerva's own API: a video from a sentence. Every video costs credits, so the price is always shown and approved first, and sent along as the most it may cost.
enum KDZerva {
    static let site = "https://zerva-ai.pages.dev", account = "zerva"
    static let keysPage = URL(string: "https://zerva-ai.pages.dev/studio/settings#api") ?? URL(fileURLWithPath: "/")
    static var key: String? { let kept = KeyStore.load(account: account) ?? ""; return kept.isEmpty ? nil : kept }
    static func forget() { _ = KeyStore.save("", account: account) }

    struct Me { var plan: String; var credits: Int }
    struct Engine: Equatable { var id: String; var name: String; var seconds: Int; var cost: Int }

    static func join(_ raw: String) async throws -> Me {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.hasPrefix("zrv_live_") else { throw KDWriterProblem.nothingToUse("That is not a Zerva key. It starts with zrv_live_") }
        let me = try await me(clean)
        _ = KeyStore.save(clean, account: account)
        return me
    }
    static func me(_ key: String) async throws -> Me {
        let all = try await call("/v1/me", key) as? [String: Any] ?? [:]
        return Me(plan: all["plan"] as? String ?? "", credits: number(all["credits"]) ?? 0)
    }
    private static func number(_ value: Any?) -> Int? { (value as? NSNumber).map { Int($0.doubleValue.rounded(.up)) } }

    /// The engine Zerva uses by itself if it is on, else the cheapest video one that has a price.
    static func pick(_ list: [[String: Any]]) -> Engine? {
        let films = list.compactMap { one -> Engine? in
            guard one["kind"] as? String == "video", let id = one["id"] as? String, let seconds = (one["seconds"] as? [NSNumber])?.map({ $0.intValue }).max() else { return nil }
            guard let cost = number(one["credits_each"]) ?? (one["credits_per_second"] as? NSNumber).map({ Int(($0.doubleValue * Double(seconds)).rounded(.up)) }), cost > 0 else { return nil }
            return Engine(id: id, name: one["name"] as? String ?? id, seconds: seconds, cost: cost)
        }
        return films.first { $0.id == "omni" } ?? films.min { $0.cost < $1.cost }
    }
    static func engine(_ key: String) async throws -> Engine {
        guard let found = pick(try await call("/v1/engines", key) as? [[String: Any]] ?? []) else { throw KDWriterProblem.nothingToUse("Zerva has no video engine on right now") }
        return found
    }
    static func start(_ prompt: String, _ engine: Engine, _ key: String) async throws -> String {
        let made = try await call("/v1/videos", key, body: ["prompt": String(prompt.prefix(1900)), "engine": engine.id, "seconds": engine.seconds, "aspect": "9:16", "max_credits": engine.cost]) as? [String: Any]
        guard let id = made?["id"] as? String else { throw KDWriterProblem.empty }
        return id
    }
    /// Asks every twenty seconds, for a quarter of an hour at most. The video then waits in the person's Zerva library.
    static func wait(_ id: String, _ key: String) async throws -> URL {
        var misses = 0
        for _ in 0..<45 {
            try await Task.sleep(nanoseconds: 20_000_000_000)
            let now: [String: Any]
            do { now = try await call("/v1/videos/" + id, key) as? [String: Any] ?? [:]; misses = 0 } catch { misses += 1; if misses > 4 { throw error }; continue }
            switch now["status"] as? String ?? "" {
            case "done":
                guard let address = now["url"] as? String, let url = URL(string: address), url.scheme == "https" else { throw KDWriterProblem.nothingToUse("Your video is ready in Zerva\u{2019}s library") }
                return url
            case "failed": throw KDWriterProblem.nothingToUse("Zerva could not make it: " + String((now["error"] as? String ?? "the credits are back").prefix(70)))
            default: continue
            }
        }
        throw KDWriterProblem.nothingToUse("Zerva is still working. Look in its library later")
    }
    static func save(_ url: URL, name: String) async throws -> URL {
        let (from, answer) = try await URLSession.shared.download(from: url)
        guard (answer as? HTTPURLResponse)?.statusCode == 200 else { throw KDWriterProblem.nothingToUse("The video is ready in Zerva, but it did not download") }
        let place = (FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory).appendingPathComponent("KeyDo", isDirectory: true)
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        let clean = name.components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted).joined().prefix(40).trimmingCharacters(in: .whitespaces)
        let to = place.appendingPathComponent("Ad " + clean + " " + UUID().uuidString.prefix(4) + ".mp4")
        try FileManager.default.moveItem(at: from, to: to)
        return to
    }
    private static func call(_ path: String, _ key: String, body: [String: Any]? = nil) async throws -> Any {
        guard let url = URL(string: site + path) else { throw URLError(.badURL) }
        var ask = URLRequest(url: url, timeoutInterval: 40)
        ask.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        if let body { ask.httpMethod = "POST"; ask.setValue("application/json", forHTTPHeaderField: "Content-Type"); ask.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, answer) = try await URLSession.shared.data(for: ask)
        let made = try? JSONSerialization.jsonObject(with: data)
        let code = (answer as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(code), let made else { throw KDWriterProblem.nothingToUse(((made as? [String: Any])?["error"] as? String).map { "Zerva: " + String($0.prefix(100)) } ?? "Zerva did not answer (\(code))") }
        return made
    }
    // MARK: Words from Zerva

    /// Zerva's writers cost two credits each.
    static let scriptCost = 2
    static func script(_ kind: String, _ idea: String, _ language: String, _ key: String) async throws -> String {
        let made = try await call("/v1/scripts", key, body: ["tool": kind, "idea": String(idea.prefix(1500)), "language": language]) as? [String: Any]
        guard let text = (made?["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { throw KDWriterProblem.empty }
        return text
    }
    /// The person's newest videos, for "show my Zerva videos".
    static func videos(_ key: String) async throws -> [[String: Any]] { try await call("/v1/videos?limit=8", key) as? [[String: Any]] ?? [] }

    /// The looks an ad can have. The words are sent to Zerva with the idea.
    static let looks: [(id: String, name: String, words: String)] = [
        ("person", "A person talks", "Realistic, clear product shots, one person who speaks naturally to the camera like a customer, phone camera look."),
        ("product", "Product close-ups", "Realistic close-ups of the product on a clean set, slow camera moves, soft light, natural sounds, no people talking."),
        ("story", "A small story", "Realistic, a small everyday problem in the first two seconds, then the product solves it, warm light, a happy end."),
        ("cartoon", "3D cartoon", "Friendly original 3D cartoon characters with their own look, bright colours, clear shapes, playful sounds."),
    ]
    static func prompt(_ words: String, brand: KDBrand?, look: String) -> String {
        let style = looks.first { $0.id == look }?.words ?? looks[0].words
        return "A short vertical video ad for: " + words + "." + (brand.map { " Brand: " + $0.name + "." + ($0.line.isEmpty ? "" : " " + $0.line) + ($0.main.isEmpty ? "" : " Brand colours #" + $0.ground + " and #" + $0.main + ".") } ?? "")
            + " " + style + " International look, a clear first second. No invented prices or claims."
    }

    static func prompt(_ words: String, brand: KDBrand?) -> String {
        "A short vertical video ad for: " + words + "." + (brand.map { " Brand: " + $0.name + "." + ($0.line.isEmpty ? "" : " " + $0.line) + ($0.main.isEmpty ? "" : " Brand colours #" + $0.ground + " and #" + $0.main + ".") } ?? "")
            + " Realistic, clear product shots, one person who speaks naturally to the camera, international look, a clear first second. No invented prices or claims."
    }
}
