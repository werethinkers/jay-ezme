// EzMeWhatsAppWeb.swift
// Sends a message or a picture on WhatsApp without leaving the app in use. It drives web.whatsapp.com in a page of its own, linked once with
// the person's phone (WhatsApp, Settings, Linked devices). Only the person's own command starts it, one chat at a time, and every send can be stopped first.
// WhatsApp can change its page at any time. Then nothing is sent: the chat opens in WhatsApp with the message ready.
import SwiftUI
import WebKit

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
