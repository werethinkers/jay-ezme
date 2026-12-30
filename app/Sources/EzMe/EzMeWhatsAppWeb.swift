// EzMeWhatsAppWeb.swift
// Sends a message or a picture on WhatsApp without leaving the app in use. It drives web.whatsapp.com in a page of its own, linked once with
// the person's phone (WhatsApp, Settings, Linked devices). Only the person's own yes starts it, after they saw exactly what goes out, one chat at a time.
// WhatsApp can change its page at any time. When the page could not even be made ready, the WhatsApp app on this Mac does it instead.
import SwiftUI
import WebKit
import ApplicationServices

@MainActor final class KDWhatsApp: NSObject, WKNavigationDelegate, WKUIDelegate {
    static let shared = KDWhatsApp()
    /// `notReady`: nothing was pressed, so another way may be tried. `changed`: it may have gone out, so nothing is tried again.
    enum Outcome: Equatable { case sent, needsLink, noChat, notReady, changed }

    private lazy var web: WKWebView = {
        let setup = WKWebViewConfiguration()
        // The picture tests run beside the real KeyDo and must never touch its WhatsApp.
        setup.websiteDataStore = KDShots.on ? .nonPersistent() : .default()
        let page = WKWebView(frame: NSRect(x: 0, y: 0, width: 1100, height: 760), configuration: setup)
        page.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.4 Safari/605.1.15"
        page.navigationDelegate = self
        page.uiDelegate = self
        KDRestingWindow.keepAwake(page)
        return page
    }()
    private lazy var window: KDRestingWindow = {
        let made = KDRestingWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        made.title = "Link WhatsApp"
        made.isReleasedWhenClosed = false
        made.contentView = web
        return made
    }()
    private var busy = false
    /// Set once the list of chats was seen, taken back when WhatsApp asks for the phone again.
    static let linkedKey = "keydoWhatsAppLinked"
    static var linked: Bool { UserDefaults.standard.bool(forKey: linkedKey) }

    private func ask(_ script: String, _ values: [String: Any] = [:]) async -> String {
        await withCheckedContinuation { (next: CheckedContinuation<String, Never>) in
            web.callAsyncJavaScript(script, arguments: values, in: nil, in: .defaultClient) { result in
                if case .success(let value) = result { next.resume(returning: (value as? String) ?? "") } else { next.resume(returning: "error") }
            }
        }
    }

    private static let state = """
    if (document.querySelector('footer [contenteditable="true"], #main [contenteditable="true"][role="textbox"]')) return 'chat';
    if (document.querySelector('[data-animate-modal-popup="true"], [role="dialog"]') && /invalid|not on whatsapp|isn.t on whatsapp/i.test(document.body.innerText)) return 'nochat';
    if (document.querySelector('canvas[aria-label], [data-ref] canvas') || /link with phone number|scan (?:the|to)|linked devices/i.test(document.body.innerText)) return 'link';
    if (document.querySelector('#side, #pane-side')) return 'home';
    return 'wait';
    """
    /// The write box, the Send button in any language (WhatsApp keeps the name of its icon), and a press the way a hand does it.
    private static let hands = """
    const nap = ms => new Promise(k => setTimeout(k, ms));
    const box = () => document.querySelector('footer [contenteditable="true"]') || document.querySelector('#main [contenteditable="true"][role="textbox"]');
    const caption = () => [...document.querySelectorAll('[contenteditable="true"]')].filter(x => !x.closest('footer') && !x.closest('#side') && x !== box()).pop();
    const button = () => {
      const icon = [...document.querySelectorAll('[data-icon]')].filter(x => /(^|-)send(-|$)/i.test(x.getAttribute('data-icon')) && x.getClientRects().length).pop();
      const named = [...document.querySelectorAll('button, [role="button"]')].filter(x => /^(send|enviar|envoyer|senden|invia|verzenden|भेजें)$/i.test((x.getAttribute('aria-label') || '').trim()) && x.getClientRects().length).pop();
      const hit = named || icon; return hit ? (hit.closest('button, [role="button"]') || hit) : null;
    };
    const press = at => { for (const kind of ['pointerdown', 'mousedown', 'pointerup', 'mouseup', 'click']) at.dispatchEvent(new (kind.startsWith('pointer') ? PointerEvent : MouseEvent)(kind, { bubbles: true, cancelable: true, view: window, button: 0 })); };
    const text = at => at ? (at.innerText || '') : '';
    // Compared by letters and numbers only: WhatsApp draws emoji as pictures and changes spaces.
    const bare = words => (words || '').replace(/[^\\p{L}\\p{N}]/gu, '');
    const holds = (at, words) => !at ? false : bare(words) ? bare(text(at)) === bare(words) : !!(text(at).trim() || at.querySelector('img'));
    // The page has no keyboard while it works out of sight, so the box is told that it is the one in use.
    const hold = at => {
      at.focus();
      if (!document.hasFocus()) { at.dispatchEvent(new FocusEvent('focus')); at.dispatchEvent(new FocusEvent('focusin', { bubbles: true })); }
      const here = getSelection(); here.selectAllChildren(at); document.dispatchEvent(new Event('selectionchange')); return here;
    };
    const clear = async at => {
      if (!at || !text(at).trim()) return true;
      hold(at); document.execCommand('delete'); await nap(150);
      if (text(at).trim()) { hold(at); at.dispatchEvent(new InputEvent('beforeinput', { inputType: 'deleteContentBackward', bubbles: true, cancelable: true })); await nap(150); }
      return !text(at).trim();
    };
    const write = async (at, words) => {
      if (!at) return false;
      if (holds(at, words)) return true;
      const typed = () => document.execCommand('insertText', false, words);
      const pasted = () => { const kit = new DataTransfer(); kit.setData('text/plain', words); at.dispatchEvent(new ClipboardEvent('paste', { clipboardData: kit, bubbles: true, cancelable: true })); };
      const told = () => at.dispatchEvent(new InputEvent('beforeinput', { inputType: 'insertText', data: words, bubbles: true, cancelable: true }));
      for (const way of words.includes('\\n') ? [pasted, typed, told] : [typed, pasted, told]) {
        await clear(at); hold(at).collapseToEnd(); await nap(60); way();
        for (let i = 0; i < 7; i++) { await nap(120); if (holds(at, words)) return true; }
      }
      return false;
    };
    // With an empty write box WhatsApp shows the microphone. A Send button then means the picture is up and waits.
    const shown = async turns => { for (let i = 0; i < turns; i++) { await nap(150); if (button()) return true; } return false; };
    const kit = data => { const made = new DataTransfer(); made.items.add(new File([Uint8Array.from(atob(data), c => c.charCodeAt(0))], 'KeyDo.png', { type: 'image/png' })); return made; };
    const menu = async () => { const plus = document.querySelector('footer [data-icon*="plus"], footer [data-icon*="attach"], footer [data-icon*="clip"]'); if (plus) press(plus.closest('button, [role="button"]') || plus); await nap(600); };
    """
    private static let paste = """
    const base = box(); if (!base) return 'no box';
    if (!(await clear(base)) || button()) return 'draft';
    hold(base); base.dispatchEvent(new ClipboardEvent('paste', { clipboardData: kit(data), bubbles: true, cancelable: true }));
    return (await shown(30)) ? 'ok' : 'no';
    """
    private static let attach = """
    if (button()) return 'ok';
    const files = () => [...document.querySelectorAll('input[type="file"]')], fit = () => files().find(x => /image/.test(x.accept) && /video/.test(x.accept)) || files().find(x => /image/.test(x.accept));
    if (!fit()) await menu();
    const file = fit(); if (!file) return 'no';
    file.files = kit(data).files; file.dispatchEvent(new Event('change', { bubbles: true }));
    return (await shown(30)) ? 'ok' : 'no';
    """
    /// Presses "Photos and videos". WhatsApp then asks for a file, and KeyDo hands over the picture instead of opening a window.
    private static let choose = """
    const items = () => [...document.querySelectorAll('[role="menuitem"], [role="menu"] li, li [role="button"], li, [role="button"]')].filter(x => !x.closest('#side') && !x.closest('header') && x.getClientRects().length);
    const right = () => items().find(x => { const icon = x.querySelector('[data-icon]'); return icon && /media|image|photo|gallery/i.test(icon.getAttribute('data-icon')); }) || items().find(x => /^(photos?|fotos?|bilder|immagini|imágenes|फ़ोटो)/i.test(text(x).trim()));
    const hit = right(); if (!hit) return 'no'; press(hit); return 'pressed';
    """
    /// What the page looks like when nothing worked: names of icons only, no words of any chat.
    private static let look = """
    const names = [...new Set([...document.querySelectorAll('footer [data-icon], [role="menu"] [data-icon], [role="menuitem"] [data-icon], li [data-icon]')].map(x => x.getAttribute('data-icon')))].slice(0, 12).join(' ');
    return document.visibilityState + ', ' + names + ', files ' + [...document.querySelectorAll('input[type="file"]')].map(x => (x.accept || 'any').slice(0, 20)).join(' ');
    """
    private static let caption = """
    const all = [...document.querySelectorAll('[contenteditable="true"]')].filter(x => !x.closest('#side') && x.getClientRects().length), own = all.filter(x => !x.closest('#main footer'));
    return (await write((own.length ? own : all).pop(), words)) ? 'ok' : 'no';
    """
    /// Presses Send and looks if it really left. "none" means nothing was pressed: no button, or the box does not hold exactly what was approved.
    private static let send = """
    if (!big && !holds(box(), words)) return 'none';
    let at = null; for (let i = 0; i < 40 && !(at = button()); i++) await nap(150);
    if (!at) return 'none';
    press(at);
    let gone = false; for (let i = 0; i < 40 && !gone; i++) { await nap(150); gone = !button() || (!big && !text(box()).trim()); }
    if (!gone) return 'stuck';
    // Until WhatsApp shows its first tick, so the page never rests while a picture is still on its way.
    for (let i = 0; i < 100; i++) { await nap(250); const last = [...document.querySelectorAll('#main .message-out')].pop(); if (last && last.querySelector('[data-icon*="check"]') && !last.querySelector('[data-icon*="msg-time"]')) break; }
    return 'gone';
    """

    /// WhatsApp's own loading picture, with how far it is. Empty when the page shows anything else, or without internet.
    private static let splash = """
    if (!navigator.onLine || document.querySelector('#side, #pane-side, canvas')) return '';
    const text = document.body ? document.body.innerText : '', bar = document.querySelector('progress');
    return text.length < 400 && (bar || /end-to-end encrypted/i.test(text)) ? 'at ' + (bar ? bar.value : '') + ' ' + text : '';
    """
    /// Throws away what WhatsApp kept in KeyDo's browser and opens it fresh. The code has to be scanned once more after it.
    private func mend() async {
        web.loadHTMLString("", baseURL: nil)
        try? await Task.sleep(nanoseconds: 500_000_000)
        await KDAddress.clear("web.whatsapp.com")
        UserDefaults.standard.set(false, forKey: Self.linkedKey)
        web.load(URLRequest(url: Self.front))
        try? await Task.sleep(nanoseconds: 900_000_000)
    }
    private static let front = URL(string: "https://web.whatsapp.com")!

    private func wait(_ seconds: Double) async -> String {
        let end = Date().addingTimeInterval(seconds)
        var seen = "wait", mark = "", since = Date()
        while Date() < end {
            seen = await ask(Self.state)
            if seen == "chat" || seen == "nochat" || seen == "link" { return seen }
            // The loading picture that does not move is not worth the whole wait.
            let now = await ask(Self.splash)
            if now != mark { mark = now; since = Date() } else if !now.isEmpty, now != "error", Date().timeIntervalSince(since) > 14 { return "stuck" }
            try? await Task.sleep(nanoseconds: 350_000_000)
        }
        return seen
    }

    /// The picture for the moment WhatsApp asks for a file.
    private var handing: URL?
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor @Sendable ([URL]?) -> Void) {
        completionHandler(handing.map { [$0] })
    }

    /// Opens one chat and puts the message or the picture in it. Nothing is sent yet.
    private func fill(_ number: String, _ text: String, _ picture: Data?) async -> (Outcome?, String) {
        var link = URLComponents(string: "https://web.whatsapp.com/send")
        // WhatsApp puts the words of the link in its box by itself.
        link?.queryItems = [URLQueryItem(name: "phone", value: number)] + (picture == nil ? [URLQueryItem(name: "text", value: text)] : [])
        guard let url = link?.url else { return (.noChat, "") }
        window.rest()
        web.load(URLRequest(url: url))
        try? await Task.sleep(nanoseconds: 900_000_000)
        let place = await wait(32)
        if place == "chat" || place == "link" { UserDefaults.standard.set(place == "chat", forKey: Self.linkedKey) }
        switch place {
        case "link": return (.needsLink, place)
        case "nochat": return (.noChat, place)
        case "chat": break
        default: return (.notReady, place)
        }
        try? await Task.sleep(nanoseconds: 700_000_000)
        if let picture { return await put(picture, text) }
        let there = await ask(Self.hands + "for (let i = 0; i < 20; i++) { if (holds(box(), words)) return 'typed'; await nap(150); } return (await write(box(), words)) ? 'typed' : 'none';", ["words": text])
        return there == "typed" ? (nil, there) : (.notReady, "text " + there)
    }
    /// Three ways to hand over a picture, each only when the one before did not work.
    private func put(_ picture: Data, _ words: String) async -> (Outcome?, String) {
        let data = ["data": picture.base64EncodedString()]
        var way = "paste", done = await ask(Self.hands + Self.paste, data)
        if done == "draft" { return (.notReady, "an unsent message is in that chat") }
        if done != "ok" { way = "attach"; done = await ask(Self.hands + Self.attach, data) }
        if done != "ok" {
            way = "choose"
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("KeyDo-" + UUID().uuidString + ".png")
            if (try? picture.write(to: file)) != nil {
                handing = file
                if await ask(Self.hands + Self.choose) == "no" { _ = await ask(Self.hands + "await menu(); return '';"); _ = await ask(Self.hands + Self.choose) }
                done = await ask(Self.hands + "return (await shown(34)) ? 'ok' : 'no';")
                handing = nil
                try? FileManager.default.removeItem(at: file)
            }
        }
        guard done == "ok" else { return (.notReady, "picture no, " + (await ask(Self.look))) }
        guard !words.isEmpty else { return (nil, way) }
        // Without its caption the words go out as a message of their own right after the picture.
        return (nil, await ask(Self.hands + Self.caption, ["words": words]) == "ok" ? way : way + " apart")
    }

    /// `number` with its country code, digits only.
    func send(to number: String, text: String, picture: Data?) async -> Outcome {
        guard !busy else { return .notReady }
        busy = true
        defer { busy = false; hide() }
        let filled = await fill(number, text, picture)
        if let problem = filled.0 {
            if problem == .noChat { return .noChat }
            // The page did not get ready. WhatsApp itself is on many Macs and can do the same, in sight for a moment.
            if let done = await Self.throughApp(number, text: text, picture: picture), done != .notReady { return done }
            guard filled.1 == "stuck" else { return problem }
            // Nothing went out. The page is put right now, so the next try works or shows the code to scan.
            return await home() == "home" ? .notReady : .needsLink
        }
        switch await ask(Self.hands + Self.send, ["words": text, "big": picture != nil]) {
        case "none": return await Self.throughApp(number, text: text, picture: picture) ?? .notReady
        case "gone":
            if filled.1.hasSuffix(" apart") {
                guard await fill(number, text, nil).0 == nil, await ask(Self.hands + Self.send, ["words": text, "big": false]) == "gone" else { return .changed }
            }
            return .sent
        default: return .changed
        }
    }

    /// Everything but the last press, in the person's own chat with themselves, and then it is taken out again. Says how far it came.
    func rehearse(picture: Data?) async -> String {
        guard !busy else { return "busy" }
        busy = true
        defer { busy = false; hide() }
        let place = await home()
        guard place == "home" else { return place == "link" ? "not linked, press Link" : place == "stuck" ? "WhatsApp is stuck, press Open" : "WhatsApp did not open" }
        let me = await mine()
        guard !me.isEmpty else { return "own number not found" }
        let button = Self.hands + "return (await shown(30)) ? 'yes' : 'no';"
        var said: [String] = []
        for one in [nil, picture] where said.isEmpty || one != nil {
            let kind = one == nil ? "text" : "picture", filled = await fill(me, "KeyDo test", one)
            let ready = filled.0 == nil ? await ask(button) == "yes" : false
            said.append(ready ? kind + " ready" + (one == nil ? "" : " (" + filled.1 + ")") : kind + " failed: " + (filled.0 == nil ? "no send button" : filled.1))
            if one == nil { _ = await ask(Self.hands + "await clear(box()); await nap(400); return '';") }
        }
        // The page is loaded again, which throws the unsent picture away.
        web.load(URLRequest(url: Self.front))
        return said.joined(separator: ", ") + ". Nothing was sent"
    }
    /// The number this WhatsApp belongs to, as WhatsApp's page keeps it.
    private func mine() async -> String {
        let kept = await ask("return localStorage.getItem('last-wid-md') || localStorage.getItem('last-wid') || '';")
        return String(kept.filter { $0.isNumber || $0 == ":" || $0 == "@" }.prefix { $0.isNumber })
    }
    /// Looks once if the phone is linked, without opening a chat. For the Accounts page.
    func look() async { guard !busy else { return }; busy = true; defer { busy = false; hide() }; _ = await home() }
    /// A real message to oneself. Only from the button in Accounts.
    func testMyself() async -> Outcome {
        guard await home() == "home" else { return .needsLink }
        let me = await mine()
        return me.isEmpty ? .notReady : await send(to: me, text: "Hello from KeyDo. Sending works.", picture: nil)
    }

    // MARK: Through the WhatsApp app

    /// Opens the chat in WhatsApp for Mac, puts the message in and presses its Send button. Nil when that is not possible here.
    static func throughApp(_ number: String, text: String, picture: Data?) async -> Outcome? {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "net.whatsapp.WhatsApp"), AXIsProcessTrusted() else { return nil }
        var link = URLComponents(string: "whatsapp://send")
        link?.queryItems = [URLQueryItem(name: "phone", value: number)] + (picture == nil ? [URLQueryItem(name: "text", value: text)] : [])
        guard let url = link?.url else { return nil }
        let before = NSWorkspace.shared.frontmostApplication
        _ = try? await NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: "net.whatsapp.WhatsApp").first else { return nil }
        if let picture {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setData(picture, forType: .png)
            running.activate(options: [])
            try? await Task.sleep(nanoseconds: 500_000_000)
            // The person looked away or opened something else: then nothing is pasted anywhere.
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == running.processIdentifier else { return .notReady }
            await withCheckedContinuation { (next: CheckedContinuation<Void, Never>) in KDKeys.paste(into: running) { next.resume() } }
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if !text.isEmpty { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string); await withCheckedContinuation { (next: CheckedContinuation<Void, Never>) in KDKeys.paste(into: running) { next.resume() } } }
        }
        let id = running.processIdentifier
        for _ in 0..<12 {
            if await Task.detached(priority: .userInitiated, operation: { KDPress.press(id, "^send(?: message)?$") }).value {
                try? await Task.sleep(nanoseconds: 900_000_000)
                before?.activate(options: [])
                return .sent
            }
            try? await Task.sleep(nanoseconds: 450_000_000)
        }
        return .notReady
    }

    // MARK: Reading and answering

    struct Chat: Codable, Equatable { var name: String; var last: String; var new: Int }
    struct Line: Codable, Equatable { var mine: Bool; var text: String }

    /// The page with the list of chats. "home", or what is in the way.
    private func home(shown: Bool = false) async -> String {
        if !shown { window.rest() }
        if web.url?.host != "web.whatsapp.com" { web.load(URLRequest(url: Self.front)) }
        let end = Date().addingTimeInterval(100)
        var mark = "", since = Date(), again = shown && !Self.linked, mended = false
        while Date() < end {
            // Stuck on its loading picture: opened again first. When that does not help and no phone is linked, it starts fresh.
            // A linked phone is never thrown out without a yes.
            let now = await ask(Self.splash)
            if now != mark { mark = now; since = Date() } else if !now.isEmpty, now != "error", Date().timeIntervalSince(since) > (shown ? 9 : 16) {
                if !again { again = true; web.reload(); try? await Task.sleep(nanoseconds: 900_000_000) } else if !Self.linked, !mended { mended = true; await mend() } else { return "stuck" }
                mark = ""
                since = Date()
            }
            let ready = await ask("if (document.querySelector('#pane-side [role=\"row\"], #pane-side [role=\"listitem\"]')) return 'home'; if (document.querySelector('canvas[aria-label], [data-ref] canvas') || /link with phone number/i.test(document.body.innerText)) return 'link'; return 'wait';")
            if ready == "home" || ready == "link" { UserDefaults.standard.set(ready == "home", forKey: Self.linkedKey); return ready }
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
        let put = await ask(Self.hands + """
        const head = document.querySelector('#main header');
        if (!head || !box() || !head.innerText.includes(chat) || text(box()).trim()) return 'none';
        return (await write(box(), words)) ? 'ready' : 'none';
        """, ["chat": chat, "words": text])
        guard put == "ready" else { return .notReady }
        switch await ask(Self.hands + Self.send, ["words": text, "big": false]) {
        case "gone": return .sent
        case "none": return .notReady
        default: return .changed
        }
    }
    private func hide() { if window.resting { window.orderOut(nil) } }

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
        window.wake()
        if web.url == nil || web.url?.host != "web.whatsapp.com" { web.load(URLRequest(url: Self.front)) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            let before = Self.linked
            var place = await home(shown: true)
            if place == "stuck", window.isVisible {
                let ask = NSAlert()
                ask.messageText = "WhatsApp is stuck"
                ask.informativeText = "KeyDo can open it fresh. You then scan the code with your phone once more. Your chats stay on your phone."
                ask.addButton(withTitle: "Open it fresh")
                ask.addButton(withTitle: "Not now")
                guard ask.runModal() == .alertFirstButtonReturn else { return }
                await mend()
                place = await home(shown: true)
            }
            // The code is on the screen. As soon as the chats appear the phone is linked and the window has done its work.
            while window.isVisible, !window.resting, place == "link" {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                if await ask("return document.querySelector('#pane-side [role=\"row\"], #pane-side [role=\"listitem\"]') ? 'home' : '';") == "home" { place = "home" }
            }
            guard place == "home" else { return }
            UserDefaults.standard.set(true, forKey: Self.linkedKey)
            if !before {
                window.orderOut(nil)
                PillCenter.shared.done("WhatsApp is linked")
            }
        }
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
