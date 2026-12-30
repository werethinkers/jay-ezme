// EzMeGeminiPage.swift
// For people without an AI key: KeyDo asks the person's own Gemini page (gemini.google.com), in a page nobody sees, and brings the answer or the picture back.
// It is off until the person turns it on, uses their own sign-in, and asks one thing at a time. With a key, the official service is used instead.
// Google can change the page at any time; then KeyDo says so and nothing is lost.
import SwiftUI
import WebKit
#if canImport(ImagePlayground)
import ImagePlayground
#endif

@MainActor final class KDGeminiPage {
    static let shared = KDGeminiPage()
    static let key = "keydoGeminiPage", site = "https://gemini.google.com/app"
    static var on: Bool { UserDefaults.standard.bool(forKey: key) }

    private lazy var web: WKWebView = {
        let setup = WKWebViewConfiguration()
        setup.websiteDataStore = .default()
        let page = WKWebView(frame: NSRect(x: 0, y: 0, width: 1200, height: 900), configuration: setup)
        page.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.4 Safari/605.1.15"
        KDRestingWindow.keepAwake(page)
        return page
    }()
    private lazy var window: KDRestingWindow = {
        let made = KDRestingWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 900), styleMask: [.borderless], backing: .buffered, defer: false)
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

    enum Problem: LocalizedError {
        case busy, signIn, first, changed
        var errorDescription: String? {
            switch self {
            case .busy: return "Still working on the last one"
            case .signIn: return "Sign in to Google once in KeyDo\u{2019}s browser"
            // Google shows its terms the first time. Only the person can say yes to those.
            case .first: return "Open Gemini once and press Chat with Gemini"
            case .changed: return "Gemini\u{2019}s page did not answer. Try again, or add a free Google key in Settings, AI"
            }
        }
    }

    /// Opens a new talk and sends the words.
    private func send(_ words: String) async throws {
        window.rest()
        web.load(URLRequest(url: URL(string: Self.site)!))
        var place = "wait"
        for _ in 0..<70 {
            try? await Task.sleep(nanoseconds: 400_000_000)
            if web.url?.host == "accounts.google.com" { throw Problem.signIn }
            place = await ask("return document.querySelector('rich-textarea [contenteditable=\"true\"], .ql-editor[contenteditable=\"true\"], [role=\"textbox\"][contenteditable=\"true\"]') ? 'ready' : 'wait';")
            if place == "ready" { break }
        }
        guard place == "ready" else {
            let welcome = await ask("return /chat with gemini|use gemini|sign in/i.test(document.body.innerText) ? 'yes' : 'no';")
            throw welcome == "yes" ? Problem.first : Problem.changed
        }
        let sent = await ask("""
        const nap = ms => new Promise(k => setTimeout(k, ms));
        const box = document.querySelector('rich-textarea [contenteditable="true"], .ql-editor[contenteditable="true"], [role="textbox"][contenteditable="true"]');
        box.focus(); document.execCommand('selectAll'); document.execCommand('insertText', false, words); await nap(350);
        if (!box.innerText.trim()) { const line = document.createElement('p'); line.textContent = words; box.replaceChildren(line); box.dispatchEvent(new Event('input', { bubbles: true })); await nap(350); }
        for (let i = 0; i < 25; i++) {
          const go = [...document.querySelectorAll('button')].find(x => !x.disabled && x.getAttribute('aria-disabled') !== 'true' && (/send/i.test(x.getAttribute('aria-label') || '') || x.classList.contains('send-button')));
          if (go) { go.click(); return 'sent'; } await nap(160);
        }
        box.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true, cancelable: true }));
        await nap(700); return box.innerText.trim() ? 'none' : 'sent';
        """, ["words": words])
        guard sent == "sent" else { throw Problem.changed }
    }
    private func rest() { busy = false; window.orderOut(nil) }

    func words(_ prompt: String) async throws -> String {
        guard !busy else { throw Problem.busy }
        busy = true
        defer { rest() }
        try await send(String(prompt.prefix(9000)))
        var last = "", still = 0
        for _ in 0..<110 {
            try? await Task.sleep(nanoseconds: 450_000_000)
            let now = await ask("const all = document.querySelectorAll('model-response message-content, .model-response-text'); return all.length ? all[all.length - 1].innerText.trim() : '';")
            if !now.isEmpty, now == last { still += 1 } else { still = 0 }
            last = now
            if still >= 4 { return last }
        }
        if last.isEmpty { throw Problem.changed }
        return last
    }

    func picture(_ words: String) async throws -> Data {
        guard await KDAccount.has("gmail") else { throw Problem.signIn }
        guard !busy else { throw Problem.busy }
        busy = true
        defer { rest() }
        try await send("Create one image, no text answer: " + words)
        for _ in 0..<150 {
            try? await Task.sleep(nanoseconds: 800_000_000)
            let found = await ask("""
            const all = [...document.querySelectorAll('model-response img, .model-response-text img, generated-image img')].filter(x => x.complete && x.naturalWidth > 400);
            const hit = all[all.length - 1]; if (!hit) return '';
            try {
              // The picture as it is shown, in full size. Its own address is often gone by now.
              const paper = document.createElement('canvas'); paper.width = hit.naturalWidth; paper.height = hit.naturalHeight; paper.getContext('2d').drawImage(hit, 0, 0);
              const made = paper.toDataURL('image/png'); if (made.length > 20000) return 'data:' + made.split(',')[1];
            } catch (e) {}
            try {
              const got = await fetch(hit.src, { credentials: 'include' }), raw = new Uint8Array(await got.arrayBuffer());
              if (raw.length > 20000) { let text = ''; for (let i = 0; i < raw.length; i += 32768) text += String.fromCharCode.apply(null, raw.subarray(i, i + 32768)); return 'data:' + btoa(text); }
            } catch (e) {}
            hit.scrollIntoView({ block: 'center' }); await new Promise(k => setTimeout(k, 500));
            const at = hit.getBoundingClientRect(); return 'at:' + [at.x, at.y, at.width, at.height].join(',');
            """)
            if found.hasPrefix("data:"), let data = Data(base64Encoded: String(found.dropFirst(5))) { return data }
            if found.hasPrefix("at:") {
                let place = found.dropFirst(3).split(separator: ",").compactMap { Double($0) }
                guard place.count == 4, place[2] > 100 else { continue }
                let setup = WKSnapshotConfiguration()
                setup.rect = CGRect(x: place[0], y: place[1], width: place[2], height: place[3])
                setup.snapshotWidth = NSNumber(value: 1024)
                if let image = try? await web.takeSnapshot(configuration: setup), let png = image.kdPNG { return png }
            }
        }
        throw Problem.changed
    }
}

extension NSImage {
    var kdPNG: Data? { tiffRepresentation.flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) } }
}

/// Apple's own picture maker: free, on this Mac, in drawn styles. Needs Apple Intelligence.
enum KDApplePicture {
    static func make(_ words: String) async -> Data? {
        #if canImport(ImagePlayground)
        if #available(macOS 15.4, *) {
            guard let maker = try? await ImageCreator(), let style = maker.availableStyles.first(where: { $0 == .illustration }) ?? maker.availableStyles.first else { return nil }
            do {
                for try await one in maker.images(for: [.text(String(words.prefix(300)))], style: style, limit: 1) {
                    return NSBitmapImageRep(cgImage: one.cgImage).representation(using: .png, properties: [:])
                }
            } catch { return nil }
        }
        #endif
        return nil
    }
}
