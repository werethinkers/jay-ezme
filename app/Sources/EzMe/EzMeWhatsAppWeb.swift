// EzMeWhatsAppWeb.swift
// Sends a message or a picture on WhatsApp without leaving the app in use. It drives web.whatsapp.com in a page of its own, linked once with
// the person's phone (WhatsApp, Settings, Linked devices). Only the person's own command starts it, one chat at a time, and every send can be stopped first.
// WhatsApp can change its page at any time. Then nothing is sent: the chat opens in WhatsApp with the message ready.
import SwiftUI
import WebKit
import ApplicationServices

@MainActor final class KDWhatsApp: NSObject, WKNavigationDelegate {
    static let shared = KDWhatsApp()
    enum Outcome: Equatable { case sent, needsLink, noChat, changed }

    private lazy var web: WKWebView = {
        let setup = WKWebViewConfiguration()
        setup.websiteDataStore = .default()
        let page = WKWebView(frame: NSRect(x: 0, y: 0, width: 1100, height: 760), configuration: setup)
        page.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.4 Safari/605.1.15"
        page.navigationDelegate = self
        return page
    }()
    private lazy var window: NSWindow = {
        let made = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 1100, height: 760), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        made.title = "Link WhatsApp"
        made.isReleasedWhenClosed = false
        made.contentView = web
        return made
    }()
    private var busy = false

    private func ask(_ script: String, _ values: [String: Any] = [:]) async -> String {
        await withCheckedContinuation { (next: CheckedContinuation<String, Never>) in
            web.callAsyncJavaScript(script, arguments: values, in: nil, in: .defaultClient) { result in
                if case .success(let value) = result { next.resume(returning: (value as? String) ?? "") } else { next.resume(returning: "error") }
            }
        }
    }

    private static let state = """
    if (document.querySelector('footer [contenteditable="true"]')) return 'chat';
    if (document.querySelector('[data-animate-modal-popup="true"], [role="dialog"]') && /invalid|not on whatsapp|isn.t on whatsapp/i.test(document.body.innerText)) return 'nochat';
    if (document.querySelector('canvas[aria-label], [data-ref] canvas') || /link with phone number|scan (?:the|to)|linked devices/i.test(document.body.innerText)) return 'link';
    if (document.querySelector('#side, #pane-side')) return 'home';
    return 'wait';
    """
    private static let press = """
    const find = () => document.querySelector('[data-icon="wds-ic-send-filled"], [data-icon="send"], [data-testid="send"], button[aria-label="Send"], [role="button"][aria-label="Send"]');
    for (let i = 0; i < 40; i++) { const hit = find(); if (hit) { (hit.closest('button, [role="button"]') || hit).click(); return 'pressed'; } await new Promise(k => setTimeout(k, 150)); }
    return 'none';
    """

    private func wait(_ seconds: Double) async -> String {
        let end = Date().addingTimeInterval(seconds)
        var seen = "wait"
        while Date() < end {
            seen = await ask(Self.state)
            if seen == "chat" || seen == "nochat" || seen == "link" { return seen }
            try? await Task.sleep(nanoseconds: 350_000_000)
        }
        return seen
    }

    /// `number` with its country code, digits only.
    func send(to number: String, text: String, picture: Data?) async -> Outcome {
        guard !busy else { return .changed }
        busy = true
        defer { busy = false; if web.title != nil, window.frame.minX < -10000 { window.orderOut(nil) } }
        var link = URLComponents(string: "https://web.whatsapp.com/send")
        link?.queryItems = [URLQueryItem(name: "phone", value: number)] + (picture == nil ? [URLQueryItem(name: "text", value: text)] : [])
        guard let url = link?.url else { return .noChat }
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderFrontRegardless()
        web.load(URLRequest(url: url))
        try? await Task.sleep(nanoseconds: 900_000_000)
        switch await wait(32) {
        case "link": return .needsLink
        case "nochat": return .noChat
        case "chat": break
        default: return .changed
        }
        try? await Task.sleep(nanoseconds: 700_000_000)
        if let picture {
            let put = await ask("""
            const box = document.querySelector('footer [contenteditable="true"]'); if (!box) return 'none';
            const bytes = Uint8Array.from(atob(data), c => c.charCodeAt(0)), kit = new DataTransfer();
            kit.items.add(new File([bytes], 'KeyDo.png', { type: 'image/png' })); box.focus();
            box.dispatchEvent(new ClipboardEvent('paste', { clipboardData: kit, bubbles: true, cancelable: true }));
            for (let i = 0; i < 40; i++) { await new Promise(k => setTimeout(k, 150)); const more = [...document.querySelectorAll('[contenteditable="true"]')].filter(x => !x.closest('footer') && !x.closest('#side')); if (more.length) { if (words) { more[more.length - 1].focus(); document.execCommand('insertText', false, words); } return 'ready'; } }
            return 'none';
            """, ["data": picture.base64EncodedString(), "words": text])
            guard put == "ready" else { return .changed }
        }
        guard await ask(Self.press) == "pressed" else { return .changed }
        // Let it leave this Mac before the page rests.
        try? await Task.sleep(nanoseconds: picture == nil ? 1_800_000_000 : 5_000_000_000)
        let left = await ask("const box = document.querySelector('footer [contenteditable=\"true\"]'); return box ? (box.innerText.trim() ? 'full' : 'empty') : 'none';")
        return left == "empty" ? .sent : .changed
    }

    // MARK: Reading and answering

    struct Chat: Codable, Equatable { var name: String; var last: String; var new: Int }
    struct Line: Codable, Equatable { var mine: Bool; var text: String }

    /// The page with the list of chats. "home", or what is in the way.
    private func home() async -> String {
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderFrontRegardless()
        if web.url?.host != "web.whatsapp.com" { web.load(URLRequest(url: URL(string: "https://web.whatsapp.com")!)) }
        for _ in 0..<80 {
            let ready = await ask("if (document.querySelector('#pane-side [role=\"row\"], #pane-side [role=\"listitem\"]')) return 'home'; if (document.querySelector('canvas[aria-label], [data-ref] canvas') || /link with phone number/i.test(document.body.innerText)) return 'link'; return 'wait';")
            if ready == "home" || ready == "link" { return ready }
            try? await Task.sleep(nanoseconds: 400_000_000)
        }
        return "wait"
    }
    private static let rows = """
    const rows = [...document.querySelectorAll('#pane-side [role="listitem"], #pane-side [role="row"]')];
    const name = row => row.querySelector('span[title]')?.getAttribute('title') || '';
    """

    /// Chats with something new in them. Nil when the phone is not linked or the page changed.
    func waiting() async -> (chats: [Chat]?, needsLink: Bool) {
        guard !busy else { return (nil, false) }
        busy = true
        defer { busy = false; hide() }
        let place = await home()
        guard place == "home" else { return (nil, place == "link") }
        let found = await ask(Self.rows + """
        const seen = new Set();
        return JSON.stringify(rows.map(row => {
          const marks = [...row.querySelectorAll('span[aria-label]')].map(x => x.innerText.trim()).filter(x => /^\\d{1,3}$/.test(x));
          const texts = [...row.querySelectorAll('span[title]')].map(x => x.getAttribute('title'));
          return { name: name(row), last: (texts[1] || '').slice(0, 200), new: marks.length ? parseInt(marks[0]) : 0 };
        }).filter(x => x.name && x.new && !seen.has(x.name) && seen.add(x.name)).slice(0, 12));
        """)
        return ((try? JSONDecoder().decode([Chat].self, from: Data(found.utf8))), false)
    }

    /// Opens a chat from the list by its exact name.
    private func enter(_ chat: String) async -> Bool {
        await ask(Self.rows + """
        const hit = rows.find(row => name(row) === chat); if (!hit) return 'none';
        const at = hit.querySelector('span[title]');
        for (const kind of ['mousedown', 'mouseup', 'click']) at.dispatchEvent(new MouseEvent(kind, { bubbles: true, cancelable: true, view: window }));
        for (let i = 0; i < 40; i++) { await new Promise(k => setTimeout(k, 150)); const head = document.querySelector('#main header'); if (head && head.innerText.includes(chat) && document.querySelector('footer [contenteditable="true"]')) return 'open'; }
        return 'none';
        """, ["chat": chat]) == "open"
    }

    /// The last words of one chat, newest at the end.
    func read(_ chat: String) async -> [Line]? {
        guard !busy else { return nil }
        busy = true
        defer { busy = false; hide() }
        guard await home() == "home", await enter(chat) else { return nil }
        try? await Task.sleep(nanoseconds: 600_000_000)
        let found = await ask("""
        const all = [...document.querySelectorAll('#main .message-in, #main .message-out')].slice(-10);
        return JSON.stringify(all.map(x => ({ mine: x.classList.contains('message-out'), text: (x.querySelector('.selectable-text')?.innerText || '').slice(0, 600) })).filter(x => x.text));
        """)
        return try? JSONDecoder().decode([Line].self, from: Data(found.utf8))
    }

    /// An approved answer into one chat of the list.
    func answer(_ chat: String, _ text: String) async -> Outcome {
        guard !busy else { return .changed }
        busy = true
        defer { busy = false; hide() }
        let place = await home()
        guard place == "home" else { return place == "link" ? .needsLink : .changed }
        guard await enter(chat) else { return .changed }
        // The name is looked at once more right before the words go in, so nothing lands in another chat.
        let put = await ask("""
        const head = document.querySelector('#main header'), box = document.querySelector('footer [contenteditable="true"]');
        if (!head || !box || !head.innerText.includes(chat) || box.innerText.trim()) return 'none';
        box.focus(); document.execCommand('insertText', false, words); await new Promise(k => setTimeout(k, 400));
        return box.innerText.trim() ? 'ready' : 'none';
        """, ["chat": chat, "words": text])
        guard put == "ready", await ask(Self.press) == "pressed" else { return .changed }
        try? await Task.sleep(nanoseconds: 1_600_000_000)
        return await ask("const box = document.querySelector('footer [contenteditable=\"true\"]'); return box && !box.innerText.trim() ? 'empty' : 'full';") == "empty" ? .sent : .changed
    }
    private func hide() { if window.frame.minX < -10000 { window.orderOut(nil) } }

    // MARK: Calling

    /// Opens the chat in the WhatsApp app and presses its call button. WhatsApp has no other way in for calls.
    static func call(_ number: String, video: Bool) async -> Bool {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "net.whatsapp.WhatsApp"), let link = URL(string: "whatsapp://send?phone=" + number), AXIsProcessTrusted() else { return false }
        _ = try? await NSWorkspace.shared.open([link], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        for turn in 0..<14 {
            try? await Task.sleep(nanoseconds: turn == 0 ? 1_800_000_000 : 600_000_000)
            guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: "net.whatsapp.WhatsApp").first else { continue }
            let id = running.processIdentifier
            let pressed = await Task.detached(priority: .userInitiated) { () -> Bool in
                let wanted = video ? "video call" : "voice call|audio call"
                if KDPress.press(id, wanted) { return true }
                // Newer versions keep both behind one button.
                guard KDPress.press(id, "^(?:start )?call$|^call (?:options|menu)$") else { return false }
                Thread.sleep(forTimeInterval: 0.7)
                return KDPress.press(id, wanted + (video ? "|^video$" : "|^voice$|^audio$"))
            }.value
            if pressed { return true }
        }
        return false
    }

    /// The code to scan, once.
    func showLink() {
        window.styleMask = [.titled, .closable]
        window.setContentSize(NSSize(width: 1000, height: 720))
        window.center()
        if web.url == nil { web.load(URLRequest(url: URL(string: "https://web.whatsapp.com")!)) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

/// Presses a button in another app by the name it gives to screen readers.
enum KDPress {
    nonisolated static func press(_ app: pid_t, _ pattern: String) -> Bool {
        let root = AXUIElementCreateApplication(app)
        AXUIElementSetMessagingTimeout(root, 0.6)
        var line: [AXUIElement] = [root], seen = 0
        while !line.isEmpty, seen < 5000 {
            let here = line.removeFirst()
            seen += 1
            let role = text(here, kAXRoleAttribute)
            if role == kAXButtonRole as String || role == kAXMenuItemRole as String || role == kAXMenuButtonRole as String || role == kAXPopUpButtonRole as String {
                for name in [text(here, kAXDescriptionAttribute), text(here, kAXTitleAttribute), text(here, kAXHelpAttribute)] where !name.isEmpty {
                    if name.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil { return AXUIElementPerformAction(here, kAXPressAction as CFString) == .success }
                }
            }
            var inside: CFTypeRef?
            if AXUIElementCopyAttributeValue(here, kAXChildrenAttribute as CFString, &inside) == .success, let more = inside as? [AXUIElement] { line.append(contentsOf: more) }
        }
        return false
    }
    nonisolated private static func text(_ item: AXUIElement, _ name: String) -> String {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(item, name as CFString, &value) == .success ? (value as? String ?? "") : ""
    }
}
